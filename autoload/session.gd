extends Node
## Session (autoload): who is playing right now (account profile + active character).
## Cloud layout (Firestore):
##   tsm_players/{uid}                       -> account profile
##   tsm_players/{uid}/characters/slot_{n}   -> one character per slot

signal character_loaded(character: Dictionary)
## Fires whenever the active character changes (items, equipment, attribute
## points, level). Stats and screens listen to this to refresh themselves.
signal character_changed
## Kill rewards and picked-up items: {"exp", "gold", "levels_gained", "level", "items": [...]}.
signal reward_granted(summary: Dictionary)

const SCHEMA_VERSION := 1
const MAX_SLOTS := 4

# The nine classes from the design document. These move into a data file later.
const CLASS_IDS := [
	"warrior", "mage", "archer", "rogue", "gunner",
	"extreme", "brawler", "healer", "necromancer",
]
const NAME_PATTERN := "^[A-Za-z0-9_]{3,16}$"    # must match docs/firestore.rules
const NAME_MIN_LENGTH := 3
const NAME_MAX_LENGTH := 16

var character: Dictionary = {}
var slot: int = 0
## Tests can turn this off to change the character without touching the cloud.
var save_enabled: bool = true

## How often gameplay changes (kills, loot) are sent to the cloud.
const AUTOSAVE_SECONDS := 10.0
## A change you make yourself (equip, spend a point) is sent this soon after.
const QUICK_FLUSH_SECONDS := 1.5

var _saving: bool = false
var _dirty: Dictionary = {}       # character fields changed but not saved yet
var _autosave: Timer
var _quick_flush: Timer           # sends a change shortly after it happens


func _ready() -> void:
	FirebaseService.signed_out.connect(clear)
	_autosave = Timer.new()
	_autosave.wait_time = AUTOSAVE_SECONDS
	_autosave.timeout.connect(_on_autosave)
	add_child(_autosave)
	_autosave.start()
	_quick_flush = Timer.new()
	_quick_flush.one_shot = true
	_quick_flush.wait_time = QUICK_FLUSH_SECONDS
	_quick_flush.timeout.connect(_on_autosave)
	add_child(_quick_flush)


func _notification(what: int) -> void:
	# Closing or minimising the game: send what is still waiting.
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		flush()


func has_character() -> bool:
	return not character.is_empty() and slot > 0


func clear() -> void:
	character = {}
	slot = 0
	_dirty.clear()


func profile_path() -> String:
	return "tsm_players/%s" % FirebaseService.uid


func character_path(slot_number: int) -> String:
	return "tsm_players/%s/characters/slot_%d" % [FirebaseService.uid, slot_number]


## Checks a character name. Returns "" when it is fine, otherwise a message
## that tells the player exactly what is wrong. Allowed: A-Z, a-z, 0-9 and _.
func name_problem(char_name: String) -> String:
	if char_name == "":
		return "Enter a name."

	var has_space := false
	var bad: PackedStringArray = []
	for i in char_name.length():
		var code := char_name.unicode_at(i)
		var allowed := (code >= 48 and code <= 57) or (code >= 65 and code <= 90) \
				or (code >= 97 and code <= 122) or code == 95
		if allowed:
			continue
		var ch := char_name[i]
		if ch == " ":
			has_space = true
		elif not bad.has(ch):
			bad.append(ch)

	var shown := " ".join(bad.slice(0, 5))
	if has_space and not bad.is_empty():
		return "Spaces and special characters (%s) are not allowed. Use only letters, numbers and underscores (_)." % shown
	if has_space:
		return "Spaces are not allowed in names. Use an underscore (_) instead."
	if not bad.is_empty():
		return "Special characters (%s) are not allowed. Use only letters, numbers and underscores (_)." % shown
	if char_name.length() < NAME_MIN_LENGTH:
		return "Name must be at least %d characters." % NAME_MIN_LENGTH
	if char_name.length() > NAME_MAX_LENGTH:
		return "Name can be at most %d characters (you typed %d)." % [NAME_MAX_LENGTH, char_name.length()]
	return ""


