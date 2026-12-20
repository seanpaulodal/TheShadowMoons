class_name RebirthWindow
extends GameWindow
## The Rebirth screen: who you are and your Rebirth Rank and points, what the next
## Rebirth needs (level, trial, materials), its rewards, the Rebirth button with its
## confirmation, point allocation with the class's recommended build, redistribution
## and the history. It shows and asks; everything changes through Session.

signal trial_requested(rank: int)

var _mode: String = "main"            # "main", "confirm" or "success"
var _summary: Dictionary = {}
var _content: VBoxContainer
var _message: Label
var rebirth_button: Button
var trial_button: Button
var confirm_button: Button
var attribute_rows: Dictionary = {}       # attribute id -> {"label", "plus1", "plus5"}
var state_label: Label
var reset_button: Button


func setup() -> void:
	build("REBIRTH")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	scroll.add_child(_content)
	_message = Label.new()
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.add_theme_font_size_override("font_size", 20)
	body.add_child(_message)
	Session.character_changed.connect(func() -> void:
		if visible:
			refresh())


func open() -> void:
	_mode = "main"
	_message.text = ""
	super.open()


# ---------- drawing ----------

func refresh() -> void:
	if _content == null or not Session.has_character():
		return
	clear_children(_content)
	attribute_rows.clear()
	rebirth_button = null
	trial_button = null
	confirm_button = null
	reset_button = null
	state_label = null
	match _mode:
		"confirm":
			_draw_confirm()
		"success":
			_draw_success()
		_:
			_draw_main()


