class_name QuestWindow
extends GameWindow
## The quest log: active quests with their progress, quests you can take on now,
## and the ones already finished. Taking a quest on / turning one in goes through
## QuestTracker + Session, so the state is saved with the character.

signal sign_out_requested
signal quest_tracked(quest_id: String, quest_data: Dictionary)

const EXTRA_QUESTS := {
	"fallen_moons": {
		"title": "The Fallen Moons",
		"type": "main",
		"description": "Investigate the strange darkness near Oakhaven.",
		"required": 1,
		"location_label": "Oakhaven Outskirts",
		"target_pos": Vector2(24.0, -18.0),
		"map_id": "map_1",
		"reward_exp": 45,
		"reward_gold": 60,
	},
	"training_dummy": {
		"title": "Training Dummy",
		"type": "side",
		"description": "Practice your combat skills on a training dummy.",
		"required": 1,
		"location_label": "Oakhaven Training Yard",
		"target_pos": Vector2(-14.0, 12.0),
		"map_id": "map_1",
		"reward_exp": 25,
		"reward_gold": 30,
	},
	"goblin_scouts": {
		"title": "Scouts in Goblin Hollow",
		"type": "side",
		"description": "Clear out goblin scouts encroaching on the road to Goblin Hollow.",
		"required": 5,
		"location_label": "Goblin Hollow Approach",
		"target_pos": Vector2(48.0, 34.0),
		"map_id": "map_1",
		"reward_exp": 80,
		"reward_gold": 110,
	},
	"moonshard_relics": {
		"title": "Shards of Astraea",
		"type": "main",
		"description": "Recover fallen moonshards scattered along the ancient ridge.",
		"required": 3,
		"location_label": "Astraea Ridge",
		"target_pos": Vector2(-52.0, -36.0),
		"map_id": "map_1",
		"reward_exp": 120,
		"reward_gold": 160,
	},
	"fountain_blessing": {
		"title": "Waters of Renewal",
		"type": "side",
		"description": "Visit a healing fountain and prepare your quick-use potions.",
		"required": 1,
		"location_label": "Sanctuary Fountain",
		"target_pos": Vector2(8.0, -40.0),
		"map_id": "map_1",
		"reward_exp": 35,
		"reward_gold": 45,
	},
	"spider_marsh_hunt": {
		"title": "Webs Over Spider Marsh",
		"type": "side",
		"description": "Thin out broodstalkers lingering around Spider Marsh.",
		"required": 4,
		"location_label": "Spider Marsh",
		"target_pos": Vector2(-18.0, -6.0),
		"map_id": "map_1",
		"reward_exp": 70,
		"reward_gold": 95,
	},
	"ruined_temple_echoes": {
		"title": "Echoes of the Ruined Temple",
		"type": "main",
		"description": "Uncover ancient markings near the Ruined Temple.",
		"required": 2,
		"location_label": "Ruined Temple",
		"target_pos": Vector2(22.0, 38.0),
		"map_id": "map_1",
		"reward_exp": 140,
		"reward_gold": 190,
	},
}

const LOCATION_VISIT_RADIUS := 5.5
const EXTRA_TRACKER_NAMES: Array[String] = []
const TRACKER_NAME_HINTS := [
	"quest_tracker",
	"questtracker",
	"quest_marker",
	"questmarker",
	"tracked_quest",
	"world_tracker",
	"tracker_3d",
	"tracker3d",
	"target_marker",
	"objective_marker",
	"objective_indicator",
	"quest_indicator",
	"quest_arrow",
	"quest_pointer",
	"quest_compass",
]

var _player: Node3D = null
var _message: Label
var _list: VBoxContainer
var _tracked_quest_id: String = ""
var _visit_check_timer: float = 0.0
var _visited_quest_locks: Dictionary = {}

var _hud_panel: PanelContainer = null
var _hud_list: VBoxContainer = null
var _hud_toggle_btn: Button = null
var _hud_collapsed: bool = false
var _hidden_tracker_nodes: Array[Node] = []


