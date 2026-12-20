extends Node
## DEV ONLY. Checks the Rebirth screen, the Rebirth Keeper, the trial and the HUD
## button in the real game scene. Needs no login and saves nothing. Run with F6.

var _passed: int = 0
var _failed: int = 0
var _world: Node3D
var _player: PlayerController
var _hud: CombatHud


func _ready() -> void:
	await get_tree().process_frame
	Session.save_enabled = false
	await _build("warrior", 1, 0)
	await _test_states_and_button()
	await _test_keeper()
	await _test_buying_and_trial()
	await _test_trial_failure()
	await _test_rebirth_flow()
	await _test_allocation_ui()
	Session.save_enabled = true
	Session.clear()
	print("[rebirthui] RESULT: %d passed, %d failed" % [_passed, _failed])


func _eq(label: String, got: Variant, expected: Variant) -> void:
	_report(label, got == expected, "expected %s, got %s" % [str(expected), str(got)])


func _report(label: String, passed: bool, detail: String = "") -> void:
	if passed:
		_passed += 1
		print("[rebirthui] PASS  ", label)
	else:
		_failed += 1
		print("[rebirthui] FAIL  %s  (%s)" % [label, detail])


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _build(class_id: String, level: int, rank: int) -> void:
	if _world != null:
		_world.queue_free()
		await _frames(3)
	Session.character = {"name": "Fighter", "class_id": class_id, "level": level, "exp": 0, "rebirth": rank, "stat_points": 0,
			"gold": 1000000, "attributes": {}, "inventory": [], "equipment": {}}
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
	await _frames(3)


func _texts(node: Node) -> Array:
	var found: Array = []
	for child in node.find_children("*", "Label", true, false):
		found.append((child as Label).text)
	for child in node.find_children("*", "Button", true, false):
		found.append((child as Button).text)
	return found


func _has_text(window: Node, needle: String) -> bool:
	for text in _texts(window):
		if needle in str(text):
			return true
	return false


func _test_states_and_button() -> void:
	print("[rebirthui] --- states and the button ---")
	await _frames(15)
	var buttons := _hud.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Rebirth" and b.custom_minimum_size.x == 130.0)
	_eq("the HUD has a Rebirth button", buttons.size(), 1)
	_eq("it is hidden at level 1", (buttons[0] as Button).visible, false)
	Session.character["level"] = 300
	Session.character_changed.emit()
	await _frames(15)
	_eq("it shows at level 300", (buttons[0] as Button).visible, true)
	_hud.open_rebirth()
	await _frames(2)
	var window := _hud.rebirth_window
	_eq("the Rebirth window opens", window.visible, true)
	_eq("...and switches the touch controls off", _world.controls.enabled, false)
	_eq("level 300, no trial: Trial incomplete", window.state_label.text, "Trial incomplete")
	_eq("the Rebirth button is off", window.rebirth_button.disabled, true)
	_report("it shows the character, rank and title", _has_text(window, "Fighter") and _has_text(window, "Rebirth 0 / 10") and _has_text(window, "Mortal"))
	_report("...the points (total 0, spent 0, available 0)", _has_text(window, "total 0   |   spent 0   |   available 0"))
	_report("...the next requirements and the reward", _has_text(window, "Basic Rebirth Trial") and _has_text(window, "Rebirth Sigil") and _has_text(window, "Awakened title"))
	_report("...the class's recommended build", _has_text(window, "STR, VIT first, then AGI, DEX"))
	_report("...an empty history", _has_text(window, "No Rebirths yet."))
	_hud.close_windows()
	Session.character["level"] = 299
	Session.character_changed.emit()
	_hud.open_rebirth()
	await _frames(2)
	_eq("level 299: Level requirement not met", window.state_label.text, "Level requirement not met")
	_eq("...and the trial can't be started", window.trial_button.disabled, true)
	_hud.close_windows()
	Session.character["level"] = 300
	Session.character["rebirth_trial"] = {"rank": 1, "completed": true}
	Session.character_changed.emit()
	_hud.open_rebirth()
	await _frames(2)
	_eq("trial done, no materials: Materials missing", window.state_label.text, "Materials missing")
	_hud.close_windows()
	Session.character["rebirth_trial"] = {"rank": 1, "completed": false}


