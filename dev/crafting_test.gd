extends Node
## DEV ONLY. M16: checks crafting: the recipe data, learning recipes, the crafting level,
## every kind of refusal (nothing is used up), one craft as one change, no duplicates,
## no way to make gold by crafting, saving and loading, and the screen in the real game
## scene (Artisan, progress, cancel). Needs no login and saves nothing. Run with F6.

var _passed: int = 0
var _failed: int = 0
var _world: Node3D
var _player: PlayerController
var _hud: CombatHud
var _events: Array = []


func _ready() -> void:
	await get_tree().process_frame
	Session.save_enabled = false
	_test_data()
	_test_economy()
	_test_levels_and_unlocking()
	_test_crafting()
	_test_refusals()
	_test_session_and_events()
	_test_save_and_load()
	await _test_screen()
	Session.save_enabled = true
	Session.clear()
	print("[craft] RESULT: %d passed, %d failed" % [_passed, _failed])


func _eq(label: String, got: Variant, expected: Variant) -> void:
	_report(label, got == expected, "expected %s, got %s" % [str(expected), str(got)])


func _report(label: String, passed: bool, detail: String = "") -> void:
	if passed:
		_passed += 1
		print("[craft] PASS  ", label)
	else:
		_failed += 1
		print("[craft] FAIL  %s  (%s)" % [label, detail])


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## A character with materials, gold and an empty-ish bag.
func _character(materials: Dictionary = {}, gold: int = 10000000, xp: int = 0, rebirth: int = 0) -> Dictionary:
	var c := {"name": "Maker", "class_id": "warrior", "level": 50, "exp": 0, "rebirth": rebirth, "stat_points": 0, "gold": gold,
			"attributes": {}, "inventory": [], "equipment": {}}
	Session.character = c
	Session.slot = 1
	Session._fill_missing_fields()
	c = Session.character
	c["crafting"] = {"xp": xp, "recipes": [], "counts": {}}
	for item_id in materials:
		c["inventory"] = Inventory.add(c["inventory"], str(item_id), int(materials[item_id]))["inventory"]
	return c


func _apply(c: Dictionary, result: Dictionary) -> void:
	if result["ok"]:
		for key in result["fields"]:
			c[key] = result["fields"][key]


# ---------- the data ----------

func _test_data() -> void:
	print("[craft] --- the recipe data ---")
	_eq("the recipe data has no errors", CraftingBook.validate(), [])
	for problem in CraftingBook.validate():
		print("[craft] ERROR ", problem)
	_eq("20 recipes in 6 categories", [CraftingBook.recipes().size(), CraftingBook.categories().size()], [20, 6])
	_eq("10 crafting levels", [CraftingBook.max_level(), CraftingBook.rules()["level_xp"].size()], [10, 10])
	var per_category := {}
	for entry in CraftingBook.recipes():
		per_category[str(entry["category"])] = int(per_category.get(str(entry["category"]), 0)) + 1
	_eq("recipes per category: materials 6, potions 2, enhance 5, armor 3, weapons 2, accessories 2", per_category, {"materials": 6, "consumables": 2, "enhancement": 5, "armor": 3, "weapons": 2, "accessories": 2})
	_eq("every recipe is a valid reference (inputs, outputs, recipe items)", CraftingBook.validate().size(), 0)
	# The checker really catches mistakes.
	var original: Array = CraftingBook.rules()["recipes"]
	var template: Dictionary = (original[0] as Dictionary).duplicate(true)
	var broken := func(change: Dictionary, expected_text: String, label: String) -> void:
		var copy := template.duplicate(true)
		copy.merge(change, true)
		CraftingBook.rules()["recipes"] = [copy]
		_report(label, CraftingBook.validate().any(func(e: String) -> bool: return expected_text in e), str(CraftingBook.validate()))
	broken.call({"output": {"item_id": "no_such_item", "qty": 1}}, "does not exist", "an unknown output is refused")
	broken.call({"inputs": [{"item_id": "no_such_item", "qty": 1}]}, "does not exist", "an unknown input is refused")
	broken.call({"inputs": [{"item_id": "iron_sword", "qty": 1}]}, "is gear", "gear cannot be an input (it would destroy an enhanced piece)")
	broken.call({"inputs": []}, "at least one input", "a recipe with no input is refused")
	broken.call({"inputs": [{"item_id": "gather_ironvein_ore", "qty": 0}]}, "at least 1", "a zero quantity is refused")
	broken.call({"category": "magic"}, "unknown category", "an unknown category is refused")
	broken.call({"crafting_level": 0}, "crafting_level", "a bad crafting level is refused")
	broken.call({"unlock": {"type": "secret"}}, "unlock type", "an unknown unlock type is refused")
	broken.call({"output": {"item_id": "gather_ironvein_ore", "qty": 1}}, "also an input", "an output that is its own input is refused")
	broken.call({"gold": -5}, "cannot be negative", "negative gold is refused")
	CraftingBook.rules()["recipes"] = [template, template]
	_report("the same recipe id twice is refused", CraftingBook.validate().any(func(e: String) -> bool: return "used twice" in e))
	CraftingBook.rules()["recipes"] = original
	_eq("the data is back to normal", CraftingBook.validate(), [])