## Makes sure the account profile document exists.
func ensure_profile() -> Dictionary:
	if not FirebaseService.is_signed_in():
		return _fail("NOT_SIGNED_IN", "Please sign in first.")

	var existing: Dictionary = await FirestoreService.get_document(profile_path())
	if not existing["ok"]:
		return existing
	if existing["found"]:
		return {"ok": true, "created": false}

	var created: Dictionary = await FirestoreService.set_document(profile_path(), {
		"schema_version": SCHEMA_VERSION,
		"email": FirebaseService.user_email,
		"created_at": Time.get_datetime_string_from_system(true),
	})
	if not created["ok"]:
		return created
	return {"ok": true, "created": true}


## Loads a character into Session.character. Result has "found": true/false.
func load_character(slot_number: int = 1) -> Dictionary:
	if not FirebaseService.is_signed_in():
		return _fail("NOT_SIGNED_IN", "Please sign in first.")

	var result: Dictionary = await FirestoreService.get_document(character_path(slot_number))
	if not result["ok"]:
		return result
	if not result["found"]:
		clear()
		return {"ok": true, "found": false}

	character = result["data"]
	_fill_missing_fields()
	slot = slot_number
	character_loaded.emit(character)
	character_changed.emit()
	return {"ok": true, "found": true}


## Creates a new character in an empty slot and makes it the active one.
func create_character(slot_number: int, char_name: String, class_id: String,
		appearance: Dictionary) -> Dictionary:
	if not FirebaseService.is_signed_in():
		return _fail("NOT_SIGNED_IN", "Please sign in first.")

	var problem := name_problem(char_name)
	if problem != "":
		return _fail("INVALID_NAME", problem)
	if not CLASS_IDS.has(class_id):
		return _fail("INVALID_CLASS", "Unknown class: %s" % class_id)
	if slot_number < 1 or slot_number > MAX_SLOTS:
		return _fail("INVALID_SLOT", "Invalid character slot.")

	var existing: Dictionary = await FirestoreService.get_document(character_path(slot_number))
	if not existing["ok"]:
		return existing
	if existing["found"]:
		return _fail("SLOT_TAKEN", "That slot already has a character.")

	var now := Time.get_datetime_string_from_system(true)
	# Starting values are placeholders. M3 (stats) defines the real ones.
	var doc := {
		"schema_version": SCHEMA_VERSION,
		"name": char_name,
		"class_id": class_id,
		"appearance": appearance,
		"level": 1,
		"exp": 0,
		"rebirth": 0,
		"stat_points": 0,
		"gold": 0,
		"current_map": "map_1",
		"inventory": [],
		"equipment": {},
		"created_at": now,
		"updated_at": now,
	}
	# The name reservation and the character are written together, all or
	# nothing, so two players can never end up with the same name.
	var saved: Dictionary = await FirestoreService.create_documents([
		{
			"path": "tsm_names/%s" % char_name.to_lower(),
			"data": {
				"uid": FirebaseService.uid,
				"name": char_name,
				"slot": "slot_%d" % slot_number,
				"created_at": now,
			},
		},
		{"path": character_path(slot_number), "data": doc},
	])
	if not saved["ok"]:
		if saved["error"] == "ALREADY_EXISTS":
			return _fail("NAME_TAKEN", "That character name is already taken.")
		return saved

	character = doc
	_fill_missing_fields()
	slot = slot_number
	character_loaded.emit(character)
	character_changed.emit()
	return {"ok": true}


## Saves only the listed top-level fields of the active character.
func save_fields(fields: Dictionary) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")

	var payload := fields.duplicate(true)
	payload["updated_at"] = Time.get_datetime_string_from_system(true)
	var result: Dictionary = await FirestoreService.update_fields(character_path(slot), payload)
	if result["ok"]:
		character.merge(payload, true)
	return result


# ---------- gameplay changes: applied at once, saved a little later ----------
# Kills and loot happen all the time, so they change the character immediately
# and are sent to the cloud in batches (every few seconds, on sign out, and when
# the game closes). If a save fails, the changes stay waiting and are sent next time.