func setup(player: Node3D = null) -> void:
	_player = player
	mouse_filter = Control.MOUSE_FILTER_STOP
	build("QUESTS")
	_build_layout()
	_ensure_hud_tracker()
	if not visibility_changed.is_connected(_on_quest_window_visibility_changed):
		visibility_changed.connect(_on_quest_window_visibility_changed)
	if not Session.character_changed.is_connected(_on_session_character_changed):
		Session.character_changed.connect(_on_session_character_changed)
	refresh_hud_tracker()
	_sync_world_tracker_visibility()


func _on_quest_window_visibility_changed() -> void:
	refresh_hud_tracker()
	_sync_world_tracker_visibility()


func _on_session_character_changed() -> void:
	refresh_hud_tracker()
	_sync_world_tracker_visibility()
	if visible:
		refresh()


func _exit_tree() -> void:
	_restore_hidden_tracker_nodes()
	if _hud_panel != null and is_instance_valid(_hud_panel):
		_hud_panel.queue_free()
		_hud_panel = null
		_hud_list = null
		_hud_toggle_btn = null


func _is_any_game_window_open() -> bool:
	if visible:
		return true
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return false
	return _has_visible_game_window(tree.current_scene)


func _has_visible_game_window(node: Node) -> bool:
	if node != self and is_instance_valid(node) and node is GameWindow:
		if (node as GameWindow).visible:
			return true
	for child in node.get_children():
		if _has_visible_game_window(child):
			return true
	return false


func _looks_like_tracker_node(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if node == self or is_ancestor_of(node) or node.is_ancestor_of(self):
		return false
	if node == _hud_panel:
		return false
	if _hud_panel != null and is_instance_valid(_hud_panel) and _hud_panel.is_ancestor_of(node):
		return false
	if node is GameWindow or node is Window:
		return false
	if not ("visible" in node):
		return false

	var n_lower := str(node.name).to_lower()
	for exact_name in EXTRA_TRACKER_NAMES:
		var ex := str(exact_name).to_lower()
		if not ex.is_empty() and (n_lower == ex or n_lower.find(ex) != -1):
			return true

	for hint in TRACKER_NAME_HINTS:
		if n_lower.find(hint) != -1:
			return true

	for grp in node.get_groups():
		var g_lower := str(grp).to_lower()
		if g_lower.find("quest_tracker") != -1 or g_lower.find("quest_marker") != -1:
			return true

	return false


func _collect_tracker_nodes(node: Node, out: Array[Node]) -> void:
	if _looks_like_tracker_node(node):
		if not out.has(node):
			out.append(node)
		return
	for child in node.get_children():
		_collect_tracker_nodes(child, out)


func _restore_hidden_tracker_nodes() -> void:
	for n in _hidden_tracker_nodes:
		if n != null and is_instance_valid(n) and ("visible" in n):
			n.visible = true
	_hidden_tracker_nodes.clear()


func _sync_world_tracker_visibility() -> void:
	var should_hide := _is_any_game_window_open()
	if not should_hide:
		_restore_hidden_tracker_nodes()
		return

	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var found: Array[Node] = []
	_collect_tracker_nodes(tree.current_scene, found)
	for n in found:
		if n.visible and not _hidden_tracker_nodes.has(n):
			n.visible = false
			_hidden_tracker_nodes.append(n)


func _find_hud_parent() -> Node:
	var p := get_parent()
	if p is Control and is_instance_valid(p):
		return p
	return null


func _ensure_hud_tracker() -> void:
	if _hud_panel != null and is_instance_valid(_hud_panel):
		return
	var host := _find_hud_parent()
	if host == null:
		return

	var panel := PanelContainer.new()
	panel.name = "HudActiveQuestsPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = Vector2(14.0, 232.0)
	panel.custom_minimum_size = Vector2(316.0, 0.0)
	panel.z_index = 10

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.02, 0.14, 0.82)
	style.border_color = Color("5b2a8c")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 8)
	header_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var header := Label.new()
	header.text = "ACTIVE QUESTS"
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_theme_font_size_override("font_size", 15)
	header.add_theme_color_override("font_color", Color("d4af37"))
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_child(header)

	var toggle_btn := Button.new()
	toggle_btn.text = "Show" if _hud_collapsed else "Hide"
	toggle_btn.custom_minimum_size = Vector2(58, 24)
	toggle_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	toggle_btn.focus_mode = Control.FOCUS_NONE
	toggle_btn.add_theme_font_size_override("font_size", 12)
	toggle_btn.pressed.connect(_on_toggle_hud_collapsed)
	header_row.add_child(toggle_btn)

	vbox.add_child(header_row)

	_hud_list = VBoxContainer.new()
	_hud_list.add_theme_constant_override("separation", 6)
	_hud_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_list.visible = not _hud_collapsed
	vbox.add_child(_hud_list)

	panel.add_child(vbox)
	host.add_child(panel)

	_hud_panel = panel
	_hud_toggle_btn = toggle_btn
	refresh_hud_tracker()


