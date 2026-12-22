class_name Enhancement
extends RefCounted
## Equipment enhancement from +1 to +30, as pure logic. The level is saved on the item
## itself ("enh" in its bag or equipment entry), so the item keeps its id, rarity and
## properties. Each level adds a percentage to everything the piece gives. Costs, success
## chances and failure results are in data/enhancement/TSM_Enhancement_Rules.json.
##
## An attempt is worked out completely first (materials, gold, the new level) and returned
## as ONE set of changed fields; nothing changes until the caller saves them all together.
## The success roll (0 to 100) is passed in, so tests can decide it.

const MESSAGES := {
	"NOT_FOUND": "That item was not found.",
	"NOT_ENHANCEABLE": "That cannot be enhanced.",
	"MAX_LEVEL": "It is already at the maximum enhancement.",
	"NOT_ENOUGH_STONES": "You do not have enough enhancement stones.",
	"NOT_ENOUGH_GOLD": "You do not have enough gold.",
	"NO_PROTECTION": "You have no Protection Charm.",
	"NO_BLESSING": "You have no Blessing Scroll.",
}


static func rules() -> Dictionary:
	return DataRegistry.get_config("enhancement_rules")


static func max_level() -> int:
	return int(rules().get("max_level", 30))


static func _fail(code: String) -> Dictionary:
	return {"ok": false, "error": code, "message": str(MESSAGES.get(code, "That did not work."))}


## Weapons, armor and accessories that can be worn (mounts and everything else cannot).
static func is_enhanceable(item_id: String) -> bool:
	if not ItemDB.exists(item_id):
		return false
	if not (rules().get("enhanceable_categories", []) as Array).has(ItemDB.category(item_id)):
		return false
	return not Equipment.slot_options(item_id).is_empty()


## The enhancement level saved on a bag or equipment entry (0 when it has none).
static func level_of(entry: Dictionary) -> int:
	return clampi(int(entry.get("enh", 0)), 0, max_level())


## The saved level of gear is always a whole number from 0 to 30, and only gear has one.
static func normalize_entry(entry: Dictionary) -> Dictionary:
	var cleaned := entry.duplicate(true)
	if not cleaned.has("enh"):
		return cleaned
	var level := clampi(int(cleaned["enh"]) if (cleaned["enh"] is int or cleaned["enh"] is float) else 0, 0, max_level())
	if level <= 0 or not is_enhanceable(str(cleaned.get("item_id", ""))):
		cleaned.erase("enh")
	else:
		cleaned["enh"] = level
	return cleaned


## The row for reaching `level` (1-30): {"level", "stone", "stones_needed", "gold", "success_percent", "on_fail"}.
static func step(level: int) -> Dictionary:
	for row in rules().get("levels", []):
		if int(row["level"]) == level:
			return row
	return {}


## The running total of the bonus (in percent) a piece has at a level (+10 = 40, +30 = 180).
static func bonus_percent(level: int) -> float:
	var table: Array = rules().get("stat_bonus_percent_total", [])
	return float(table[clampi(level, 0, table.size() - 1)]) if not table.is_empty() else 0.0


static func multiplier(level: int) -> float:
	return 1.0 + bonus_percent(level) / 100.0


## The look of a level: {"name", "color", "min"} for +1 and up, {} for +0.
static func tier(level: int) -> Dictionary:
	var found := {}
	for entry in rules().get("tiers", []):
		if level >= int(entry["min"]):
			found = entry
	return found


static func tier_color(level: int) -> Color:
	return Color(str(tier(level).get("color", "ffffff")))


static func name_with_level(item_id: String, level: int) -> String:
	return "%s +%d" % [ItemDB.display_name(item_id), level] if level > 0 else ItemDB.display_name(item_id)


## What enhancement adds to a worn piece: the same stats the piece already gives, times the bonus.
static func modifiers(item_id: String, level: int) -> Array:
	var result: Array = []
	if level <= 0:
		return result
	var extra := bonus_percent(level) / 100.0
	for base in ItemDB.stat_modifiers(item_id):
		var copy: Dictionary = (base as Dictionary).duplicate()
		copy["flat"] = float(base.get("flat", 0.0)) * extra
		copy["source"] = "enhance:%s+%d" % [item_id, level]
		result.append(copy)
	return result


