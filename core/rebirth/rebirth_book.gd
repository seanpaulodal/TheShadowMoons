class_name RebirthBook
extends RefCounted
## The Rebirth System, as pure logic on a character record. A Rebirth resets the
## level to 1 (using Progression.apply_rebirth, the original rule), raises the Rebirth
## Rank by one and gives exactly 5 Rebirth Points (max 50), which the player spends on
## the 8 attributes. Rebirth Points are kept apart from normal level-up attributes
## and are added in ONE place (effective_attributes), never stored twice.
##
## Character fields used (all per character):
##   rebirth             the rank 0-10 (the existing field)
##   rebirth_attributes  points spent per attribute, {str: n, ...}
##   rebirth_trial       {"rank": the rank being earned, "completed": bool}
##   rebirth_claimed     ranks whose rewards were given (each only once)
##   rebirth_history     [{"rank", "at", "level_before", "title"}]
## Total points = rank x 5 and available = total - spent; neither is stored.

const MESSAGES := {
	"MAX_REBIRTH": "You have reached the maximum Rebirth.",
	"LEVEL_TOO_LOW": "Reach the maximum level first.",
	"TRIAL_INCOMPLETE": "Complete the Rebirth Trial first.",
	"TRIAL_DONE": "You already completed this trial.",
	"MATERIALS_MISSING": "You do not have all the materials.",
	"INVENTORY_FULL": "Make room in your bag first.",
	"NO_POINTS": "You have no Rebirth Points to spend.",
	"NOT_ENOUGH_POINTS": "Not enough Rebirth Points.",
	"BAD_AMOUNT": "That amount is not allowed.",
	"BAD_ATTRIBUTE": "Unknown attribute.",
	"NOT_ENOUGH_GOLD": "Not enough gold.",
	"NOTHING_TO_RESET": "No points are allocated.",
	"WRONG_TRIAL": "That is not your next trial.",
}


static func rules() -> Dictionary:
	return DataRegistry.get_config("rebirth_rules")


static func max_rank() -> int:
	return int(rules().get("max_rank", 10))


static func points_per_rebirth() -> int:
	return int(rules().get("points_per_rebirth", 5))


static func attribute_ids() -> Array:
	return rules().get("attributes", ["str", "vit", "int", "dex", "wis", "lck", "agi", "cha"])


static func rank_of(character: Dictionary) -> int:
	return clampi(int(character.get("rebirth", 0)), 0, max_rank())


static func title_for(rank: int) -> String:
	for entry in rules().get("ranks", []):
		if int(entry["rank"]) == clampi(rank, 0, max_rank()):
			return str(entry["title"])
	return ""


## Total Rebirth Points of a rank: rank x 5 (never more than 50).
static func total_points(rank: int) -> int:
	return clampi(rank, 0, max_rank()) * points_per_rebirth()


static func _fail(code: String, message: String = "") -> Dictionary:
	return {"ok": false, "error": code, "message": message if message != "" else str(MESSAGES.get(code, "That did not work."))}


# ---------- points and attributes ----------

static func default_attributes() -> Dictionary:
	var result := {}
	for attribute in attribute_ids():
		result[str(attribute)] = 0
	return result


## The 8 attributes as whole numbers of zero or more (anything else is ignored).
static func normalize_attributes(raw: Variant) -> Dictionary:
	var result := default_attributes()
	if raw is Dictionary:
		for attribute in result:
			result[attribute] = maxi(0, int((raw as Dictionary).get(attribute, 0)))
	return result


static func allocated_points(character: Dictionary) -> int:
	var total := 0
	var spent := normalize_attributes(character.get("rebirth_attributes"))
	for attribute in spent:
		total += int(spent[attribute])
	return total


static func available_points(character: Dictionary) -> int:
	return maxi(0, total_points(rank_of(character)) - allocated_points(character))


## The attributes the stat pipeline uses: the points from levels plus the Rebirth
## Points. This is the ONE place they are added together.
static func effective_attributes(character: Dictionary) -> Dictionary:
	var level_points: Dictionary = character.get("attributes", {})
	var rebirth_points := normalize_attributes(character.get("rebirth_attributes"))
	var result := {}
	for attribute in default_attributes():
		result[attribute] = int(level_points.get(attribute, 0)) + int(rebirth_points[attribute])
	for key in level_points:                    # keep anything unusual the saved attributes hold
		if not result.has(key):
			result[key] = level_points[key]
	return result


## Spends Rebirth Points. Returns {"ok", "fields": {"rebirth_attributes": ...}} or a failure.
static func allocate(character: Dictionary, attribute: String, amount: int) -> Dictionary:
	if not attribute_ids().has(attribute):
		return _fail("BAD_ATTRIBUTE")
	if amount <= 0:
		return _fail("BAD_AMOUNT")
	var available := available_points(character)
	if available <= 0:
		return _fail("NO_POINTS")
	if amount > available:
		return _fail("NOT_ENOUGH_POINTS")
	var spent := normalize_attributes(character.get("rebirth_attributes"))
	spent[attribute] = int(spent[attribute]) + amount
	return {"ok": true, "fields": {"rebirth_attributes": spent}}