func _on_toggle_hud_collapsed() -> void:
	_hud_collapsed = not _hud_collapsed
	if _hud_toggle_btn != null and is_instance_valid(_hud_toggle_btn):
		_hud_toggle_btn.text = "Show" if _hud_collapsed else "Hide"
	if _hud_list != null and is_instance_valid(_hud_list):
		_hud_list.visible = not _hud_collapsed
	if _hud_panel != null and is_instance_valid(_hud_panel):
		_hud_panel.reset_size()


func _on_pin_pressed(qid: String) -> void:
	_on_track(qid)


func _on_pin_gui_input(event: InputEvent, qid: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_track(qid)
		accept_event()


func refresh_hud_tracker() -> void:
	_ensure_hud_tracker()
	if _hud_panel == null or not is_instance_valid(_hud_panel) or _hud_list == null:
		return

	if _is_any_game_window_open() or not Session.has_character():
		_hud_panel.visible = false
		return

	var active: Dictionary = Session.character.get("active_quests", {})
	if active.is_empty():
		_hud_panel.visible = false
		return

	_hud_panel.visible = true
	if _hud_toggle_btn != null and is_instance_valid(_hud_toggle_btn):
		_hud_toggle_btn.text = "Show" if _hud_collapsed else "Hide"
	_hud_list.visible = not _hud_collapsed

	clear_children(_hud_list)
	var p := _find_player()
	var player_v2 := Vector2(p.global_position.x, p.global_position.z) if (p != null and is_instance_valid(p)) else Vector2.ZERO
	var has_player := p != null and is_instance_valid(p)
	var session_tracked := str(Session.get_meta("tracked_quest_id", ""))

	for quest_id in active.keys():
		var qid := str(quest_id)
		var q := _quest_data(qid)
		var title_str := str(q.get("title", qid))
		var prog := int((active[quest_id] as Dictionary).get("progress", 0))
		var req := maxi(1, int(q.get("required", 1)))
		var is_tracked := (_tracked_quest_id == qid) or (_tracked_quest_id.is_empty() and session_tracked == qid)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var item_box := VBoxContainer.new()
		item_box.add_theme_constant_override("separation", 1)
		item_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item_box.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var top_line := Label.new()
		var prefix := "▸ " if is_tracked else "• "
		top_line.text = "%s%s (%d/%d)" % [prefix, title_str, mini(prog, req), req]
		top_line.add_theme_font_size_override("font_size", 14)
		top_line.add_theme_color_override("font_color", Color("ff9f1c") if is_tracked else Color("f3ecff"))
		top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item_box.add_child(top_line)

		var loc_str := str(q.get("location_label", ""))
		var dist_part := ""
		var pos_val = q.get("target_pos", null)
		if has_player and pos_val is Vector2:
			dist_part = "%.0fm" % player_v2.distance_to(pos_val as Vector2)

		var sub_line := Label.new()
		if not loc_str.is_empty() and not dist_part.is_empty():
			sub_line.text = "  %s • %s" % [loc_str, dist_part]
		elif not loc_str.is_empty():
			sub_line.text = "  %s" % loc_str
		elif not dist_part.is_empty():
			sub_line.text = "  %s" % dist_part
		else:
			sub_line.text = "  %s" % str(q.get("description", ""))
		sub_line.add_theme_font_size_override("font_size", 12)
		sub_line.add_theme_color_override("font_color", Color("b8a8d8"))
		sub_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item_box.add_child(sub_line)

		row.add_child(item_box)

		if q.has("target_pos") or not loc_str.is_empty():
			var pin_btn := Button.new()
			pin_btn.text = "📍✓" if is_tracked else "📍"
			pin_btn.tooltip_text = "Untrack on map" if is_tracked else "Track on map"
			pin_btn.custom_minimum_size = Vector2(38, 28)
			pin_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pin_btn.mouse_filter = Control.MOUSE_FILTER_STOP
			pin_btn.focus_mode = Control.FOCUS_NONE
			pin_btn.add_theme_font_size_override("font_size", 13)
			if is_tracked:
				pin_btn.add_theme_color_override("font_color", Color("ff9f1c"))
			pin_btn.pressed.connect(_on_pin_pressed.bind(qid))
			pin_btn.gui_input.connect(_on_pin_gui_input.bind(qid))
			row.add_child(pin_btn)

		_hud_list.add_child(row)

	_hud_panel.reset_size()


func _process(delta: float) -> void:
	_visit_check_timer += delta
	if _visit_check_timer >= 0.35:
		_visit_check_timer = 0.0
		_check_location_quests_progress()
		refresh_hud_tracker()
		_sync_world_tracker_visibility()


func set_player(player: Node3D) -> void:
	_player = player
	refresh_hud_tracker()
	_sync_world_tracker_visibility()
	if visible:
		refresh()


func get_tracked_quest_id() -> String:
	return _tracked_quest_id


func get_tracked_quest_data() -> Dictionary:
	if _tracked_quest_id.is_empty():
		return {}
	return _quest_data(_tracked_quest_id)


func _find_player() -> Node3D:
	if _player != null and is_instance_valid(_player):
		return _player
	var tree := get_tree()
	if tree == null:
		return null
	var players := tree.get_nodes_in_group("player")
	if not players.is_empty() and players[0] is Node3D:
		_player = players[0] as Node3D
		return _player
	return null


func _refresh_if_visible() -> void:
	refresh_hud_tracker()
	_sync_world_tracker_visibility()
	if visible:
		refresh()


func _build_layout() -> void:
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 10)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	body.add_child(scroll)

	_message = Label.new()
	_message.add_theme_font_size_override("font_size", 20)
	_message.add_theme_color_override("font_color", TSMTheme.MUTED)
	body.add_child(_message)


