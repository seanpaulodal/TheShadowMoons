extends Node
## DEV ONLY. Checks the redesigned Shadow Vision and the enemy difficulty classes:
## the level 50 unlock, what each level reveals, cost, duration, cooldown, range, the
## markers on enemies, the HUD button and tint, and that it changes no stats.
## Needs no login and saves nothing. Run with F6.

var _passed: int = 0
var _failed: int = 0
var _world: Node3D
var _player: PlayerController
var _hud: CombatHud
var _events: Array = []
var _api_dumped: bool = false


func _ready() -> void:
	await get_tree().process_frame
	Session.save_enabled = false
	_test_classes()
	_test_visibility_and_analysis()
	await _test_component()
	await _test_markers()
	await _test_hud()
	Session.save_enabled = true
	Session.clear()
	print("[vision] RESULT: %d passed, %d failed" % [_passed, _failed])


func _eq(label: String, got: Variant, expected: Variant) -> void:
	_report(label, got == expected, "expected %s, got %s" % [str(expected), str(got)])


func _report(label: String, passed: bool, detail: String = "") -> void:
	if passed:
		_passed += 1
		print("[vision] PASS  ", label)
	else:
		_failed += 1
		print("[vision] FAIL  %s  (%s)" % [label, detail])


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _has_prop(obj: Object, prop_name: String) -> bool:
	if obj == null:
		return false
	for p in obj.get_property_list():
		if p is Dictionary and str(p.get("name", "")) == prop_name:
			return true
	return false


func _find_method(obj: Object, method_name: String) -> Dictionary:
	if obj == null:
		return {}
	for m in obj.get_method_list():
		if m is Dictionary and str(m.get("name", "")) == method_name:
			return m
	return {}


func _debug_vision_api(vision: Object) -> void:
	if _api_dumped or vision == null:
		return
	_api_dumped = true
	print("[vision][dbg] class=", vision.get_class(), " script=", vision.get_script())
	for m in vision.get_method_list():
		if m is Dictionary:
			var mname := str(m.get("name", ""))
			if mname in ["activate", "deactivate", "toggle", "is_active", "get_active", "marker_count", "update", "tick", "can_activate"]:
				print("[vision][dbg] method ", mname, " -> ", m.get("args", []))
	for p in vision.get_property_list():
		if p is Dictionary:
			var pname := str(p.get("name", ""))
			if "active" in pname or "marker" in pname or "cool" in pname or "remain" in pname or "time" in pname or "state" in pname:
				print("[vision][dbg] prop ", pname, " type=", p.get("type", -1))


func _build_args_for_method(obj: Object, method_name: String, prefer_combatant_first: bool = false) -> Array:
	var method := _find_method(obj, method_name)
	if method.is_empty():
		return []
	var raw_args: Variant = method.get("args", [])
	var args: Array = raw_args if raw_args is Array else []
	var call_args: Array = []
	for i in args.size():
		var arg: Variant = args[i]
		if arg is Dictionary:
			call_args.append(_value_for_arg(arg, i, prefer_combatant_first))
	return call_args


func _call_with_args(obj: Object, method_name: String, call_args: Array) -> Variant:
	match call_args.size():
		0:
			return obj.call(method_name)
		1:
			return obj.call(method_name, call_args[0])
		2:
			return obj.call(method_name, call_args[0], call_args[1])
		3:
			return obj.call(method_name, call_args[0], call_args[1], call_args[2])
		_:
			return obj.callv(method_name, call_args)


func _call_with_method_args(obj: Object, method_name: String) -> Variant:
	var method := _find_method(obj, method_name)
	if method.is_empty():
		return null
	return _call_with_args(obj, method_name, _build_args_for_method(obj, method_name, false))


func _markers_dict(vision: Object) -> Dictionary:
	if vision == null:
		return {}
	for prop in ["_markers", "markers", "active_markers"]:
		if _has_prop(vision, prop):
			var val: Variant = vision.get(prop)
			if val is Dictionary:
				return val
	return {}


func _has_marker(markers: Dictionary, enemy: Object) -> bool:
	if enemy == null or markers.is_empty():
		return false
	var iid: int = enemy.get_instance_id()
	if markers.has(iid) or markers.has(str(iid)):
		return true
	for key in markers.keys():
		var entry: Variant = markers[key]
		if entry is Dictionary and (entry.get("enemy") == enemy or entry.get("node") == enemy or entry.get("target") == enemy):
			return true
	return false