func _add(text: String, size: int = 20, color: Color = TSMTheme.TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	_content.add_child(label)
	return label


func _button(text: String, handler: Callable, min_width: int = 0, parent: Control = null) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(min_width, 64)
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(handler)
	(parent if parent != null else _content).add_child(button)
	return button


func _draw_main() -> void:
	var c := Session.character
	var rank := RebirthBook.rank_of(c)
	var total := RebirthBook.total_points(rank)
	var allocated := RebirthBook.allocated_points(c)

	_add("%s  -  %s  -  Level %d" % [str(c.get("name", "?")), str(c.get("class_id", "")).capitalize(), int(c.get("level", 1))], 24, TSMTheme.ACCENT)
	_add("Rebirth %d / %d    %s" % [rank, RebirthBook.max_rank(), RebirthBook.title_for(rank)], 26)
	var progress := ProgressBar.new()
	progress.show_percentage = false
	progress.min_value = 0.0
	progress.max_value = float(RebirthBook.max_rank())
	progress.value = float(rank)
	progress.custom_minimum_size = Vector2(0, 18)
	_content.add_child(progress)
	_add("Rebirth Points:  total %d   |   spent %d   |   available %d" % [total, allocated, RebirthBook.available_points(c)], 22, Color("d4af37"))

	# The state of the next Rebirth.
	var state := RebirthBook.state_of(c)
	var state_text := {
		"MAX": "Maximum Rebirth achieved",
		"LEVEL": "Level requirement not met",
		"TRIAL": "Trial incomplete",
		"MATERIALS": "Materials missing",
		"READY": "Ready for Rebirth",
	}
	state_label = _add(str(state_text[state]), 26, TSMTheme.OK if state == "READY" else (TSMTheme.ACCENT if state == "MAX" else TSMTheme.ERROR))

	if state != "MAX":
		var block := RebirthBook.next_requirement(c)
		_add("Next: Rebirth %d - %s" % [rank + 1, RebirthBook.title_for(rank + 1)], 24, TSMTheme.ACCENT)
		var level_ok := int(c.get("level", 1)) >= RebirthBook.level_needed(c)
		_add("%s  Reach level %d  (you are level %d)" % ["[done]" if level_ok else "[ ]", RebirthBook.level_needed(c), int(c.get("level", 1))], 20, TSMTheme.OK if level_ok else TSMTheme.MUTED)
		var trial: Dictionary = block.get("trial", {})
		var done := RebirthBook.trial_done(c)
		_add("%s  %s" % ["[done]" if done else "[ ]", str(trial.get("name", "Trial"))], 20, TSMTheme.OK if done else TSMTheme.TEXT)
		_add(str(trial.get("description", "")), 17, TSMTheme.MUTED)
		trial_button = _button("Trial complete" if done else "Begin trial", _on_begin_trial)
		trial_button.disabled = done or level_ok == false
		_add("Materials", 22, TSMTheme.ACCENT)
		for material in RebirthBook.materials(c):
			var item_id := str(material["item_id"])
			_add("%s  %s   %d / %d" % ["[done]" if material["ok"] else "[ ]", ItemDB.display_name(item_id), int(material["have"]), int(material["need"])], 20,
					TSMTheme.rarity_color(ItemDB.rarity(item_id)) if not material["ok"] else TSMTheme.OK)
		var buy_row := HBoxContainer.new()
		buy_row.add_theme_constant_override("separation", 10)
		_content.add_child(buy_row)
		_button("Buy 1 Rebirth Sigil  (%s gold)" % StatDisplay.format_number(Shop.buy_price("rebirth_sigil")), _on_buy_sigil.bind(1), 0, buy_row)
		_button("Buy 5", _on_buy_sigil.bind(5), 150, buy_row)
		_add("Reward: %s  (and exactly %d Rebirth Points)" % [str(block.get("rewards", {}).get("text", "")), RebirthBook.points_per_rebirth()], 19, Color("c9b8ff"))
		rebirth_button = _button("REBIRTH", _on_rebirth_pressed)
		rebirth_button.disabled = state != "READY"
		rebirth_button.add_theme_font_size_override("font_size", 30)

	_draw_allocation()
	_draw_history()


func _draw_allocation() -> void:
	var c := Session.character
	var class_id := str(c.get("class_id", ""))
	var build: Dictionary = RebirthBook.rules().get("recommended_builds", {}).get(class_id, {})
	_add("Spend Rebirth Points", 24, TSMTheme.ACCENT)
	if not build.is_empty():
		_add("Recommended for a %s (optional): %s first, then %s.  %s" % [class_id.capitalize(), ", ".join(_upper(build["primary"])), ", ".join(_upper(build["secondary"])), str(build.get("role", ""))], 17, TSMTheme.MUTED)
	var spent := RebirthBook.normalize_attributes(c.get("rebirth_attributes"))
	var effective := StatCalculator.attribute_totals(class_id, RebirthBook.effective_attributes(c))
	var available := RebirthBook.available_points(c)
	for attribute in RebirthBook.attribute_ids():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_content.add_child(row)
		var mark := ""
		if (build.get("primary", []) as Array).has(attribute):
			mark = " *"
		elif (build.get("secondary", []) as Array).has(attribute):
			mark = " +"
		var label := Label.new()
		label.text = "%s%s   %d  (total %d)" % [str(attribute).to_upper(), mark, int(spent[attribute]), int(effective.get(attribute, 0))]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", 21)
		row.add_child(label)
		var plus1 := _button("+1", _on_allocate.bind(str(attribute), 1), 90, row)
		var plus5 := _button("+5", _on_allocate.bind(str(attribute), 5), 90, row)
		plus1.disabled = available < 1
		plus5.disabled = available < 5
		attribute_rows[attribute] = {"label": label, "plus1": plus1, "plus5": plus5}
	reset_button = _button("Redistribute points  (%s gold)" % StatDisplay.format_number(RebirthBook.reset_price(c)), _on_reset_allocation)
	reset_button.disabled = RebirthBook.allocated_points(c) <= 0


func _draw_history() -> void:
	var history: Array = Session.character.get("rebirth_history", [])
	_add("Rebirth history", 24, TSMTheme.ACCENT)
	if history.is_empty():
		_add("No Rebirths yet.", 19, TSMTheme.MUTED)
		return
	for entry in history:
		var when := Time.get_datetime_string_from_unix_time(int(entry.get("at", 0)), true)
		_add("Rebirth %d  -  %s  (from level %d, %s)" % [int(entry.get("rank", 0)), str(entry.get("title", "")), int(entry.get("level_before", 0)), when], 18, TSMTheme.MUTED)


func _upper(list: Array) -> Array:
	var result: Array = []
	for entry in list:
		result.append(str(entry).to_upper())
	return result


func _draw_confirm() -> void:
	var c := Session.character
	var rank := RebirthBook.rank_of(c)
	_add("Confirm Rebirth", 32, TSMTheme.ACCENT)
	_add("Are you sure? This is what will happen:", 22)
	_add("- Your level resets to 1.", 21)
	_add("- Your Rebirth Rank goes from %d to %d (%s)." % [rank, rank + 1, RebirthBook.title_for(rank + 1)], 21)
	_add("- You receive exactly %d Rebirth Points to spend on your attributes." % RebirthBook.points_per_rebirth(), 21)
	_add("- The materials for this Rebirth are used up.", 21)
	_add("- You keep your equipment, bag, gold, skills, enhancements and all other permanent progress.", 21, TSMTheme.OK)
	confirm_button = _button("Yes, Rebirth now", _on_confirm)
	confirm_button.add_theme_font_size_override("font_size", 28)
	_button("Cancel", _on_cancel)


func _draw_success() -> void:
	_add("Rebirth successful!", 34, TSMTheme.ACCENT)
	_add("You are now Rebirth %d: %s." % [int(_summary.get("rank", 0)), str(_summary.get("title", ""))], 26)
	_add("You received %d Rebirth Points. Spend them below or later." % int(_summary.get("points", 0)), 22, Color("d4af37"))
	_button("Continue", _on_continue)


# ---------- buttons ----------

func _on_begin_trial() -> void:
	trial_requested.emit(RebirthBook.rank_of(Session.character) + 1)


func _on_buy_sigil(quantity: int) -> void:
	var result := Session.buy_rebirth_sigils(quantity)
	_show(result, "Bought %d Rebirth Sigil%s." % [quantity, "" if quantity == 1 else "s"])


func _on_rebirth_pressed() -> void:
	if RebirthBook.rebirth_error(Session.character) != "":
		return                                   # the button is off anyway; never trust it
	_mode = "confirm"
	refresh()


func _on_cancel() -> void:
	_mode = "main"
	refresh()


func _on_confirm() -> void:
	var result := Session.perform_rebirth()
	if result["ok"]:
		_summary = result
		_mode = "success"
		_message.text = ""
		refresh()
	else:
		_mode = "main"
		refresh()
		_show(result, "")


func _on_continue() -> void:
	_mode = "main"
	refresh()


func _on_allocate(attribute: String, amount: int) -> void:
	_show(Session.allocate_rebirth_points(attribute, amount), "")


func _on_reset_allocation() -> void:
	_show(Session.reset_rebirth_allocation(), "Points returned. You can spend them again.")


func _show(result: Dictionary, success_text: String) -> void:
	_message.text = success_text if result["ok"] else str(result.get("message", "That did not work."))
	_message.add_theme_color_override("font_color", TSMTheme.OK if result["ok"] else TSMTheme.ERROR)
