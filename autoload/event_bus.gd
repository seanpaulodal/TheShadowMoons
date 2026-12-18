extends Node
## EventBus (autoload): global signals only. No logic lives here, apart from the
## small helpers that keep subscriptions safe (no duplicate connections).

@warning_ignore("unused_signal")
signal data_loaded(report: Dictionary)

## One generic signal for things that happen in the game. `kind` says what
## ("enemy_killed", "rebirth_completed", "rebirth_trial_completed", "shadow_vision"...),
## `data` carries the details. Systems listen with subscribe() and ignore kinds they do not need.
signal game_event(kind: String, data: Dictionary)


func emit_game_event(kind: String, data: Dictionary = {}) -> void:
	game_event.emit(kind, data)


## Connects a listener once. Returns false (and does nothing) if it is already connected.
func subscribe(listener: Callable) -> bool:
	if game_event.is_connected(listener):
		return false
	game_event.connect(listener)
	return true


func unsubscribe(listener: Callable) -> bool:
	if not game_event.is_connected(listener):
		return false
	game_event.disconnect(listener)
	return true