## Gives EXP and gold (after a kill). Levels up when it can.
func grant_rewards(exp_amount: int, gold_amount: int) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var outcome := Progression.add_exp(_progress_state(), maxi(0, exp_amount))
	var state: Dictionary = outcome["state"]
	var gold_now := int(character.get("gold", 0)) + maxi(0, gold_amount)
	_apply_local({
		"level": state["level"], "exp": state["exp"],
		"stat_points": state["stat_points"], "gold": gold_now,
	})
	var summary := {
		"exp": maxi(0, exp_amount), "gold": maxi(0, gold_amount),
		"levels_gained": outcome["levels_gained"], "level": state["level"],
	}
	reward_granted.emit(summary)
	return {"ok": true, "summary": summary}


## Puts a picked-up item in the bag. Fails if the bag is full.
func collect_item(item_id: String, qty: int = 1) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var outcome := Inventory.add(character["inventory"], item_id, qty)
	if not outcome["ok"]:
		return outcome
	_apply_local({"inventory": outcome["inventory"]})
	reward_granted.emit({"items": [{"item_id": item_id, "qty": qty}]})
	return {"ok": true}


## True when something changed locally and has not reached the cloud yet.
func has_unsaved_changes() -> bool:
	return not _dirty.is_empty()


## Sends everything that is waiting. Safe to call at any time.
func flush() -> Dictionary:
	if _dirty.is_empty():
		return {"ok": true}
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	if not save_enabled:
		_dirty.clear()
		return {"ok": true}
	if _saving:
		return _fail("BUSY", "Still saving.")

	var keys: Array = _dirty.keys()
	_dirty.clear()
	var fields := {}
	for key in keys:
		fields[key] = character[key]
	fields["updated_at"] = Time.get_datetime_string_from_system(true)

	_saving = true
	var result: Dictionary = await FirestoreService.update_fields(character_path(slot), fields)
	_saving = false
	if not result["ok"]:
		for key in keys:
			_dirty[key] = true     # try again next time
	return result


func _apply_local(fields: Dictionary, notify: bool = true) -> void:
	character.merge(fields.duplicate(true), true)
	for key in fields:
		_dirty[key] = true
	if save_enabled and _quick_flush != null and _quick_flush.is_stopped():
		_quick_flush.start()
	if notify:
		character_changed.emit()


func _on_autosave() -> void:
	if not _dirty.is_empty() and has_character() and not _saving:
		flush()


# ---------- crafting ----------

var _craft_busy: bool = false


## Crafts a recipe (1 to 10 at a time): materials and gold are used up, the item is added and
## crafting XP is gained, all saved as one change. A second request during one is refused,
## and a craft that cannot be completed (missing materials, no room) changes nothing.
func craft(recipe_id: String, quantity: int = 1) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	if _craft_busy:
		return _fail("DUPLICATE", "Something is already being crafted.")
	_craft_busy = true
	var result := CraftingBook.craft(character, recipe_id, quantity)
	if result["ok"]:
		_commit(result["fields"])
		EventBus.emit_game_event("item_crafted", {"recipe_id": recipe_id, "item_id": result["output_id"], "quantity": result["output_qty"]})
		if result["leveled_up"]:
			EventBus.emit_game_event("crafting_level_up", {"level": result["level_after"]})
	_craft_busy = false
	return result


## Uses a recipe item ("Recipe: ...") from the bag to learn its recipe.
func use_recipe_item(item_id: String) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var result := CraftingBook.learn(character, item_id)
	if result["ok"]:
		_commit(result["fields"])
		EventBus.emit_game_event("recipe_learned", {"recipe_id": result["recipe_id"]})
	return result


# ---------- enhancement ----------

var _enhance_busy: bool = false
## Tests set this (0 to 100) to decide the roll; otherwise it is random.
var enhance_roll_override: float = -1.0


