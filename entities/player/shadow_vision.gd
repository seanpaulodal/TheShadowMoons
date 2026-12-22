class_name ShadowVision
extends Node
## Shadow Vision: a short-lived scan that reveals nearby enemies' elements,
## weaknesses, resistances, immunities, difficulty class, and level, plus
## Node-based runtime state, cooldowns, and 3D world markers.

signal changed(active: bool)

const UNLOCK_LEVEL := 50

## Tunable defaults. Can be overridden by res://data/TSM_Vision_Rules.json.
const DEFAULTS := {
	"mana_cost": 25.0,
	"cost": 25,
	"duration": 15.0,
	"duration_seconds": 20.0,
	"cooldown": 60.0,
	"cooldown_seconds": 45.0,
	"reveal_radius": 25.0,
	"detection_range": 25.0,
	"refresh_seconds": 0.4,
	"max_revealed": 12,
}

var player: PlayerController
var active: bool = false
var remaining: float = 0.0
var cooldown_left: float = 0.0

var _markers: Dictionary = {}          # enemy instance id -> {"node": Node3D, "label": Label3D, "ring": MeshInstance3D}
var _refresh_timer: float = 0.0
var _time: float = 0.0


func setup(owner_player: PlayerController) -> void:
	player = owner_player


static func rules() -> Dictionary:
	var r := DEFAULTS.duplicate()
	var file := "res://data/TSM_Vision_Rules.json"
	if FileAccess.file_exists(file):
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(file)) == OK and json.data is Dictionary:
			r.merge(json.data, false)
	return r


static func _session_character() -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return {}
	var session_node := tree.root.get_node_or_null("Session")
	if session_node == null:
		return {}
	var char_val: Variant = session_node.get("character")
	return char_val if char_val is Dictionary else {}


static func is_unlocked(character: Dictionary = {}) -> bool:
	var data: Dictionary = character if not character.is_empty() else _session_character()
	return ShadowVisionRules.unlocked(data)


## The scan result for one enemy: its elements, what it is weak to / resists /
## immune to, its level, and the best elements to hit it with.
static func reveal_enemy(enemy_id: String, level: int) -> Dictionary:
	var profile := ElementalSystem.profile_for_enemy(enemy_id)
	var weak: Array = profile.get("weak", [])
	var resist: Array = profile.get("resist", [])
	var immune: Array = profile.get("immune", [])
	var multipliers: Dictionary = DataRegistry.get_config("element_rules").get("multipliers", {})
	return {
		"enemy_id": enemy_id,
		"level": level,
		"elements": profile.get("elements", []),
		"weak": weak,
		"resist": resist,
		"immune": immune,
		"weak_multiplier": float(multipliers.get("weak", 1.5)),
		"resist_multiplier": float(multipliers.get("resist", 0.5)),
		"best_attacks": _best_elements(weak, resist),
	}


static func _best_elements(weak: Array, resist: Array) -> Array:
	if not weak.is_empty():
		return weak.duplicate()
	var known: Array = (DataRegistry.get_config("element_rules").get("elements", {}) as Dictionary).keys()
	var out: Array = []
	for element in known:
		if str(element) == "physical" or resist.has(element):
			continue
		out.append(element)
		if out.size() >= 3:
			break
	return out


static func seconds_left(character: Dictionary, kind: String, now: int = -1) -> int:
	var t := now if now >= 0 else int(Time.get_unix_time_from_system())
	var vision: Dictionary = character.get("settings", {}).get("shadow_vision", {})
	return maxi(0, int(vision.get(kind + "_until", 0)) - t)


func cost() -> int:
	var r := rules()
	if r.has("cost"):
		return int(r["cost"])
	return int(r.get("mana_cost", 25))


func cooldown_total() -> float:
	var r := rules()
	if r.has("cooldown_seconds"):
		return float(r["cooldown_seconds"])
	return float(r.get("cooldown", 45.0))


func duration_total() -> float:
	var r := rules()
	if r.has("duration_seconds"):
		return float(r["duration_seconds"])
	return float(r.get("duration", 20.0))


func range_meters() -> float:
	var r := rules()
	if r.has("detection_range"):
		return float(r["detection_range"])
	return float(r.get("reveal_radius", 25.0))


func marker_count() -> int:
	_prune_markers()
	return _markers.size()


func toggle() -> Dictionary:
	if active:
		deactivate()
		return {"ok": true, "active": false}
	return activate()


func activate() -> Dictionary:
	if player == null:
		return _fail("NO_PLAYER", "Shadow Vision has no player owner.")
	var fighter := player.combatant
	if fighter == null or fighter.is_dead:
		return _fail("DEAD", "You can't use Shadow Vision while dead.")
	var char_data := _session_character()
	if not is_unlocked(char_data):
		return _fail("LOCKED", "Shadow Vision unlocks at level %d." % ShadowVisionRules.unlock_level())
	if active:
		return _fail("ALREADY_ACTIVE", "Shadow Vision is already on.")
	if fighter.status != null and not fighter.status.can_cast():
		return _fail("CANNOT_CAST", "You can't use it right now.")
	if cooldown_left > 0.0:
		return _fail("COOLDOWN", "Not ready (%ds)." % ceili(cooldown_left))
	var needed := cost()
	if fighter.mp < needed:
		var class_id := str(char_data.get("class_id", ""))
		return _fail("NOT_ENOUGH_RESOURCE", "Not enough %s." % ClassResource.label(class_id))
	fighter.mp -= needed
	fighter.changed.emit()
	active = true
	remaining = duration_total()
	cooldown_left = cooldown_total()
	_refresh_timer = 0.0
	changed.emit(true)
	EventBus.emit_game_event("shadow_vision", {"state": "on"})
	refresh_markers()
	return {"ok": true, "active": true}