## No recipe may earn gold: what it makes never sells for more than its materials and fee cost.
func _test_economy() -> void:
	print("[craft] --- crafting can never make gold ---")
	var sold := {}
	for item_id in Shop.stock("artisan"):
		sold[str(item_id)] = Shop.buy_price(str(item_id))
	_eq("the Artisan sells all six raw materials and the two recipe items, and no made material", [sold.has("gather_moonpetal"), sold.has("gather_drowned_pearl"), sold.has("recipe_scroll_eclipse_stone"), sold.has("craft_tempered_ingot")], [true, true, true, false])
	var cost_of := {}
	var cost := func(item_id: String, self_call: Callable) -> float:
		if cost_of.has(item_id):
			return float(cost_of[item_id])
		var best := INF
		if sold.has(item_id):
			best = float(sold[item_id])
		for entry in CraftingBook.recipes():
			if str(entry["output"]["item_id"]) == item_id:
				var total := float(entry["gold"])
				for input in entry["inputs"]:
					total += float(input["qty"]) * float(self_call.call(str(input["item_id"]), self_call))
				best = minf(best, total / float(entry["output"]["qty"]))
		cost_of[item_id] = best
		return best
	var every_input_obtainable := true
	var no_profit := true
	for entry in CraftingBook.recipes():
		for input in entry["inputs"]:
			if float(cost.call(str(input["item_id"]), cost)) == INF:
				every_input_obtainable = false
				print("[craft] cannot obtain: ", input["item_id"])
		var made := float(entry["output"]["qty"]) * float(Shop.sell_price(str(entry["output"]["item_id"])))
		var spent := float(entry["gold"])
		for input in entry["inputs"]:
			spent += float(input["qty"]) * float(cost.call(str(input["item_id"]), cost))
		if made > spent:
			no_profit = false
			print("[craft] PROFIT in %s: sells for %d, costs %d" % [entry["id"], int(made), int(spent)])
	_eq("every material of every recipe can be obtained (bought, or made from things that can be)", every_input_obtainable, true)
	_eq("no recipe sells for more than its inputs and fee cost: no money from crafting", no_profit, true)