## One enhancement attempt on a worn or carried piece (by its uid). The stones, gold, any
## charm or scroll and the new level are changed together and saved as one change, and a second
## request while one is running is refused.
func enhance_item(uid: String, use_protection: bool = false, use_blessing: bool = false) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	if _enhance_busy:
		return _fail("DUPLICATE", "An enhancement is already in progress.")
	_enhance_busy = true
	var roll := enhance_roll_override if enhance_roll_override >= 0.0 else randf() * 100.0
	var result := Enhancement.attempt(character, uid, use_protection, use_blessing, roll)
	if result["ok"]:
		_commit(result["fields"])
		EventBus.emit_game_event("item_enhanced", {"item_id": result["item_id"], "success": result["success"],
				"from": result["level_before"], "to": result["level_after"]})
	_enhance_busy = false
	return result


# ---------- party (this session only, never saved) ----------

## The party the local player is in: see PartyBook. Empty when playing alone.
var party: Dictionary = {}


func local_member_id() -> String:
	return "local"


func party_size() -> int:
	return maxi(1, PartyBook.size(party))


func _local_member() -> Dictionary:
	return {"id": local_member_id(), "name": str(character.get("name", "")), "class_id": str(character.get("class_id", "")), "level": int(character.get("level", 1))}


## Starts a party with the local player as the leader.
func create_party() -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	if not party.is_empty():
		return _fail("ALREADY_IN", "You are already in a party.")
	party = PartyBook.create(_local_member(), "party_%d" % int(Time.get_unix_time_from_system()))
	return {"ok": true}


## Someone accepted the leader's invitation (the online backend will call this).
func party_add_member(member: Dictionary) -> Dictionary:
	if party.is_empty():
		return _fail("NO_PARTY", "You are not in a party.")
	var result := PartyBook.add_member(party, member)
	if result["ok"]:
		party = result["party"]
	return result


func party_remove_member(member_id: String) -> Dictionary:
	if party.is_empty():
		return _fail("NO_PARTY", "You are not in a party.")
	var result := PartyBook.remove_member(party, member_id, local_member_id())
	if result["ok"]:
		party = result["party"]
	return result


func leave_party() -> Dictionary:
	return party_remove_member(local_member_id())


## The local player, as the leader, chooses how rewards are shared.
func party_set_rule(key: String, value: String) -> Dictionary:
	if party.is_empty():
		return _fail("NO_PARTY", "You are not in a party.")
	var result := PartyBook.set_rule(party, local_member_id(), key, value)
	if result["ok"]:
		party = result["party"]
	return result


## Shares a kill's rewards with the party by its rules and gives the local player THEIR share
## (EXP and gold now). Returns what to do with the items: "mine" and "ground" are for this
## player's world; "owed" is what other members were assigned (the online backend sends it to them).
func grant_party_kill(rewards: Dictionary, participants: Dictionary = {}) -> Dictionary:
	var people := participants
	if people.is_empty():
		for member_id in PartyBook.member_ids(party):
			people[member_id] = {"damage": 1.0, "nearby": true, "alive": true}
	var shared := PartyBook.distribute(party, rewards, people)
	party = shared["party"]
	var mine_id := local_member_id()
	var my_exp := int(shared["exp"].get(mine_id, 0))
	var my_gold := int(shared["gold"].get(mine_id, 0))
	if my_exp > 0 or my_gold > 0:
		grant_rewards(my_exp, my_gold)
	var owed := {}
	for member_id in shared["items"]:
		if member_id != mine_id and not (shared["items"][member_id] as Array).is_empty():
			owed[member_id] = shared["items"][member_id]
	return {"exp": my_exp, "gold": my_gold, "mine": shared["items"].get(mine_id, []), "ground": shared["ground"], "owed": owed,
			"eligible": shared["eligible"], "shared": shared}


# ---------- Rebirth ----------

var _rebirth_busy: bool = false