## What redistributing costs: gold per rank x your rank. (Nothing else changes: rank and
## total points stay, the spent points go back to the pool.)
static func reset_price(character: Dictionary) -> int:
	return int(rules().get("redistribution_gold_per_rank", 2000)) * rank_of(character)


static func reset_allocation(character: Dictionary) -> Dictionary:
	if allocated_points(character) <= 0:
		return _fail("NOTHING_TO_RESET")
	var price := reset_price(character)
	if int(character.get("gold", 0)) < price:
		return _fail("NOT_ENOUGH_GOLD", "Not enough gold (need %d)." % price)
	return {"ok": true, "price": price, "fields": {"rebirth_attributes": default_attributes(), "gold": int(character.get("gold", 0)) - price}}


# ---------- requirements, trials and materials ----------

## The requirement block for a rank (1-10), or {}.
static func requirement(rank: int) -> Dictionary:
	for entry in rules().get("requirements", []):
		if int(entry["rank"]) == rank:
			return entry
	return {}


static func next_requirement(character: Dictionary) -> Dictionary:
	return requirement(rank_of(character) + 1)


## {"rank": the rank being earned, "completed": bool}. A trial record for any other rank counts as not started.
static func trial_record(character: Dictionary) -> Dictionary:
	var next := rank_of(character) + 1
	var raw: Variant = character.get("rebirth_trial")
	if raw is Dictionary and int((raw as Dictionary).get("rank", 0)) == next:
		return {"rank": next, "completed": bool((raw as Dictionary).get("completed", false))}
	return {"rank": next, "completed": false}


static func trial_done(character: Dictionary) -> bool:
	return bool(trial_record(character)["completed"])


## [{"item_id", "need", "have", "ok"}] for the next rebirth.
static func materials(character: Dictionary) -> Array:
	var result: Array = []
	for entry in next_requirement(character).get("materials", []):
		var have := Inventory.count(character.get("inventory", []), str(entry["item_id"]))
		result.append({"item_id": str(entry["item_id"]), "need": int(entry["qty"]), "have": have, "ok": have >= int(entry["qty"])})
	return result


static func level_needed(character: Dictionary) -> int:
	return int(next_requirement(character).get("required_level", int(rules().get("required_level", 300))))


## "" when a Rebirth can be done now, otherwise why not.
static func rebirth_error(character: Dictionary) -> String:
	if rank_of(character) >= max_rank():
		return "MAX_REBIRTH"
	if int(character.get("level", 1)) < level_needed(character) or not Progression.can_rebirth(_state(character)):
		return "LEVEL_TOO_LOW"
	if not trial_done(character):
		return "TRIAL_INCOMPLETE"
	for entry in materials(character):
		if not entry["ok"]:
			return "MATERIALS_MISSING"
	return ""


## For the interface: MAX, LEVEL, TRIAL, MATERIALS or READY.
static func state_of(character: Dictionary) -> String:
	match rebirth_error(character):
		"MAX_REBIRTH":
			return "MAX"
		"LEVEL_TOO_LOW":
			return "LEVEL"
		"TRIAL_INCOMPLETE":
			return "TRIAL"
		"MATERIALS_MISSING":
			return "MATERIALS"
	return "READY"


static func _state(character: Dictionary) -> Dictionary:
	return {"level": int(character.get("level", 1)), "exp": int(character.get("exp", 0)),
			"stat_points": int(character.get("stat_points", 0)), "rebirth": rank_of(character)}


## "" if the trial for the next rank may be started now, otherwise why not.
static func trial_start_error(character: Dictionary) -> String:
	if rank_of(character) >= max_rank():
		return "MAX_REBIRTH"
	if int(character.get("level", 1)) < level_needed(character):
		return "LEVEL_TOO_LOW"
	if trial_done(character):
		return "TRIAL_DONE"
	return ""


## Finishing a trial gives its Relic (a material for that Rebirth) and marks the trial done.
static func complete_trial(character: Dictionary, rank: int) -> Dictionary:
	if rank != rank_of(character) + 1:
		return _fail("WRONG_TRIAL")
	var blocked := trial_start_error(character)
	if blocked != "":
		return _fail(blocked)
	var relic := str(requirement(rank).get("trial", {}).get("relic", ""))
	var inventory: Array = (character.get("inventory", []) as Array).duplicate(true)
	if relic != "":
		var added := Inventory.add(inventory, relic, 1)
		if not added["ok"]:
			return _fail("INVENTORY_FULL")
		inventory = added["inventory"]
	return {"ok": true, "relic": relic, "fields": {"rebirth_trial": {"rank": rank, "completed": true}, "inventory": inventory}}


# ---------- the Rebirth itself ----------

