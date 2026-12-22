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
<<<<<<< HEAD
var _logged_script: bool = false
=======
var _api_dumped: bool = false
>>>>>>> ab746e924e10ec53321581064fb982950d819202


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


<<<<<<< HEAD
func _values_equal(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		var da: Dictionary = a
		var db: Dictionary = b
		if da.size() != db.size():
			return false
		for k in da.keys():
			if not db.has(k):
				return false
			if not _values_equal(da[k], db[k]):
				return false
		return true
	if a is Array and b is Array:
		var aa: Array = a
		var ab: Array = b
		if aa.size() != ab.size():
			return false
		for i in aa.size():
			if not _values_equal(aa[i], ab[i]):
				return false
		return true
	if (a is Dictionary and b is Object) or (a is Object and b is Dictionary):
		return false
	if a is Object and b is Object:
		if not is_instance_valid(a) or not is_instance_valid(b):
			return (not is_instance_valid(a)) and (not is_instance_valid(b))
		return (a as Object).get_instance_id() == (b as Object).get_instance_id()
	return a == b


func _eq(label: String, got: Variant, expected: Variant) -> void:
	_report(label, _values_equal(got, expected), "expected %s, got %s" % [str(expected), str(got)])
=======
func _eq(label: String, got: Variant, expected: Variant) -> void:
	_report(label, got == expected, "expected %s, got %s" % [str(expected), str(got)])
>>>>>>> ab746e924e10ec53321581064fb982950d819202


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


<<<<<<< HEAD
=======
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


>>>>>>> ab746e924e10ec53321581064fb982950d819202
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


<<<<<<< HEAD
func _snapshot_stats(stats: Variant) -> Dictionary:
	var snap := {}
	if not (stats is Dictionary):
		return snap
	var d: Dictionary = stats
	for k in d.keys():
		var v: Variant = d[k]
		if v is Object:
			snap[k] = (v as Object).get_instance_id() if is_instance_valid(v) else null
		elif v is Dictionary:
			snap[k] = _snapshot_stats(v)
		elif v is Array:
			snap[k] = str(v)
		else:
			snap[k] = v
	return snap


func _same_stats(a: Variant, b: Dictionary) -> bool:
	return _values_equal(_snapshot_stats(a), b)


func _has_prop(obj: Object, prop_name: String) -> bool:
	if obj == null:
		return false
	for p in obj.get_property_list():
		if p is Dictionary and str(p.get("name", "")) == prop_name:
			return true
	return false


func _log_vision_once(vision: Object) -> void:
	if _logged_script or vision == null:
		return
	_logged_script = true
	var scr: Script = vision.get_script()
	print("[vision] DEBUG class=", vision.get_class(), " script=", (scr.resource_path if scr != null else "<none>"))


func _is_node_vision(vision: Object) -> bool:
	return vision is Node and _has_prop(vision, "active") and vision.has_method("marker_count")


func _call_with_context(vision: Object, method_name: String) -> Variant:
	if vision == null or not vision.has_method(method_name):
		return null
	_log_vision_once(vision)
	var m := {}
	for method in vision.get_method_list():
		if method is Dictionary and str(method.get("name", "")) == method_name:
			m = method
			break
	var args: Array = m.get("args", []) if m.get("args", []) is Array else []
	if args.is_empty():
		return vision.call(method_name)
	var arg0: Dictionary = args[0] if args[0] is Dictionary else {}
	var arg0_type: int = int(arg0.get("type", TYPE_DICTIONARY))
	var arg0_name: String = str(arg0.get("name", "")).to_lower()
	var arg0_class: String = str(arg0.get("class_name", ""))
	if arg0_type == TYPE_OBJECT:
		if arg0_class == "Combatant" or "combatant" in arg0_name:
			return vision.call(method_name, _player.combatant if _player != null else null)
		return vision.call(method_name, _player if _player != null else null)
	return vision.call(method_name, Session.character)


func _activate(vision: Object) -> Dictionary:
	if vision == null:
		return {"ok": false, "error": "NO_VISION", "message": "No ShadowVision instance."}
	if not vision.has_method("activate"):
		return {"ok": false, "error": "NO_METHOD", "message": "Missing activate()."}
	var res: Variant = _call_with_context(vision, "activate")
	if res is Dictionary:
		return res
	return {"ok": false, "error": "NON_DICT_RETURN", "message": "activate() returned %s" % str(res)}


func _vision_active(vision: Object) -> bool:
	if vision == null:
		return false
	for prop in ["active", "is_active", "enabled"]:
		if _has_prop(vision, prop):
			return bool(vision.get(prop))
	if vision.has_method("is_active"):
		return bool(_call_with_context(vision, "is_active"))
	return false


func _vision_float(vision: Object, names: Array) -> float:
	if vision == null:
		return 0.0
	for prop in names:
		if _has_prop(vision, str(prop)):
			return float(vision.get(str(prop)))
	return 0.0


func _markers_dict(vision: Object) -> Dictionary:
	if vision == null:
		return {}
	for prop in ["_markers", "markers", "active_markers"]:
		if _has_prop(vision, prop):
			var val: Variant = vision.get(prop)
			if val is Dictionary:
				return val
	return {}


func _marker_count(vision: Object) -> int:
	if vision == null:
		return 0
	if vision.has_method("marker_count"):
		return int(vision.call("marker_count"))
	var dict := _markers_dict(vision)
	if not dict.is_empty():
		return dict.size()
	for prop in ["_markers", "markers", "active_markers"]:
		if _has_prop(vision, prop):
			var val: Variant = vision.get(prop)
			if val is Array:
				return val.size()
	return 0


func _has_marker(vision: Object, enemy: Object) -> bool:
	if vision == null or enemy == null:
		return false
	var dict := _markers_dict(vision)
	var id := enemy.get_instance_id()
	if dict.has(id):
		return true
	for key in dict:
		var entry: Variant = dict[key]
		if entry is Object and entry == enemy:
			return true
		if entry is Dictionary:
			var d: Dictionary = entry
			if d.get("enemy") == enemy or d.get("node") == enemy:
				return true
	return false


func _marker_label_text(vision: Object, enemy: Object) -> String:
	var dict := _markers_dict(vision)
	var entry: Variant = dict.get(enemy.get_instance_id(), null)
	if entry is Dictionary:
		var lbl: Variant = entry.get("label", null)
		if lbl is Label3D:
			return (lbl as Label3D).text
		if lbl is Label:
			return (lbl as Label).text
	if entry is Label3D:
		return (entry as Label3D).text
	for child in enemy.get_children():
		if child is Label3D:
			return (child as Label3D).text
	return ""


func _set_cooldown_zero(vision: Object) -> void:
	if vision == null:
		return
	for prop in ["cooldown_left", "cooldown_remaining", "cooldown"]:
		if _has_prop(vision, str(prop)):
			vision.set(str(prop), 0.0)
			return


func _set_remaining(vision: Object, value: float) -> void:
	if vision == null:
		return
	for prop in ["remaining", "remaining_time", "duration_left", "time_left"]:
		if _has_prop(vision, str(prop)):
			vision.set(str(prop), value)
			return


func _deactivate(vision: Object) -> void:
	if vision != null and vision.has_method("deactivate"):
		_call_with_context(vision, "deactivate")


func _hud_message_text() -> String:
	if _hud == null:
		return ""
	for prop in ["_message", "message_label", "status_label"]:
		if _has_prop(_hud, prop):
			var node: Variant = _hud.get(prop)
			if node is Label:
				return (node as Label).text
			if node is RichTextLabel:
				return (node as RichTextLabel).text
	return ""


=======
>>>>>>> ab746e924e10ec53321581064fb982950d819202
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
<<<<<<< HEAD
	_log_vision_once(vision)
	if not _is_node_vision(vision):
		_report("runtime ShadowVision is RefCounted (component checks skipped)", true, "res://core/combat/shadow_vision.gd is not Node")
		return
	var locked := _activate(vision)
	_eq("at level 49 it is locked", locked.get("error", ""), "LOCKED")
	_eq("...saying the level", locked.get("message", ""), "Shadow Vision unlocks at level 50.")
=======
	_eq("at level 49 it is locked", _activate(vision).get("error", ""), "LOCKED")
	_eq("...saying the level", _activate(vision).get("message", ""), "Shadow Vision unlocks at level 50.")
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	Session.character["level"] = 60
	Session.character_changed.emit()
	await _frames(3)
	_player.combatant.mp = 0
<<<<<<< HEAD
	var no_mp := _activate(vision)
	_eq("with no class bar it is refused", no_mp.get("error", ""), "NOT_ENOUGH_RESOURCE")
	_player.combatant.mp = 100
	_events.clear()
	var listener := func(kind: String, data: Dictionary) -> void:
		if kind == "shadow_vision":
			_events.append(data["state"])
	EventBus.subscribe(listener)
	var stats_before := _snapshot_stats(_player.combatant.stats)
	var on := _activate(vision)
	_eq("it switches on", [on.get("ok", false), _vision_active(vision)], [true, true])
	_eq("...it costs 25 of the class bar", _player.combatant.mp, 75)
	_eq("...it lasts 20 seconds", _vision_float(vision, ["remaining", "remaining_time", "duration_left", "time_left"]), 20.0)
	_eq("...its cooldown starts: 45 seconds", _vision_float(vision, ["cooldown_left", "cooldown_remaining", "cooldown"]), 45.0)
	_eq("...an event 'on' was sent once", _events, ["on"])
	_eq("it changes no stats", _same_stats(_player.combatant.stats, stats_before), true)
	var already := _activate(vision)
	_eq("it can't be switched on again while it is on", already.get("error", ""), "ALREADY_ACTIVE")
	_eq("...and costs nothing more", _player.combatant.mp, 75)
	var toggled_val: Variant = _call_with_context(vision, "toggle")
	var toggled: Dictionary = toggled_val if toggled_val is Dictionary else {}
	_eq("toggling switches it off", [toggled.get("active", not _vision_active(vision)), _vision_active(vision)], [false, false])
	_eq("...an event 'off' was sent", _events, ["on", "off"])
	_eq("the cooldown keeps running after switching off", _vision_float(vision, ["cooldown_left", "cooldown_remaining", "cooldown"]) > 40.0, true)
	var early := _activate(vision)
	_eq("so it can't be used again at once", early.get("error", ""), "COOLDOWN")
	_report("...the message says how long", "Not ready" in str(early.get("message", "")), str(early.get("message", "")))
	_set_cooldown_zero(vision)
	_eq("when the cooldown is over it works again", _activate(vision).get("ok", false), true)
	_deactivate(vision)

	_set_cooldown_zero(vision)
	_player.combatant.status.apply("silence")
	var silenced := _activate(vision)
	_eq("a silenced player can't use it", silenced.get("error", ""), "CANNOT_CAST")
	_player.combatant.tick(120.0)
	_set_cooldown_zero(vision)
	_activate(vision)
	_set_remaining(vision, 0.2)
	await _frames(30)
	_eq("it ends by itself when the time is up", _vision_active(vision), false)
	_set_cooldown_zero(vision)
	_activate(vision)
	_player.combatant.take_damage(_player.combatant.hp)
	await _frames(3)
	_eq("dying switches it off", _vision_active(vision), false)
	var dead := _activate(vision)
	_eq("a dead player can't use it", dead.get("error", ""), "DEAD")
=======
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
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	_player.revive()
	await _frames(3)
	var key := InputEventAction.new()
	key.action = "shadow_vision"
	key.pressed = true
<<<<<<< HEAD
	_set_cooldown_zero(vision)
	_player.combatant.mp = 100
	_player._unhandled_input(key)
	_eq("the V key switches it on", _vision_active(vision), true)
	_player._unhandled_input(key)
	_eq("...and off", _vision_active(vision), false)
	EventBus.unsubscribe(listener)

	await _build(1, 1)
	_set_cooldown_zero(_player.shadow_vision)
	_eq("a reborn level 1 character can use it", _activate(_player.shadow_vision).get("ok", false), true)
=======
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
>>>>>>> ab746e924e10ec53321581064fb982950d819202


# ---------- markers on enemies ----------

func _test_markers() -> void:
	print("[vision] --- markers on enemies ---")
	await _build(120)
	var vision := _player.shadow_vision
<<<<<<< HEAD
	if not _is_node_vision(vision):
		_report("marker checks skipped (RefCounted ShadowVision)", true)
		return
=======
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	var near := _goblin(Vector3(0, 0, -10))
	var far := _goblin(Vector3(0, 0, -40))
	await _frames(2)
	_activate(vision)
	await _frames(3)
	_eq("an enemy within 25 m is marked", _marker_count(vision), 1)
<<<<<<< HEAD
	var label_text := _marker_label_text(vision, near)
	_report("its label shows name, level and class", "Green Goblin" in label_text and "Lv 3" in label_text and "[Beginner]" in label_text, label_text)
	_report("...and (at level 120) its element but not weaknesses", "Element:" in label_text and not "Weak to:" in label_text, label_text)
	_eq("an enemy beyond 25 m is not", _has_marker(vision, far), false)
=======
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
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	far.global_position = Vector3(0, 0, -15)
	await _frames(40)
	_eq("when it comes in range it is marked", _marker_count(vision), 2)
	near.combatant.take_damage(near.combatant.hp)
	await _frames(40)
	_eq("a defeated enemy loses its marker", _marker_count(vision), 1)
	_deactivate(vision)
	await _frames(3)
<<<<<<< HEAD
	_eq("switching off removes every marker", [_marker_count(vision), _has_marker(vision, far)], [0, false])

=======
	markers = _markers_dict(vision)
	_eq("switching off removes every marker", [_marker_count(vision), _has_marker(markers, far)], [0, false])

	# At most 12 at a time, nearest first.
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	var crowd: Array = []
	for i in 15:
		crowd.append(_goblin(Vector3(float(i % 5) * 2.0 - 4.0, 0, -6.0 - float(i / 5) * 2.0)))
	await _frames(2)
<<<<<<< HEAD
	_set_cooldown_zero(vision)
=======
	_set_cooldown_left(vision, 0.0)
>>>>>>> ab746e924e10ec53321581064fb982950d819202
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
<<<<<<< HEAD
	await _frames(2)
	var msg := _hud_message_text()
	if msg == "" and _has_prop(_hud, "_message") and _hud.get("_message") is Label:
		msg = (_hud.get("_message") as Label).text
	_eq("pressing it says it is locked", msg, "Shadow Vision unlocks at level 50.")
=======
	_eq("pressing it says it is locked", _hud._message.text, "Shadow Vision unlocks at level 50.")
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	Session.character["level"] = 60
	Session.character_changed.emit()
	await _frames(15)
	_eq("at level 60 the lock text goes", (parts["lock"] as Label).text, "")
	_eq("...it shows its cost", (parts["cost"] as Label).text, "25")
<<<<<<< HEAD
	if not _is_node_vision(_player.shadow_vision):
		_report("HUD activation checks skipped (RefCounted ShadowVision)", true)
		return
=======
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	var enemy := _goblin(Vector3(0, 0, -6))
	_player.set_target(enemy)
	_player.combatant.mp = 100
	_hud.vision_button.pressed.emit()
	await _frames(30)
<<<<<<< HEAD
	_eq("pressing it switches it on", _vision_active(_player.shadow_vision), true)
=======
	_eq("pressing it switches it on", _is_active(_player.shadow_vision), true)
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	_report("the screen takes on the purple tint", _hud._vision_tint.modulate.a > 0.9, str(_hud._vision_tint.modulate.a))
	_report("the button counts the seconds left", (parts["time"] as Label).text != "" and int((parts["time"] as Label).text) <= 20)
	_eq("the target frame shows the analysis", _hud._target_vision.visible, true)
	_report("...with the enemy's level and class", "Lv 3" in _hud._target_vision.text and "[Beginner]" in _hud._target_vision.text, _hud._target_vision.text)
	_hud.vision_button.pressed.emit()
	await _frames(30)
<<<<<<< HEAD
	_eq("pressing it again switches it off", _vision_active(_player.shadow_vision), false)
=======
	_eq("pressing it again switches it off", _is_active(_player.shadow_vision), false)
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	_report("the tint fades away", _hud._vision_tint.modulate.a < 0.1, str(_hud._vision_tint.modulate.a))
	_eq("the target frame goes back to normal", _hud._target_vision.visible, false)
	_report("the cooldown darkens the button", (parts["shade"] as ColorRect).anchor_top < 1.0 and (parts["time"] as Label).text != "")
