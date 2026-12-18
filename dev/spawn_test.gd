extends Node
## DEV ONLY. M14: checks enemy spawning and boss encounters in the real world scene.
## Part A audits the data (which enemies are connected to a spawn). Part B spawns
## camps in the world and checks levels, health, limits, respawns and that nothing
## spawns twice or forever. Part C fights a boss end to end (waking it, its health bar,
## slam and enrage, rewards, respawn, party scaling). The bosses used in part C are
## TEST FIXTURES: the real boss list is empty because no boss locations exist in the data.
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
	_test_data_audit()
	_test_boss_data_rules()
	await _build(30)
	await _test_world_spawning()
	await _test_limits_and_respawn()
	await _test_enemy_behaviour()
	await _test_boss_wakes()
	await _test_boss_fight()
	await _test_boss_defeat_and_respawn()
	await _test_boss_party_scaling()
	Session.save_enabled = true
	Session.clear()
	print("[spawn] RESULT: %d passed, %d failed" % [_passed, _failed])


func _eq(label: String, got: Variant, expected: Variant) -> void:
	_report(label, got == expected, "expected %s, got %s" % [str(expected), str(got)])


func _report(label: String, passed: bool, detail: String = "") -> void:
	if passed:
		_passed += 1
		print("[spawn] PASS  ", label)
	else:
		_failed += 1
		print("[spawn] FAIL  %s  (%s)" % [label, detail])


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _build(level: int, with_camps: bool = true) -> void:
	if _world != null:
		_world.queue_free()
		await _frames(3)
	Session.party = {}
	Session.character = {"name": "Fighter", "class_id": "warrior", "level": level, "exp": 0, "rebirth": 0, "stat_points": 0, "gold": 0,
			"attributes": {"vit": 40, "str": 30}, "inventory": [], "equipment": {}}
	Session.slot = 1
	Session._fill_missing_fields()
	_world = load("res://maps/world_test.tscn").instantiate()
	add_child(_world)
	await _frames(3)
	_player = _world.player
	_hud = _world.combat_hud
	_world.clear_decor()
	if not with_camps:
		for camp in _world.camps:
			camp.queue_free()
		_world.camps.clear()
		for node in get_tree().get_nodes_in_group("targetable"):
			node.queue_free()
	await _frames(3)
	_tank_player()


## A level 450 boss kills a level 60 character in one hit, which is right for the game
## but would end every test fight at once: so the test player gets a large health pool.
func _tank_player() -> void:
	_player.combatant.base_stats["max_health"] = 5000000
	_player.combatant.stats["max_health"] = 5000000
	_player.combatant.hp = 5000000


func _place_player(at: Vector3) -> void:
	_player.global_position = Vector3(at.x, 0.2, at.z)
	_player.velocity = Vector3.ZERO


func _clear_enemies() -> void:
	for node in get_tree().get_nodes_in_group("targetable"):
		node.queue_free()


# ---------- A. the data audit ----------

func _test_data_audit() -> void:
	print("[spawn] --- A. which enemy records are connected to a spawn ---")
	var camp_defs: Array = DataRegistry.get_config("world_camps")["map_1"]["camps"]
	var used := {}
	for camp in camp_defs:
		used[str(camp["enemy_id"])] = true
		_report("camp %s: enemy exists, count and radius are valid" % str(camp["enemy_id"]),
				not DataRegistry.get_enemy(str(camp["enemy_id"])).is_empty() and int(camp["count"]) >= 1 and float(camp["radius"]) > 0.0)
	_eq("19 camps", camp_defs.size(), 19)
	var low_level_unconnected: Array = []
	var unconnected := 0
	var bosses_connected := 0
	for enemy_id in DataRegistry.get_ids("enemies"):
		var row := DataRegistry.get_enemy(enemy_id)
		if str(enemy_id) == "training_dummy":
			continue
		var level := int(float(row["enemy_level"]))
		if not used.has(str(enemy_id)):
			unconnected += 1
			if level <= 50:
				low_level_unconnected.append(str(enemy_id))
		elif BossRules.is_boss_row(row):
			bosses_connected += 1
	_eq("every enemy of level 1-50 (the level range of Map 1) is connected to a camp", low_level_unconnected, [])
	_eq("136 enemies (without the practice dummy): 19 connected, 117 not (they are above level 50 and no map exists for them)", unconnected, 117)
	_eq("21 bosses exist; none can be connected without locations", [bosses_connected, DataRegistry.get_ids("enemies").filter(func(i: Variant) -> bool: return BossRules.is_boss_row(DataRegistry.get_enemy(i))).size()], [0, 21])
	_eq("the lowest boss is level 450, above Map 1's range (1-50)", DataRegistry.get_enemy("oakhaven_grove_warden")["enemy_level"], 450)
	_eq("the boss spawn list is empty on purpose (no boss location exists in your data)", BossRules.config()["bosses"].size(), 0)
	_eq("the data check for it has no errors", BossRules.validate()["errors"], [])


