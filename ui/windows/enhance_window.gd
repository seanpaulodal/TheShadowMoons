class_name EnhanceWindow
extends GameWindow
## The enhancement screen: pick a worn or carried piece, see what the next level costs
## and how likely it is, optionally add a Protection Charm or Blessing Scroll, and press
## Enhance. It shows and asks; the attempt itself is Session.enhance_item.

signal shop_requested

var _list: VBoxContainer
var _detail: VBoxContainer
var _result: Label
var _selected_uid: String = ""
var _use_protection: bool = false
var _use_blessing: bool = false
var row_buttons: Dictionary = {}          # uid -> Button
var enhance_button: Button
var protection_toggle: Button
var blessing_toggle: Button
var title_label: Label
var cost_label: Label
var chance_label: Label
var fail_label: Label
var bonus_label: Label


func setup() -> void:
	build("ENHANCEMENT")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	scroll.add_child(column)
	var heading := Label.new()
	heading.text = "Choose a piece"
	heading.add_theme_font_size_override("font_size", 22)
	heading.add_theme_color_override("font_color", TSMTheme.ACCENT)
	column.add_child(heading)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	column.add_child(_list)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 8)
	column.add_child(_detail)
	_result = Label.new()
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result.add_theme_font_size_override("font_size", 24)
	body.add_child(_result)
	Session.character_changed.connect(func() -> void:
		if visible:
			refresh())


## Opens the screen, optionally with a piece already chosen.
func open_for(uid: String = "") -> void:
	if uid != "":
		_selected_uid = uid
	_result.text = ""
	open()


func refresh() -> void:
	if _list == null or not Session.has_character():
		return
	_fill_list()
	_fill_detail()


# ---------- the list of pieces ----------

func _pieces() -> Array:
	var pieces: Array = []
	var worn: Dictionary = Session.character.get("equipment", {})
	for slot in Equipment.slots():
		if worn.has(slot) and Enhancement.is_enhanceable(str(worn[slot].get("item_id", ""))):
			pieces.append({"entry": worn[slot], "worn": true})
	for entry in Session.character.get("inventory", []):
		if entry.has("uid") and Enhancement.is_enhanceable(str(entry.get("item_id", ""))):
			pieces.append({"entry": entry, "worn": false})
	return pieces


func _fill_list() -> void:
	clear_children(_list)
	row_buttons.clear()
	var pieces := _pieces()
	if pieces.is_empty():
		var none := Label.new()
		none.text = "You have no weapon, armor or accessory to enhance."
		none.add_theme_color_override("font_color", TSMTheme.MUTED)
		_list.add_child(none)
		_selected_uid = ""
		return
	var still_there := false
	for piece in pieces:
		if str(piece["entry"]["uid"]) == _selected_uid:
			still_there = true
	if not still_there:
		_selected_uid = str(pieces[0]["entry"]["uid"])
	for piece in pieces:
		var entry: Dictionary = piece["entry"]
		var item_id := str(entry["item_id"])
		var level := Enhancement.level_of(entry)
		var button := Button.new()
		button.text = "%s%s" % [Enhancement.name_with_level(item_id, level), "   (worn)" if piece["worn"] else ""]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 56)
		button.add_theme_font_size_override("font_size", 21)
		button.add_theme_color_override("font_color", TSMTheme.rarity_color(ItemDB.rarity(item_id)))
		button.toggle_mode = true
		button.button_pressed = str(entry["uid"]) == _selected_uid
		button.pressed.connect(_on_pick.bind(str(entry["uid"])))
		_list.add_child(button)
		row_buttons[str(entry["uid"])] = button


func _on_pick(uid: String) -> void:
	_selected_uid = uid
	_result.text = ""
	_use_protection = false
	_use_blessing = false
	refresh()


# ---------- the chosen piece ----------