func _quest_data(quest_id: String) -> Dictionary:
	var q: Dictionary = QuestTracker.get_quest(quest_id)
	if not q.is_empty():
		var merged = EXTRA_QUESTS.get(quest_id, {}).duplicate(true)
		merged.merge(q, true)
		return merged
	return EXTRA_QUESTS.get(quest_id, {}).duplicate(true)


func _is_location_quest(qid: String, q: Dictionary) -> bool:
	var kind := str(q.get("tracker_kind", q.get("tracker_style", ""))).strip_edges().to_lower()
	if kind == "location":
		return true
	if kind == "enemy" or qid == "training_dummy" or qid == "goblin_scouts" or qid == "spider_marsh_hunt":
		return false
	var text := "%s %s %s" % [
		qid.to_lower(),
		str(q.get("title", "")).to_lower(),
		str(q.get("description", "")).to_lower(),
	]
	for kw in ["goblin", "scout", "spider", "broodstalker", "dummy", "hunt", "clear", "defeat", "slay", "kill", "enemy"]:
		if text.find(kw) != -1:
			return false
	return q.has("target_pos")


func _check_location_quests_progress() -> void:
	if not Session.has_character():
		return
	var p := _find_player()
	if p == null or not is_instance_valid(p):
		return
	var active: Dictionary = Session.character.get("active_quests", {})
	if active.is_empty():
		return
	var player_v2 := Vector2(p.global_position.x, p.global_position.z)

	for qid_key in active.keys():
		var qid := str(qid_key)
		var q := _quest_data(qid)
		if not _is_location_quest(qid, q):
			continue
		var pos_val = q.get("target_pos", null)
		if not (pos_val is Vector2):
			continue
		var target_v2 := pos_val as Vector2
		var radius := float(q.get("visit_radius", LOCATION_VISIT_RADIUS))
		var dist := player_v2.distance_to(target_v2)
		var lock_key := "%s:%d" % [qid, int(active[qid_key].get("progress", 0))]
		if dist <= radius and not _visited_quest_locks.has(lock_key):
			_visited_quest_locks[lock_key] = true
			report_progress(qid, 1)