func _test_boss_data_rules() -> void:
	print("[spawn] --- A2. boss data rules ---")
	var ok_def := {"id": "t1", "enemy_id": "oakhaven_grove_warden", "map_id": "map_1", "position": [80, 80], "enabled": true,
			"activation": {"radius": 30.0}, "respawn": {"mode": "timer", "seconds": 60}}
	var original: Array = BossRules.config()["bosses"]
	var check := func(def: Dictionary, expected_text: String, label: String) -> void:
		BossRules.config()["bosses"] = [def]
		var errors: Array = BossRules.validate()["errors"]
		_report(label, errors.any(func(e: String) -> bool: return expected_text in e), str(errors))
	BossRules.config()["bosses"] = [ok_def]
	_eq("a good boss definition has no errors", BossRules.validate()["errors"], [])
	check.call(ok_def.merged({"enemy_id": "nope"}, true), "does not exist", "an unknown enemy is refused")
	check.call(ok_def.merged({"enemy_id": "green_goblin"}, true), "not a Mini-Boss or World Boss", "an ordinary enemy as a boss is refused")
	check.call(ok_def.merged({"map_id": "map_9"}, true), "map 'map_9' does not exist", "an unknown map is refused")
	check.call(ok_def.merged({"position": [150, 0]}, true), "outside the map", "a position outside the map is refused")
	check.call(ok_def.merged({"position": [5, 8]}, true), "safe places", "a boss next to a waypoint is refused")
	check.call(ok_def.merged({"respawn": {"mode": "never"}}, true), "respawn mode", "an unknown respawn mode is refused")
	check.call(ok_def.merged({"respawn": {"mode": "timer", "seconds": -5}}, true), "negative", "negative respawn seconds are refused")
	check.call(ok_def.merged({"activation": {"radius": 0}}, true), "activation radius", "a zero activation radius is refused")
	check.call(ok_def.merged({"activation": {"radius": 30, "required_item": "no_such_item"}}, true), "required item", "an unknown required item is refused")
	check.call(ok_def.merged({"abilities": [{"type": "fireball"}]}, true), "unknown ability", "an unknown ability is refused")
	check.call(ok_def.merged({"abilities": [{"type": "slam", "interval": 10, "radius": 5, "telegraph": 0.1}]}, true), "telegraph", "a slam you cannot see coming is refused")
	BossRules.config()["bosses"] = [ok_def, ok_def]
	_report("the same id twice is refused", BossRules.validate()["errors"].any(func(e: String) -> bool: return "used twice" in e))
	BossRules.config()["bosses"] = original

	_eq("a Mini-Boss waits 600 s by default", BossRules.respawn_seconds({"enemy_id": "oakhaven_grove_warden"}), 600.0)
	_eq("a World Boss waits 1800 s", BossRules.respawn_seconds({"enemy_id": "the_black_sun_abyssal_king"}), 1800.0)
	_eq("a definition can set its own", BossRules.respawn_seconds({"enemy_id": "oakhaven_grove_warden", "respawn": {"seconds": 45}}), 45.0)
	var def := {"activation": {"radius": 20.0, "min_level": 100, "required_item": "quest_ash_hallow_key"}}
	var c := {"level": 120, "inventory": []}
	_eq("activation: too far", BossRules.can_activate(def, c, 25.0)["reason"], "TOO_FAR")
	_eq("activation: level too low", BossRules.can_activate(def, {"level": 50, "inventory": []}, 5.0)["reason"], "LEVEL_TOO_LOW")
	_eq("activation: a required item is missing", BossRules.can_activate(def, c, 5.0)["reason"], "ITEM_MISSING")
	c["inventory"] = Inventory.add(c["inventory"], "quest_ash_hallow_key", 1)["inventory"]
	_eq("activation: everything met", BossRules.can_activate(def, c, 5.0)["ok"], true)
	_eq("...and the item is not used up", Inventory.count(c["inventory"], "quest_ash_hallow_key"), 1)