## Performs the Rebirth: level back to 1, rank + 1, exactly 5 Rebirth Points, materials
## used up, rewards given. Everything is applied and saved as ONE change, and a second
## request while one is running (or right after it) is refused.
func perform_rebirth() -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	if _rebirth_busy:
		return _fail("DUPLICATE", "A Rebirth is already in progress.")
	_rebirth_busy = true
	var result := RebirthBook.perform(character, int(Time.get_unix_time_from_system()))
	if result["ok"]:
		_commit(result["fields"])
		EventBus.emit_game_event("rebirth_completed", {"rank": result["rank"], "title": result["title"],
				"points": result["points"], "class_id": str(character.get("class_id", ""))})
		if save_enabled:
			flush()                        # save at once (not awaited): the next autosave also retries it
	_rebirth_busy = false
	return result


## Spends Rebirth Points on an attribute.
func allocate_rebirth_points(attribute: String, amount: int = 1) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var result := RebirthBook.allocate(character, attribute, amount)
	if not result["ok"]:
		return result
	_commit(result["fields"])
	return {"ok": true}


## Gives all spent Rebirth Points back (the rank and total points do not change).
func reset_rebirth_allocation() -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var result := RebirthBook.reset_allocation(character)
	if not result["ok"]:
		return result
	_commit(result["fields"])
	return {"ok": true, "price": result["price"]}


## Records a finished Rebirth Trial and gives its Relic.
func complete_rebirth_trial(rank: int) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var result := RebirthBook.complete_trial(character, rank)
	if not result["ok"]:
		return result
	_commit(result["fields"])
	EventBus.emit_game_event("rebirth_trial_completed", {"rank": rank, "relic": result["relic"]})
	return {"ok": true, "relic": result["relic"]}


func buy_rebirth_sigils(quantity: int = 1) -> Dictionary:
	return buy_item("rebirth_sigil", quantity)


# ---------- unlocks (titles, cosmetics, auras, access) ----------

## Records an unlockable on the character (a title, cosmetic, aura or access flag).
func unlock(kind: String, unlock_id: String) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var result := Unlocks.unlock(character, kind, unlock_id)
	if not result["ok"]:
		return result
	if result["new"]:
		_commit({"unlocks": result["unlocks"]})
	return {"ok": true, "new": result["new"]}


## Uses a Title or Cosmetic item from the bag: the item is used up and its unlockable recorded.
func use_unlock_item(item_id: String) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var target := Unlocks.for_item(item_id)
	if target.is_empty():
		return _fail("NOT_USABLE", "That does not unlock anything.")
	if Unlocks.is_unlocked(character, str(target["kind"]), str(target["id"])):
		return _fail("ALREADY_UNLOCKED", "You already have that.")
	var removed := Inventory.remove(character["inventory"], item_id, 1)
	if not removed["ok"]:
		return removed
	var result := Unlocks.unlock(character, str(target["kind"]), str(target["id"]))
	_commit({"inventory": removed["inventory"], "unlocks": result["unlocks"]})
	return {"ok": true, "kind": target["kind"], "id": target["id"], "name": Unlocks.display_name(str(target["kind"]), str(target["id"]))}


## Chooses the title shown beside the character's name ("" for none).
func set_active_title(title_id: String) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	if title_id != "" and not Unlocks.is_unlocked(character, "titles", title_id):
		return _fail("LOCKED", "You have not unlocked that title.")
	var record: Dictionary = Unlocks.normalize(character.get("unlocks"))
	record["active_title"] = title_id
	return _commit({"unlocks": record})


# ---------- skills ----------

func skill_points() -> int:
	return SkillBook.available_points(character) if has_character() else 0


## Learns a skill or raises its rank. Applied at once, saved a moment later.
func learn_skill(skill_id: String) -> Dictionary:
	return _skill_change(SkillBook.learn(character, skill_id))


func equip_skill(skill_id: String, slot_name: String) -> Dictionary:
	return _skill_change(SkillBook.equip(character, skill_id, slot_name))


func unequip_skill(slot_name: String) -> Dictionary:
	return _skill_change(SkillBook.unequip(character, slot_name))


func rank_up_ability(ability_id: String) -> Dictionary:
	return _skill_change(SkillBook.rank_up_ability(character, ability_id))