func _is_already_known(qid: String, active: Dictionary, done: Array) -> bool:
	if active.has(qid) or done.has(qid):
		return true
	var q_title := str(_quest_data(qid).get("title", "")).strip_edges().to_lower()
	if q_title.is_empty():
		return false
	for active_id in active.keys():
		var active_title := str(_quest_data(str(active_id)).get("title", "")).strip_edges().to_lower()
		if active_title == q_title:
			return true
	for done_id in done:
		var done_title := str(_quest_data(str(done_id)).get("title", "")).strip_edges().to_lower()
		if done_title == q_title:
			return true
	return false


func _all_quest_ids(character: Dictionary) -> Array:
	var ids: Array = []
	for qid in EXTRA_QUESTS.keys():
		var k := str(qid)
		if not ids.has(k):
			ids.append(k)
	for qid in QuestTracker.available(character):
		var k := str(qid)
		if not ids.has(k):
			ids.append(k)
	for qid in character.get("active_quests", {}).keys():
		var k := str(qid)
		if not ids.has(k):
			ids.append(k)
	for qid in character.get("completed_quests", []):
		var k := str(qid)
		if not ids.has(k):
			ids.append(k)
	return ids


func _distance_text_for_quest(quest: Dictionary) -> String:
	var p := _find_player()
	if p == null or not quest.has("target_pos"):
		return ""
	var target_v2 := quest["target_pos"] as Vector2
	var player_v2 := Vector2(p.global_position.x, p.global_position.z)
	var dist := player_v2.distance_to(target_v2)
	return "%.0f m" % dist


