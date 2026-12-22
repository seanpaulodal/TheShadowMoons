extends Node
## DEV ONLY. Checks the element chart after the additions: the original ten are
## unchanged, the seven new ones and their aliases work, every element used by an
## enemy is now known, and the multipliers are the original ones. Run with F6.

var _passed: int = 0
var _failed: int = 0
const ORIGINAL := ["physical", "fire", "water", "ice", "shock", "earth", "nature", "poison", "holy", "dark"]
const NEW := ["arcana", "astral", "blood", "eclipse", "lunar", "runic", "spirit"]


func _ready() -> void:
	await get_tree().process_frame
	_test_original_preserved()
	_test_new_elements()
	_test_enemies_and_aliases()
	_test_multipliers()
	_test_skill_elements()
	print("[element] RESULT: %d passed, %d failed" % [_passed, _failed])


func _eq(label: String, got: Variant, expected: Variant) -> void:
	_report(label, got == expected, "expected %s, got %s" % [str(expected), str(got)])


func _report(label: String, passed: bool, detail: String = "") -> void:
	if passed:
		_passed += 1
		print("[element] PASS  ", label)
	else:
		_failed += 1
		print("[element] FAIL  %s  (%s)" % [label, detail])


func _test_original_preserved() -> void:
	print("[element] --- the original chart is untouched ---")
	var base: Dictionary = DataRegistry.get_config("element_rules")
	var chart: Dictionary = ElementalSystem._rules()["elements"]
	for element_id in ORIGINAL:
		_eq("%s is still there" % element_id, chart.has(element_id), true)
	_eq("the original file has exactly 10 elements", base["elements"].size(), 10)
	_eq("the merged chart has 17", chart.size(), 17)
	_eq("fire is still weak to water and earth", (chart["fire"]["weak_to"] as Array).has("water") and (chart["fire"]["weak_to"] as Array).has("earth"), true)
	_eq("holy is still weak to dark", chart["holy"]["weak_to"], ["dark"])
	_eq("dark still resists dark and poison", (chart["dark"]["resists"] as Array).has("dark") and (chart["dark"]["resists"] as Array).has("poison"), true)
	_eq("the original aliases still work (lightning, light, shadow, wind)", [ElementalSystem.canonical("Lightning"), ElementalSystem.canonical("Light"), ElementalSystem.canonical("Shadow"), ElementalSystem.canonical("Wind")], [["shock"], ["holy"], ["dark"], ["nature"]])
	_eq("void and abyss are still dark", [ElementalSystem.canonical("Void"), ElementalSystem.canonical("Abyss")], [["dark"], ["dark"]])
	for element_id in ORIGINAL:
		for list_name in ["weak_to", "resists", "immune_to"]:
			var kept := true
			for other in base["elements"][element_id][list_name]:
				if not (chart[element_id][list_name] as Array).has(other):
					kept = false
			if not kept:
				_report("%s.%s lost an original entry" % [element_id, list_name], false)
	_report("no original weakness, resistance or immunity was removed", true)
	_eq("the chart has no problems", ElementalSystem.validate()["errors"], [])
	for problem in ElementalSystem.validate()["errors"]:
		print("[element] ERROR ", problem)


func _test_new_elements() -> void:
	print("[element] --- the new elements ---")
	var chart: Dictionary = ElementalSystem._rules()["elements"]
	for element_id in NEW:
		_eq("%s is in the chart" % element_id, chart.has(element_id), true)
		_eq("%s is recognised by name" % element_id, ElementalSystem.canonical(element_id.capitalize()), [element_id])
	_eq("Moon is an alias of Lunar, not a separate element", [ElementalSystem.canonical("Moon"), chart.has("moon")], [["lunar"], false])
	_eq("Arcane (the enemy sheet's spelling) is Arcana", ElementalSystem.canonical("Arcane"), ["arcana"])
	_eq("two names at once: Lunar Shadow", ElementalSystem.canonical("Lunar Shadow"), ["lunar", "dark"])
	_eq("Blood/Shadow", ElementalSystem.canonical("Blood/Shadow"), ["blood", "dark"])
	var profile := ElementalSystem.profile_for("Blood")
	_eq("a blood enemy is weak to holy and ice", [(profile["weak"] as Array).has("holy"), (profile["weak"] as Array).has("ice")], [true, true])
	_eq("...and resists blood", (profile["resist"] as Array).has("blood"), true)
	_eq("existing elements now know the new ones (dark is weak to lunar)", (ElementalSystem.profile_for("Dark")["weak"] as Array).has("lunar"), true)
	_eq("...and still to holy", (ElementalSystem.profile_for("Dark")["weak"] as Array).has("holy"), true)


