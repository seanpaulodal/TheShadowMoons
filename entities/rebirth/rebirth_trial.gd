class_name RebirthTrial
extends Node
## A Rebirth Trial: enemies from the data appear around the player, and the trial is
## won when they are all defeated. There is no time limit. If the player falls the
## attempt ends (nothing is lost; the trial can be tried again). Winning records the
## trial and gives its Relic (through Session). Trial enemies give no EXP or loot.

signal finished(success: bool)

var rank: int = 0
var active: bool = false

var _player: PlayerController
var _enemies: Array = []
var _remaining: int = 0


func is_active() -> bool:
	return active


func enemies() -> Array:
	_enemies = _enemies.filter(func(e: Variant) -> bool: return is_instance_valid(e))
	return _enemies


## Starts the trial for the player's next Rebirth. Returns {"ok": true} or a failure.
func start(player: PlayerController, trial_rank: int) -> Dictionary:
	if active:
		return {"ok": false, "error": "BUSY", "message": "A trial is already running."}
	var blocked := RebirthBook.trial_start_error(Session.character)
	if blocked != "":
		return {"ok": false, "error": blocked, "message": RebirthBook.MESSAGES.get(blocked, "Cannot start.")}
	if trial_rank != RebirthBook.rank_of(Session.character) + 1:
		return {"ok": false, "error": "WRONG_TRIAL", "message": RebirthBook.MESSAGES["WRONG_TRIAL"]}
	var block := RebirthBook.requirement(trial_rank)
	var trial: Dictionary = block.get("trial", {})
	var wanted: Array = []
	for entry in trial.get("enemies", []):
		for i in int(entry.get("count", 1)):
			wanted.append(str(entry["enemy_id"]))
	if wanted.is_empty():
		return {"ok": false, "error": "NO_ENEMIES", "message": "This trial has no enemies."}

	_player = player
	rank = trial_rank
	_enemies.clear()
	var hp_scale := clampf(float(trial.get("hp_scale", 1.0)), 0.01, 1.0)
	for index in wanted.size():
		var angle := TAU * float(index) / float(wanted.size()) + PI * 0.25
		var at := player.global_position + Vector3(cos(angle), 0.0, sin(angle)) * 9.0
		var enemy := Enemy.new()
		enemy.setup(wanted[index], at, player.get_parent())
		enemy.give_rewards = false
		player.get_parent().add_child(enemy)
		var maximum := maxi(1, int(float(enemy.combatant.max_health()) * hp_scale))
		enemy.combatant.base_stats["max_health"] = maximum
		enemy.combatant.stats["max_health"] = maximum
		enemy.combatant.hp = maximum
		enemy.killed.connect(_on_enemy_killed)
		_enemies.append(enemy)
	_remaining = wanted.size()
	if not player.died.is_connected(_on_player_died):
		player.died.connect(_on_player_died)
	active = true
	return {"ok": true, "enemies": wanted.size(), "name": str(trial.get("name", "Rebirth Trial"))}


func _on_enemy_killed(_enemy: Enemy, _rewards: Dictionary) -> void:
	if not active:
		return
	_remaining -= 1
	if _remaining <= 0:
		_finish(true)


func _on_player_died() -> void:
	if active:
		_finish(false)


## Ends the trial without a result (for example when the window is closed on purpose).
func cancel() -> void:
	if active:
		_finish(false)


func _finish(success: bool) -> void:
	active = false
	for enemy in enemies():
		if not (enemy as Enemy).is_dead():
			(enemy as Enemy).queue_free()
	_enemies.clear()
	if success:
		Session.complete_rebirth_trial(rank)
	if _player != null and is_instance_valid(_player) and _player.died.is_connected(_on_player_died):
		_player.died.disconnect(_on_player_died)
	finished.emit(success)