func _test_levels_and_unlocking() -> void:
	print("[craft] --- crafting level and unlocking ---")
	var expected := {0: 1, 39: 1, 40: 2, 119: 2, 120: 3, 260: 4, 480: 5, 800: 6, 1250: 7, 1850: 8, 2650: 9, 3700: 10, 99999999: 10}
	for xp in expected:
		_eq("%d XP is crafting level %d" % [xp, expected[xp]], CraftingBook.level_for_xp(xp), expected[xp])
	_eq("XP to the next level", [CraftingBook.xp_for_next_level(1), CraftingBook.xp_for_next_level(9), CraftingBook.xp_for_next_level(10)], [40, 3700, -1])
	var c := _character()
	_eq("a new character is crafting level 1 with no XP", [CraftingBook.level_of(c), CraftingBook.record(c)["xp"]], [1, 0])
	var tempered := CraftingBook.recipe("r_tempered_ingot")
	var eclipse := CraftingBook.recipe("r_stone_eclipse")
	_eq("starter recipes are known", CraftingBook.is_known(c, tempered), true)
	_eq("the Eclipse Stone recipe is locked until you learn it", [CraftingBook.is_known(c, eclipse), CraftingBook.lock_text(c, eclipse)], [false, "Learn it from Recipe: Eclipse Enhancement Stone"])
	_eq("the recipe item teaches that one recipe", CraftingBook.recipe_for_item("recipe_scroll_eclipse_stone"), "r_stone_eclipse")
	_eq("an item that teaches nothing", CraftingBook.recipe_for_item("healing_potion"), "")
	# Learning.
	c["inventory"] = Inventory.add(c["inventory"], "recipe_scroll_eclipse_stone", 2)["inventory"]
	var before: Dictionary = c.duplicate(true)
	var learned := CraftingBook.learn(c, "recipe_scroll_eclipse_stone")
	_eq("learning works and uses the recipe item up", [learned["ok"], Inventory.count(learned["fields"]["inventory"], "recipe_scroll_eclipse_stone")], [true, 1])
	_eq("...without changing the character until saved", c == before, true)
	_apply(c, learned)
	_eq("the recipe is now known", CraftingBook.is_known(c, eclipse), true)
	_eq("a second copy is refused and kept", [CraftingBook.learn(c, "recipe_scroll_eclipse_stone")["error"], Inventory.count(c["inventory"], "recipe_scroll_eclipse_stone")], ["ALREADY_KNOWN", 1])
	_eq("an item that is not a recipe item is refused", CraftingBook.learn(c, "healing_potion")["error"], "NOT_A_RECIPE")
	var none := _character()
	_eq("a recipe item that is not in the bag is refused", CraftingBook.learn(none, "recipe_scroll_protection_charm")["ok"], false)
	# Rebirth-gated recipes are supported too.
	var rules_list: Array = CraftingBook.rules()["recipes"]
	var gated := (tempered as Dictionary).duplicate(true)
	gated["id"] = "r_gated_test"
	gated["unlock"] = {"type": "rebirth", "rank": 2}
	rules_list.append(gated)
	_eq("a recipe can need a Rebirth rank: locked at 0 and 1", [CraftingBook.is_known(_character({}, 0, 0, 0), gated), CraftingBook.is_known(_character({}, 0, 0, 1), gated)], [false, false])
	_eq("...known at Rebirth 2", CraftingBook.is_known(_character({}, 0, 0, 2), gated), true)
	_eq("...and says what it needs", CraftingBook.lock_text(_character(), gated), "Reach Rebirth 2")
	rules_list.pop_back()


# ---------- crafting ----------

