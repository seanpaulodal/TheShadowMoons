class_name EnemyBalance
extends RefCounted
## Keeps enemy defense compatible with the game's damage formula (see
## data/enemies/TSM_Enemy_Balance.json). Applied once, in memory, when the data
## loads. It only lowers a defense that would block more damage than its level allows;
## nothing else about an enemy changes, and the original sheet is never edited.


static func rules() -> Dictionary:
	return DataRegistry.get_config("enemy_balance")


## The most damage (0 to 0.9) the defense of an enemy of this level may block.
static func max_block_for_level(level: int, is_boss: bool = false) -> float:
	var anchors: Array = rules().get("max_block_by_level", [])
	if anchors.is_empty():
		return 0.9
	var block := float(anchors[anchors.size() - 1][1])
	if level <= int(anchors[0][0]):
		block = float(anchors[0][1])
	else:
		for i in range(1, anchors.size()):
			var low: Array = anchors[i - 1]
			var high: Array = anchors[i]
			if level <= int(high[0]):
				var t := float(level - int(low[0])) / float(int(high[0]) - int(low[0]))
				block = lerpf(float(low[1]), float(high[1]), t)
				break
	if is_boss:
		block += float(rules().get("boss_bonus", 0.0))
	return minf(block, float(DataRegistry.get_config("combat_rules").get("max_reduction", 0.9)))


## The defense that blocks exactly `block` of the damage under the game's own rule.
static func defense_for_block(block: float) -> float:
	var constant := float(DataRegistry.get_config("combat_rules").get("defense_constant", 100.0))
	return constant * block / maxf(0.0001, 1.0 - block)


static func is_boss(row: Dictionary) -> bool:
	return ["Mini-Boss", "World Boss"].has(str(row.get("enemy_type", "")))


## Applies the balance to every enemy row (once; running it again changes nothing).
static func apply() -> int:
	var changed := 0
	var table: Dictionary = DataRegistry.get_table("enemies")
	var skip: Array = rules().get("skip", [])
	var overrides: Dictionary = rules().get("overrides", {})
	for enemy_id in table:
		var row: Dictionary = table[enemy_id]
		if skip.has(str(enemy_id)) or row.has("_original_def_power") or int(float(row.get("enemy_level", 1))) > 2000:
			continue
		var original := float(row.get("def_power", 0.0))
		var allowed := max_block_for_level(int(float(row.get("enemy_level", 1))), is_boss(row))
		var target := defense_for_block(allowed)
		var block_now := original / (original + float(DataRegistry.get_config("combat_rules").get("defense_constant", 100.0)))
		if block_now <= allowed + float(rules().get("tolerance", 0.0)):
			continue                              # close enough to the curve: keep the original
		if overrides.has(str(enemy_id)) and overrides[str(enemy_id)].has("def_power"):
			target = float(overrides[str(enemy_id)]["def_power"])
		if original > target:
			row["_original_def_power"] = original
			row["def_power"] = roundi(target)
			changed += 1
	return changed
