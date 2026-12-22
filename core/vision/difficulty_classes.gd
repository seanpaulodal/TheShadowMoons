class_name DifficultyClasses
extends RefCounted
## The eight enemy difficulty classes (Beginner ... Ancient / Endgame) by enemy
## level, from data/enemies/TSM_Difficulty_Classes.json. They describe ENEMIES; the
## player's level stays at 300 (Rebirth 10 at most).


static func all() -> Array:
	return DataRegistry.get_config("difficulty_classes").get("classes", [])


## The class of an enemy level (levels outside 1-2000 count as the nearest class).
static func for_level(level: int) -> Dictionary:
	var classes := all()
	if classes.is_empty():
		return {}
	for entry in classes:
		if level >= int(entry["min_level"]) and level <= int(entry["max_level"]):
			return entry
	return classes[0] if level < int(classes[0]["min_level"]) else classes[classes.size() - 1]


static func name_for_level(level: int) -> String:
	return str(for_level(level).get("name", ""))


static func color_for_level(level: int) -> Color:
	return Color(str(for_level(level).get("color", "c8c8c8")))


## Problems with the table: gaps, overlaps or a range outside 1-2000.
static func validate() -> Array:
	var errors: Array = []
	var classes := all()
	if classes.size() != 8:
		errors.append("expected 8 difficulty classes, found %d" % classes.size())
	var expected_min := 1
	for entry in classes:
		if int(entry["min_level"]) != expected_min:
			errors.append("%s starts at %d but should start at %d (a gap or an overlap)" % [str(entry["id"]), int(entry["min_level"]), expected_min])
		expected_min = int(entry["max_level"]) + 1
	if not classes.is_empty() and int(classes[classes.size() - 1]["max_level"]) != 2000:
		errors.append("the last class must end at level 2000")
	return errors