func _test_keeper() -> void:
	print("[rebirthui] --- the Rebirth Keeper ---")
	var keeper: ShopNpc = null
	for npc in _world.shop_npcs:
		if npc.shop_id == "rebirth_keeper":
			keeper = npc
	_eq("the Rebirth Keeper stands in the world", keeper != null, true)
	_eq("...named Rebirth Keeper", keeper.display_name, "Rebirth Keeper")
	_player.global_position = keeper.global_position + Vector3(0, 0.2, 2.2)
	_player.velocity = Vector3.ZERO
	await _frames(15)
	_eq("next to him the Talk button shows", _hud._interact_button.text, "Talk: Rebirth Keeper")
	_hud._interact_button.pressed.emit()
	await _frames(3)
	_eq("pressing it opens the Rebirth window (not a shop)", [_hud.rebirth_window.visible, _hud.shop_window.visible], [true, false])
	_hud.close_windows()
	_eq("his stock is just the Rebirth Sigil", Shop.stock("rebirth_keeper"), ["rebirth_sigil"])


func _test_buying_and_trial() -> void:
	print("[rebirthui] --- buying sigils and the trial ---")
	_hud.open_rebirth()
	await _frames(2)
	var window := _hud.rebirth_window
	var gold_before: int = Session.character["gold"]
	var buy_button := window._content.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return "Buy 1 Rebirth Sigil" in b.text)[0] as Button
	buy_button.pressed.emit()
	await _frames(2)
	_eq("buying a sigil costs 15,000", [Session.character["gold"], Inventory.count(Session.character["inventory"], "rebirth_sigil")], [gold_before - 15000, 1])
	_report("...the materials list follows (1 / 2)", _has_text(window, "1 / 2"))
	window._on_buy_sigil(5)
	_eq("buying 5 more", Inventory.count(Session.character["inventory"], "rebirth_sigil"), 6)

	_eq("the trial can be started", window.trial_button.disabled, false)
	window.trial_button.pressed.emit()
	await _frames(5)
	_eq("the trial begins: the windows close and one foe appears", [window.visible, _hud._trial.is_active(), _hud._trial.enemies().size()], [false, true, 1])
	_report("...a banner announces it", "TRIAL" in _hud._banner.text, _hud._banner.text)
	var foe := _hud._trial.enemies()[0] as Enemy
	_eq("the foe gives no rewards", foe.give_rewards, false)
	_report("its health is scaled down (10% for the first trial)", foe.combatant.max_health() < 200000, str(foe.combatant.max_health()))
	var exp_before: int = Session.character["exp"]
	foe.set_physics_process(false)
	foe.combatant.last_attacker = _player.combatant
	foe.combatant.take_damage(foe.combatant.hp)
	await _frames(5)
	_eq("defeating it wins the trial", [_hud._trial.is_active(), RebirthBook.trial_done(Session.character)], [false, true])
	_eq("...you get the relic", Inventory.count(Session.character["inventory"], "relic_r01_awakened"), 1)
	_eq("...but no EXP from the trial foe", Session.character["exp"], exp_before)
	_report("...and a banner", "COMPLETE" in _hud._banner.text, _hud._banner.text)
	_hud.open_rebirth()
	await _frames(2)
	_eq("now the Rebirth is ready", window.state_label.text, "Ready for Rebirth")
	_eq("...and the button is on", window.rebirth_button.disabled, false)
	_eq("the trial button says it is complete", window.trial_button.text, "Trial complete")
	_hud.close_windows()


func _test_trial_failure() -> void:
	print("[rebirthui] --- failing a trial ---")
	await _build("warrior", 300, 0)
	_hud.open_rebirth()
	await _frames(2)
	_hud.rebirth_window.trial_button.pressed.emit()
	await _frames(5)
	_eq("a trial is running", _hud._trial.is_active(), true)
	_player.combatant.take_damage(_player.combatant.hp)
	await _frames(5)
	_eq("when the player falls, the trial ends", _hud._trial.is_active(), false)
	_eq("...nothing is recorded", RebirthBook.trial_done(Session.character), false)
	_eq("...the trial foes are gone", _hud._trial.enemies().size(), 0)
	_player.revive()
	await _frames(5)
	_eq("it can be tried again", _hud._trial.start(_player, 1)["ok"], true)
	_eq("but not twice at once", _hud._trial.start(_player, 1)["error"], "BUSY")
	_hud._trial.cancel()
	await _frames(3)