func complete_trial(kind: String) -> Dictionary:
	return _skill_change(SkillBook.complete_trial(character, kind))


## Forgets all skills and returns the points (costs respec_gold per level; free for now).
func reset_skills() -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var price := int(DataRegistry.get_config("skill_rules").get("respec_gold", 0)) * int(character.get("level", 1))
	if int(character.get("gold", 0)) < price:
		return _fail("NOT_ENOUGH_GOLD", "Not enough gold (need %d)." % price)
	var result := SkillBook.reset(character)
	var fields := {"skills": result["skills"]}
	if price > 0:
		fields["gold"] = int(character.get("gold", 0)) - price
	return _commit(fields)


func _skill_change(result: Dictionary) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	if not result["ok"]:
		return result
	var committed := _commit({"skills": result["skills"]})
	for key in ["rank", "cost"]:
		if result.has(key):
			committed[key] = result[key]
	return committed


# ---------- waypoints ----------

## Activates a waypoint so you can teleport to it from now on. Applied at once.
func unlock_waypoint(waypoint_id: String) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	if MapData.waypoint(str(character.get("current_map", "map_1")), waypoint_id).is_empty():
		return _fail("UNKNOWN", "Unknown waypoint.")
	var open_waypoints: Array = character.get("waypoints", []).duplicate()
	if open_waypoints.has(waypoint_id):
		return {"ok": true, "already": true}
	open_waypoints.append(waypoint_id)
	_commit({"waypoints": open_waypoints})
	return {"ok": true, "already": false}


# ---------- potions, shop, elixirs ----------

## Changes Auto Pot settings: "auto_hp", "auto_mp" (on / off) and "hp_percent",
## "mp_percent" (kept between the min and max in the rules).
func update_settings(changes: Dictionary) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var rules: Dictionary = DataRegistry.get_config("consumable_rules").get("auto_pot", {})
	var low := int(rules.get("min_percent", 5))
	var high := int(rules.get("max_percent", 95))
	var settings: Dictionary = character["settings"].duplicate(true)
	for key in changes:
		match str(key):
			"auto_hp", "auto_mp":
				settings[key] = bool(changes[key])
			"hp_percent", "mp_percent":
				settings[key] = clampi(int(changes[key]), low, high)
			_:
				return _fail("UNKNOWN_SETTING", "Unknown setting: %s" % str(key))
	return _commit({"settings": settings})


## Puts a potion on a quick-use slot ("health", "mana" or "stamina").
## An empty item_id clears the slot.
func set_quick_slot(resource: String, item_id: String) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	if not DataRegistry.get_config("consumable_rules").get("quick_slots", []).has(resource):
		return _fail("UNKNOWN_SLOT", "Unknown slot: %s" % resource)
	if item_id != "":
		var effect := ItemDB.consumable_effect(item_id)
		if effect.is_empty() or str(effect["resource"]) != resource:
			return _fail("WRONG_SLOT", "That does not go in the %s slot." % resource)
	var settings: Dictionary = character["settings"].duplicate(true)
	settings["quick_slots"][resource] = item_id
	return _commit({"settings": settings})


## Buys from a shop: gold and bag change together or not at all.
func buy_item(item_id: String, qty: int = 1) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var outcome := Shop.buy(int(character.get("gold", 0)), character["inventory"], item_id, qty)
	if not outcome["ok"]:
		return outcome
	_commit({"gold": outcome["gold"], "inventory": outcome["inventory"]})
	return {"ok": true, "cost": outcome["cost"]}


## Sells from the bag. Gear by its unique id, stacks by item id.
func sell_item(item_id: String, qty: int = 1, uid: String = "") -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var outcome := Shop.sell(int(character.get("gold", 0)), character["inventory"], item_id, qty, uid)
	if not outcome["ok"]:
		return outcome
	_commit({"gold": outcome["gold"], "inventory": outcome["inventory"]})
	return {"ok": true, "earned": outcome["earned"]}