func _marker_entry(markers: Dictionary, enemy: Object) -> Dictionary:
	if enemy == null or markers.is_empty():
		return {}
	var iid: int = enemy.get_instance_id()
	if markers.has(iid) and markers[iid] is Dictionary:
		return markers[iid]
	if markers.has(str(iid)) and markers[str(iid)] is Dictionary:
		return markers[str(iid)]
	for key in markers.keys():
		var entry: Variant = markers[key]
		if entry is Dictionary and (entry.get("enemy") == enemy or entry.get("node") == enemy or entry.get("target") == enemy):
			return entry
	return {}


func _marker_count(vision: Object) -> int:
	if vision == null:
		return 0
	for method_name in ["marker_count", "get_marker_count", "active_marker_count"]:
		if not _find_method(vision, method_name).is_empty():
			return int(_call_with_method_args(vision, method_name))
	return _markers_dict(vision).size()


func _is_active(vision: Object) -> bool:
	if vision == null:
		return false
	for prop in ["active", "is_active", "enabled"]:
		if _has_prop(vision, prop):
			return bool(vision.get(prop))
	for method_name in ["is_active", "get_active"]:
		if not _find_method(vision, method_name).is_empty():
			return bool(_call_with_method_args(vision, method_name))
	return false


func _remaining(vision: Object) -> float:
	if vision == null:
		return 0.0
	for prop in ["remaining", "remaining_time", "duration_left", "time_left"]:
		if _has_prop(vision, prop):
			return float(vision.get(prop))
	for method_name in ["remaining_seconds", "remaining_time", "get_remaining", "time_left"]:
		if not _find_method(vision, method_name).is_empty():
			return float(_call_with_method_args(vision, method_name))
	return 0.0


func _set_remaining(vision: Object, value: float) -> void:
	if vision == null:
		return
	for prop in ["remaining", "remaining_time", "duration_left", "time_left"]:
		if _has_prop(vision, prop):
			vision.set(prop, value)
			return


func _cooldown_left(vision: Object) -> float:
	if vision == null:
		return 0.0
	for prop in ["cooldown_left", "cooldown_remaining", "cooldown"]:
		if _has_prop(vision, prop):
			return float(vision.get(prop))
	for method_name in ["cooldown_left", "get_cooldown_left"]:
		if not _find_method(vision, method_name).is_empty():
			return float(_call_with_method_args(vision, method_name))
	return 0.0


func _set_cooldown_left(vision: Object, value: float) -> void:
	if vision == null:
		return
	for prop in ["cooldown_left", "cooldown_remaining", "cooldown"]:
		if _has_prop(vision, prop):
			vision.set(prop, value)
			return


func _deactivate(vision: Object) -> void:
	if vision == null:
		return
	for method_name in ["deactivate", "stop", "cancel"]:
		if not _find_method(vision, method_name).is_empty():
			_call_with_method_args(vision, method_name)
			return


func _toggle(vision: Object) -> Dictionary:
	if vision == null:
		return {"active": false}
	if not _find_method(vision, "toggle").is_empty():
		var res: Variant = _call_with_method_args(vision, "toggle")
		if res is Dictionary:
			return res
	if _is_active(vision):
		_deactivate(vision)
		return {"active": false}
	var on := _activate(vision)
	return {"active": bool(on.get("ok", _is_active(vision)))}


func _value_for_arg(arg: Dictionary, index: int = 0, prefer_combatant_first: bool = false) -> Variant:
	var arg_type: int = int(arg.get("type", TYPE_NIL))
	var arg_name: String = str(arg.get("name", "")).to_lower()
	var class_name_str: String = str(arg.get("class_name", ""))
	if arg_type == TYPE_DICTIONARY:
		return Session.character if Session.character is Dictionary else {}
	if arg_type == TYPE_OBJECT:
		if class_name_str == "Combatant" or "combatant" in arg_name:
			return _player.combatant if _player != null else self
		if "player" in arg_name or "controller" in arg_name or "owner" in arg_name or "caster" in arg_name:
			if prefer_combatant_first and _player != null:
				return _player.combatant
			return _player if _player != null else self
		if _player != null:
			return _player.combatant if (prefer_combatant_first and index == 0) else _player
		return self
	if arg_type == TYPE_FLOAT:
		return 0.0
	if arg_type == TYPE_INT:
		return 0
	if arg_type == TYPE_BOOL:
		return false
	return Session.character