## Works out everything a Rebirth changes and returns it as ONE set of fields
## ({"ok", "rank", "title", "points", "fields"}). Nothing is changed until the caller
## saves all of them together, so a failed save can never leave a half-reborn character.
static func perform(character: Dictionary, now_unix: int) -> Dictionary:
	var blocked := rebirth_error(character)
	if blocked != "":
		return _fail(blocked)
	var next := rank_of(character) + 1
	var block := requirement(next)

	var inventory: Array = (character.get("inventory", []) as Array).duplicate(true)
	for entry in block.get("materials", []):
		var removed := Inventory.remove(inventory, str(entry["item_id"]), int(entry["qty"]))
		if not removed["ok"]:
			return _fail("MATERIALS_MISSING")
		inventory = removed["inventory"]

	var claimed: Array = (character.get("rebirth_claimed", []) as Array).duplicate()
	var unlocks := Unlocks.normalize(character.get("unlocks"))
	if not claimed.has(next):
		var rewards: Dictionary = block.get("rewards", {})
		for entry in rewards.get("items", []):
			var added := Inventory.add(inventory, str(entry["item_id"]), int(entry["qty"]))
			if not added["ok"]:
				return _fail("INVENTORY_FULL")
			inventory = added["inventory"]
		for kind in Unlocks.KINDS:
			for unlock_id in rewards.get(kind, []):
				if not (unlocks[kind] as Array).has(str(unlock_id)):
					unlocks[kind].append(str(unlock_id))
		claimed.append(next)

	var reset := Progression.apply_rebirth(_state(character))
	if not reset["ok"]:
		return _fail("LEVEL_TOO_LOW")
	var history: Array = (character.get("rebirth_history", []) as Array).duplicate(true)
	history.append({"rank": next, "at": now_unix, "level_before": int(character.get("level", 1)), "title": title_for(next)})

	return {"ok": true, "rank": next, "title": title_for(next), "points": points_per_rebirth(), "fields": {
		"level": int(reset["state"]["level"]), "exp": int(reset["state"]["exp"]), "rebirth": int(reset["state"]["rebirth"]),
		"inventory": inventory, "unlocks": unlocks, "rebirth_claimed": claimed, "rebirth_history": history,
		"rebirth_trial": {"rank": next + 1, "completed": false},
	}}


# ---------- data check ----------

## {"errors": [...], "warnings": [...]}: caps, ranks, references to items, enemies, unlockables and classes.
static func validate() -> Dictionary:
	var errors: Array = []
	var data := rules()
	if int(data.get("max_rank", 0)) != Progression.max_rebirth():
		errors.append("max_rank (%d) differs from the progression's maximum rebirth (%d)" % [int(data.get("max_rank", 0)), Progression.max_rebirth()])
	if int(data.get("points_per_rebirth", 0)) != 5:
		errors.append("points_per_rebirth must be exactly 5")
	if int(data.get("max_points", 0)) != int(data.get("max_rank", 0)) * int(data.get("points_per_rebirth", 0)):
		errors.append("max_points must equal max_rank x points_per_rebirth")
	if (data.get("ranks", []) as Array).size() != max_rank() + 1:
		errors.append("there must be a title for rank 0 to %d" % max_rank())
	if (data.get("requirements", []) as Array).size() != max_rank():
		errors.append("there must be one requirement block for each rank 1 to %d" % max_rank())
	for entry in data.get("requirements", []):
		var rank := int(entry["rank"])
		if int(entry.get("required_level", 0)) != Progression.max_level():
			errors.append("rank %d: required_level must be the maximum level (%d)" % [rank, Progression.max_level()])
		for enemy in entry.get("trial", {}).get("enemies", []):
			if DataRegistry.get_enemy(str(enemy["enemy_id"])).is_empty():
				errors.append("rank %d trial: enemy '%s' does not exist" % [rank, str(enemy["enemy_id"])])
		var relic := str(entry.get("trial", {}).get("relic", ""))
		if relic != "" and not ItemDB.exists(relic):
			errors.append("rank %d trial: relic '%s' does not exist" % [rank, relic])
		for material in entry.get("materials", []):
			if not ItemDB.exists(str(material["item_id"])):
				errors.append("rank %d: material '%s' does not exist" % [rank, str(material["item_id"])])
		for reward in entry.get("rewards", {}).get("items", []):
			if not ItemDB.exists(str(reward["item_id"])):
				errors.append("rank %d: reward item '%s' does not exist" % [rank, str(reward["item_id"])])
		for kind in Unlocks.KINDS:
			for unlock_id in entry.get("rewards", {}).get(kind, []):
				if not Unlocks.exists(kind, str(unlock_id)):
					errors.append("rank %d: %s '%s' is not in TSM_Unlockables.json" % [rank, kind, str(unlock_id)])
	for class_id in DataRegistry.get_ids("classes"):
		if not (data.get("recommended_builds", {}) as Dictionary).has(str(class_id)):
			errors.append("class %s has no recommended build" % str(class_id))
	for class_id in data.get("recommended_builds", {}):
		for key in ["primary", "secondary"]:
			for attribute in data["recommended_builds"][class_id].get(key, []):
				if not attribute_ids().has(str(attribute)):
					errors.append("recommended build of %s lists unknown attribute %s" % [class_id, str(attribute)])
	return {"errors": errors, "warnings": []}