func _label(parent: Control, text: String, size: int = 20, color: Color = TSMTheme.TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _fill_detail() -> void:
	clear_children(_detail)
	title_label = null
	enhance_button = null
	protection_toggle = null
	blessing_toggle = null
	if _selected_uid == "":
		return
	var info := Enhancement.preview(Session.character, _selected_uid, _use_protection, _use_blessing)
	if not info["ok"]:
		var level := int(info.get("level", 0))
		var found := Enhancement.find(Session.character, _selected_uid)
		var item_id := str(found.get("entry", {}).get("item_id", ""))
		title_label = _label(_detail, Enhancement.name_with_level(item_id, level) if item_id != "" else "", 28, Enhancement.tier_color(level))
		var note := _label(_detail, str(info["message"]), 22, TSMTheme.ACCENT if str(info["error"]) == "MAX_LEVEL" else TSMTheme.ERROR)
		note.name = "Note"
		_add_buy_button()
		return
	var item_id := str(info["item_id"])
	var level := int(info["level"])
	title_label = _label(_detail, "%s   ->   +%d" % [Enhancement.name_with_level(item_id, level), int(info["next_level"])], 28, Enhancement.tier_color(level + 1))
	var tier := Enhancement.tier(level + 1)
	_label(_detail, "%s tier%s" % [str(tier.get("name", "")), "" if level + 1 < Enhancement.max_level() else "  (maximum)"], 18, TSMTheme.MUTED)
	bonus_label = _label(_detail, "Bonus to everything it gives: +%d%%  ->  +%d%%" % [roundi(float(info["bonus_now"])), roundi(float(info["bonus_next"]))], 20, TSMTheme.OK)
	var enough_stones: bool = int(info["stones_have"]) >= int(info["stones_needed"])
	var enough_gold: bool = int(info["gold_have"]) >= int(info["gold"])
	cost_label = _label(_detail, "%s:  %d / %d" % [ItemDB.display_name(str(info["stone"])), int(info["stones_have"]), int(info["stones_needed"])], 21, TSMTheme.OK if enough_stones else TSMTheme.ERROR)
	_label(_detail, "Gold:  %s / %s" % [StatDisplay.format_number(int(info["gold_have"])), StatDisplay.format_number(int(info["gold"]))], 21, TSMTheme.OK if enough_gold else TSMTheme.ERROR)
	chance_label = _label(_detail, "Chance of success: %d%%" % roundi(float(info["success_percent"])), 24, Color("d4af37"))
	if str(info["on_fail"]) == "downgrade":
		fail_label = _label(_detail, "If it fails: the stones and gold are lost and the piece drops one level (a Protection Charm prevents the drop).", 18, TSMTheme.ERROR)
	else:
		fail_label = _label(_detail, "If it fails: the stones and gold are lost. The level stays.", 18, TSMTheme.MUTED)
	if str(info["on_fail"]) == "downgrade":
		protection_toggle = _toggle_button("Use a Protection Charm  (you have %d)" % int(info["protection_have"]), _use_protection, _on_toggle_protection)
	if float(info["base_success_percent"]) < 100.0:
		blessing_toggle = _toggle_button("Use a Blessing Scroll: +%d points  (you have %d)" % [int(Enhancement.rules()["blessing"]["bonus_points"]), int(info["blessing_have"])], _use_blessing, _on_toggle_blessing)
	enhance_button = Button.new()
	enhance_button.text = "ENHANCE"
	enhance_button.custom_minimum_size = Vector2(0, 72)
	enhance_button.add_theme_font_size_override("font_size", 30)
	enhance_button.disabled = not bool(info["can_enhance"])
	enhance_button.pressed.connect(_on_enhance)
	_detail.add_child(enhance_button)
	if not bool(info["can_enhance"]):
		_label(_detail, str(info["problem_text"]), 19, TSMTheme.ERROR)
	_add_buy_button()


func _add_buy_button() -> void:
	var buy := Button.new()
	buy.text = "Buy stones and scrolls"
	buy.custom_minimum_size = Vector2(0, 60)
	buy.add_theme_font_size_override("font_size", 21)
	buy.pressed.connect(func() -> void: shop_requested.emit())
	_detail.add_child(buy)


func _toggle_button(text: String, pressed: bool, handler: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.button_pressed = pressed
	button.custom_minimum_size = Vector2(0, 56)
	button.add_theme_font_size_override("font_size", 19)
	button.toggled.connect(handler)
	_detail.add_child(button)
	return button


func _on_toggle_protection(on: bool) -> void:
	_use_protection = on
	refresh()


func _on_toggle_blessing(on: bool) -> void:
	_use_blessing = on
	refresh()


# ---------- the attempt ----------

func _on_enhance() -> void:
	var before := Enhancement.find(Session.character, _selected_uid)
	var name_before := ItemDB.display_name(str(before.get("entry", {}).get("item_id", "")))
	var result := Session.enhance_item(_selected_uid, _use_protection, _use_blessing)
	if not result["ok"]:
		_result.text = str(result.get("message", "That did not work."))
		_result.add_theme_color_override("font_color", TSMTheme.ERROR)
		return
	if result["success"]:
		_result.text = "SUCCESS!  %s is now +%d." % [name_before, int(result["level_after"])]
		_result.add_theme_color_override("font_color", Enhancement.tier_color(int(result["level_after"])))
	elif result["protected"]:
		_result.text = "It failed, but the Protection Charm kept %s at +%d." % [name_before, int(result["level_after"])]
		_result.add_theme_color_override("font_color", Color("d4af37"))
	elif result["downgraded"]:
		_result.text = "It failed. %s dropped to +%d." % [name_before, int(result["level_after"])]
		_result.add_theme_color_override("font_color", TSMTheme.ERROR)
	else:
		_result.text = "It failed. %s stays at +%d." % [name_before, int(result["level_after"])]
		_result.add_theme_color_override("font_color", TSMTheme.ERROR)
	_use_protection = false
	_use_blessing = false
	refresh()