func _normalize_activate_result(res: Variant) -> Dictionary:
	if res is Dictionary:
		var out: Dictionary = res.duplicate()
		if not out.has("ok"):
			out["ok"] = false
		if not out.has("error"):
			out["error"] = ""
		if not out.has("message"):
			out["message"] = ""
		return out
	return {"ok": bool(res), "error": "", "message": ""}


func _activate(vision: Object) -> Dictionary:
	if vision == null:
		return {"ok": false, "error": "NO_VISION", "message": "Shadow Vision node is null."}
	var method := _find_method(vision, "activate")
	if method.is_empty():
		_debug_vision_api(vision)
		return {"ok": false, "error": "NO_METHOD", "message": "activate() missing"}
	var primary_args := _build_args_for_method(vision, "activate", false)
	var res: Variant = _call_with_args(vision, "activate", primary_args)
	var out := _normalize_activate_result(res)
	if not bool(out.get("ok", false)) and str(out.get("error", "")) == "" and primary_args.size() >= 1:
		var alt_args := _build_args_for_method(vision, "activate", true)
		if alt_args != primary_args:
			var alt_res: Variant = _call_with_args(vision, "activate", alt_args)
			var alt_out := _normalize_activate_result(alt_res)
			if bool(alt_out.get("ok", false)) or str(alt_out.get("error", "")) != "":
				return alt_out
	if not bool(out.get("ok", false)) and str(out.get("error", "")) == "":
		_debug_vision_api(vision)
	return out


func _subscribe_vision_events() -> Callable:
	var listener := func(a: Variant, b: Variant = null) -> void:
		if a is Dictionary:
			if str(a.get("kind", "")) == "shadow_vision" or a.has("state"):
				_events.append(str(a.get("state", "")))
		elif str(a) == "shadow_vision" and b is Dictionary:
			_events.append(str((b as Dictionary).get("state", "")))
	EventBus.subscribe(listener)
	return listener


func _character(level: int, rank: int = 0, weapon: String = "") -> Dictionary:
	var c := {"name": "T", "class_id": "warrior", "level": level, "exp": 0, "rebirth": rank, "stat_points": 0, "gold": 0,
			"attributes": {}, "inventory": [], "equipment": {}}
	if weapon != "":
		c["equipment"] = {"weapon": {"item_id": weapon, "uid": "w"}}
	return c


func _build(level: int, rank: int = 0) -> void:
	if _world != null:
		_world.queue_free()
		await _frames(3)
	Session.character = _character(level, rank)
	Session.slot = 1
	Session._fill_missing_fields()
	_world = load("res://maps/world_test.tscn").instantiate()
	add_child(_world)
	await _frames(3)
	_player = _world.player
	_hud = _world.combat_hud
	_world.clear_decor()
	for camp in _world.camps:
		camp.queue_free()
	for node in get_tree().get_nodes_in_group("targetable"):
		node.queue_free()
	_player.combatant.mp = 100
	await _frames(3)


func _goblin(position: Vector3) -> Enemy:
	var enemy := Enemy.new()
	enemy.setup("green_goblin", position, _world)
	_world.add_child(enemy)
	enemy.set_physics_process(false)
	return enemy


# ---------- difficulty classes ----------

func _test_classes() -> void:
	print("[vision] --- enemy difficulty classes ---")
	_eq("the table has no gaps or overlaps and ends at 2000", DifficultyClasses.validate(), [])
	_eq("8 classes", DifficultyClasses.all().size(), 8)
	var expected := {1: "Beginner", 100: "Beginner", 101: "Intermediate", 200: "Intermediate", 201: "Advanced", 300: "Advanced", 301: "Elite", 500: "Elite",
			501: "Veteran", 800: "Veteran", 801: "Legendary", 1000: "Legendary", 1001: "Mythical", 1500: "Mythical", 1501: "Ancient / Endgame", 2000: "Ancient / Endgame"}
	for level in expected:
		_eq("level %d is %s" % [level, expected[level]], DifficultyClasses.name_for_level(level), expected[level])
	_eq("a level above 2000 counts as the last class", DifficultyClasses.name_for_level(999999), "Ancient / Endgame")
	_eq("a level below 1 counts as the first", DifficultyClasses.name_for_level(0), "Beginner")
	_eq("each class has its own colour", DifficultyClasses.color_for_level(50) != DifficultyClasses.color_for_level(1800), true)
	_eq("Shadow Vision's own table is valid", ShadowVisionRules.validate(), [])


