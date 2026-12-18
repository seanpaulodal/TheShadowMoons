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
	_eq("at level 49 it is locked", vision.activate()["error"], "LOCKED")
	_eq("...saying the level", vision.activate()["message"], "Shadow Vision unlocks at level 50.")
	Session.character["level"] = 60
	Session.character_changed.emit()
	await _frames(3)
	_player.combatant.mp = 0
	_eq("with no class bar it is refused", vision.activate()["error"], "NOT_ENOUGH_RESOURCE")
	_player.combatant.mp = 100
	_events.clear()
	var listener := func(kind: String, data: Dictionary) -> void:
		if kind == "shadow_vision":
			_events.append(data["state"])
	EventBus.subscribe(listener)
	var stats_before: Dictionary = _player.combatant.stats.duplicate()
	var on := vision.activate()
	_eq("it switches on", [on["ok"], vision.active], [true, true])
	_eq("...it costs 25 of the class bar", _player.combatant.mp, 75)
	_eq("...it lasts 20 seconds", vision.remaining, 20.0)
	_eq("...its cooldown starts: 45 seconds", vision.cooldown_left, 45.0)
	_eq("...an event 'on' was sent once", _events, ["on"])
	_eq("it changes no stats", _player.combatant.stats == stats_before, true)
	_eq("it can't be switched on again while it is on", vision.activate()["error"], "ALREADY_ACTIVE")
	_eq("...and costs nothing more", _player.combatant.mp, 75)
	var toggled := vision.toggle()
	_eq("toggling switches it off", [toggled["active"], vision.active], [false, false])
	_eq("...an event 'off' was sent", _events, ["on", "off"])
	_eq("the cooldown keeps running after switching off", vision.cooldown_left > 40.0, true)
	var early := vision.activate()
	_eq("so it can't be used again at once", early["error"], "COOLDOWN")
	_report("...the message says how long", "Not ready" in early["message"], early["message"])
	vision.cooldown_left = 0.0
	_eq("when the cooldown is over it works again", vision.activate()["ok"], true)
	vision.deactivate()

	vision.cooldown_left = 0.0
	_player.combatant.status.apply("silence")
	_eq("a silenced player can't use it", vision.activate()["error"], "CANNOT_CAST")
	_player.combatant.tick(120.0)
	vision.cooldown_left = 0.0
	vision.activate()
	vision.remaining = 0.2
	await _frames(30)
	_eq("it ends by itself when the time is up", vision.active, false)
	vision.cooldown_left = 0.0
	vision.activate()
	_player.combatant.take_damage(_player.combatant.hp)
	await _frames(3)
	_eq("dying switches it off", vision.active, false)
	_eq("a dead player can't use it", vision.activate()["error"], "DEAD")
	_player.revive()
	await _frames(3)
	var key := InputEventAction.new()
	key.action = "shadow_vision"
	key.pressed = true
	vision.cooldown_left = 0.0
	_player.combatant.mp = 100
	_player._unhandled_input(key)
	_eq("the V key switches it on", vision.active, true)
	_player._unhandled_input(key)
	_eq("...and off", vision.active, false)
	EventBus.unsubscribe(listener)

	await _build(1, 1)
	_player.shadow_vision.cooldown_left = 0.0
	_eq("a reborn level 1 character can use it", _player.shadow_vision.activate()["ok"], true)


# ---------- markers on enemies ----------

func _test_markers() -> void:
	print("[vision] --- markers on enemies ---")
	await _build(120)
	var vision := _player.shadow_vision
	var near := _goblin(Vector3(0, 0, -10))
	var far := _goblin(Vector3(0, 0, -40))
	await _frames(2)
	vision.activate()
	await _frames(3)
	_eq("an enemy within 25 m is marked", vision.marker_count(), 1)
	var label: Label3D = vision._markers[near.get_instance_id()]["label"]
	_report("its label shows name, level and class", "Green Goblin" in label.text and "Lv 3" in label.text and "[Beginner]" in label.text, label.text)
	_report("...and (at level 120) its element but not weaknesses", "Element:" in label.text and not "Weak to:" in label.text, label.text)
	_eq("an enemy beyond 25 m is not", vision._markers.has(far.get_instance_id()), false)
	far.global_position = Vector3(0, 0, -15)
	await _frames(40)
	_eq("when it comes in range it is marked", vision.marker_count(), 2)
	near.combatant.take_damage(near.combatant.hp)
	await _frames(40)
	_eq("a defeated enemy loses its marker", vision.marker_count(), 1)
	vision.deactivate()
	await _frames(3)
	_eq("switching off removes every marker", [vision.marker_count(), vision._markers.has(far.get_instance_id())], [0, false])

	# At most 12 at a time, nearest first.
	var crowd: Array = []
	for i in 15:
		crowd.append(_goblin(Vector3(float(i % 5) * 2.0 - 4.0, 0, -6.0 - float(i / 5) * 2.0)))
	await _frames(2)
	vision.cooldown_left = 0.0
	_player.combatant.mp = 100
	vision.activate()
	await _frames(3)
	_eq("at most 12 enemies are analysed at once", vision.marker_count(), 12)
	vision.deactivate()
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
	_eq("pressing it switches it on", _player.shadow_vision.active, true)
	_report("the screen takes on the purple tint", _hud._vision_tint.modulate.a > 0.9, str(_hud._vision_tint.modulate.a))
	_report("the button counts the seconds left", (parts["time"] as Label).text != "" and int((parts["time"] as Label).text) <= 20)
	_eq("the target frame shows the analysis", _hud._target_vision.visible, true)
	_report("...with the enemy's level and class", "Lv 3" in _hud._target_vision.text and "[Beginner]" in _hud._target_vision.text, _hud._target_vision.text)
	_hud.vision_button.pressed.emit()
	await _frames(30)
	_eq("pressing it again switches it off", _player.shadow_vision.active, false)
	_report("the tint fades away", _hud._vision_tint.modulate.a < 0.1, str(_hud._vision_tint.modulate.a))
	_eq("the target frame goes back to normal", _hud._target_vision.visible, false)
	_report("the cooldown darkens the button", (parts["shade"] as ColorRect).anchor_top < 1.0 and (parts["time"] as Label).text != "")