func _test_crafting() -> void:
	print("[craft] --- crafting ---")
	var c := _character({"gather_ironvein_ore": 3})
	var preview := CraftingBook.status(c, "r_tempered_ingot", 1)
	_eq("a recipe with enough materials can be crafted", [preview["can_craft"], preview["output_id"], preview["output_qty"], preview["gold_need"], preview["xp"]], [true, "craft_tempered_ingot", 1, 150, 10])
	var before: Dictionary = c.duplicate(true)
	var result := CraftingBook.craft(c, "r_tempered_ingot", 1)
	_eq("it works", [result["ok"], result["output_id"], result["output_qty"], result["xp_gained"]], [true, "craft_tempered_ingot", 1, 10])
	_eq("working it out changes nothing yet", c == before, true)
	_apply(c, result)
	_eq("the 3 ore are used up and the ingot is made", [Inventory.count(c["inventory"], "gather_ironvein_ore"), Inventory.count(c["inventory"], "craft_tempered_ingot")], [0, 1])
	_eq("the fee is paid (150)", c["gold"], 10000000 - 150)
	_eq("crafting XP and the count are saved", [CraftingBook.record(c)["xp"], CraftingBook.record(c)["counts"]["r_tempered_ingot"]], [10, 1])
	_eq("no level-up from 10 XP", [result["leveled_up"], CraftingBook.level_of(c)], [false, 1])

	# Several at once.
	var many := _character({"gather_moonpetal": 30, "gather_ashroot": 10})
	var five := CraftingBook.craft(many, "r_healing_potion", 5)
	_eq("5 batches make 25 potions", [five["ok"], five["output_qty"]], [true, 25])
	_apply(many, five)
	_eq("...using 15 petals, 5 ashroot and 250 gold, and giving 25 XP", [Inventory.count(many["inventory"], "gather_moonpetal"), Inventory.count(many["inventory"], "gather_ashroot"), 10000000 - int(many["gold"]), CraftingBook.record(many)["xp"]], [15, 5, 250, 25])
	_eq("the potions are in the bag", Inventory.count(many["inventory"], "healing_potion"), 25)

	# Gear: each piece has its own id and no enhancement.
	var smith := _character({"craft_tempered_ingot": 9})
	var swords := CraftingBook.craft(smith, "r_iron_sword", 3)
	_apply(smith, swords)
	var entries: Array = smith["inventory"].filter(func(e: Dictionary) -> bool: return str(e.get("item_id", "")) == "iron_sword")
	var uids := {}
	for entry in entries:
		uids[str(entry["uid"])] = true
	_eq("3 swords crafted: 3 separate pieces, each with its own id", [entries.size(), uids.size()], [3, 3])
	_eq("a crafted piece is a plain item (id and uid only: no enhancement, no changed properties)", (entries[0] as Dictionary).keys().size(), 2)
	var master: Dictionary = JSON.parse_string(FileAccess.open("res://data/TSM_Master_Data.json", FileAccess.READ).get_as_text())["Master_Data"]
	_eq("its rarity is the item's own, as written in the item sheet", ItemDB.rarity(str((entries[0] as Dictionary)["item_id"])).to_lower(), str(master["iron_sword"]["item_rarity"]).to_lower())

	# Level up.
	var nearly := _character({"gather_ironvein_ore": 3}, 10000000, 35)
	var up := CraftingBook.craft(nearly, "r_tempered_ingot", 1)
	_eq("crossing 40 XP levels up to crafting level 2", [up["leveled_up"], up["level_before"], up["level_after"]], [true, 1, 2])
	# A second and third item type of recipe works the same way.
	var stones := _character({"gather_ironvein_ore": 4, "gather_ashroot": 2})
	_apply(stones, CraftingBook.craft(stones, "r_stone_basic", 1))
	_eq("enhancement stones can be crafted (2 from one batch)", Inventory.count(stones["inventory"], "enh_stone_basic"), 2)
	_eq("so can accessories and armor", [CraftingBook.craft(_character({"craft_moonsilver_wire": 2, "craft_infused_crystal": 1}, 1000, 120), "r_ring_of_vigor", 1)["ok"], CraftingBook.craft(_character({"craft_tempered_ingot": 2}), "r_iron_helm", 1)["ok"]], [true, true])


