class_name ShadowVisionRules
extends RefCounted
## What Shadow Vision shows about an enemy, and when the player may use it. Pure
## logic: no scenes. The numbers (unlock level, cost, duration, cooldown, range, and
## what each level reveals) are in data/skills/TSM_Shadow_Vision.json.
## It only SHOWS information; it changes no damage and no stats.


static func rules() -> Dictionary:
	return DataRegistry.get_config("shadow_vision")


static func unlock_level() -> int:
	return int(rules().get("unlock_level", 50))


## A character who has been reborn has reached the maximum level, so it keeps
## what a level 300 character would see.
static func effective_level(character: Dictionary) -> int:
	if int(character.get("rebirth", 0)) > 0:
		return maxi(int(character.get("level", 1)), Progression.max_level())
	return int(character.get("level", 1))


static func unlocked(character: Dictionary) -> bool:
	return effective_level(character) >= unlock_level()


## The kinds of information this character can see: "name", "level", "class", "hp",
## "element", "weakness", "resistance", "status", "strategy", "defense".
static func visible_info(character: Dictionary) -> Array:
	var shown: Array = []
	var level := effective_level(character)
	for tier in rules().get("tiers", []):
		if level >= int(tier["level"]):
			shown.append_array(tier["shows"])
	return shown


## Everything known about an enemy, then cut down to what the character may see:
## {"name", "level", "class", "class_color", "hp", "max_hp", "elements", "weak", "resist", "immune",
##  "inflicts", "vulnerable", "best", "avoid", "physical_block", "magic_block"} (only the allowed keys).
## `enemy` is {"enemy_id", "name", "level", "hp", "max_hp", "def_power", "magic_resist"}.
static func analyze(enemy: Dictionary, character: Dictionary, equipped_weapon: String = "") -> Dictionary:
	var shown := visible_info(character)
	if equipped_weapon == "":
		equipped_weapon = str(character.get("equipment", {}).get("weapon", {}).get("item_id", ""))
	var result := {}
	var level := int(enemy.get("level", 1))
	var class_data := DifficultyClasses.for_level(level)
	if shown.has("name"):
		result["name"] = str(enemy.get("name", ""))
	if shown.has("level"):
		result["level"] = level
	if shown.has("class"):
		result["class"] = str(class_data.get("name", ""))
		result["class_color"] = Color(str(class_data.get("color", "c8c8c8")))
	if shown.has("hp"):
		result["hp"] = int(enemy.get("hp", 0))
		result["max_hp"] = int(enemy.get("max_hp", 0))
	var profile := ElementalSystem.profile_for_enemy(str(enemy.get("enemy_id", "")))
	var row := DataRegistry.get_enemy(str(enemy.get("enemy_id", "")))
	if shown.has("element"):
		result["elements"] = profile["elements"]
	if shown.has("weakness"):
		result["weak"] = profile["weak"]
	if shown.has("resistance"):
		result["resist"] = profile["resist"]
		result["immune"] = profile["immune"]
	if shown.has("status"):
		result["inflicts"] = str(row.get("status_EFF", "")) if str(row.get("status_EFF", "")) not in ["", "N/A", "None"] else ""
		var by_element: Dictionary = rules().get("status_vulnerability_by_element", {})
		var vulnerable: Array = []
		for element in profile["elements"]:
			for effect_name in by_element.get(str(element), []):
				if not vulnerable.has(effect_name):
					vulnerable.append(effect_name)
		result["vulnerable"] = vulnerable
	if shown.has("strategy"):
		result["best"] = profile["weak"].duplicate()
		var avoid: Array = (profile["resist"] as Array).duplicate()
		for element in profile["immune"]:
			if not avoid.has(element):
				avoid.append(element)
		result["avoid"] = avoid
		var weapon_element := str(ItemDB.element_damage(equipped_weapon).get("element", "")) if equipped_weapon != "" else ""
		if weapon_element != "":
			var factor := ElementalSystem.multiplier(weapon_element, profile)
			result["weapon"] = {"element": weapon_element, "verdict": "strong" if factor > 1.0 else ("weak" if factor < 1.0 else "neutral")}
	if shown.has("defense"):
		result["physical_block"] = block_percent(float(enemy.get("def_power", 0.0)))
		result["magic_block"] = block_percent(float(enemy.get("magic_resist", 0.0)))
	return result


