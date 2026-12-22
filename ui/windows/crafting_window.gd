class_name CraftingWindow
extends GameWindow
## The crafting screen: choose a category and a recipe, see the materials, gold, crafting
## level and time, pick a quantity and craft. Crafting takes a few seconds with a progress
## bar; nothing is spent until the progress finishes (then it is checked again and done as
## one change by Session.craft), so closing the window or cancelling costs nothing.

var _tabs: HBoxContainer
var _list: VBoxContainer
var _detail: VBoxContainer
var _result: Label
var _level_label: Label
var _category: String = "materials"
var _selected: String = ""
var _quantity: int = 1
var _job: Dictionary = {}
var category_buttons: Dictionary = {}
var recipe_buttons: Dictionary = {}
var craft_button: Button
var cancel_button: Button
var progress: ProgressBar
var quantity_buttons: Dictionary = {}
var title_label: Label
var output_label: Label
var level_line: Label
var gold_line: Label
var time_line: Label
var material_lines: Array = []


func setup() -> void:
	build("CRAFTING")
	_level_label = Label.new()
	_level_label.add_theme_font_size_override("font_size", 21)
	_level_label.add_theme_color_override("font_color", TSMTheme.ACCENT)
	body.add_child(_level_label)
	var tab_scroll := ScrollContainer.new()
	tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab_scroll.custom_minimum_size = Vector2(0, 66)
	body.add_child(tab_scroll)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	tab_scroll.add_child(_tabs)
	for category in CraftingBook.categories():
		var tab := Button.new()
		tab.text = str(category["name"])
		tab.toggle_mode = true
		tab.custom_minimum_size = Vector2(150, 56)
		tab.add_theme_font_size_override("font_size", 20)
		tab.pressed.connect(_on_category.bind(str(category["id"])))
		_tabs.add_child(tab)
		category_buttons[str(category["id"])] = tab
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	scroll.add_child(column)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	column.add_child(_list)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 6)
	column.add_child(_detail)
	_result = Label.new()
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result.add_theme_font_size_override("font_size", 22)
	body.add_child(_result)
	Session.character_changed.connect(func() -> void:
		if visible and _job.is_empty():
			refresh())


func open() -> void:
	_result.text = ""
	super.open()


func close() -> void:
	cancel_job()                           # leaving cancels a craft in progress: nothing was spent
	super.close()


func is_crafting() -> bool:
	return not _job.is_empty()


func refresh() -> void:
	if _list == null or not Session.has_character():
		return
	var level := CraftingBook.level_of(Session.character)
	var next_xp := CraftingBook.xp_for_next_level(level)
	var xp := int(CraftingBook.record(Session.character)["xp"])
	_level_label.text = "Crafting level %d   (%s)" % [level, ("%d / %d XP" % [xp, next_xp]) if next_xp > 0 else "maximum"]
	for id in category_buttons:
		(category_buttons[id] as Button).button_pressed = str(id) == _category
	_fill_list()
	_fill_detail()


func _on_category(category_id: String) -> void:
	if is_crafting():
		return
	_category = category_id
	_selected = ""
	_result.text = ""
	refresh()


# ---------- the recipes ----------

func _fill_list() -> void:
	clear_children(_list)
	recipe_buttons.clear()
	var shown: Array = []
	for entry in CraftingBook.recipes():
		if str(entry["category"]) == _category:
			shown.append(entry)
	if shown.is_empty():
		return
	var found := false
	for entry in shown:
		if str(entry["id"]) == _selected:
			found = true
	if not found:
		_selected = str(shown[0]["id"])
	for entry in shown:
		var known := CraftingBook.is_known(Session.character, entry)
		var button := Button.new()
		var level_ok := CraftingBook.level_of(Session.character) >= int(entry["crafting_level"])
		var tag := "" if known and level_ok else ("   [locked]" if not known else "   [level %d]" % int(entry["crafting_level"]))
		button.text = "%s%s" % [str(entry["name"]), tag]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 56)
		button.toggle_mode = true
		button.button_pressed = str(entry["id"]) == _selected
		button.add_theme_font_size_override("font_size", 21)
		var item_id := str(entry["output"]["item_id"])
		button.add_theme_color_override("font_color", TSMTheme.rarity_color(ItemDB.rarity(item_id)) if known and level_ok else TSMTheme.MUTED)
		button.pressed.connect(_on_recipe.bind(str(entry["id"])))
		_list.add_child(button)
		recipe_buttons[str(entry["id"])] = button


func _on_recipe(recipe_id: String) -> void:
	if is_crafting():
		return
	_selected = recipe_id
	_quantity = 1
	_result.text = ""
	refresh()


# ---------- the chosen recipe ----------

