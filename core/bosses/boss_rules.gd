class_name BossRules
extends RefCounted
## Boss spawn definitions (data/bosses/TSM_Boss_Spawns.json) and the rules for when a
## boss wakes up, how long it stays away after it is defeated, and what its abilities
## may be. Pure logic: BossSpawner does the spawning in the world.

const RESPAWN_MODES := ["timer", "once"]


static func config() -> Dictionary:
	return DataRegistry.get_config("boss_spawns")


static func rules() -> Dictionary:
	return config().get("rules", {})


static func is_boss_row(row: Dictionary) -> bool:
	return ["Mini-Boss", "World Boss"].has(str(row.get("enemy_type", "")))


## The enabled boss spawns of one map.
static func defs_for_map(map_id: String) -> Array:
	var result: Array = []
	for def in config().get("bosses", []):
		if str(def.get("map_id", "")) == map_id and bool(def.get("enabled", true)):
			result.append(def)
	return result


static func activation_radius(def: Dictionary) -> float:
	return float(def.get("activation", {}).get("radius", rules().get("default_activation_radius", 30.0)))


## Seconds before a defeated boss can appear again (World Bosses wait longer by default).
static func respawn_seconds(def: Dictionary) -> float:
	var respawn: Dictionary = def.get("respawn", {})
	if respawn.has("seconds"):
		return float(respawn["seconds"])
	var row := DataRegistry.get_enemy(str(def.get("enemy_id", "")))
	if str(row.get("enemy_type", "")) == "World Boss":
		return float(rules().get("world_boss_respawn_seconds", 1800))
	return float(rules().get("default_respawn_seconds", 600))


static func respawn_mode(def: Dictionary) -> String:
	return str(def.get("respawn", {}).get("mode", "timer"))


## Whether the player can wake this boss from `distance` away: {"ok": bool, "reason": ""}.
## Conditions: inside the activation radius, at least min_level if set, and holding
## required_item if set (it is not used up).
static func can_activate(def: Dictionary, character: Dictionary, distance: float) -> Dictionary:
	if distance > activation_radius(def):
		return {"ok": false, "reason": "TOO_FAR"}
	var activation: Dictionary = def.get("activation", {})
	if int(character.get("level", 1)) < int(activation.get("min_level", 0)):
		return {"ok": false, "reason": "LEVEL_TOO_LOW"}
	var needed := str(activation.get("required_item", ""))
	if needed != "" and Inventory.count(character.get("inventory", []), needed) <= 0:
		return {"ok": false, "reason": "ITEM_MISSING"}
	return {"ok": true, "reason": ""}


## Problems with the boss spawn data: {"errors": [...]}.
static func validate() -> Dictionary:
	var errors: Array = []
	var seen := {}
	var maps: Dictionary = DataRegistry.get_config("maps")
	var safe_distance := float(rules().get("min_distance_from_safe_places", 24.0))
	for def in config().get("bosses", []):
		var id := str(def.get("id", ""))
		if id == "" or seen.has(id):
			errors.append("boss spawn id '%s' is missing or used twice" % id)
		seen[id] = true
		var row := DataRegistry.get_enemy(str(def.get("enemy_id", "")))
		if row.is_empty():
			errors.append("%s: enemy '%s' does not exist" % [id, str(def.get("enemy_id", ""))])
		elif not is_boss_row(row):
			errors.append("%s: '%s' is not a Mini-Boss or World Boss" % [id, str(def.get("enemy_id", ""))])
		var map_id := str(def.get("map_id", ""))
		if not maps.has(map_id):
			errors.append("%s: map '%s' does not exist" % [id, map_id])
			continue
		var at: Array = def.get("position", [])
		if at.size() != 2:
			errors.append("%s: position must be [x, z]" % id)
			continue
		var half := float(maps[map_id].get("size", 200.0)) / 2.0
		if absf(float(at[0])) > half or absf(float(at[1])) > half:
			errors.append("%s: position is outside the map" % id)
		var point := Vector2(float(at[0]), float(at[1]))
		for place in _safe_places(map_id):
			if point.distance_to(place) < safe_distance:
				errors.append("%s: is within %.0f m of a waypoint, fountain or shop (safe places)" % [id, safe_distance])
				break
		if activation_radius(def) <= 0.0 or activation_radius(def) > 200.0:
			errors.append("%s: activation radius must be between 0 and 200" % id)
		if not RESPAWN_MODES.has(respawn_mode(def)):
			errors.append("%s: respawn mode '%s' is not allowed" % [id, respawn_mode(def)])
		if respawn_seconds(def) < 0.0:
			errors.append("%s: respawn seconds cannot be negative" % id)
		var needed := str(def.get("activation", {}).get("required_item", ""))
		if needed != "" and not ItemDB.exists(needed):
			errors.append("%s: required item '%s' does not exist" % [id, needed])
		for ability in def.get("abilities", []):
			if not (rules().get("ability_types", []) as Array).has(str(ability.get("type", ""))):
				errors.append("%s: unknown ability type '%s'" % [id, str(ability.get("type", ""))])
			elif str(ability["type"]) == "slam" and (float(ability.get("interval", 0.0)) <= 0.0 or float(ability.get("radius", 0.0)) <= 0.0 or float(ability.get("telegraph", 0.0)) < 0.5):
				errors.append("%s: a slam needs interval and radius above 0 and a telegraph of at least 0.5 s (so it can be seen)" % id)
	return {"errors": errors}


static func _safe_places(map_id: String) -> Array:
	var places: Array = []
	var map: Dictionary = DataRegistry.get_config("maps").get(map_id, {})
	for waypoint in map.get("waypoints", []):
		places.append(Vector2(float(waypoint["position"][0]), float(waypoint["position"][1])))
	for fountain in map.get("fountains", []):
		places.append(Vector2(float(fountain["position"][0]), float(fountain["position"][1])))
	if map_id == "map_1":
		for shop in DataRegistry.get_config("shop_rules").get("shops", []):
			places.append(Vector2(float(shop["position"][0]), float(shop["position"][1])))
	return places