func refresh() -> void:
	refresh_hud_tracker()
	_sync_world_tracker_visibility()
	clear_children(_list)
	var character := Session.character
	if character.is_empty():
		_message.text = "No character loaded."
		return

	var active: Dictionary = character.get("active_quests", {})
	var done: Array = character.get("completed_quests", [])
	var available: Array = []
	var seen_titles: Dictionary = {}
	for qid in _all_quest_ids(character):
		if _is_already_known(qid, active, done):
			continue
		var title_key := str(_quest_data(qid).get("title", qid)).strip_edges().to_lower()
		if seen_titles.has(title_key):
			continue
		seen_titles[title_key] = true
		available.append(qid)

	if not _tracked_quest_id.is_empty() and not active.has(_tracked_quest_id):
		var session_tracked := str(Session.get_meta("tracked_quest_id", ""))
		if session_tracked != _tracked_quest_id:
			_tracked_quest_id = ""
	if _tracked_quest_id.is_empty() and not active.is_empty():
		_tracked_quest_id = str(active.keys()[0])
		Session.set_meta("tracked_quest_id", _tracked_quest_id)

	if active.is_empty() and done.is_empty() and available.is_empty():
		_message.text = "No quests yet."
		return
	_message.text = ""

	if not active.is_empty():
		_list.add_child(_section("Active"))
		for quest_id in active:
			var qid := str(quest_id)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var card := _quest_card(qid, int(active[quest_id].get("progress", 0)), true)
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(card)
			var track_btn := Button.new()
			var is_tracked := _tracked_quest_id == qid
			track_btn.text = "Tracking ✓" if is_tracked else "Track on Map"
			track_btn.custom_minimum_size = Vector2(164, 48)
			track_btn.add_theme_font_size_override("font_size", 18)
			if is_tracked:
				track_btn.add_theme_color_override("font_color", TSMTheme.OK)
			track_btn.pressed.connect(_on_track.bind(qid))
			row.add_child(track_btn)
			_list.add_child(row)

	if not available.is_empty():
		_list.add_child(_section("Available"))
		for quest_id in available:
			var qid := str(quest_id)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var card := _quest_card(qid, 0, false)
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(card)
			var track_btn := Button.new()
			var is_tracked := _tracked_quest_id == qid
			track_btn.text = "Tracking ✓" if is_tracked else "Track on Map"
			track_btn.custom_minimum_size = Vector2(164, 48)
			track_btn.add_theme_font_size_override("font_size", 18)
			if is_tracked:
				track_btn.add_theme_color_override("font_color", TSMTheme.OK)
			track_btn.pressed.connect(_on_track.bind(qid))
			row.add_child(track_btn)
			var accept := Button.new()
			accept.text = "Accept"
			accept.custom_minimum_size = Vector2(136, 48)
			accept.add_theme_font_size_override("font_size", 19)
			accept.pressed.connect(_on_accept.bind(qid))
			row.add_child(accept)
			_list.add_child(row)

	if not done.is_empty():
		_list.add_child(_section("Completed"))
		for quest_id in done:
			var label := Label.new()
			label.text = "Done:  %s" % _quest_data(str(quest_id)).get("title", str(quest_id))
			label.add_theme_font_size_override("font_size", 21)
			label.add_theme_color_override("font_color", TSMTheme.MUTED)
			_list.add_child(label)


func _section(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", TSMTheme.ACCENT)
	return label


func _quest_card(quest_id: String, progress: int, is_active: bool) -> Control:
	var quest := _quest_data(quest_id)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var title := Label.new()
	title.text = str(quest.get("title", quest_id))
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", TSMTheme.rarity_color(str(quest.get("type", "side"))))
	box.add_child(title)
	var desc := Label.new()
	desc.text = str(quest.get("description", quest.get("desc", "")))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 18)
	desc.add_theme_color_override("font_color", TSMTheme.MUTED)
	box.add_child(desc)
	var loc := str(quest.get("location_label", ""))
	var dist_str := _distance_text_for_quest(quest)
	if not loc.is_empty():
		var loc_label := Label.new()
		loc_label.text = "Location: %s (%s)" % [loc, dist_str] if not dist_str.is_empty() else "Location: %s" % loc
		loc_label.add_theme_font_size_override("font_size", 17)
		loc_label.add_theme_color_override("font_color", TSMTheme.ACCENT)
		box.add_child(loc_label)
	var required := int(quest.get("required", 1))
	if is_active:
		var status := Label.new()
		status.text = "Progress: %d / %d" % [mini(progress, required), required]
		status.add_theme_font_size_override("font_size", 19)
		status.add_theme_color_override("font_color", TSMTheme.OK if progress >= required else TSMTheme.TEXT)
		box.add_child(status)
	return box