# ---------- B. spawning in the world ----------

func _test_world_spawning() -> void:
	print("[spawn] --- B. spawning in the world ---")
	_eq("the real world has 19 camps and no boss spawners (no boss locations in the data)", [_world.camps.size(), _world.boss_spawners.size()], [19, 0])
	var checked := 0
	var all_correct := true
	var world_rules: Dictionary = DataRegistry.get_config("world_camps")["map_1"]
	var real_cap: int = world_rules["max_active_enemies"]
	world_rules["max_active_enemies"] = 1000          # the limit has its own test below; here every camp must be able to fill
	for camp in _world.camps:
		_clear_enemies()
		await _frames(2)                   # let the removed enemies leave before counting
		for other in _world.camps:
			other.tick(0.0)
		_place_player(camp.global_position)
		for i in 3:
			camp.tick(0.6)
		var row := DataRegistry.get_enemy(camp.enemy_id)
		var found := 0
		for node in get_tree().get_nodes_in_group("targetable"):
			if node is Enemy and (node as Enemy).enemy_id == camp.enemy_id:
				found += 1
				var e := node as Enemy
				if e.combatant.level != int(float(row["enemy_level"])) or e.combatant.max_health() != int(float(row["max_health"])) \
						or e.combatant.display_name != str(row["enemy_name"]) or float(e.combatant.stats["atk_power"]) != float(row["atk_power"]):
					all_correct = false
		if found != int(camp.count):
			all_correct = false
			print("[spawn] camp %s: %d of %d" % [camp.enemy_id, found, camp.count])
		checked += 1
	world_rules["max_active_enemies"] = real_cap
	_eq("all 19 camps spawned their enemies when the player came near", checked, 19)
	_eq("...with the right database record: name, level, health and attack", all_correct, true)
	_clear_enemies()
	for camp in _world.camps:
		camp.tick(0.0)
	_place_player(Vector3(0, 0, 0))
	for camp in _world.camps:
		camp.tick(0.6)
	var asleep: int = _world.camps.filter(func(c: EnemyCamp) -> bool: return not c.is_awake()).size()
	_report("camps far from the player stay empty (%d asleep at the start)" % asleep, asleep >= 8)
	var in_far := 0
	for camp in _world.camps:
		if not camp.is_awake():
			in_far += camp.alive_count()
	_eq("...no enemies exist in them", in_far, 0)


