class_name ShadowVision
extends Node
## The player's Shadow Vision. Switch it on to see what enemies near you really are
## (name, level, difficulty class, health, elements, weaknesses and more, depending on
## your level). It costs class bar, lasts a while, then needs a cooldown; it cannot be
## switched on again while it is on. Unlocks at level 50 (kept after Rebirth). It only
## shows information: it never changes damage or stats.

signal changed(active: bool)

var player: PlayerController
var active: bool = false
var remaining: float = 0.0
var cooldown_left: float = 0.0

var _markers: Dictionary = {}          # enemy instance id -> {"node": Node3D, "label": Label3D, "ring": MeshInstance3D}
var _refresh_timer: float = 0.0
var _time: float = 0.0


func setup(owner_player: PlayerController) -> void:
	player = owner_player


func _rules() -> Dictionary:
	return ShadowVisionRules.rules()


func is_unlocked() -> bool:
	return ShadowVisionRules.unlocked(Session.character)


func cost() -> int:
	return int(_rules().get("cost", 25))


func cooldown_total() -> float:
	return float(_rules().get("cooldown_seconds", 45.0))


func duration_total() -> float:
	return float(_rules().get("duration_seconds", 20.0))


func range_meters() -> float:
	return float(_rules().get("detection_range", 25.0))


func marker_count() -> int:
	_prune_markers()
	return _markers.size()


## Switches it on (or off, when it is on). Returns {"ok", "active"} or a failure.
func toggle() -> Dictionary:
	if active:
		deactivate()
		return {"ok": true, "active": false}
	return activate()


func activate() -> Dictionary:
	var fighter := player.combatant
	if fighter == null or fighter.is_dead:
		return _fail("DEAD", "You can't use Shadow Vision while dead.")
	if not is_unlocked():
		return _fail("LOCKED", "Shadow Vision unlocks at level %d." % ShadowVisionRules.unlock_level())
	if active:
		return _fail("ALREADY_ACTIVE", "Shadow Vision is already on.")
	if not fighter.status.can_cast():
		return _fail("CANNOT_CAST", "You can't use it right now.")
	if cooldown_left > 0.0:
		return _fail("COOLDOWN", "Not ready (%ds)." % ceili(cooldown_left))
	if fighter.mp < cost():
		return _fail("NOT_ENOUGH_RESOURCE", "Not enough %s." % ClassResource.label(str(Session.character.get("class_id", ""))))
	fighter.mp -= cost()
	fighter.changed.emit()
	active = true
	remaining = duration_total()
	cooldown_left = cooldown_total()
	_refresh_timer = 0.0
	changed.emit(true)
	EventBus.emit_game_event("shadow_vision", {"state": "on"})
	refresh_markers()
	return {"ok": true, "active": true}


## Switches it off early. The cooldown keeps running.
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


func _process(delta: float) -> void:
	_time += delta
	if cooldown_left > 0.0:
		cooldown_left = maxf(0.0, cooldown_left - delta)
	if not active:
		return
	if player == null or player.is_dead():
		deactivate()
		return
	remaining -= delta
	if remaining <= 0.0:
		deactivate()
		return
	_refresh_timer -= delta
	if _refresh_timer <= 0.0:
		_refresh_timer = float(_rules().get("refresh_seconds", 0.4))
		refresh_markers()
	for entry in _markers.values():                  # a gentle pulse on the rings
		var ring := entry["ring"] as MeshInstance3D
		if is_instance_valid(ring):
			ring.scale = Vector3.ONE * (1.0 + sin(_time * 4.0) * 0.06)


## The enemy (or dummy) nodes within range, nearest first, up to max_revealed.
func targets_in_range() -> Array:
	var found: Array = []
	for node in get_tree().get_nodes_in_group("targetable"):
		if node is Node3D and Targeting.is_valid_target(node):
			var distance := Targeting.distance(player, node)
			if distance <= range_meters():
				found.append([distance, node])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var result: Array = []
	for entry in found:
		if result.size() >= int(_rules().get("max_revealed", 12)):
			break
		result.append(entry[1])
	return result


func refresh_markers() -> void:
	var wanted := targets_in_range()
	var keep := {}
	var weapon := str(Session.character.get("equipment", {}).get("weapon", {}).get("item_id", ""))
	for node in wanted:
		var key := (node as Object).get_instance_id()
		keep[key] = true
		var analysis := ShadowVisionRules.analyze(ShadowVisionRules.enemy_input(node), Session.character, weapon)
		if not _markers.has(key):
			_markers[key] = _make_marker(node, analysis)
		_set_label(_markers[key]["label"], analysis)
	for key in _markers.keys():
		if not keep.has(key):
			_remove_marker(key)


func analysis_for(node: Node) -> Dictionary:
	var weapon := str(Session.character.get("equipment", {}).get("weapon", {}).get("item_id", ""))
	return ShadowVisionRules.analyze(ShadowVisionRules.enemy_input(node), Session.character, weapon)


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

	var fade := label.create_tween()                # fade in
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
		if not is_instance_valid(entry["node"]) or not Targeting.is_valid_target(entry["node"]):
			_remove_marker(key)


func _clear_markers() -> void:
	for key in _markers.keys():
		_remove_marker(key)
