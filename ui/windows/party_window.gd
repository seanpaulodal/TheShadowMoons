class_name PartyWindow
extends GameWindow
## Displays the current party and the EXP bonus, and creates / leaves parties.
## Membership lives in the character's "party" field and is committed through
## Session, so it is saved with the character.

var _list: VBoxContainer
var _status: Label
var _message: Label


func setup() -> void:
	build("PARTY")
	_build_layout()
	Session.character_changed.connect(_refresh_if_visible)


func _refresh_if_visible() -> void:
	if visible:
		refresh()


func _build_layout() -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	body.add_child(top)

	var create_btn := Button.new()
	create_btn.text = "Create Party"
	create_btn.custom_minimum_size = Vector2(200, 56)
	create_btn.pressed.connect(_on_create)
	top.add_child(create_btn)

	var leave_btn := Button.new()
	leave_btn.text = "Leave Party"
	leave_btn.custom_minimum_size = Vector2(200, 56)
	leave_btn.pressed.connect(_on_leave)
	top.add_child(leave_btn)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 24)
	_status.add_theme_color_override("font_color", TSMTheme.ACCENT)
	body.add_child(_status)

	var bonus_note := Label.new()
	bonus_note.text = "Party members share EXP: +2% per member beyond the first, on kills."
	bonus_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bonus_note.add_theme_font_size_override("font_size", 18)
	bonus_note.add_theme_color_override("font_color", TSMTheme.MUTED)
	body.add_child(bonus_note)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)

	_message = Label.new()
	_message.add_theme_font_size_override("font_size", 20)
	_message.add_theme_color_override("font_color", TSMTheme.ERROR)
	body.add_child(_message)

	refresh()


func refresh() -> void:
	clear_children(_list)
	var character := Session.character
	if character.is_empty():
		return
	_message.text = ""
	var members := PartyManager.members(character)
	if members.is_empty():
		_status.text = "You are not in a party."
		return
	var party: Dictionary = character.get("party", {})
	var bonus := roundi((PartyManager.exp_multiplier(character) - 1.0) * 100.0)
	var uid := FirebaseService.uid
	_status.text = "Party Leader: %s" % _display_name(str(party.get("leader", "")), uid, character)
	var bonus_lbl := Label.new()
	bonus_lbl.text = "Party Bonus: +%d%% EXP" % bonus
	bonus_lbl.add_theme_font_size_override("font_size", 22)
	bonus_lbl.add_theme_color_override("font_color", TSMTheme.OK)
	_list.add_child(bonus_lbl)

	for member_id in members:
		var lbl := Label.new()
		var member_uid := str(member_id)
		var suffix := " (Leader)" if member_uid == str(party.get("leader", "")) else ""
		suffix += " (You)" if member_uid == uid else ""
		lbl.text = "- " + _display_name(member_uid, uid, character) + suffix
		lbl.add_theme_font_size_override("font_size", 21)
		lbl.add_theme_color_override("font_color", TSMTheme.TEXT)
		_list.add_child(lbl)


## Resolve a party member's uid to a readable name. You -> your character name;
## anyone else -> a shortened id (full name lookup happens over the network
## once multiplayer sync lands).
func _display_name(member_uid: String, uid: String, character: Dictionary) -> String:
	if member_uid == "":
		return "Unknown"
	if member_uid == uid:
		return str(character.get("name", "You"))
	return "…" + member_uid.substr(member_uid.length() - 6)


func _on_create() -> void:
	var uid := FirebaseService.uid
	var result := PartyManager.create(Session.character, uid)
	if not result["ok"]:
		_message.text = str(result.get("message", "Could not create party."))
		return
	Session.set_party(result["party"])
	refresh()


func _on_leave() -> void:
	var uid := FirebaseService.uid
	var result := PartyManager.leave(Session.character, uid)
	if not result["ok"]:
		_message.text = str(result.get("message", "Could not leave party."))
		return
	Session.set_party(result["party"])
	refresh()
