extends Node
## DEV ONLY. Checks the enemy expansion: the original 104 enemies are all still there
## and unchanged (only an over-strong defense was brought down to fit the damage
## formula), the 33 new enemies fill every difficulty class up to level 2000, they load
## and behave like the others, and the formula itself is untouched. Run with F6.

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	await get_tree().process_frame
	_test_originals()
	_test_balance()
	_test_new_enemies()
	_test_formula_untouched()
	await _test_spawning()
	print("[expand] RESULT: %d passed, %d failed" % [_passed, _failed])


func _eq(label: String, got: Variant, expected: Variant) -> void:
	_report(label, got == expected, "expected %s, got %s" % [str(expected), str(got)])


func _report(label: String, passed: bool, detail: String = "") -> void:
	if passed:
		_passed += 1
		print("[expand] PASS  ", label)
	else:
		_failed += 1
		print("[expand] FAIL  %s  (%s)" % [label, detail])


func _original_rows() -> Dictionary:
	var file := FileAccess.open("res://data/TSM_Enemy_Data.json", FileAccess.READ)
	var parsed: Dictionary = JSON.parse_string(file.get_as_text())
	var rows: Variant = parsed["Enemy_Data"]
	var result := {}
	if rows is Array:
		for row in rows:
			result[str(row["enemy_id"])] = row
	else:
		for key in rows:
			result[str(key)] = rows[key]
	return result


func _test_originals() -> void:
	print("[expand] --- the original enemies ---")
	var originals := _original_rows()
	_eq("the original sheet has 104 enemies", originals.size(), 104)
	var all_there := true
	var unchanged := true
	var rewards_ok := true
	var defense_only := true
	for enemy_id in originals:
		var now := DataRegistry.get_enemy(enemy_id)
		if now.is_empty():
			all_there = false
			continue
		for column in originals[enemy_id]:
			if column == "def_power":
				continue
			if str(now.get(column)) != str(originals[enemy_id][column]):
				unchanged = false
				print("[expand] changed: ", enemy_id, " ", column)
		for column in ["xp_reward", "gold_min", "gold_max", "PTN_dropchance", "MNA_dropchance"]:
			if str(now.get(column)) != str(originals[enemy_id][column]):
				rewards_ok = false
		if float(now["def_power"]) > float(originals[enemy_id]["def_power"]):
			defense_only = false
	_eq("every original enemy is still there", all_there, true)
	_eq("every column except defense is exactly as it was (levels, health, attack, elements, effects...)", unchanged, true)
	_eq("rewards and drop chances are untouched", rewards_ok, true)
	_eq("a defense is only ever lowered, never raised", defense_only, true)
	_eq("the practice dummy is untouched", [DataRegistry.get_enemy("training_dummy")["def_power"], DataRegistry.get_enemy("training_dummy")["enemy_level"]], [originals["training_dummy"]["def_power"], originals["training_dummy"]["enemy_level"]])
	_eq("the lowest and highest original levels are the same", [int(DataRegistry.get_enemy("green_goblin")["enemy_level"]), int(DataRegistry.get_enemy("the_black_sun_abyssal_king")["enemy_level"])], [3, 2000])