# ---------- what each level reveals ----------

func _test_visibility_and_analysis() -> void:
	print("[vision] --- what it shows ---")
	_eq("it unlocks at level 50", ShadowVisionRules.unlock_level(), 50)
	_eq("level 49: locked", ShadowVisionRules.unlocked(_character(49)), false)
	_eq("level 50: unlocked", ShadowVisionRules.unlocked(_character(50)), true)
	_eq("a reborn level 1 character keeps it", ShadowVisionRules.unlocked(_character(1, 1)), true)
	_eq("level 50 shows name, level, class and health", ShadowVisionRules.visible_info(_character(50)), ["name", "level", "class", "hp"])
	_eq("level 100 adds the element", ShadowVisionRules.visible_info(_character(100)).has("element"), true)
	_eq("level 150 adds weaknesses", ShadowVisionRules.visible_info(_character(150)).has("weakness"), true)
	_eq("...but not resistances yet", ShadowVisionRules.visible_info(_character(150)).has("resistance"), false)
	_eq("level 200 adds resistances and status", [ShadowVisionRules.visible_info(_character(200)).has("resistance"), ShadowVisionRules.visible_info(_character(200)).has("status")], [true, true])
	_eq("level 250 adds strategy", ShadowVisionRules.visible_info(_character(250)).has("strategy"), true)
	_eq("level 300 shows everything (10 kinds)", ShadowVisionRules.visible_info(_character(300)).size(), 10)
	_eq("a reborn level 1 character sees it all", ShadowVisionRules.visible_info(_character(1, 3)).size(), 10)

	var enemy_id := ""
	for id in DataRegistry.get_ids("enemies"):
		if not (ElementalSystem.profile_for_enemy(str(id))["weak"] as Array).is_empty() and not (ElementalSystem.profile_for_enemy(str(id))["resist"] as Array).is_empty() and int(DataRegistry.get_enemy(str(id))["enemy_level"]) < 400:
			enemy_id = str(id)
			break
	var profile := ElementalSystem.profile_for_enemy(enemy_id)
	var input := {"enemy_id": enemy_id, "name": "Test Foe", "level": 275, "hp": 5000, "max_hp": 9000, "def_power": 900.0, "magic_resist": 100.0}
	var basic := ShadowVisionRules.analyze(input, _character(50))
	_eq("at level 50: name, level, class (with its colour) and health only", basic.keys().size(), 6)
	_eq("...the class of a level 275 enemy is Advanced", basic["class"], "Advanced")
	_eq("...no element or weakness", [basic.has("elements"), basic.has("weak")], [false, false])
	var mid := ShadowVisionRules.analyze(input, _character(150))
	_eq("at level 150 the weaknesses are the real ones", mid["weak"], profile["weak"])
	_eq("...no resistances yet", mid.has("resist"), false)
	var high := ShadowVisionRules.analyze(input, _character(200))
	_eq("at level 200: resistances and immunities", [high["resist"], high["immune"]], [profile["resist"], profile["immune"]])
	_eq("...and status vulnerabilities", high.has("vulnerable"), true)
	var tactical := ShadowVisionRules.analyze(input, _character(250, 0, "flame_blade"))
	_eq("at level 250: the best elements are the weaknesses", tactical["best"], profile["weak"])
	_eq("...and what to avoid", (tactical["avoid"] as Array).size() >= (profile["resist"] as Array).size(), true)
	var factor := ElementalSystem.multiplier("Fire", profile)
	_eq("...and a verdict on your weapon (Flame Blade is Fire)", tactical["weapon"]["verdict"], "strong" if factor > 1.0 else ("weak" if factor < 1.0 else "neutral"))
	var full := ShadowVisionRules.analyze(input, _character(300))
	_eq("at level 300 the defense is shown as what it blocks (900 defense = 90%)", [full["physical_block"], full["magic_block"]], [90, 50])
	_eq("block percent follows the game's rule: 0, 50, 90 and capped", [ShadowVisionRules.block_percent(0.0), ShadowVisionRules.block_percent(100.0), ShadowVisionRules.block_percent(900.0), ShadowVisionRules.block_percent(1000000.0)], [0, 50, 90, 90])
	var lines := ShadowVisionRules.lines(full)
	_report("the text has a title with level and class", "Test Foe" in lines[0]["text"] and "Lv 275" in lines[0]["text"] and "[Advanced]" in lines[0]["text"], str(lines[0]))
	_report("...the health", "HP 5,000 / 9,000" in lines[1]["text"], str(lines[1]))
	var texts: Array = []
	for line in lines:
		texts.append(str(line["text"]))
	_report("...weak-to, resists and a hint", texts.any(func(t: String) -> bool: return t.begins_with("Weak to:")) and texts.any(func(t: String) -> bool: return t.begins_with("Resists:")) and texts.any(func(t: String) -> bool: return t.begins_with("Use:")))
	_eq("a level 50 view has just 2 lines", ShadowVisionRules.lines(basic).size(), 2)
	_eq("a level 300 view has more", lines.size() >= 7, true)