## Drinks an elixir from the bag: uses it up and starts (or replaces) the active one.
func activate_elixir(item_id: String, now_unix: int = -1) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var now := now_unix if now_unix >= 0 else int(Time.get_unix_time_from_system())
	var outcome := ElixirRules.activate(character.get("elixir", {}), item_id, now)
	if not outcome["ok"]:
		return outcome
	var removed := Inventory.remove(character["inventory"], item_id, 1)
	if not removed["ok"]:
		return removed
	_commit({"inventory": removed["inventory"], "elixir": outcome["elixir"]})
	return {"ok": true, "replaced": outcome["replaced"], "elixir": outcome["elixir"]}


func clear_elixir() -> void:
	if has_character() and not (character.get("elixir", {}) as Dictionary).is_empty():
		_commit({"elixir": {}})


## Remembers current health, mana and stamina (so they survive a restart).
## Quiet: it does not tell the screens, and it only saves when something changed.
func record_vitals(hp: int, mp: int, sp: int) -> void:
	if not has_character():
		return
	var saved: Dictionary = character.get("vitals", {})
	if int(saved.get("hp", -1)) == hp and int(saved.get("mp", -1)) == mp and int(saved.get("sp", -1)) == sp:
		return
	_apply_local({"vitals": {"hp": hp, "mp": mp, "sp": sp}}, false)


# ---------- stats and build ----------

## The character's total stats: class + level + allocated points + worn equipment.
func total_stats(mounted: bool = false) -> Dictionary:
	return CharacterStats.compute(character, mounted)


## Spends stat points on one attribute. Applied at once, saved a moment later.
func allocate_attribute(attribute: String, amount: int = 1) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var outcome := Progression.allocate(_progress_state(), character["attributes"], attribute, amount)
	if not outcome["ok"]:
		return outcome
	return _commit({
		"attributes": outcome["allocated"],
		"stat_points": outcome["state"]["stat_points"],
	})


## Adds EXP (levels up if it can). Result has "levels_gained".
func grant_exp(amount: int) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var outcome := Progression.add_exp(_progress_state(), amount)
	var state: Dictionary = outcome["state"]
	var result := _commit({
		"level": state["level"],
		"exp": state["exp"],
		"stat_points": state["stat_points"],
	})
	if result["ok"]:
		result["levels_gained"] = outcome["levels_gained"]
	return result


func add_item(item_id: String, qty: int = 1) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var outcome := Inventory.add(character["inventory"], item_id, qty)
	if not outcome["ok"]:
		return outcome
	return _commit({"inventory": outcome["inventory"]})


func remove_item(item_id: String, qty: int = 1) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var outcome := Inventory.remove(character["inventory"], item_id, qty)
	if not outcome["ok"]:
		return outcome
	return _commit({"inventory": outcome["inventory"]})


## Removes one specific piece of gear from the bag. The result has the removed "entry".
func remove_uid(uid: String) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var outcome := Inventory.remove_uid(character["inventory"], uid)
	if not outcome["ok"]:
		return outcome
	_commit({"inventory": outcome["inventory"]})
	return {"ok": true, "entry": outcome["entry"]}


## Puts the bag in order. mode: "type", "rarity" or "name".
func sort_inventory(mode: String) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	return _commit({"inventory": InventoryView.sorted(character["inventory"], mode)})


## Wears a piece of gear from the bag (the one with this uid).
func equip_item(uid: String, target_slot: String = "") -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var outcome := Equipment.equip(character["inventory"], character["equipment"], uid,
			{"level": character.get("level", 1), "class_id": character.get("class_id", "")}, target_slot)
	if not outcome["ok"]:
		return outcome
	return _commit({"inventory": outcome["inventory"], "equipment": outcome["equipped"]})


## Takes the piece in this slot off and puts it back in the bag.
func unequip_item(equipment_slot: String) -> Dictionary:
	if not has_character():
		return _fail("NO_CHARACTER", "No character is loaded.")
	var outcome := Equipment.unequip(character["inventory"], character["equipment"], equipment_slot)
	if not outcome["ok"]:
		return outcome
	return _commit({"inventory": outcome["inventory"], "equipment": outcome["equipped"]})