# ---------- finding the piece ----------

## {"where": "inventory" or "equipment", "index": n, "slot": "weapon", "entry": {...}} or {}.
static func find(character: Dictionary, uid: String) -> Dictionary:
	if uid == "":
		return {}
	var bag: Array = character.get("inventory", [])
	var index := Inventory.find_uid(bag, uid)
	if index >= 0:
		return {"where": "inventory", "index": index, "slot": "", "entry": bag[index]}
	var worn: Dictionary = character.get("equipment", {})
	for slot in worn:
		if str(worn[slot].get("uid", "")) == uid:
			return {"where": "equipment", "index": -1, "slot": str(slot), "entry": worn[slot]}
	return {}


# ---------- the cost and chances of the next level ----------

## Everything the screen shows before an attempt: {"ok", "level", "next_level", ... , "can_enhance", "problem"}.
static func preview(character: Dictionary, uid: String, use_protection: bool = false, use_blessing: bool = false) -> Dictionary:
	var found := find(character, uid)
	if found.is_empty():
		return _fail("NOT_FOUND")
	var entry: Dictionary = found["entry"]
	var item_id := str(entry.get("item_id", ""))
	if not is_enhanceable(item_id):
		return _fail("NOT_ENHANCEABLE")
	var level := level_of(entry)
	if level >= max_level():
		var done := _fail("MAX_LEVEL")
		done["level"] = level
		return done
	var row := step(level + 1)
	var bag: Array = character.get("inventory", [])
	var blessing_item := str(rules().get("blessing", {}).get("item", ""))
	var protection_item := str(rules().get("protection", {}).get("item", ""))
	var base_success := float(row["success_percent"])
	var blessing_points := float(rules().get("blessing", {}).get("bonus_points", 0)) if (use_blessing and base_success < 100.0) else 0.0
	var success := minf(base_success + blessing_points, maxf(base_success, float(rules().get("blessing", {}).get("max_success_percent", 95)))) if blessing_points > 0.0 else base_success
	var stone := str(row["stone"])
	var have_stones := Inventory.count(bag, stone)
	var gold := int(row["gold"])
	var problem := ""
	if have_stones < int(row["stones_needed"]):
		problem = "NOT_ENOUGH_STONES"
	elif int(character.get("gold", 0)) < gold:
		problem = "NOT_ENOUGH_GOLD"
	elif use_protection and Inventory.count(bag, protection_item) < 1:
		problem = "NO_PROTECTION"
	elif use_blessing and base_success < 100.0 and Inventory.count(bag, blessing_item) < 1:
		problem = "NO_BLESSING"
	return {"ok": true, "uid": uid, "item_id": item_id, "where": found["where"], "level": level, "next_level": level + 1,
			"stone": stone, "stones_needed": int(row["stones_needed"]), "stones_have": have_stones,
			"gold": gold, "gold_have": int(character.get("gold", 0)),
			"success_percent": success, "base_success_percent": base_success, "on_fail": str(row["on_fail"]),
			"bonus_now": bonus_percent(level), "bonus_next": bonus_percent(level + 1),
			"protection_have": Inventory.count(bag, protection_item), "blessing_have": Inventory.count(bag, blessing_item),
			"can_enhance": problem == "", "problem": problem,
			"problem_text": str(MESSAGES.get(problem, ""))}


# ---------- the attempt ----------