func _test_limits_and_respawn() -> void:
	print("[spawn] --- B2. limits, respawn timers, no duplicates ---")
	await _build(30, false)
	var rules: Dictionary = DataRegistry.get_config("world_camps")["map_1"]
	var def := {"enemy_id": "green_goblin", "count": 4, "position": [30, 30], "radius": 6, "respawn_seconds": 5.0}
	var camp := EnemyCamp.new()
	camp.setup(def, rules, _world)
	_world.add_child(camp)
	_place_player(Vector3(30, 0, 30))
	camp.tick(0.6)
	_eq("the camp's own respawn time is used (5 s, not the world's 30 s)", camp.respawn_seconds, 5.0)
	_eq("4 enemies appear", camp.alive_count(), 4)
	camp.tick(0.6)
	camp.tick(0.6)
	_eq("ticking again does not add more", camp.alive_count(), 4)
	var nodes := get_tree().get_nodes_in_group("targetable").filter(func(n: Node) -> bool: return n is Enemy)
	_eq("exactly 4 enemy nodes exist in the world", nodes.size(), 4)

	var cap_before: int = rules["max_active_enemies"]
	rules["max_active_enemies"] = 6
	var second := EnemyCamp.new()
	second.setup({"enemy_id": "venomous_spider", "count": 5, "position": [34, 30], "radius": 4}, rules, _world)
	_world.add_child(second)
	second.tick(0.6)
	_eq("the active enemy limit holds (6): the second camp only fills up to it", Enemy.active_count, 6)
	rules["max_active_enemies"] = cap_before
	_eq("a configured limit of 25 is the default", cap_before, 25)
	for n in get_tree().get_nodes_in_group("targetable"):
		if n is Enemy and (n as Enemy).enemy_id == "venomous_spider":
			n.queue_free()
	second.queue_free()
	await _frames(3)

	# Kill one: it comes back after its time, not before.
	var victim := get_tree().get_nodes_in_group("targetable").filter(func(n: Node) -> bool: return n is Enemy)[0] as Enemy
	victim.set_physics_process(false)
	victim.combatant.take_damage(victim.combatant.hp)
	await _frames(3)
	_eq("a defeated enemy leaves the camp with 3 alive", camp.alive_count(), 3)
	camp.tick(2.0)
	_eq("2 s later it has not come back", camp.alive_count(), 3)
	camp.tick(4.0)
	_eq("after the respawn time it has", camp.alive_count(), 4)

	# Many cycles: nothing leaks and nothing doubles.
	var ai: Dictionary = DataRegistry.get_config("combat_rules")["ai"]
	var real_corpse: float = ai["corpse_seconds"]
	ai["corpse_seconds"] = 0.3                         # corpses normally stay 3 s; shortened so 12 cycles run quickly
	var steady := true
	var leaked := false
	var start_active := Enemy.active_count
	for cycle in 12:
		for n in get_tree().get_nodes_in_group("targetable"):
			if n is Enemy and not (n as Enemy).is_dead():
				(n as Enemy).set_physics_process(false)
				(n as Enemy).combatant.take_damage((n as Enemy).combatant.hp)
		await _frames(30)
		camp.tick(6.0)
		camp.tick(0.6)
		await _frames(2)
		var alive := get_tree().get_nodes_in_group("targetable").filter(func(n: Node) -> bool: return n is Enemy and not (n as Enemy).is_dead()).size()
		if alive != 4 or camp.alive_count() != 4:
			steady = false
			print("[spawn] cycle %d: %d alive in the world, camp says %d" % [cycle, alive, camp.alive_count()])
	await _frames(120)         # corpses are cleaned up
	ai["corpse_seconds"] = real_corpse
	if Enemy.active_count > start_active + 1:
		leaked = true
	_eq("12 kill-and-respawn cycles: always exactly 4 alive, never more", steady, true)
	_eq("...and corpses are removed (the active enemy count does not grow)", leaked, false)
	camp.queue_free()
	_clear_enemies()
	await _frames(5)


func _test_enemy_behaviour() -> void:
	print("[spawn] --- B3. enemies detect, attack, die and reward ---")
	await _build(30, false)
	var enemy := Enemy.new()
	enemy.setup("green_goblin", Vector3(0, 0, -7), _world)
	_world.add_child(enemy)
	_place_player(Vector3(0, 0, 0))
	var hp_before: int = _player.combatant.hp
	await _frames(40)
	_eq("it notices the player 7 m away and chases", enemy.is_engaged(), true)
	await _frames(150)
	_eq("it reaches the player and attacks", _player.combatant.hp < hp_before, true)
	var exp_before: int = Session.character["exp"]
	var gold_before: int = Session.character["gold"]
	var level_before: int = Session.character["level"]
	enemy.set_physics_process(false)
	enemy.combatant.last_attacker = _player.combatant
	enemy.combatant.take_damage(enemy.combatant.hp)
	await _frames(5)
	_eq("it can be defeated", enemy.is_dead(), true)
	_report("its EXP and gold go to the player", int(Session.character["exp"]) > exp_before or int(Session.character["level"]) > level_before)
	_report("...gold too", int(Session.character["gold"]) > gold_before)
	await _frames(240)
	_eq("the corpse is cleaned up", is_instance_valid(enemy), false)


# ---------- C. bosses ----------