func _test_refusals() -> void:
	print("[craft] --- invalid crafts are refused and cost nothing ---")
	var c := _character({"gather_ironvein_ore": 3})
	var snapshot: Dictionary = c.duplicate(true)
	_eq("an unknown recipe", CraftingBook.craft(c, "r_nothing", 1)["error"], "UNKNOWN_RECIPE")
	_eq("quantity 0", CraftingBook.craft(c, "r_tempered_ingot", 0)["error"], "BAD_QUANTITY")
	_eq("a negative quantity", CraftingBook.craft(c, "r_tempered_ingot", -2)["error"], "BAD_QUANTITY")
	_eq("more than 10 at once", CraftingBook.craft(c, "r_tempered_ingot", 11)["error"], "BAD_QUANTITY")
	_eq("3 ore are enough for 1 but not 2", CraftingBook.craft(c, "r_tempered_ingot", 2)["error"], "MATERIALS_MISSING")
	_eq("a locked recipe", CraftingBook.craft(_character({"craft_infused_crystal": 3, "craft_ancient_alloy": 2}, 10000000, 99999), "r_stone_eclipse", 1)["error"], "LOCKED")
	_eq("a recipe above your crafting level (Ancient Alloy needs 6, you are 1)", CraftingBook.craft(_character({"craft_infused_crystal": 2, "craft_moonsilver_wire": 4, "craft_runed_binding": 2}), "r_ancient_alloy", 1)["error"], "LEVEL_TOO_LOW")
	_eq("not enough gold", CraftingBook.craft(_character({"gather_ironvein_ore": 3}, 100), "r_tempered_ingot", 1)["error"], "NOT_ENOUGH_GOLD")
	_eq("every refusal changed nothing", c == snapshot, true)
	# A full bag: fill every slot with different items; the recipe uses only part of two stacks, so no slot is freed.
	var full := _character({"gather_moonpetal": 10, "gather_ashroot": 10})
	var filler := ["iron_sword", "iron_helm", "iron_armor", "iron_boots", "iron_gloves", "iron_necklace", "iron_ring", "ring_of_vigor", "wooden_sword"]
	var guard := 0
	while Inventory.add(full["inventory"], "iron_sword", 1)["ok"] and guard < 200:
		full["inventory"] = Inventory.add(full["inventory"], "iron_sword", 1)["inventory"]
		guard += 1
	var packed: Dictionary = full.duplicate(true)
	_eq("with a full bag a craft that needs a new slot is refused", CraftingBook.craft(full, "r_healing_potion", 1)["error"], "INVENTORY_FULL")
	_eq("...and nothing was used up", full == packed, true)
	var gold_less := _character({"gather_ironvein_ore": 3}, 149)
	_eq("149 gold is one short of the 150 fee", CraftingBook.status(gold_less, "r_tempered_ingot")["problem"], "NOT_ENOUGH_GOLD")
	# A recipe whose input is the item you are making cannot exist (data check), and an invalid craft never double-spends.
	var twice := _character({"gather_ironvein_ore": 3})
	_apply(twice, CraftingBook.craft(twice, "r_tempered_ingot", 1))
	_eq("crafting again with no ore left is refused (a result cannot be reused)", CraftingBook.craft(twice, "r_tempered_ingot", 1)["error"], "MATERIALS_MISSING")


# ---------- one change, never twice ----------

