class_name BossSpawner
extends Node3D
## Keeps one boss at one place. The boss is DORMANT (not in the world at all) until the
## player meets its activation conditions; then it appears once. When it is defeated
## its rewards are given by the normal enemy code, and it comes back after its respawn
## time (or never, in "once" mode). Only one copy of the boss can exist at a time.
## Enemies for a party get tougher at the moment the boss appears (see Enemy).

signal boss_spawned(spawner: BossSpawner, boss: Enemy)
signal boss_defeated(spawner: BossSpawner)

enum State { DORMANT, ALIVE, DEFEATED }

var def: Dictionary = {}
var world_root: Node
var state: State = State.DORMANT
var boss: Enemy
var respawn_left: float = 0.0
var kill_count: int = 0
var spawn_count: int = 0
var last_refusal: String = ""

var _check_timer: float = 0.0


func setup(boss_def: Dictionary, root: Node) -> void:
	def = boss_def
	world_root = root
	var at: Array = def.get("position", [0, 0])
	position = Vector3(float(at[0]), 0.0, float(at[1]))


func is_alive() -> bool:
	return state == State.ALIVE and boss != null and is_instance_valid(boss) and not boss.is_dead()


func _process(delta: float) -> void:
	_check_timer += delta
	if _check_timer >= 0.5:
		tick(_check_timer)
		_check_timer = 0.0


## Moves the spawner's clock forward (tests call this directly).
func tick(delta: float) -> void:
	match state:
		State.DORMANT:
			var player := get_tree().get_first_node_in_group("player") as Node3D
			if player == null or not Session.has_character():
				return
			var distance := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length()
			var check := BossRules.can_activate(def, Session.character, distance)
			last_refusal = str(check["reason"])
			if check["ok"] and not (player.get("combatant") != null and player.combatant.is_dead):
				_spawn_boss()
		State.ALIVE:
			if boss == null or not is_instance_valid(boss):
				_on_gone()                      # removed without being defeated: treat it as defeated so it never duplicates
		State.DEFEATED:
			if BossRules.respawn_mode(def) == "timer":
				respawn_left = maxf(0.0, respawn_left - delta)
				if respawn_left <= 0.0:
					state = State.DORMANT        # asleep again; it wakes when the player comes near


func _spawn_boss() -> void:
	if boss != null and is_instance_valid(boss):
		return                                   # never two copies
	boss = Enemy.new()
	boss.setup(str(def["enemy_id"]), global_position, world_root)
	boss.killed.connect(_on_boss_killed)
	world_root.add_child(boss)
	var abilities: Array = def.get("abilities", [])
	if not abilities.is_empty():
		var behavior := BossBehavior.new()
		behavior.setup(boss, abilities)
		boss.add_child(behavior)
	state = State.ALIVE
	spawn_count += 1
	EventBus.emit_game_event("boss_spawned", {"spawn_id": str(def.get("id", "")), "enemy_id": str(def["enemy_id"]), "name": boss.combatant.display_name if boss.combatant != null else ""})
	boss_spawned.emit(self, boss)


func _on_boss_killed(_dead: Enemy, rewards: Dictionary) -> void:
	kill_count += 1
	EventBus.emit_game_event("boss_defeated", {"spawn_id": str(def.get("id", "")), "enemy_id": str(def["enemy_id"]), "exp": int(rewards.get("exp", 0)), "gold": int(rewards.get("gold", 0))})
	_on_gone()
	boss_defeated.emit(self)


func _on_gone() -> void:
	state = State.DEFEATED
	boss = null
	respawn_left = BossRules.respawn_seconds(def)