func _boss_def(extra: Dictionary = {}) -> Dictionary:
	var def := {"id": "test_boss_a", "enemy_id": "oakhaven_grove_warden", "map_id": "map_1", "position": [60, 60], "enabled": true,
			"activation": {"type": "proximity", "radius": 25.0},
			"respawn": {"mode": "timer", "seconds": 20},
			"abilities": [{"type": "slam", "interval": 10.0, "radius": 6.0, "telegraph": 1.0, "damage_percent": 150},
					{"type": "enrage", "hp_below_percent": 20, "attack_percent": 30}]}
	def.merge(extra, true)
	return def


func _bosses_in_world() -> Array:
	return get_tree().get_nodes_in_group("boss").filter(func(n: Node) -> bool: return is_instance_valid(n) and not (n as Enemy).is_dead())


func _test_boss_wakes() -> void:
	print("[spawn] --- C. bosses: waking up ---")
	await _build(60, false)
	var spawner: BossSpawner = _world.add_boss_spawner(_boss_def())
	_place_player(Vector3(0, 0, 0))
	spawner.tick(0.6)
	_eq("the boss is dormant: it is not in the world at all", [spawner.state, _bosses_in_world().size()], [BossSpawner.State.DORMANT, 0])
	_place_player(Vector3(60, 0, 40))
	spawner.tick(0.6)
	_eq("the player 20 m away wakes it (radius 25)", [spawner.state, _bosses_in_world().size()], [BossSpawner.State.ALIVE, 1])
	var boss: Enemy = spawner.boss
	var row := DataRegistry.get_enemy("oakhaven_grove_warden")
	_eq("it is the database boss: name, level 450, health and attack", [boss.combatant.display_name, boss.combatant.level, boss.combatant.max_health(), float(boss.combatant.stats["atk_power"])],
			[str(row["enemy_name"]), 450, int(float(row["max_health"])), float(row["atk_power"])])
	_eq("it is in the boss group", [boss.is_boss(), boss.is_in_group("boss")], [true, true])
	for i in 6:
		spawner.tick(0.6)
	_eq("ticking again never makes a second copy", [_bosses_in_world().size(), spawner.spawn_count], [1, 1])
	_place_player(Vector3(0, 0, 0))
	for i in 4:
		spawner.tick(0.6)
	_place_player(Vector3(60, 0, 40))
	spawner.tick(0.6)
	_eq("leaving and coming back does not duplicate it either", [_bosses_in_world().size(), spawner.spawn_count], [1, 1])
	_eq("the player's level is not a hidden restriction (level 60 can wake a level 450 boss)", Session.character["level"], 60)

	# Conditions.
	boss.queue_free()
	spawner.queue_free()
	_clear_enemies()
	await _frames(3)
	var gated: BossSpawner = _world.add_boss_spawner(_boss_def({"id": "t_gate", "activation": {"radius": 25.0, "min_level": 100, "required_item": "quest_ash_hallow_key"}}))
	_place_player(Vector3(60, 0, 50))
	gated.tick(0.6)
	_eq("a boss that needs level 100 stays asleep for level 60", [gated.state, gated.last_refusal], [BossSpawner.State.DORMANT, "LEVEL_TOO_LOW"])
	Session.character["level"] = 100
	gated.tick(0.6)
	_eq("at level 100 it still needs the key", [gated.state, gated.last_refusal], [BossSpawner.State.DORMANT, "ITEM_MISSING"])
	Session.character["inventory"] = Inventory.add(Session.character["inventory"], "quest_ash_hallow_key", 1)["inventory"]
	gated.tick(0.6)
	_eq("with the key it wakes", gated.state, BossSpawner.State.ALIVE)
	gated.boss.queue_free()
	gated.queue_free()
	_clear_enemies()
	await _frames(3)