func _label(text: String, size: int = 20, color: Color = TSMTheme.TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	_detail.add_child(label)
	return label


func _fill_detail() -> void:
	clear_children(_detail)
	material_lines.clear()
	craft_button = null
	cancel_button = null
	progress = null
	quantity_buttons.clear()
	if _selected == "":
		return
	var info := CraftingBook.status(Session.character, _selected, _quantity)
	if not info["ok"]:
		return
	var entry: Dictionary = info["recipe"]
	title_label = _label(str(entry["name"]), 28, TSMTheme.ACCENT)
	_label(str(entry.get("description", "")), 17, TSMTheme.MUTED)
	output_label = _label("Makes:  %d x %s" % [int(info["output_qty"]), ItemDB.display_name(str(info["output_id"]))], 23, TSMTheme.rarity_color(ItemDB.rarity(str(info["output_id"]))))
	_label("Materials", 21, TSMTheme.ACCENT)
	for input in info["inputs"]:
		material_lines.append(_label("%s  %d / %d" % [ItemDB.display_name(str(input["item_id"])), int(input["have"]), int(input["need"])], 20, TSMTheme.OK if input["ok"] else TSMTheme.ERROR))
	gold_line = _label("Gold:  %s / %s" % [StatDisplay.format_number(int(info["gold_have"])), StatDisplay.format_number(int(info["gold_need"]))], 20, TSMTheme.OK if int(info["gold_have"]) >= int(info["gold_need"]) else TSMTheme.ERROR)
	level_line = _label("Crafting level:  %d / %d" % [int(info["level_have"]), int(info["level_need"])], 20, TSMTheme.OK if int(info["level_have"]) >= int(info["level_need"]) else TSMTheme.ERROR)
	time_line = _label("Time: %d s   |   +%d crafting XP" % [roundi(float(info["seconds"])), int(info["xp"])], 18, TSMTheme.MUTED)
	if not bool(info["known"]):
		_label(str(info["lock_text"]), 20, TSMTheme.ERROR)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_detail.add_child(row)
	for amount in [1, 5, 10]:
		var button := Button.new()
		button.text = "x%d" % amount
		button.toggle_mode = true
		button.button_pressed = _quantity == amount
		button.custom_minimum_size = Vector2(110, 56)
		button.add_theme_font_size_override("font_size", 22)
		button.disabled = is_crafting()
		button.pressed.connect(_on_quantity.bind(amount))
		row.add_child(button)
		quantity_buttons[amount] = button
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(0, 22)
	progress.max_value = 1.0
	progress.value = 0.0
	progress.visible = is_crafting()
	_detail.add_child(progress)
	craft_button = Button.new()
	craft_button.text = "CRAFT"
	craft_button.custom_minimum_size = Vector2(0, 72)
	craft_button.add_theme_font_size_override("font_size", 30)
	craft_button.disabled = not bool(info["can_craft"]) or is_crafting()
	craft_button.pressed.connect(start_craft)
	_detail.add_child(craft_button)
	cancel_button = Button.new()
	cancel_button.text = "Cancel"
	cancel_button.custom_minimum_size = Vector2(0, 56)
	cancel_button.visible = is_crafting()
	cancel_button.pressed.connect(cancel_job)
	_detail.add_child(cancel_button)
	if not bool(info["can_craft"]) and bool(info["known"]):
		_label(str(info["problem_text"]), 19, TSMTheme.ERROR)


func _on_quantity(amount: int) -> void:
	if is_crafting():
		return
	_quantity = amount
	refresh()


# ---------- the job ----------

## Starts crafting the chosen recipe (a progress bar runs; the craft happens when it finishes).
func start_craft() -> void:
	if is_crafting() or _selected == "":
		return
	var info := CraftingBook.status(Session.character, _selected, _quantity)
	if not info["ok"] or not info["can_craft"]:
		_result.text = str(info.get("problem_text", info.get("message", "You cannot craft that now.")))
		_result.add_theme_color_override("font_color", TSMTheme.ERROR)
		return
	_job = {"recipe": _selected, "quantity": _quantity, "left": float(info["seconds"]), "total": maxf(0.01, float(info["seconds"]))}
	_result.text = "Crafting..."
	_result.add_theme_color_override("font_color", TSMTheme.TEXT)
	refresh()


func cancel_job() -> void:
	if _job.is_empty():
		return
	_job = {}
	_result.text = "Cancelled. Nothing was used."
	_result.add_theme_color_override("font_color", TSMTheme.MUTED)
	if visible:
		refresh()


func _process(delta: float) -> void:
	if not _job.is_empty():
		advance(delta)


## Moves the crafting forward by `delta` seconds (tests call this directly).
func advance(delta: float) -> void:
	if _job.is_empty():
		return
	_job["left"] = float(_job["left"]) - delta
	if progress != null:
		progress.value = clampf(1.0 - float(_job["left"]) / float(_job["total"]), 0.0, 1.0)
	if float(_job["left"]) <= 0.0:
		_finish_job()


func _finish_job() -> void:
	var recipe_id := str(_job["recipe"])
	var quantity := int(_job["quantity"])
	_job = {}
	var result := Session.craft(recipe_id, quantity)           # checked again and done as one change
	if result["ok"]:
		_result.text = "Crafted %d x %s  (+%d XP)%s" % [int(result["output_qty"]), ItemDB.display_name(str(result["output_id"])), int(result["xp_gained"]),
				"   CRAFTING LEVEL %d!" % int(result["level_after"]) if result["leveled_up"] else ""]
		_result.add_theme_color_override("font_color", TSMTheme.OK)
	else:
		_result.text = "Crafting stopped: %s" % str(result.get("message", ""))
		_result.add_theme_color_override("font_color", TSMTheme.ERROR)
	refresh()