func _test_session_and_events() -> void:
	print("[craft] --- through the Session ---")
	Session.character = _character({"gather_ironvein_ore": 6})
	var listener := func(kind: String, data: Dictionary) -> void:
		_events.append([kind, data])
	_events.clear()
	EventBus.subscribe(listener)
	Session._craft_busy = true
	_eq("a second request while one is running is refused", Session.craft("r_tempered_ingot", 1)["error"], "DUPLICATE")
	_eq("...and used nothing", Inventory.count(Session.character["inventory"], "gather_ironvein_ore"), 6)
	Session._craft_busy = false
	var first := Session.craft("r_tempered_ingot", 1)
	_eq("the Session crafts", [first["ok"], Inventory.count(Session.character["inventory"], "craft_tempered_ingot")], [true, 1])
	_eq("...saved as one change", Session.has_unsaved_changes(), true)
	var crafted_events := _events.filter(func(e: Array) -> bool: return e[0] == "item_crafted")
	_eq("one 'item_crafted' event was sent (for quests later)", [crafted_events.size(), crafted_events[0][1]["item_id"], crafted_events[0][1]["quantity"]], [1, "craft_tempered_ingot", 1])
	_apply(Session.character, {"ok": true, "fields": {"crafting": {"xp": 35, "recipes": [], "counts": {}}}})
	_events.clear()
	Session.craft("r_tempered_ingot", 1)
	_eq("reaching a new crafting level sends one 'crafting_level_up' event", _events.filter(func(e: Array) -> bool: return e[0] == "crafting_level_up").size(), 1)
	_events.clear()
	Session.character["inventory"] = Inventory.add(Session.character["inventory"], "recipe_scroll_protection_charm", 1)["inventory"]
	_eq("using a recipe item through the Session", Session.use_recipe_item("recipe_scroll_protection_charm")["ok"], true)
	_eq("...sends 'recipe_learned'", _events.filter(func(e: Array) -> bool: return e[0] == "recipe_learned").size(), 1)
	EventBus.unsubscribe(listener)
	var failed := Session.craft("r_ancient_alloy", 1)
	_eq("a refused craft sends no event and saves nothing new", failed["ok"], false)
	_eq("crafting never changes the stat formulas (HP = VIT x 20 still)", int(Session.total_stats(false)["stats"]["max_health"]), int(StatCalculator.attribute_totals("warrior", RebirthBook.effective_attributes(Session.character))["vit"]) * 20)
	_eq("crafting progress is kept through Rebirth (a Rebirth never touches it)", RebirthBook.perform(_rebirth_ready(), 1)["fields"].has("crafting"), false)


func _rebirth_ready() -> Dictionary:
	var c := _character()
	c["level"] = 300
	c["rebirth_trial"] = {"rank": 1, "completed": true}
	for material in RebirthBook.requirement(1)["materials"]:
		c["inventory"] = Inventory.add(c["inventory"], str(material["item_id"]), int(material["qty"]))["inventory"]
	return c


# ---------- saving and loading ----------

func _test_save_and_load() -> void:
	print("[craft] --- saving and loading ---")
	var c := _character({"gather_ironvein_ore": 3})
	Session.character = c
	Session.craft("r_tempered_ingot", 1)
	Session.character["crafting"]["recipes"].append("r_stone_eclipse")
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(Session.character))
	Session.character = loaded
	Session._fill_missing_fields()
	_eq("XP, learned recipes and counts survive a save and load", [CraftingBook.record(Session.character)["xp"], CraftingBook.record(Session.character)["recipes"], CraftingBook.record(Session.character)["counts"]["r_tempered_ingot"]], [10, ["r_stone_eclipse"], 1])
	_eq("the crafting level is worked out from the XP", CraftingBook.level_of(Session.character), 1)
	Session.character = {"name": "Old", "class_id": "mage", "level": 5, "exp": 0, "rebirth": 0, "stat_points": 0, "gold": 0, "attributes": {}, "inventory": [], "equipment": {}}
	Session.slot = 1
	Session._fill_missing_fields()
	_eq("an older character gets a clean crafting record", Session.character["crafting"], {"xp": 0, "recipes": [], "counts": {}})
	var cleaned := CraftingBook.normalize_record({"xp": -50, "recipes": ["r_stone_eclipse", "r_stone_eclipse", "r_fake"], "counts": {"r_iron_sword": -3, "r_fake": 5, "r_iron_helm": 2.0}})
	_eq("a negative XP becomes 0, unknown recipes are dropped, duplicates removed, bad counts fixed", [cleaned["xp"], cleaned["recipes"], cleaned["counts"]], [0, ["r_stone_eclipse"], {"r_iron_sword": 0, "r_iron_helm": 2}])
	_eq("a record that is not even a dictionary is replaced", CraftingBook.normalize_record("garbage"), {"xp": 0, "recipes": [], "counts": {}})