func _on_track(quest_id: String) -> void:
	if _tracked_quest_id == quest_id:
		_tracked_quest_id = ""
		Session.set_meta("tracked_quest_id", "")
		if _message != null and is_instance_valid(_message):
			_message.text = "Stopped tracking quest."
			_message.add_theme_color_override("font_color", TSMTheme.MUTED)
		quest_tracked.emit("", {})
		refresh()
		return

	_tracked_quest_id = quest_id
	Session.set_meta("tracked_quest_id", quest_id)
	var quest := _quest_data(quest_id)
	var loc := str(quest.get("location_label", quest.get("title", quest_id)))
	if _message != null and is_instance_valid(_message):
		_message.text = "Tracking on map: %s" % loc
		_message.add_theme_color_override("font_color", TSMTheme.OK)
	quest_tracked.emit(quest_id, quest)
	refresh()


func _on_accept(quest_id: String) -> void:
	var result := QuestTracker.accept(Session.character, quest_id)
	if not result["ok"] and str(result.get("error", "")) == "UNKNOWN_QUEST" and EXTRA_QUESTS.has(quest_id):
		var active: Dictionary = Session.character.get("active_quests", {}).duplicate(true)
		var done: Array = Session.character.get("completed_quests", [])
		if not done.has(quest_id) and not active.has(quest_id):
			active[quest_id] = {"progress": 0}
		result = {"ok": true, "active_quests": active}
	if not result["ok"]:
		_message.text = str(result.get("message", "Could not accept quest."))
		_message.add_theme_color_override("font_color", TSMTheme.ERROR)
		return
	_tracked_quest_id = quest_id
	Session.set_meta("tracked_quest_id", quest_id)
	_message.text = ""
	Session.set_quests(result["active_quests"], Session.character.get("completed_quests", []))
	quest_tracked.emit(quest_id, _quest_data(quest_id))
	refresh()


## Records quest progress (called by gameplay: kill counters, item turns-in).
## Completes the quest and grants rewards when the target is reached.
func report_progress(quest_id: String, amount: int = 1) -> void:
	var q_def := _quest_data(quest_id)
	var required := int(q_def.get("required", 1))
	var result := QuestTracker.progress(Session.character, quest_id, amount)
	if not result["ok"] and str(result.get("error", "")) == "NOT_ACTIVE":
		return
	if not result["ok"] and EXTRA_QUESTS.has(quest_id):
		var active: Dictionary = Session.character.get("active_quests", {}).duplicate(true)
		if not active.has(quest_id):
			return
		var next_prog := int(active[quest_id].get("progress", 0)) + maxi(0, amount)
		active[quest_id]["progress"] = next_prog
		result = {
			"ok": true,
			"active_quests": active,
			"progress": next_prog,
			"required": required,
			"completed": next_prog >= required and required > 0,
		}
	if not result["ok"]:
		return
	var is_done: bool = result.get("completed", false) or (int(result.get("progress", 0)) >= required and required > 0)
	if is_done:
		var done := QuestTracker.complete(Session.character, quest_id)
		var final_active: Dictionary = done.get("active_quests", {}).duplicate(true)
		var final_done: Array = (done.get("completed_quests", []) as Array).duplicate()
		if final_active.has(quest_id):
			final_active.erase(quest_id)
		if not final_done.has(quest_id):
			final_done.append(quest_id)
		Session.set_quests(final_active, final_done)
		var reward_bundle := q_def.duplicate(true)
		reward_bundle.merge(done, true)
		_grant_rewards(reward_bundle)
		if _tracked_quest_id == quest_id:
			_tracked_quest_id = ""
			Session.set_meta("tracked_quest_id", "")
			quest_tracked.emit("", {})
	else:
		Session.set_quests(result["active_quests"], Session.character.get("completed_quests", []))
	refresh()


func _grant_rewards(done: Dictionary) -> void:
	for item_id in done.get("reward_items", []):
		Session.add_item(str(item_id), 1)
	if int(done.get("reward_exp", 0)) > 0:
		Session.grant_exp(int(done["reward_exp"]))
	if int(done.get("reward_gold", 0)) > 0:
		Session.grant_rewards(0, int(done["reward_gold"]))