## Applies a change to the character at once. It is sent to the cloud a moment
## later (see flush), and if that fails it is kept and sent again, never lost.
func _commit(fields: Dictionary) -> Dictionary:
	_apply_local(fields)
	return {"ok": true}


func _progress_state() -> Dictionary:
	return {
		"level": int(character.get("level", 1)),
		"exp": int(character.get("exp", 0)),
		"stat_points": int(character.get("stat_points", 0)),
		"rebirth": int(character.get("rebirth", 0)),
	}


## Older characters were saved before some fields existed. Fill them in.
func _fill_missing_fields() -> void:
	var attributes: Dictionary = character.get("attributes", {})
	for attribute in StatCalculator.ATTRIBUTES:
		attributes[attribute] = int(attributes.get(attribute, 0))
	character["attributes"] = attributes
	if not (character.get("inventory") is Array):
		character["inventory"] = []
	if not (character.get("equipment") is Dictionary):
		character["equipment"] = {}
	# Potion settings (quick slots, Auto Pots) and the active elixir.
	var defaults := AutoPot.default_settings()
	var settings: Dictionary = character["settings"] if character.get("settings") is Dictionary else {}
	for key in defaults:
		if not settings.has(key):
			settings[key] = defaults[key]
	var quick: Dictionary = settings["quick_slots"] if settings["quick_slots"] is Dictionary else {}
	for resource in defaults["quick_slots"]:
		if not quick.has(resource):
			quick[resource] = ""
	settings["quick_slots"] = quick
	character["settings"] = settings
	if not (character.get("elixir") is Dictionary):
		character["elixir"] = {}
	# Crafting: XP, learned recipes and how many of each were made (the level is worked out from the XP).
	character["crafting"] = CraftingBook.normalize_record(character.get("crafting"))
	# Enhancement: a saved level is a whole number from 0 to 30, and only worn-able gear has one.
	var cleaned_bag: Array = []
	for entry in character.get("inventory", []):
		cleaned_bag.append(Enhancement.normalize_entry(entry) if entry is Dictionary else entry)
	character["inventory"] = cleaned_bag
	var worn: Dictionary = character.get("equipment", {})
	for slot in worn.keys():
		if worn[slot] is Dictionary:
			worn[slot] = Enhancement.normalize_entry(worn[slot])
	# Rebirth: rank, points spent per attribute, the trial record, claimed rewards and history.
	character["rebirth"] = clampi(int(character.get("rebirth", 0)), 0, RebirthBook.max_rank())
	character["rebirth_attributes"] = RebirthBook.normalize_attributes(character.get("rebirth_attributes"))
	var claimed_ranks: Array = []
	for entry in (character.get("rebirth_claimed", []) if character.get("rebirth_claimed") is Array else []):
		if not claimed_ranks.has(int(entry)):
			claimed_ranks.append(int(entry))                 # whole numbers, whatever the save format gave
	character["rebirth_claimed"] = claimed_ranks
	character["rebirth_history"] = (character["rebirth_history"] as Array) if character.get("rebirth_history") is Array else []
	character["rebirth_trial"] = RebirthBook.trial_record(character)
	# Unlocked titles, cosmetics, auras and access flags.
	character["unlocks"] = Unlocks.normalize(character.get("unlocks"))
	# Skills: points are worked out from the level, so only ranks and slots are kept.
	character["skills"] = SkillBook.normalize(character.get("skills"), str(character.get("class_id", "")))
	# Waypoints: the starting town is always open.
	var open_waypoints: Array = character["waypoints"] if character.get("waypoints") is Array else []
	for waypoint_id in MapData.default_unlocked(str(character.get("current_map", "map_1"))):
		if not open_waypoints.has(waypoint_id):
			open_waypoints.append(waypoint_id)
	character["waypoints"] = open_waypoints
	for key in ["exp", "rebirth", "stat_points", "gold"]:
		character[key] = int(character.get(key, 0))


func _fail(code: String, message: String) -> Dictionary:
	return {"ok": false, "error": code, "message": message}