## The share of damage a defense stops, by the game's own rule (defense / (defense + constant), never above the maximum).
static func block_percent(defense: float) -> int:
	var combat: Dictionary = DataRegistry.get_config("combat_rules")
	var share := minf(maxf(0.0, defense) / (maxf(0.0, defense) + float(combat.get("defense_constant", 100.0))), float(combat.get("max_reduction", 0.9)))
	return roundi(share * 100.0)


## The text lines for what an analysis holds: [{"text", "kind"}] (kind: title, info, weak, resist, hint).
static func lines(analysis: Dictionary) -> Array:
	var result: Array = []
	if analysis.has("name"):
		var head: String = str(analysis["name"])
		if analysis.has("level"):
			head += "   Lv %d" % int(analysis["level"])
		if analysis.has("class"):
			head += "   [%s]" % str(analysis["class"])
		result.append({"text": head, "kind": "title"})
	if analysis.has("hp"):
		result.append({"text": "HP %s / %s" % [StatDisplay.format_number(int(analysis["hp"])), StatDisplay.format_number(int(analysis["max_hp"]))], "kind": "info"})
	if analysis.has("elements"):
		result.append({"text": "Element: %s" % (_names(analysis["elements"]) if not (analysis["elements"] as Array).is_empty() else "Neutral"), "kind": "info"})
	if analysis.has("weak"):
		result.append({"text": "Weak to: %s" % (_names(analysis["weak"]) if not (analysis["weak"] as Array).is_empty() else "nothing"), "kind": "weak"})
	if analysis.has("resist"):
		var resist_text := _names(analysis["resist"]) if not (analysis["resist"] as Array).is_empty() else "nothing"
		if not (analysis.get("immune", []) as Array).is_empty():
			resist_text += "   Immune: " + _names(analysis["immune"])
		result.append({"text": "Resists: %s" % resist_text, "kind": "resist"})
	if analysis.has("vulnerable"):
		var status_text := "Vulnerable to: %s" % (", ".join(analysis["vulnerable"]) if not (analysis["vulnerable"] as Array).is_empty() else "nothing known")
		if str(analysis.get("inflicts", "")) != "":
			status_text += "   Inflicts: %s" % str(analysis["inflicts"])
		result.append({"text": status_text, "kind": "info"})
	if analysis.has("best"):
		var hint := "Use: %s" % (_names(analysis["best"]) if not (analysis["best"] as Array).is_empty() else "any element")
		if not (analysis.get("avoid", []) as Array).is_empty():
			hint += "   Avoid: %s" % _names(analysis["avoid"])
		if analysis.has("weapon"):
			hint += "   Your weapon (%s): %s" % [str(analysis["weapon"]["element"]), str(analysis["weapon"]["verdict"])]
		result.append({"text": hint, "kind": "hint"})
	if analysis.has("physical_block"):
		result.append({"text": "Blocks %d%% physical, %d%% magic damage" % [int(analysis["physical_block"]), int(analysis["magic_block"])], "kind": "hint"})
	return result


static func _names(list: Array) -> String:
	var names: Array = []
	for entry in list:
		names.append(str(entry).capitalize())
	return ", ".join(names)


## The analysis input for an enemy or practice-dummy node.
static func enemy_input(node: Node) -> Dictionary:
	var fighter: Combatant = node.get("combatant")
	if fighter == null:
		return {}
	return {"enemy_id": str(node.get("enemy_id") if node.get("enemy_id") != null else ""), "name": fighter.display_name, "level": fighter.level,
			"hp": fighter.hp, "max_hp": fighter.max_health(),
			"def_power": float(fighter.stats.get("def_power", 0.0)), "magic_resist": float(fighter.stats.get("magic_resist", 0.0))}


## Problems with the table: tiers not rising, or unknown kinds.
static func validate() -> Array:
	var errors: Array = []
	var known := ["name", "level", "class", "hp", "element", "weakness", "resistance", "status", "strategy", "defense"]
	var last := 0
	for tier in rules().get("tiers", []):
		if int(tier["level"]) < last:
			errors.append("tier at level %d is out of order" % int(tier["level"]))
		last = int(tier["level"])
		for kind in tier["shows"]:
			if not known.has(str(kind)):
				errors.append("tier %d shows unknown information '%s'" % [int(tier["level"]), str(kind)])
	if int(rules().get("unlock_level", 0)) != 50:
		errors.append("Shadow Vision must unlock at level 50")
	return errors