func _test_boss_fight() -> void:
	print("[spawn] --- C2. bosses: the fight, health bar, slam and enrage ---")
	await _build(60, false)
	var spawner: BossSpawner = _world.add_boss_spawner(_boss_def())
	_place_player(Vector3(60, 0, 40))
	spawner.tick(0.6)
	var boss: Enemy = spawner.boss
	_events.clear()
	var listener := func(kind: String, data: Dictionary) -> void:
		_events.append(kind)
	EventBus.subscribe(listener)
	await _frames(3)
	_eq("while the boss is not fighting there is no boss bar", _hud.boss_bar.visible, false)
	_place_player(Vector3(60, 0, 55))       # 5 m from the boss
	_player.velocity = Vector3.ZERO
	await _frames(40)
	_eq("the boss notices the player and fights", boss.is_engaged(), true)
	await _frames(15)
	_eq("the boss bar appears", _hud.boss_bar.visible, true)
	_report("...with its name, level and difficulty class", "Oakhaven Grove Warden" in _hud._boss_name.text and "Lv 450" in _hud._boss_name.text and "[Elite]" in _hud._boss_name.text, _hud._boss_name.text)
	_eq("...full health", [_hud._boss_bar_fill.value, _hud._boss_hp_text.text.begins_with("%s /" % StatDisplay.format_number(boss.combatant.max_health()))], [1.0, true])
	var behavior: BossBehavior = null
	for child in boss.get_children():
		if child is BossBehavior:
			behavior = child
	_eq("the boss has its abilities", behavior != null and behavior.abilities.size() == 2, true)

	# Slam: a visible warning, then damage only to someone who stays inside.
	boss.set_physics_process(false)             # hold the boss still so the test controls the distance
	behavior._cooldowns[0] = 0.0
	await _frames(3)
	_eq("the slam is announced by a red circle on the ground", behavior.is_telegraphing(), true)
	await _frames(10)
	_report("...and the boss bar warns the player", "step out of the red circle" in _hud._boss_status.text, _hud._boss_status.text)
	_eq("...an event announces it", _events.has("boss_telegraph"), true)
	var hp_before: int = _player.combatant.hp
	_place_player(boss.global_position + Vector3(20, 0, 0))     # step out of the circle
	await _frames(80)
	_eq("a player who stepped out takes no damage", _player.combatant.hp >= hp_before, true)
	_eq("the circle has gone", behavior.is_telegraphing(), false)
	_place_player(boss.global_position + Vector3(2, 0, 0))
	behavior._cooldowns[0] = 0.0
	await _frames(3)
	var hp_inside: int = _player.combatant.hp
	await _frames(80)
	_eq("a player who stays inside is hit", [_player.combatant.hp < hp_inside, behavior.slam_hits], [true, 1])
	_eq("a slam is not used again before its interval (10 s)", behavior.is_telegraphing(), false)

	# Enrage.
	_player.combatant.hp = _player.combatant.max_health()
	var attack_before := float(boss.combatant.stats["atk_power"])
	boss.combatant.hp = int(boss.combatant.max_health() * 0.1)
	await _frames(3)
	_eq("below 20% health the boss is enraged", behavior.enraged, true)
	_eq("...and hits 30% harder", snappedf(float(boss.combatant.stats["atk_power"]) / attack_before, 0.01), 1.3)
	await _frames(15)
	_report("...the boss bar says so", "ENRAGED" in _hud._boss_status.text, _hud._boss_status.text)
	_eq("...an event announces it, once", _events.count("boss_enraged"), 1)
	await _frames(10)
	_eq("it does not enrage twice", float(boss.combatant.stats["atk_power"]) / attack_before < 1.31, true)
	EventBus.unsubscribe(listener)
	boss.queue_free()
	spawner.queue_free()
	_clear_enemies()
	await _frames(3)