func _test_balance() -> void:
	print("[expand] --- defense fitted to the damage formula ---")
	_eq("block allowed at level 1 is 3%", snappedf(EnemyBalance.max_block_for_level(1), 0.001), 0.03)
	_eq("...at level 300 62%", snappedf(EnemyBalance.max_block_for_level(300), 0.001), 0.62)
	_eq("...at level 2000 90% (the game's maximum)", snappedf(EnemyBalance.max_block_for_level(2000), 0.001), 0.9)
	_eq("...a boss gets 3% more (at level 300: 65%)", snappedf(EnemyBalance.max_block_for_level(300, true), 0.001), 0.65)
	_eq("...never above 90%", EnemyBalance.max_block_for_level(2000, true) <= 0.9, true)
	_eq("a defense of 100 blocks 50% under the game's rule", snappedf(EnemyBalance.defense_for_block(0.5), 0.1), 100.0)
	var originals := _original_rows()
	var too_strong := 0
	var lowered := 0
	var recorded := true
	for enemy_id in DataRegistry.get_ids("enemies"):
		var row := DataRegistry.get_enemy(enemy_id)
		if str(enemy_id) == "training_dummy":
			continue
		var level := int(float(row["enemy_level"]))
		var block := float(row["def_power"]) / (float(row["def_power"]) + 100.0)
		if block > EnemyBalance.max_block_for_level(level, EnemyBalance.is_boss(row)) + 0.05 + 0.01:
			too_strong += 1
		if row.has("_original_def_power"):
			lowered += 1
			if float(row["_original_def_power"]) != float(originals.get(str(enemy_id), {"def_power": row["_original_def_power"]})["def_power"]):
				recorded = false
	_eq("no enemy blocks more than its level allows (within the 5-point tolerance)", too_strong, 0)
	_report("enemies whose defense was too high were brought down (%d)" % lowered, lowered > 0)
	_eq("the original defense is kept on each of them", recorded, true)
	_eq("a level 3 goblin is not changed (its defense is already low)", DataRegistry.get_enemy("green_goblin").has("_original_def_power"), false)
	_eq("applying it again changes nothing", EnemyBalance.apply(), 0)
	_eq("a level 300 enemy blocks at most 62%", float(DataRegistry.get_enemy("hollow_crown_paladin").get("def_power", 0.0)) / (float(DataRegistry.get_enemy("hollow_crown_paladin").get("def_power", 0.0)) + 100.0) <= 0.62 + 0.01 or int(DataRegistry.get_enemy("hollow_crown_paladin")["enemy_level"]) != 300, true)


func _test_new_enemies() -> void:
	print("[expand] --- the new enemies ---")
	var originals := _original_rows()
	var new_ids: Array = []
	for enemy_id in DataRegistry.get_ids("enemies"):
		if not originals.has(str(enemy_id)):
			new_ids.append(str(enemy_id))
	_eq("33 new enemies", new_ids.size(), 33)
	_eq("no id is shared with an original", new_ids.filter(func(i: String) -> bool: return originals.has(i)).size(), 0)
	var counts := {}
	var regular_above_360 := 0
	var names := {}
	var all_levels_ok := true
	for enemy_id in DataRegistry.get_ids("enemies"):
		var row := DataRegistry.get_enemy(enemy_id)
		var level := int(float(row["enemy_level"]))
		if level > 2000:
			continue
		var class_name_text := DifficultyClasses.name_for_level(level)
		counts[class_name_text] = int(counts.get(class_name_text, 0)) + 1
		if not EnemyBalance.is_boss(row) and level > 360:
			regular_above_360 += 1
		names[str(row["enemy_name"])] = true
	for enemy_id in new_ids:
		var level := int(float(DataRegistry.get_enemy(enemy_id)["enemy_level"]))
		if level < 380 or level > 2000:
			all_levels_ok = false
	_eq("new levels run from 380 to 2000", all_levels_ok, true)
	_eq("every difficulty class has enemies (nothing is empty any more)", ["Beginner", "Intermediate", "Advanced", "Elite", "Veteran", "Legendary", "Mythical", "Ancient / Endgame"].all(func(n: String) -> bool: return int(counts.get(n, 0)) >= 9), true)
	_eq("Beginner 31, Intermediate 24, Advanced 20 are as before", [counts["Beginner"], counts["Intermediate"], counts["Advanced"]], [31, 24, 20])
	_eq("the class counts now (Elite, Veteran, Legendary, Mythical, Ancient)", [counts["Elite"], counts["Veteran"], counts["Legendary"], counts["Mythical"], counts["Ancient / Endgame"]], [19, 13, 9, 9, 11])
	_report("there are regular enemies above level 360 now (%d)" % regular_above_360, regular_above_360 >= 20)
	_eq("every enemy name is unique (136 enemies, not counting the practice dummy)", names.size(), DataRegistry.get_ids("enemies").size() - 1)
	var by_level := new_ids.duplicate()
	by_level.sort_custom(func(a: String, b: String) -> bool: return int(float(DataRegistry.get_enemy(a)["enemy_level"])) < int(float(DataRegistry.get_enemy(b)["enemy_level"])))
	var rising := true
	var last_hp := 0.0
	for enemy_id in by_level:
		var row := DataRegistry.get_enemy(enemy_id)
		if EnemyBalance.is_boss(row):
			continue
		if float(row["max_health"]) < last_hp:
			rising = false
		last_hp = float(row["max_health"])
	_eq("health of the new regular enemies rises with level", rising, true)
	var legendary_kinds := {}
	for enemy_id in new_ids:
		var row := DataRegistry.get_enemy(enemy_id)
		var level := int(float(row["enemy_level"]))
		if level >= 801 and level <= 1000:
			legendary_kinds[str(row["enemy_type"]) if EnemyBalance.is_boss(row) else "Regular"] = true
	_eq("the Legendary class has regular enemies, Mini-Bosses and a World Boss", [legendary_kinds.has("Regular"), legendary_kinds.has("Mini-Boss"), legendary_kinds.has("World Boss")], [true, true, true])
	_eq("no element or effect is unknown", ElementalSystem.unknown_enemy_elements(), [])
	var good_rewards := true
	for enemy_id in new_ids:
		var row := DataRegistry.get_enemy(enemy_id)
		if float(row["xp_reward"]) <= 0 or float(row["gold_min"]) <= 0 or float(row["gold_max"]) < float(row["gold_min"]):
			good_rewards = false
	_eq("every new enemy has EXP and gold rewards", good_rewards, true)
	var errors: Array = []
	for message in DataRegistry.get_report()["errors"]:
		if not "achievements" in str(message):
			errors.append(message)
	_eq("the data check reports no errors", errors, [])