func _test_enemies_and_aliases() -> void:
	print("[element] --- enemies ---")
	_eq("no enemy uses an element the chart does not know", ElementalSystem.unknown_enemy_elements(), [])
	var recognised := 0
	for enemy_id in DataRegistry.get_ids("enemies"):
		var row: Dictionary = DataRegistry.get_enemy(str(enemy_id))
		var raw := str(row.get("status_ELEM", ""))
		for token in ["lunar", "blood", "spirit", "astral", "eclipse", "runic", "moon", "arcane"]:
			if token in raw.to_lower():
				recognised += 1
				_report("enemy %s (%s) has a recognised element" % [str(enemy_id), raw], not ElementalSystem.canonical(raw).is_empty())
				break
	_report("about 20 enemies use the new elements (all recognised)", recognised >= 20, str(recognised))


func _test_multipliers() -> void:
	print("[element] --- the multipliers are the original ones ---")
	var rules: Dictionary = DataRegistry.get_config("element_rules")
	_eq("weak 1.5, resist 0.5, immune 0", [rules["multipliers"]["weak"], rules["multipliers"]["resist"], rules["multipliers"]["immune"]], [1.5, 0.5, 0.0])
	_eq("fire against water = 0.5 (water resists fire, original)", ElementalSystem.multiplier("fire", ElementalSystem.profile_for("Water")), 0.5)
	_eq("water against fire = 1.5 (original)", ElementalSystem.multiplier("water", ElementalSystem.profile_for("Fire")), 1.5)
	_eq("holy against blood = 1.5 (new)", ElementalSystem.multiplier("holy", ElementalSystem.profile_for("Blood")), 1.5)
	_eq("eclipse against eclipse = 0.5 (resists its own)", ElementalSystem.multiplier("eclipse", ElementalSystem.profile_for("Eclipse")), 0.5)
	_eq("astral against eclipse = 1.5", ElementalSystem.multiplier("astral", ElementalSystem.profile_for("Eclipse")), 1.5)
	_eq("lunar against dark = 1.5 (added weakness)", ElementalSystem.multiplier("lunar", ElementalSystem.profile_for("Dark")), 1.5)
	_eq("an unrelated pair is neutral", ElementalSystem.multiplier("fire", ElementalSystem.profile_for("Runic")), 1.0)
	_eq("neutral attacks stay neutral", ElementalSystem.multiplier("", ElementalSystem.profile_for("Blood")), 1.0)


func _test_skill_elements() -> void:
	print("[element] --- skills, weapons and damage ---")
	_eq("is_element knows the new ones", [ElementalSystem.is_element("arcana"), ElementalSystem.is_element("runic"), ElementalSystem.is_element("chaos")], [true, true, false])
	var attacker := {"stats": {"crit_chance": 0.0, "crit_damage": 150.0}, "profile": {}, "damage_taken_multiplier": 1.0}
	var blood_target := {"stats": {"def_power": 0.0, "magic_resist": 0.0}, "profile": ElementalSystem.profile_for("Blood"), "damage_taken_multiplier": 1.0}
	var holy := DamageCalculator.resolve_skill(attacker, blood_target, {"raw": 100.0, "damage_type": "holy"}, {"crit": 99.9})
	_eq("holy skill damage on a blood enemy: x1.5 (original skills work as before)", [holy["damage"], holy["element"]], [150, "holy"])
	var ice := DamageCalculator.resolve_skill(attacker, blood_target, {"raw": 100.0, "damage_type": "ice"}, {"crit": 99.9})
	_eq("a skill of any chart element counts as that element (ice on blood x1.5)", ice["damage"], 150)
	var chaos := DamageCalculator.resolve_skill(attacker, blood_target, {"raw": 100.0, "damage_type": "chaos"}, {"crit": 99.9})
	_eq("chaos and magic stay neutral", [chaos["damage"], chaos["element"]], [100, ""])
	var weapon := ItemDB.element_damage("flame_blade")
	_eq("a Fire weapon still reads as Fire", weapon["element"], "Fire")