func _test_boss_defeat_and_respawn() -> void:
	print("[spawn] --- C3. bosses: defeat, rewards and respawn ---")
	await _build(60, false)
	var spawner: BossSpawner = _world.add_boss_spawner(_boss_def())
	_place_player(Vector3(60, 0, 40))
	spawner.tick(0.6)
	var boss: Enemy = spawner.boss
	_events.clear()
	var listener := func(kind: String, data: Dictionary) -> void:
		if kind == "boss_defeated":
			_events.append(data)
	EventBus.subscribe(listener)
	boss.set_physics_process(false)
	var gold_before: int = Session.character["gold"]
	var exp_before: int = Session.character["exp"]
	var level_before: int = Session.character["level"]
	boss.combatant.last_attacker = _player.combatant
	boss.combatant.take_damage(boss.combatant.hp)
	await _frames(5)
	_eq("the boss can be defeated", boss.is_dead(), true)
	_report("its EXP reward goes to the player (%d)" % int(DataRegistry.get_enemy("oakhaven_grove_warden")["xp_reward"]), int(Session.character["exp"]) > exp_before or int(Session.character["level"]) > level_before)
	_report("its gold reward too", int(Session.character["gold"]) - gold_before >= int(float(DataRegistry.get_enemy("oakhaven_grove_warden")["gold_min"])))
	_eq("an event announces the defeat, once", [_events.size(), _events[0]["enemy_id"]], [1, "oakhaven_grove_warden"])
	_eq("the spawner is in the defeated state and counts the kill", [spawner.state, spawner.kill_count], [BossSpawner.State.DEFEATED, 1])
	_eq("the boss bar is gone", _hud.boss_bar.visible, false)
	spawner.tick(10.0)
	_eq("10 s later (the respawn is 20 s) it has not returned", [spawner.state, _bosses_in_world().size()], [BossSpawner.State.DEFEATED, 0])
	spawner.tick(11.0)
	_eq("after 20 s the spawner is ready again but the boss is asleep until the player comes near", [spawner.state, _bosses_in_world().size()], [BossSpawner.State.DORMANT, 0])
	spawner.tick(0.6)
	_eq("the player is still within 25 m, so it returns once", [spawner.state, _bosses_in_world().size(), spawner.spawn_count], [BossSpawner.State.ALIVE, 1, 2])
	_eq("it is a fresh boss at full health", spawner.boss.combatant.hp, spawner.boss.combatant.max_health())

	# Once-only bosses.
	spawner.boss.queue_free()
	spawner.queue_free()
	_clear_enemies()
	await _frames(3)
	var once: BossSpawner = _world.add_boss_spawner(_boss_def({"id": "t_once", "respawn": {"mode": "once"}}))
	once.tick(0.6)
	var once_boss: Enemy = once.boss
	once_boss.set_physics_process(false)
	once_boss.combatant.last_attacker = _player.combatant
	once_boss.combatant.take_damage(once_boss.combatant.hp)
	await _frames(5)
	once.tick(100000.0)
	once.tick(0.6)
	_eq("a once-only boss never returns", [once.state, _bosses_in_world().size()], [BossSpawner.State.DEFEATED, 0])

	# Removed without being defeated: it must not duplicate.
	var gone: BossSpawner = _world.add_boss_spawner(_boss_def({"id": "t_gone"}))
	gone.tick(0.6)
	var first: Enemy = gone.boss
	first.queue_free()
	await _frames(3)
	gone.tick(0.6)
	gone.tick(0.6)
	_eq("a boss removed without a defeat counts as gone, with no second copy", [gone.state, _bosses_in_world().size()], [BossSpawner.State.DEFEATED, 0])
	EventBus.unsubscribe(listener)
	_clear_enemies()
	await _frames(3)


func _test_boss_party_scaling() -> void:
	print("[spawn] --- C4. bosses: party scaling ---")
	await _build(60, false)
	var solo: BossSpawner = _world.add_boss_spawner(_boss_def({"id": "t_solo"}))
	_place_player(Vector3(60, 0, 40))
	solo.tick(0.6)
	var row := DataRegistry.get_enemy("oakhaven_grove_warden")
	_eq("alone the boss has exactly its database health and attack", [solo.boss.combatant.max_health(), float(solo.boss.combatant.stats["atk_power"])], [int(float(row["max_health"])), float(row["atk_power"])])
	solo.boss.queue_free()
	solo.queue_free()
	_clear_enemies()
	await _frames(3)
	Session.create_party()
	Session.party_add_member({"id": "b", "name": "B", "class_id": "mage", "level": 60})
	Session.party_add_member({"id": "c", "name": "C", "class_id": "healer", "level": 60})
	var group: BossSpawner = _world.add_boss_spawner(_boss_def({"id": "t_party"}))
	group.tick(0.6)
	_eq("for a party of 3 the boss has 70% more health", group.boss.combatant.max_health(), roundi(float(int(float(row["max_health"]))) * 1.7))
	_report("...and hits 20% harder", float(group.boss.combatant.stats["atk_power"]) > float(row["atk_power"]) * 1.19)
	Session.party = {}
	group.boss.queue_free()
	group.queue_free()
	_clear_enemies()