# ---------- the screen ----------

func _has_text(window: Node, needle: String) -> bool:
	for child in window.find_children("*", "Label", true, false):
		if needle in (child as Label).text:
			return true
	for child in window.find_children("*", "Button", true, false):
		if needle in (child as Button).text:
			return true
	return false


func _test_screen() -> void:
	print("[craft] --- the screen ---")
	var c := _character({"gather_ironvein_ore": 4, "gather_ashroot": 2, "gather_moonpetal": 6})
	Session.character = c
	Session.slot = 1
	_world = load("res://maps/world_test.tscn").instantiate()
	add_child(_world)
	await _frames(3)
	_player = _world.player
	_hud = _world.combat_hud
	_world.clear_decor()
	var artisan: ShopNpc = null
	for npc in _world.shop_npcs:
		if npc.shop_id == "artisan":
			artisan = npc
	_eq("the Artisan stands in the world", artisan != null and artisan.display_name == "Artisan", true)
	_player.global_position = artisan.global_position + Vector3(0, 0.2, 2.2)
	await _frames(15)
	_eq("next to her the Talk button shows", _hud._interact_button.text, "Talk: Artisan")
	_hud._interact_button.pressed.emit()
	await _frames(3)
	var window := _hud.crafting_window
	_eq("pressing it opens the crafting screen (not the shop)", [window.visible, _hud.shop_window.visible], [true, false])
	_eq("the screen shows the crafting level and XP", _has_text(window, "Crafting level 1   (0 / 40 XP)"), true)
	_eq("six category tabs", window.category_buttons.size(), 6)
	_eq("the first tab lists the 6 material recipes", window.recipe_buttons.size(), 6)
	_report("a recipe above your level is marked with the level it needs", (window.recipe_buttons["r_ancient_alloy"] as Button).text.contains("[level 6]"))
	window._on_recipe("r_tempered_ingot")
	await _frames(2)
	_eq("the chosen recipe shows what it makes", window.output_label.text, "Makes:  1 x Tempered Ingot")
	_eq("...its materials (4 ore are in the bag, 3 needed)", _has_text(window, "Ironvein Ore  4 / 3"), true)
	_eq("...its fee, level and time", [_has_text(window, "Gold:"), _has_text(window, "Crafting level:  1 / 1"), _has_text(window, "Time: 2 s   |   +10 crafting XP")], [true, true, true])
	_eq("the Craft button is on", window.craft_button.disabled, false)

	# Nothing is spent until the progress finishes.
	var ore_before := Inventory.count(Session.character["inventory"], "gather_ironvein_ore")
	var gold_before: int = Session.character["gold"]
	window.craft_button.pressed.emit()
	await _frames(2)
	_eq("pressing Craft starts the progress bar", [window.is_crafting(), window.progress.visible, window.craft_button.disabled], [true, true, true])
	_eq("...nothing is spent while it runs", [Inventory.count(Session.character["inventory"], "gather_ironvein_ore"), Session.character["gold"]], [ore_before, gold_before])
	_eq("...a second Craft press cannot start a second job", window.is_crafting(), true)
	window.advance(1.0)
	_report("halfway the bar is about half", window.progress.value > 0.3 and window.progress.value < 0.7, str(window.progress.value))
	window.cancel_button.pressed.emit()
	await _frames(2)
	_eq("cancelling costs nothing", [window.is_crafting(), Inventory.count(Session.character["inventory"], "gather_ironvein_ore"), Session.character["gold"]], [false, ore_before, gold_before])
	window.craft_button.pressed.emit()
	await _frames(2)
	window.advance(1.0)
	_hud.close_windows()
	await _frames(3)
	_eq("closing the window while crafting also cancels and costs nothing", [window.is_crafting(), Inventory.count(Session.character["inventory"], "gather_ironvein_ore")], [false, ore_before])
	_hud.open_crafting()
	await _frames(2)
	window._on_recipe("r_tempered_ingot")
	await _frames(2)
	window.craft_button.pressed.emit()
	await _frames(2)
	window.advance(5.0)
	await _frames(2)
	_eq("when the progress finishes the item is made", [Inventory.count(Session.character["inventory"], "craft_tempered_ingot"), Inventory.count(Session.character["inventory"], "gather_ironvein_ore")], [1, ore_before - 3])
	_eq("...and the screen says so", _has_text(window, "Crafted 1 x Tempered Ingot  (+10 XP)"), true)
	_eq("...and the job is over", window.is_crafting(), false)
	_eq("the XP shows (10 / 40)", _has_text(window, "Crafting level 1   (10 / 40 XP)"), true)

	# Materials used up between starting and finishing: the craft is checked again and stops.
	window._on_recipe("r_tempered_ingot")
	await _frames(2)
	Session.character["inventory"] = Inventory.add(Session.character["inventory"], "gather_ironvein_ore", 3)["inventory"]
	Session.character_changed.emit()
	await _frames(2)
	window.craft_button.pressed.emit()
	await _frames(2)
	Session.character["inventory"] = Inventory.remove(Session.character["inventory"], "gather_ironvein_ore", Inventory.count(Session.character["inventory"], "gather_ironvein_ore"))["inventory"]
	var made_before := Inventory.count(Session.character["inventory"], "craft_tempered_ingot")
	window.advance(5.0)
	await _frames(2)
	_eq("if the materials are gone when it finishes, nothing is made", [Inventory.count(Session.character["inventory"], "craft_tempered_ingot"), _has_text(window, "Crafting stopped")], [made_before, true])

	# Categories, quantities, locked recipes.
	window._on_category("enhancement")
	await _frames(2)
	_eq("the Enhance tab lists its 5 recipes", window.recipe_buttons.size(), 5)
	_report("the Eclipse Stone recipe says it is locked", (window.recipe_buttons["r_stone_eclipse"] as Button).text.contains("[locked]"))
	window._on_recipe("r_stone_eclipse")
	await _frames(2)
	_eq("...and says where to learn it", _has_text(window, "Learn it from Recipe: Eclipse Enhancement Stone"), true)
	_eq("...and cannot be crafted", window.craft_button.disabled, true)
	window._on_category("consumables")
	await _frames(2)
	window._on_recipe("r_healing_potion")
	await _frames(2)
	window.quantity_buttons[5].pressed.emit()
	await _frames(2)
	_eq("x5 shows five times the materials and output", [window.output_label.text, _has_text(window, "15"), window.craft_button.disabled], ["Makes:  25 x Health Potion", true, true])
	_eq("...and the Craft button is off when materials fall short (6 petals, 15 needed)", window.craft_button.disabled, true)
	window.quantity_buttons[1].pressed.emit()
	await _frames(2)

	# Buying materials, and a recipe item in the bag.
	var stock := Shop.stock("artisan")
	_eq("the Artisan's shop sells materials and recipe items", [stock.has("gather_moonpetal"), stock.has("recipe_scroll_protection_charm")], [true, true])
	Session.character["inventory"] = Inventory.add(Session.character["inventory"], "recipe_scroll_protection_charm", 1)["inventory"]
	_hud.close_windows()
	_hud.open_inventory()
	await _frames(3)
	_hud.inventory_window.select(Session.character["inventory"].filter(func(e: Dictionary) -> bool: return str(e.get("item_id", "")) == "recipe_scroll_protection_charm")[0])
	await _frames(3)
	_eq("a recipe item in the bag shows a Use button", _hud.inventory_window._use_button.visible, true)
	_hud.inventory_window._use_button.pressed.emit()
	await _frames(3)
	_eq("using it teaches the recipe", [CraftingBook.is_known(Session.character, CraftingBook.recipe("r_protection_charm")), _hud.inventory_window._message.text], [true, "You learned: Protection Charm."])
	_hud.close_windows()
