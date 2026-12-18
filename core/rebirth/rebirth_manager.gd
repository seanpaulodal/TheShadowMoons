class_name RebirthManager
extends RefCounted
## Rebirth System, pure logic in the Progression style: takes the character state,
## returns new state. A Rebirth requires level 300 and rank < 10, resets level to
## 1, keeps everything else (equipment, skills, items, gold), and awards +5 Rebirth
## Points (max 50). Rebirth Point allocation is tracked separately from normal
## attribute points and applied through the existing stat pipeline.

const RANK_TITLES := {
	0: "Mortal", 1: "Awakened", 2: "Ascendant", 3: "Elite", 4: "Exalted",
	5: "Champion", 6: "Veteran", 7: "Legendary", 8: "Mythic", 9: "Celestial", 10: "Eternal",
}
const POINTS_PER_REBIRTH := 5
const MAX_REBIRTH_RANK := 10
const MAX_REBIRTH_POINTS := 50


static func rank_of(character: Dictionary) -> int:
	return int(character.get("rebirth", 0))


static func points_of(character: Dictionary) -> int:
	# Earned points always equal rank * 5, capped - so they cannot drift out of
	# sync with the stored rank.
	return mini(rank_of(character) * POINTS_PER_REBIRTH, MAX_REBIRTH_POINTS)


static func allocated_points(character: Dictionary) -> int:
	var allocated: Dictionary = character.get("rebirth_points_allocated", {})
	var total := 0
	for value in allocated.values():
		total += int(value)
	return total


static func available_points(character: Dictionary) -> int:
	return points_of(character) - allocated_points(character)


static func title_of(character: Dictionary) -> String:
	return str(RANK_TITLES.get(rank_of(character), "Mortal"))


static func can_rebirth(character: Dictionary) -> Dictionary:
	var cfg := DataRegistry.get_config("progression")
	var max_level := int(cfg.get("max_level", 300))
	if rank_of(character) >= MAX_REBIRTH_RANK:
		return {"ok": false, "error": "MAX_REBIRTH", "message": "You have reached the maximum Rebirth rank."}
	if int(character.get("level", 1)) < max_level:
		return {"ok": false, "error": "NOT_MAX_LEVEL",
				"message": "Reach level %d first (you are level %d)." % [max_level, int(character.get("level", 1))]}
	return {"ok": true}


## Performs the Rebirth. Returns {"ok": true, "character": updated} - the caller
## commits it (Session.apply_rebirth), so a failed save never leaves the
## character half-rebirthed.
static func perform(character: Dictionary) -> Dictionary:
	var check := can_rebirth(character)
	if not check["ok"]:
		return check
	var updated := character.duplicate(true)
	updated["level"] = 1
	updated["exp"] = 0
	updated["rebirth"] = rank_of(character) + 1
	updated["rebirth_points"] = mini(updated["rebirth"] * POINTS_PER_REBIRTH, MAX_REBIRTH_POINTS)
	return {"ok": true, "character": updated}


## Spends Rebirth Points on one attribute. Separate from normal stat points.
## Returns {"ok": true, "allocated", "character"} or a failure.
static func allocate(character: Dictionary, attribute: String, amount: int = 1) -> Dictionary:
	if not StatCalculator.ATTRIBUTES.has(attribute):
		return _fail("UNKNOWN_ATTRIBUTE", "Unknown attribute: %s" % attribute)
	if amount < 1:
		return _fail("INVALID_AMOUNT", "Amount must be at least 1.")
	if available_points(character) < amount:
		return _fail("NOT_ENOUGH_POINTS",
				"Not enough Rebirth Points (%d available)." % available_points(character))
	var updated := character.duplicate(true)
	var allocated: Dictionary = updated.get("rebirth_points_allocated", {})
	allocated[attribute] = int(allocated.get(attribute, 0)) + amount
	updated["rebirth_points_allocated"] = allocated
	return {"ok": true, "allocated": allocated, "character": updated}


## Returns all allocated Rebirth Points to the available pool. Rank and earned
## points are untouched.
static func reset_allocation(character: Dictionary) -> Dictionary:
	var updated := character.duplicate(true)
	updated["rebirth_points_allocated"] = {}
	return {"ok": true, "character": updated}


## Flat stat modifiers the Rebirth points add, for the existing stat pipeline.
## Applied exactly once, on top of base + equipment - never stacked onto itself.
static func stat_modifiers(character: Dictionary) -> Array:
	var rules: Dictionary = DataRegistry.get_config("stat_rules")
	var attribute_defs: Dictionary = rules.get("attributes", {})
	var allocated: Dictionary = character.get("rebirth_points_allocated", {})
	var flat := {}
	for attribute in allocated:
		if not StatCalculator.ATTRIBUTES.has(attribute):
			continue
		for stat in attribute_defs.get(attribute, {}).get("per_point", {}):
			flat[stat] = float(flat.get(stat, 0.0)) + float(allocated[attribute]) * float(attribute_defs[attribute]["per_point"][stat])
	var modifiers := []
	for stat in flat:
		modifiers.append({"stat": stat, "flat": flat[stat], "source": "rebirth"})
	return modifiers


## Suggested content range per rank (informational only - defeating anything
## depends on your build, gear, elements and party, never a fixed time).
static func content_range(rank: int) -> String:
	match rank:
		0: return "Level 1-300"
		1, 2: return "Level 300-500"
		3, 4, 5: return "Level 500-1000"
		6, 7, 8: return "Level 1000-1500"
		9, 10: return "Level 1500-2000"
	return "?"


static func _fail(code: String, message: String) -> Dictionary:
	return {"ok": false, "error": code, "message": message}