func _test_rebirth_flow() -> void:
	print("[rebirthui] --- the Rebirth ---")
	await _build("mage", 300, 0)
	Session.character["rebirth_trial"] = {"rank": 1, "completed": true}
	for material in RebirthBook.requirement(1)["materials"]:
		Session.character["inventory"] = Inventory.add(Session.character["inventory"], str(material["item_id"]), int(material["qty"]))["inventory"]
	Session.character["gold"] = 123456
	Session.character_changed.emit()
	_hud.open_rebirth()
	await _frames(2)
	var window := _hud.rebirth_window
	_eq("everything ready", window.state_label.text, "Ready for Rebirth")
	window.rebirth_button.pressed.emit()
	await _frames(2)
	_eq("pressing REBIRTH asks first (nothing changed yet)", [Session.character["level"], Session.character["rebirth"]], [300, 0])
	_report("the confirmation explains the reset to level 1", _has_text(window, "Your level resets to 1"))
	_report("...the rank rising by one", _has_text(window, "goes from 0 to 1"))
	_report("...exactly 5 Rebirth Points", _has_text(window, "exactly 5 Rebirth Points"))
	_report("...and what is kept", _has_text(window, "keep your equipment"))
	_eq("Cancel goes back with nothing changed", [window._mode, Session.character["level"]], ["confirm", 300])
	window._on_cancel()
	_eq("...back to the main screen", window._mode, "main")
	window.rebirth_button.pressed.emit()
	await _frames(2)
	window.confirm_button.pressed.emit()
	await _frames(3)
	_eq("confirming does the Rebirth", [Session.character["level"], Session.character["rebirth"], Session.character["gold"]], [1, 1, 123456])
	_report("the success screen shows", _has_text(window, "Rebirth successful!") and _has_text(window, "Awakened"))
	_report("a banner was shown (from the EventBus event)", "REBIRTH 1" in _hud._banner.text, _hud._banner.text)
	window._on_continue()
	await _frames(2)
	_eq("5 points are waiting", RebirthBook.available_points(Session.character), 5)
	_report("the history lists the Rebirth", _has_text(window, "Rebirth 1  -  Awakened"))
	_eq("the Rebirth button is off again", window.rebirth_button.disabled, true)
	_report("it says Level requirement not met", window.state_label.text == "Level requirement not met")
	# Maximum.
	await _build("warrior", 300, 10)
	_hud.open_rebirth()
	await _frames(2)
	_eq("at Rebirth 10: Maximum Rebirth achieved", _hud.rebirth_window.state_label.text, "Maximum Rebirth achieved")
	_eq("...no Rebirth button", _hud.rebirth_window.rebirth_button, null)
	_report("...Eternal and 50 points", _has_text(_hud.rebirth_window, "Eternal") and _has_text(_hud.rebirth_window, "total 50"))


func _test_allocation_ui() -> void:
	print("[rebirthui] --- spending points on the screen ---")
	await _build("necromancer", 1, 2)
	_hud.open_rebirth()
	await _frames(2)
	var window := _hud.rebirth_window
	_eq("eight attribute rows", window.attribute_rows.size(), 8)
	_eq("with 10 points the + buttons are on", [(window.attribute_rows["int"]["plus1"] as Button).disabled, (window.attribute_rows["int"]["plus5"] as Button).disabled], [false, false])
	_report("the primary attributes are marked (INT, WIS)", (window.attribute_rows["int"]["label"] as Label).text.contains("*") and (window.attribute_rows["wis"]["label"] as Label).text.contains("*"))
	_report("the secondary attributes are marked (VIT, LCK)", (window.attribute_rows["vit"]["label"] as Label).text.contains("+") and (window.attribute_rows["lck"]["label"] as Label).text.contains("+"))
	(window.attribute_rows["int"]["plus5"] as Button).pressed.emit()
	await _frames(2)
	_eq("+5 on INT is spent", Session.character["rebirth_attributes"]["int"], 5)
	(window.attribute_rows["wis"]["plus5"] as Button).pressed.emit()
	await _frames(2)
	_eq("another +5 on WIS: all 10 spent", [RebirthBook.available_points(Session.character), RebirthBook.allocated_points(Session.character)], [0, 10])
	_eq("with none left the + buttons turn off", (window.attribute_rows["str"]["plus1"] as Button).disabled, true)
	_eq("the redistribute button is on (and costs 4,000 at rank 2)", [window.reset_button.disabled, window.reset_button.text.contains("4,000")], [false, true])
	var gold: int = Session.character["gold"]
	window.reset_button.pressed.emit()
	await _frames(2)
	_eq("redistributing returns the points and costs the gold", [RebirthBook.available_points(Session.character), Session.character["gold"]], [10, gold - 4000])
	_eq("the rank and the total points are unchanged", [Session.character["rebirth"], RebirthBook.total_points(2)], [2, 10])
