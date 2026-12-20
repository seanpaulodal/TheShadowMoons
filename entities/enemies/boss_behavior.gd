class_name BossBehavior
extends Node
## A boss's own abilities, from its spawn data (see BossRules). Two kinds for now:
##   slam   - every `interval` seconds the boss marks a red circle on the ground
##            (`telegraph` seconds, so players can step out of it), then hits everyone
##            standing in it for `damage_percent` of a normal hit.
##   enrage - once its health falls below `hp_below_percent` it hits harder
##            (`attack_percent` more attack) for the rest of the fight.
## It only acts while the boss is fighting. M20 builds the larger set of abilities on this.

var enemy: Enemy
var abilities: Array = []
var enraged: bool = false
var telegraph_count: int = 0
var slam_hits: int = 0

var _cooldowns: Array = []
var _marker: MeshInstance3D
var _marker_left: float = 0.0
var _marker_ability: Dictionary = {}
var _marker_center: Vector3 = Vector3.ZERO


func setup(boss: Enemy, boss_abilities: Array) -> void:
	enemy = boss
	abilities = boss_abilities
	for ability in abilities:
		_cooldowns.append(float(ability.get("interval", 10.0)) if str(ability.get("type", "")) == "slam" else 0.0)


func is_telegraphing() -> bool:
	return _marker != null and is_instance_valid(_marker)


func _physics_process(delta: float) -> void:
	if enemy == null or not is_instance_valid(enemy) or enemy.is_dead():
		_clear_marker()
		return
	if is_telegraphing():
		_marker_left -= delta
		if _marker_left <= 0.0:
			_land()
	if not enemy.is_engaged():
		return
	for index in abilities.size():
		var ability: Dictionary = abilities[index]
		match str(ability.get("type", "")):
			"slam":
				_cooldowns[index] = float(_cooldowns[index]) - delta
				if float(_cooldowns[index]) <= 0.0 and not is_telegraphing() and enemy.combatant.status.can_attack():
					_cooldowns[index] = float(ability.get("interval", 10.0))
					_telegraph(ability)
			"enrage":
				_check_enrage(ability)


## Marks the circle (red disc on the ground) around the boss's current spot.
func _telegraph(ability: Dictionary) -> void:
	_marker_ability = ability
	_marker_center = enemy.global_position
	_marker_left = float(ability.get("telegraph", 1.2))
	var disc := CylinderMesh.new()
	var radius := float(ability.get("radius", 6.0))
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.06
	disc.radial_segments = 24
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.15, 0.1, 0.38)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc.material = material
	_marker = MeshInstance3D.new()
	_marker.mesh = disc
	enemy.get_parent().add_child(_marker)
	_marker.global_position = Vector3(_marker_center.x, 0.06, _marker_center.z)
	telegraph_count += 1
	EventBus.emit_game_event("boss_telegraph", {"enemy_id": enemy.enemy_id, "ability": "slam", "radius": radius, "seconds": _marker_left})


## The circle goes off: hits the player if they are still inside it.
func _land() -> void:
	var player := get_tree().get_first_node_in_group("player") as PlayerController
	var radius := float(_marker_ability.get("radius", 6.0))
	if player != null and not player.combatant.is_dead:
		var distance := Vector2(player.global_position.x - _marker_center.x, player.global_position.z - _marker_center.z).length()
		if distance <= radius:
			# A slam never misses (you avoid it by stepping out of the circle), but your defense still counts.
			var raw := float(enemy.combatant.stats.get("atk_power", 0.0)) * float(_marker_ability.get("damage_percent", 150)) / 100.0
			var result := CombatResolver.skill_hit(enemy.combatant, player.combatant,
					{"raw": raw, "damage_type": "physical", "crit_bonus": 0.0, "power_multiplier": 1.0}, enemy.test_rolls)
			if result["ok"]:
				slam_hits += 1
	_clear_marker()


func _clear_marker() -> void:
	if _marker != null and is_instance_valid(_marker):
		_marker.queue_free()
	_marker = null


func _check_enrage(ability: Dictionary) -> void:
	if enraged:
		return
	var share := float(enemy.combatant.hp) / float(maxi(1, enemy.combatant.max_health())) * 100.0
	if share < float(ability.get("hp_below_percent", 20)):
		enraged = true
		enemy.combatant.stats["atk_power"] = float(enemy.combatant.stats.get("atk_power", 0.0)) * (1.0 + float(ability.get("attack_percent", 30)) / 100.0)
		EventBus.emit_game_event("boss_enraged", {"enemy_id": enemy.enemy_id})


func _exit_tree() -> void:
	_clear_marker()