func deactivate() -> void:
	if not active:
		return
	active = false
	remaining = 0.0
	_clear_markers()
	changed.emit(false)
	EventBus.emit_game_event("shadow_vision", {"state": "off"})


func _fail(code: String, message: String) -> Dictionary:
	return {"ok": false, "error": code, "message": message}


func _is_player_dead() -> bool:
	if player == null:
		return true
	if player.combatant != null and player.combatant.is_dead:
		return true
	return false


func _process(delta: float) -> void:
	_time += delta
	if cooldown_left > 0.0:
		cooldown_left = maxf(0.0, cooldown_left - delta)
	if not active:
		return
	if _is_player_dead():
		deactivate()
		return
	remaining -= delta
	if remaining <= 0.0:
		deactivate()
		return
	_refresh_timer -= delta
	if _refresh_timer <= 0.0:
		_refresh_timer = float(rules().get("refresh_seconds", 0.4))
		refresh_markers()
	for entry in _markers.values():
		var ring := entry.get("ring") as MeshInstance3D
		if is_instance_valid(ring):
			ring.scale = Vector3.ONE * (1.0 + sin(_time * 4.0) * 0.06)


func targets_in_range() -> Array:
	if player == null or not is_inside_tree():
		return []
	var found: Array = []
	for node in get_tree().get_nodes_in_group("targetable"):
		if node is Node3D and Targeting.is_valid_target(node):
			var distance := Targeting.distance(player, node)
			if distance <= range_meters():
				found.append([distance, node])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var result: Array = []
	var limit := int(rules().get("max_revealed", 12))
	for entry in found:
		if result.size() >= limit:
			break
		result.append(entry[1])
	return result


func _weapon_id(char_data: Dictionary) -> String:
	var equip_val: Variant = char_data.get("equipment", {})
	if not (equip_val is Dictionary):
		return ""
	var weapon_val: Variant = (equip_val as Dictionary).get("weapon", {})
	if not (weapon_val is Dictionary):
		return ""
	return str((weapon_val as Dictionary).get("item_id", ""))


func refresh_markers() -> void:
	var wanted := targets_in_range()
	var keep := {}
	var char_data := _session_character()
	var weapon := _weapon_id(char_data)
	for node in wanted:
		if not is_instance_valid(node):
			continue
		var key := (node as Object).get_instance_id()
		keep[key] = true
		var analysis := ShadowVisionRules.analyze(ShadowVisionRules.enemy_input(node), char_data, weapon)
		if not _markers.has(key):
			_markers[key] = _make_marker(node, analysis)
		_set_label(_markers[key]["label"], analysis)
	for key in _markers.keys():
		if not keep.has(key):
			_remove_marker(key)


func analysis_for(node: Node) -> Dictionary:
	var char_data := _session_character()
	var weapon := _weapon_id(char_data)
	return ShadowVisionRules.analyze(ShadowVisionRules.enemy_input(node), char_data, weapon)


func _make_marker(node: Node3D, analysis: Dictionary) -> Dictionary:
	var color: Color = analysis.get("class_color", Color("b36bff"))
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 26
	label.pixel_size = 0.0055
	label.outline_size = 8
	label.no_depth_test = true
	label.position = Vector3(0, 3.6, 0)
	label.modulate = Color(1, 1, 1, 0)
	node.add_child(label)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.05
	torus.rings = 16
	torus.ring_segments = 8
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(color, 0.0)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	torus.material = material
	ring.mesh = torus
	ring.position = Vector3(0, 0.08, 0)
	node.add_child(ring)

	var fade := label.create_tween()
	fade.tween_property(label, "modulate:a", 1.0, 0.3)
	var ring_fade := ring.create_tween()
	ring_fade.tween_property(material, "albedo_color:a", 0.85, 0.3)
	return {"node": node, "label": label, "ring": ring}


func _set_label(label: Label3D, analysis: Dictionary) -> void:
	var texts: Array = []
	for line in ShadowVisionRules.lines(analysis):
		texts.append(str(line["text"]))
	label.text = "\n".join(texts)


func _remove_marker(key: int) -> void:
	var entry: Dictionary = _markers.get(key, {})
	for part in ["label", "ring"]:
		if entry.has(part) and is_instance_valid(entry[part]):
			(entry[part] as Node).queue_free()
	_markers.erase(key)


func _prune_markers() -> void:
	for key in _markers.keys():
		var entry: Dictionary = _markers[key]
		if not is_instance_valid(entry.get("node")) or not Targeting.is_valid_target(entry["node"]):
			_remove_marker(key)


func _clear_markers() -> void:
	for key in _markers.keys():
		_remove_marker(key)