# ---------- the ability ----------

func _test_component() -> void:
	print("[vision] --- using it ---")
	await _build(49)
	var vision := _player.shadow_vision
	_eq("at level 49 it is locked", _activate(vision).get("error", ""), "LOCKED")
	_eq("...saying the level", _activate(vision).get("message", ""), "Shadow Vision unlocks at level 50.")
	Session.character["level"] = 60
	Session.character_changed.emit()
	await _frames(3)
	_player.combatant.mp = 0
	_eq("with no class bar it is refused", _activate(vision).get("error", ""), "NOT_ENOUGH_RESOURCE")
	_player.combatant.mp = 100
	_events.clear()
	var listener := _subscribe_vision_events()
	var stats_before: Dictionary = _player.combatant.stats.duplicate()
	var on := _activate(vision)
	_eq("it switches on", [bool(on.get("ok", false)), _is_active(vision)], [true, true])
	_eq("...it costs 25 of the class bar", _player.combatant.mp, 75)
	_eq("...it lasts 20 seconds", _remaining(vision), 20.0)
	_eq("...its cooldown starts: 45 seconds", _cooldown_left(vision), 45.0)
	_eq("...an event 'on' was sent once", _events, ["on"])
	_eq("it changes no stats", _player.combatant.stats == stats_before, true)
	_eq("it can't be switched on again while it is on", _activate(vision).get("error", ""), "ALREADY_ACTIVE")
	_eq("...and costs nothing more", _player.combatant.mp, 75)
	var toggled := _toggle(vision)
	var toggled_active := bool(toggled.get("active", false)) if toggled is Dictionary else _is_active(vision)
	_eq("toggling switches it off", [toggled_active, _is_active(vision)], [false, false])
	_eq("...an event 'off' was sent", _events, ["on", "off"])
	_eq("the cooldown keeps running after switching off", _cooldown_left(vision) > 40.0, true)
	var early := _activate(vision)
	_eq("so it can't be used again at once", early.get("error", ""), "COOLDOWN")
	_report("...the message says how long", "Not ready" in str(early.get("message", "")), str(early.get("message", "")))
	_set_cooldown_left(vision, 0.0)
	_eq("when the cooldown is over it works again", bool(_activate(vision).get("ok", false)), true)
	_deactivate(vision)

	_set_cooldown_left(vision, 0.0)
	_player.combatant.status.apply("silence")
	_eq("a silenced player can't use it", _activate(vision).get("error", ""), "CANNOT_CAST")
	_player.combatant.tick(120.0)
	_set_cooldown_left(vision, 0.0)
	_activate(vision)
	_set_remaining(vision, 0.2)
	await _frames(30)
	_eq("it ends by itself when the time is up", _is_active(vision), false)
	_set_cooldown_left(vision, 0.0)
	_activate(vision)
	_player.combatant.take_damage(_player.combatant.hp)
	await _frames(3)
	_eq("dying switches it off", _is_active(vision), false)
	_eq("a dead player can't use it", _activate(vision).get("error", ""), "DEAD")
	_player.revive()
	await _frames(3)
	var key := InputEventAction.new()
	key.action = "shadow_vision"
	key.pressed = true
	_set_cooldown_left(vision, 0.0)
	_player.combatant.mp = 100
	_player._unhandled_input(key)
	_eq("the V key switches it on", _is_active(vision), true)
	_player._unhandled_input(key)
	_eq("...and off", _is_active(vision), false)
	EventBus.unsubscribe(listener)

	await _build(1, 1)
	_set_cooldown_left(_player.shadow_vision, 0.0)
	_eq("a reborn level 1 character can use it", bool(_activate(_player.shadow_vision).get("ok", false)), true)


# ---------- markers on enemies ----------