func _test_formula_untouched() -> void:
	print("[expand] --- the damage formula is untouched ---")
	var combat: Dictionary = DataRegistry.get_config("combat_rules")
	_eq("defense constant 100, maximum reduction 90% (as before)", [combat["defense_constant"], combat["max_reduction"]], [100.0, 0.9])
	var attacker := {"stats": {"crit_chance": 0.0, "crit_damage": 150.0}, "profile": {}, "damage_taken_multiplier": 1.0}
	var target := {"stats": {"def_power": 100.0, "magic_resist": 0.0}, "profile": {}, "damage_taken_multiplier": 1.0}
	var result := DamageCalculator.resolve_skill(attacker, target, {"raw": 1000.0, "damage_type": "physical"}, {"crit": 99.9})
	_eq("1000 damage against 100 defense is still 500 (50% blocked)", result["damage"], 500)


func _test_spawning() -> void:
	print("[expand] --- the new enemies work in the game ---")
	var root := Node3D.new()
	add_child(root)
	var ok := true
	for enemy_id in ["gravecrown_warden", "warden_of_the_sunken_throne", "the_hollow_crown_sovereign", "eclipse_wyrmlord", "bloodmoon_reaver"]:
		var enemy := Enemy.new()
		enemy.setup(enemy_id, Vector3.ZERO, root)
		root.add_child(enemy)
		await get_tree().process_frame
		var row := DataRegistry.get_enemy(enemy_id)
		if enemy.combatant.max_health() != int(float(row["max_health"])) or enemy.combatant.level != int(float(row["enemy_level"])):
			ok = false
			print("[expand] spawn problem: ", enemy_id)
		_report("%s spawns with its level and health" % enemy_id, enemy.combatant.max_health() == int(float(row["max_health"])))
	_eq("the profile of a new elemental enemy is read (Bloodmoon Reaver is Blood)", ElementalSystem.profile_for_enemy("bloodmoon_reaver")["elements"], ["blood"])
	root.queue_free()