## Works out one attempt. `roll` is 0 to 100: it succeeds when the roll is below the success
## chance. Returns {"ok", "success", "level_before", "level_after", "downgraded", "protected",
## "consumed": {...}, "fields": {"inventory", "equipment", "gold"}} or a failure. The character is not changed.
static func attempt(character: Dictionary, uid: String, use_protection: bool, use_blessing: bool, roll: float) -> Dictionary:
	var info := preview(character, uid, use_protection, use_blessing)
	if not info["ok"]:
		return info
	if not info["can_enhance"]:
		return _fail(str(info["problem"]))
	var found := find(character, uid)
	var level := int(info["level"])
	var success := roll < float(info["success_percent"])
	var downgraded := false
	var protected := false
	var new_level := level
	var inventory: Array = (character.get("inventory", []) as Array).duplicate(true)

	# Stones and gold are always used up; a failure does not give them back.
	var removed := Inventory.remove(inventory, str(info["stone"]), int(info["stones_needed"]))
	if not removed["ok"]:
		return _fail("NOT_ENOUGH_STONES")
	inventory = removed["inventory"]
	var used_blessing := use_blessing and float(info["base_success_percent"]) < 100.0
	if used_blessing:
		var blessing := Inventory.remove(inventory, str(rules()["blessing"]["item"]), 1)
		if not blessing["ok"]:
			return _fail("NO_BLESSING")
		inventory = blessing["inventory"]

	if success:
		new_level = level + 1
	elif str(info["on_fail"]) == "downgrade":
		if use_protection:
			var charm := Inventory.remove(inventory, str(rules()["protection"]["item"]), 1)
			if not charm["ok"]:
				return _fail("NO_PROTECTION")
			inventory = charm["inventory"]
			protected = true                      # the charm is used up only when it saves the piece
		else:
			new_level = maxi(0, level - 1)
			downgraded = true

	var fields := {"inventory": inventory, "gold": int(character.get("gold", 0)) - int(info["gold"])}
	if str(found["where"]) == "inventory":
		# The piece stays in the bag; find it again because removing stackable items can move entries.
		var new_index := Inventory.find_uid(inventory, uid)
		inventory[new_index] = _with_level(inventory[new_index], new_level)
		fields["inventory"] = inventory
	else:
		var worn: Dictionary = (character.get("equipment", {}) as Dictionary).duplicate(true)
		worn[str(found["slot"])] = _with_level(worn[str(found["slot"])], new_level)
		fields["equipment"] = worn
	return {"ok": true, "success": success, "level_before": level, "level_after": new_level, "downgraded": downgraded,
			"protected": protected, "item_id": str(info["item_id"]),
			"consumed": {"stone": str(info["stone"]), "stones": int(info["stones_needed"]), "gold": int(info["gold"]),
					"blessing": 1 if used_blessing else 0, "protection": 1 if protected else 0},
			"success_percent": float(info["success_percent"]), "fields": fields}


static func _with_level(entry: Dictionary, level: int) -> Dictionary:
	var updated := entry.duplicate(true)
	if level > 0:
		updated["enh"] = level
	else:
		updated.erase("enh")
	return updated


# ---------- data check ----------

static func validate() -> Array:
	var errors: Array = []
	var data := rules()
	if int(data.get("max_level", 0)) != 30:
		errors.append("max_level must be 30")
	var rows: Array = data.get("levels", [])
	if rows.size() != 30:
		errors.append("there must be one row for each level 1 to 30 (found %d)" % rows.size())
	var last_gold := 0
	var last_stones := 0
	for index in rows.size():
		var row: Dictionary = rows[index]
		if int(row["level"]) != index + 1:
			errors.append("row %d is level %d (rows must run 1 to 30 in order)" % [index + 1, int(row["level"])])
		if not ItemDB.exists(str(row["stone"])):
			errors.append("level %d: stone '%s' does not exist" % [int(row["level"]), str(row["stone"])])
		if int(row["stones_needed"]) < 1 or int(row["gold"]) <= 0:
			errors.append("level %d: stones and gold must be above 0" % int(row["level"]))
		if float(row["success_percent"]) <= 0.0 or float(row["success_percent"]) > 100.0:
			errors.append("level %d: success_percent must be above 0 and at most 100" % int(row["level"]))
		if not ["none", "downgrade"].has(str(row["on_fail"])):
			errors.append("level %d: on_fail '%s' is not allowed" % [int(row["level"]), str(row["on_fail"])])
		if int(row["gold"]) < last_gold or int(row["stones_needed"]) < last_stones:
			errors.append("level %d: cost goes down (cost must not shrink as the level rises)" % int(row["level"]))
		last_gold = int(row["gold"])
		last_stones = int(row["stones_needed"])
	var bonus: Array = data.get("stat_bonus_percent_total", [])
	if bonus.size() != 31:
		errors.append("stat_bonus_percent_total needs 31 values (+0 to +30)")
	for i in range(1, bonus.size()):
		if float(bonus[i]) < float(bonus[i - 1]):
			errors.append("the bonus goes down at +%d" % i)
	for key in ["blessing", "protection"]:
		if not ItemDB.exists(str(data.get(key, {}).get("item", ""))):
			errors.append("%s item does not exist" % key)
	return errors