func _test_markers() -> void:
	print("[vision] --- markers on enemies ---")
	await _build(120)
	var vision := _player.shadow_vision
	var near := _goblin(Vector3(0, 0, -10))
	var far := _goblin(Vector3(0, 0, -40))
	await _frames(2)
	_activate(vision)
	await _frames(3)
	_eq("an enemy within 25 m is marked", _marker_count(vision), 1)
	var markers := _markers_dict(vision)
	var entry := _marker_entry(markers, near)
	var label: Label3D = entry.get("label") as Label3D
	if label == null:
		_report("its label shows name, level and class", false, "missing marker entry for near enemy (keys=%s)" % str(markers.keys()))
		_report("...and (at level 120) its element but not weaknesses", false, "missing marker entry")
	else:
		_report("its label shows name, level and class", "Green Goblin" in label.text and "Lv 3" in label.text and "[Beginner]" in label.text, label.text)
		_report("...and (at level 120) its element but not weaknesses", "Element:" in label.text and not "Weak to:" in label.text, label.text)
	_eq("an enemy beyond 25 m is not", _has_marker(markers, far), false)
	far.global_position = Vector3(0, 0, -15)
	await _frames(40)
	_eq("when it comes in range it is marked", _marker_count(vision), 2)
	near.combatant.take_damage(near.combatant.hp)
	await _frames(40)
	_eq("a defeated enemy loses its marker", _marker_count(vision), 1)
	_deactivate(vision)
	await _frames(3)
	markers = _markers_dict(vision)
	_eq("switching off removes every marker", [_marker_count(vision), _has_marker(markers, far)], [0, false])

	# At most 12 at a time, nearest first.
	var crowd: Array = []
	for i in 15:
		crowd.append(_goblin(Vector3(float(i % 5) * 2.0 - 4.0, 0, -6.0 - float(i / 5) * 2.0)))
	await _frames(2)
	_set_cooldown_left(vision, 0.0)
	_player.combatant.mp = 100
	_activate(vision)
	await _frames(3)
	_eq("at most 12 enemies are analysed at once", _marker_count(vision), 12)
	_deactivate(vision)
	for enemy in crowd:
		enemy.queue_free()
	await _frames(3)


# ---------- the HUD ----------

func _test_hud() -> void:
	print("[vision] --- the HUD ---")
	await _build(49)
	await _frames(15)
	var parts: Dictionary = _hud._vision_parts
	_eq("a Shadow Vision button is on the screen", _hud.vision_button != null, true)
	_eq("at level 49 it shows the level it needs", (parts["lock"] as Label).text, "Lv 50")
	_eq("...and is dimmed", _hud.vision_button.modulate.a < 1.0, true)
	_hud.show_message("")
	_hud.vision_button.pressed.emit()
	_eq("pressing it says it is locked", _hud._message.text, "Shadow Vision unlocks at level 50.")
	Session.character["level"] = 60
	Session.character_changed.emit()
	await _frames(15)
	_eq("at level 60 the lock text goes", (parts["lock"] as Label).text, "")
	_eq("...it shows its cost", (parts["cost"] as Label).text, "25")
	var enemy := _goblin(Vector3(0, 0, -6))
	_player.set_target(enemy)
	_player.combatant.mp = 100
	_hud.vision_button.pressed.emit()
	await _frames(30)
	_eq("pressing it switches it on", _is_active(_player.shadow_vision), true)
	_report("the screen takes on the purple tint", _hud._vision_tint.modulate.a > 0.9, str(_hud._vision_tint.modulate.a))
	_report("the button counts the seconds left", (parts["time"] as Label).text != "" and int((parts["time"] as Label).text) <= 20)
	_eq("the target frame shows the analysis", _hud._target_vision.visible, true)
	_report("...with the enemy's level and class", "Lv 3" in _hud._target_vision.text and "[Beginner]" in _hud._target_vision.text, _hud._target_vision.text)
	_hud.vision_button.pressed.emit()
	await _frames(30)
	_eq("pressing it again switches it off", _is_active(_player.shadow_vision), false)
	_report("the tint fades away", _hud._vision_tint.modulate.a < 0.1, str(_hud._vision_tint.modulate.a))
	_eq("the target frame goes back to normal", _hud._target_vision.visible, false)
	_report("the cooldown darkens the button", (parts["shade"] as ColorRect).anchor_top < 1.0 and (parts["time"] as Label).text != "")
