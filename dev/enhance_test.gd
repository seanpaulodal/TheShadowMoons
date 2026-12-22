extends Node
## DEV ONLY. M15: checks equipment enhancement +1 to +30: the data, the cost and
## chance of every level, success, failure, downgrade, the Protection Charm and the
## Blessing Scroll, validation, that one attempt changes everything together (and never
## twice), the effect on stats and weapon damage, saving and loading, and the screen.
## Needs no login and saves nothing. Run with F6.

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
	_test_every_level()
	_test_failures_and_items()
	_test_validation()
	_test_atomic_and_session()
	_test_stats()
	_test_save_and_load()
	await _test_screen()
	Session.save_enabled = true
	Session.clear()
	print("[enhance] RESULT: %d passed, %d failed" % [_passed, _failed])


func _eq(label: String, got: Variant, expected: Variant) -> void:
	_report(label, got == expected, "expected %s, got %s" % [str(expected), str(got)])


func _report(label: String, passed: bool, detail: String = "") -> void:
	if passed:
		_passed += 1
		print("[enhance] PASS  ", label)
	else:
		_failed += 1
		print("[enhance] FAIL  %s  (%s)" % [label, detail])


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## A warrior with a sword in the bag, plenty of stones and gold.
func _character(level: int = 100, stones: int = 500, gold: int = 100000000) -> Dictionary:
	var c := {"name": "Smith", "class_id": "warrior", "level": level, "exp": 0, "rebirth": 0, "stat_points": 0, "gold": gold,
			"attributes": {}, "inventory": [], "equipment": {}}
	Session.character = c
	Session.slot = 1
	Session._fill_missing_fields()
<<<<<<< HEAD
	c = Session.character
	c["inventory"] = Inventory.add(c["inventory"], "iron_sword", 1)["inventory"]
	if stones > 0:
		for stone in ["enh_stone_basic", "enh_stone_greater", "enh_stone_eclipse"]:
			c["inventory"] = Inventory.add(c["inventory"], stone, stones)["inventory"]
	return c


func _uid(c: Dictionary, item_id: String = "iron_sword") -> String:
	for entry in c["inventory"]:
		if str(entry.get("item_id", "")) == item_id and entry.has("uid"):
=======
	if not (Session.character is Dictionary) or Session.character.is_empty():
		Session.character = c
	c = Session.character
	if not c.has("inventory") or not (c["inventory"] is Array):
		c["inventory"] = []
	if not c.has("equipment") or not (c["equipment"] is Dictionary):
		c["equipment"] = {}
	c["inventory"] = Inventory.add(c["inventory"], "iron_sword", 1).get("inventory", c["inventory"])
	if stones > 0:
		for stone in ["enh_stone_basic", "enh_stone_greater", "enh_stone_eclipse"]:
			c["inventory"] = Inventory.add(c["inventory"], stone, stones).get("inventory", c["inventory"])
	return c


func _inv(c: Dictionary) -> Array:
	var bag: Variant = c.get("inventory", [])
	return bag if bag is Array else []


func _uid(c: Dictionary, item_id: String = "iron_sword") -> String:
	for entry in _inv(c):
		if entry is Dictionary and str(entry.get("item_id", "")) == item_id and entry.has("uid"):
>>>>>>> ab746e924e10ec53321581064fb982950d819202
			return str(entry["uid"])
	return ""


func _apply(c: Dictionary, result: Dictionary) -> void:
<<<<<<< HEAD
	if result["ok"]:
		for key in result["fields"]:
			c[key] = result["fields"][key]


func _level(c: Dictionary, uid: String) -> int:
	return Enhancement.level_of(Enhancement.find(c, uid)["entry"])
=======
	if bool(result.get("ok", false)) and result.get("fields") is Dictionary:
		var fields: Dictionary = result["fields"]
		for key in fields:
			c[key] = fields[key]


func _level(c: Dictionary, uid: String) -> int:
	var found: Variant = Enhancement.find(c, uid)
	if not (found is Dictionary):
		return 0
	var entry: Variant = found.get("entry", {})
	return Enhancement.level_of(entry) if entry is Dictionary else 0
>>>>>>> ab746e924e10ec53321581064fb982950d819202


# ---------- the data ----------

func _test_data() -> void:
	print("[enhance] --- the data ---")
<<<<<<< HEAD
	_eq("the enhancement data has no errors", Enhancement.validate(), [])
	for problem in Enhancement.validate():
		print("[enhance] ERROR ", problem)
	_eq("maximum level 30", Enhancement.max_level(), 30)
	_eq("30 rows, one per level", Enhancement.rules()["levels"].size(), 30)
	_eq("basic stones for +1 to +10, greater for +11 to +20, eclipse for +21 to +30", [Enhancement.step(1)["stone"], Enhancement.step(10)["stone"], Enhancement.step(11)["stone"], Enhancement.step(20)["stone"], Enhancement.step(21)["stone"], Enhancement.step(30)["stone"]],
			["enh_stone_basic", "enh_stone_basic", "enh_stone_greater", "enh_stone_greater", "enh_stone_eclipse", "enh_stone_eclipse"])
	_eq("the first levels cannot fail", [Enhancement.step(1)["success_percent"], Enhancement.step(3)["success_percent"]], [100.0, 100.0])
	_eq("+30 is the hardest", Enhancement.step(30)["success_percent"] <= Enhancement.step(15)["success_percent"], true)
	_eq("gold cost grows with every level", Enhancement.step(30)["gold"] > Enhancement.step(20)["gold"] and Enhancement.step(20)["gold"] > Enhancement.step(10)["gold"] and Enhancement.step(10)["gold"] > Enhancement.step(1)["gold"], true)
	_eq("a failure drops the level only from +21 up (the rest stay)", [Enhancement.step(20)["on_fail"], Enhancement.step(21)["on_fail"]], ["none", "downgrade"])
	_eq("the bonus is 0, 4%, 40%, 100%, 180% at +0, +1, +10, +20, +30", [Enhancement.bonus_percent(0), Enhancement.bonus_percent(1), Enhancement.bonus_percent(10), Enhancement.bonus_percent(20), Enhancement.bonus_percent(30)], [0.0, 4.0, 40.0, 100.0, 180.0])
	_eq("tiers: none, Tempered, Glowing, Radiant, Perfected", [Enhancement.tier(0).get("name", ""), Enhancement.tier(5)["name"], Enhancement.tier(10)["name"], Enhancement.tier(25)["name"], Enhancement.tier(30)["name"]], ["", "Tempered", "Glowing", "Radiant", "Perfected"])
	_eq("a name shows its level", [Enhancement.name_with_level("iron_sword", 0), Enhancement.name_with_level("iron_sword", 7)], ["Iron Sword", "Iron Sword +7"])
	_eq("weapons, armor and accessories can be enhanced", [Enhancement.is_enhanceable("iron_sword"), Enhancement.is_enhanceable("iron_helm"), Enhancement.is_enhanceable("ascended_eternal_ring")], [true, true, true])
	_eq("potions, mounts and materials cannot", [Enhancement.is_enhanceable("healing_potion"), Enhancement.is_enhanceable("rebirth_sigil"), Enhancement.is_enhanceable("enh_stone_basic")], [false, false, false])
	var buyable := Shop.stock("blacksmith")
	_eq("the Blacksmith sells every material, so +30 can be reached", [buyable.has("enh_stone_basic"), buyable.has("enh_stone_greater"), buyable.has("enh_stone_eclipse"), buyable.has("enh_protection_charm"), buyable.has("enh_blessing_scroll")], [true, true, true, true, true])
=======
	var problems: Array = Enhancement.validate()
	_eq("the enhancement data has no errors", problems, [])
	for problem in problems:
		print("[enhance] ERROR ", problem)
	_eq("maximum level 30", Enhancement.max_level(), 30)
	var rules: Dictionary = Enhancement.rules()
	var levels: Variant = rules.get("levels", [])
	_eq("30 rows, one per level", levels.size() if levels is Array else -1, 30)
	_eq("basic stones for +1 to +10, greater for +11 to +20, eclipse for +21 to +30", [Enhancement.step(1).get("stone", ""), Enhancement.step(10).get("stone", ""), Enhancement.step(11).get("stone", ""), Enhancement.step(20).get("stone", ""), Enhancement.step(21).get("stone", ""), Enhancement.step(30).get("stone", "")],
			["enh_stone_basic", "enh_stone_basic", "enh_stone_greater", "enh_stone_greater", "enh_stone_eclipse", "enh_stone_eclipse"])
	_eq("the first levels cannot fail", [Enhancement.step(1).get("success_percent", -1), Enhancement.step(3).get("success_percent", -1)], [100.0, 100.0])
	_eq("+30 is the hardest", float(Enhancement.step(30).get("success_percent", 999.0)) <= float(Enhancement.step(15).get("success_percent", -1.0)), true)
	_eq("gold cost grows with every level", int(Enhancement.step(30).get("gold", 0)) > int(Enhancement.step(20).get("gold", 0)) and int(Enhancement.step(20).get("gold", 0)) > int(Enhancement.step(10).get("gold", 0)) and int(Enhancement.step(10).get("gold", 0)) > int(Enhancement.step(1).get("gold", 0)), true)
	_eq("a failure drops the level only from +21 up (the rest stay)", [Enhancement.step(20).get("on_fail", ""), Enhancement.step(21).get("on_fail", "")], ["none", "downgrade"])
	_eq("the bonus is 0, 4%, 40%, 100%, 180% at +0, +1, +10, +20, +30", [Enhancement.bonus_percent(0), Enhancement.bonus_percent(1), Enhancement.bonus_percent(10), Enhancement.bonus_percent(20), Enhancement.bonus_percent(30)], [0.0, 4.0, 40.0, 100.0, 180.0])
	_eq("tiers: none, Tempered, Glowing, Radiant, Perfected", [Enhancement.tier(0).get("name", ""), Enhancement.tier(5).get("name", ""), Enhancement.tier(10).get("name", ""), Enhancement.tier(25).get("name", ""), Enhancement.tier(30).get("name", "")], ["", "Tempered", "Glowing", "Radiant", "Perfected"])
	_eq("a name shows its level", [Enhancement.name_with_level("iron_sword", 0), Enhancement.name_with_level("iron_sword", 7)], ["Iron Sword", "Iron Sword +7"])
	_eq("weapons, armor and accessories can be enhanced", [Enhancement.is_enhanceable("iron_sword"), Enhancement.is_enhanceable("iron_helm"), Enhancement.is_enhanceable("ascended_eternal_ring")], [true, true, true])
	_eq("potions, mounts and materials cannot", [Enhancement.is_enhanceable("healing_potion"), Enhancement.is_enhanceable("rebirth_sigil"), Enhancement.is_enhanceable("enh_stone_basic")], [false, false, false])
	var buyable: Variant = Shop.stock("blacksmith")
	var has_stock := buyable is Dictionary
	_eq("the Blacksmith sells every material, so +30 can be reached",
			[has_stock and buyable.has("enh_stone_basic"), has_stock and buyable.has("enh_stone_greater"), has_stock and buyable.has("enh_stone_eclipse"), has_stock and buyable.has("enh_protection_charm"), has_stock and buyable.has("enh_blessing_scroll")],
			[true, true, true, true, true])
>>>>>>> ab746e924e10ec53321581064fb982950d819202


# ---------- +1 to +30 ----------

func _test_every_level() -> void:
	print("[enhance] --- every level, +1 to +30 ---")
	var c := _character()
	var uid := _uid(c)
	var gold_total := 0
	var all_right := true
	var steps_ok := true
	for target in range(1, 31):
		var row := Enhancement.step(target)
<<<<<<< HEAD
		var stones_before := Inventory.count(c["inventory"], str(row["stone"]))
		var gold_before: int = c["gold"]
		var result := Enhancement.attempt(c, uid, false, false, 0.0)          # roll 0: always succeeds
		if not result["ok"] or not result["success"] or int(result["level_after"]) != target:
=======
		var bag := _inv(c)
		var stones_before := Inventory.count(bag, str(row.get("stone", "")))
		var gold_before := int(c.get("gold", 0))
		var result := Enhancement.attempt(c, uid, false, false, 0.0)          # roll 0: always succeeds
		if not bool(result.get("ok", false)) or not bool(result.get("success", false)) or int(result.get("level_after", -1)) != target:
>>>>>>> ab746e924e10ec53321581064fb982950d819202
			all_right = false
			print("[enhance] step %d failed: %s" % [target, str(result)])
			break
		_apply(c, result)
<<<<<<< HEAD
		if Inventory.count(c["inventory"], str(row["stone"])) != stones_before - int(row["stones_needed"]) or int(c["gold"]) != gold_before - int(row["gold"]):
			steps_ok = false
			print("[enhance] cost problem at +%d" % target)
		gold_total += int(row["gold"])
=======
		bag = _inv(c)
		if Inventory.count(bag, str(row.get("stone", ""))) != stones_before - int(row.get("stones_needed", 0)) or int(c.get("gold", 0)) != gold_before - int(row.get("gold", 0)):
			steps_ok = false
			print("[enhance] cost problem at +%d" % target)
		gold_total += int(row.get("gold", 0))
>>>>>>> ab746e924e10ec53321581064fb982950d819202
		if _level(c, uid) != target:
			steps_ok = false
	_eq("+1 through +30: every attempt succeeds with a winning roll", all_right, true)
	_eq("...and each one used exactly its stones and its gold (as the table says)", steps_ok, true)
	_eq("the piece is +30", _level(c, uid), 30)
<<<<<<< HEAD
	_eq("the total gold spent is the sum of the table", 100000000 - int(c["gold"]), gold_total)
	_eq("at +30 it cannot go further", Enhancement.attempt(c, uid, false, false, 0.0)["error"], "MAX_LEVEL")
	_eq("...and the screen preview says so", Enhancement.preview(c, uid)["error"], "MAX_LEVEL")
	_eq("the item is still the same item", [Enhancement.find(c, uid)["entry"]["item_id"], Enhancement.find(c, uid)["entry"]["uid"]], ["iron_sword", uid])
	_eq("its rarity and properties are untouched", [ItemDB.rarity("iron_sword"), ItemDB.display_name("iron_sword")], [ItemDB.rarity("iron_sword"), "Iron Sword"])
	_eq("the entry holds only its id, uid and level", Enhancement.find(c, uid)["entry"].keys().size(), 3)
=======
	_eq("the total gold spent is the sum of the table", 100000000 - int(c.get("gold", 0)), gold_total)
	_eq("at +30 it cannot go further", Enhancement.attempt(c, uid, false, false, 0.0).get("error", ""), "MAX_LEVEL")
	_eq("...and the screen preview says so", Enhancement.preview(c, uid).get("error", ""), "MAX_LEVEL")
	var found: Dictionary = Enhancement.find(c, uid)
	var entry: Dictionary = found.get("entry", {}) if found.get("entry") is Dictionary else {}
	_eq("the item is still the same item", [entry.get("item_id", ""), entry.get("uid", "")], ["iron_sword", uid])
	_eq("its rarity and properties are untouched", [ItemDB.rarity("iron_sword"), ItemDB.display_name("iron_sword")], [ItemDB.rarity("iron_sword"), "Iron Sword"])
	_eq("the entry holds only its id, uid and level", entry.keys().size(), 3)
>>>>>>> ab746e924e10ec53321581064fb982950d819202


func _test_failures_and_items() -> void:
	print("[enhance] --- failure, Protection Charm and Blessing Scroll ---")
	var c := _character()
	var uid := _uid(c)
<<<<<<< HEAD
	c["inventory"] = Inventory.add(c["inventory"], "enh_protection_charm", 3)["inventory"]
	c["inventory"] = Inventory.add(c["inventory"], "enh_blessing_scroll", 3)["inventory"]
=======
	c["inventory"] = Inventory.add(_inv(c), "enh_protection_charm", 3).get("inventory", _inv(c))
	c["inventory"] = Inventory.add(_inv(c), "enh_blessing_scroll", 3).get("inventory", _inv(c))
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	# Bring the piece to +5 (levels 1-5).
	for i in 5:
		_apply(c, Enhancement.attempt(c, uid, false, false, 0.0))
	_eq("at +5", _level(c, uid), 5)
	var row := Enhancement.step(6)
<<<<<<< HEAD
	var stones: int = Inventory.count(c["inventory"], str(row["stone"]))
	var gold: int = c["gold"]
	var failed := Enhancement.attempt(c, uid, false, false, 99.9)
	_eq("a failed attempt at +5 -> +6 keeps the level (no downgrade below +21)", [failed["ok"], failed["success"], failed["level_after"], failed["downgraded"]], [true, false, 5, false])
	_apply(c, failed)
	_eq("...but the stones and gold are lost", [stones - Inventory.count(c["inventory"], str(row["stone"])), gold - int(c["gold"])], [int(row["stones_needed"]), int(row["gold"])])
=======
	var stones: int = Inventory.count(_inv(c), str(row.get("stone", "")))
	var gold: int = int(c.get("gold", 0))
	var failed := Enhancement.attempt(c, uid, false, false, 99.9)
	_eq("a failed attempt at +5 -> +6 keeps the level (no downgrade below +21)", [failed.get("ok", false), failed.get("success", true), failed.get("level_after", -1), failed.get("downgraded", true)], [true, false, 5, false])
	_apply(c, failed)
	_eq("...but the stones and gold are lost", [stones - Inventory.count(_inv(c), str(row.get("stone", ""))), gold - int(c.get("gold", 0))], [int(row.get("stones_needed", 0)), int(row.get("gold", 0))])
>>>>>>> ab746e924e10ec53321581064fb982950d819202

	# Bring it to +20 and test the downgrade zone.
	var high := _character()
	var high_uid := _uid(high)
<<<<<<< HEAD
	high["inventory"] = Inventory.add(high["inventory"], "enh_protection_charm", 3)["inventory"]
	high["inventory"] = Inventory.add(high["inventory"], "enh_blessing_scroll", 3)["inventory"]
=======
	high["inventory"] = Inventory.add(_inv(high), "enh_protection_charm", 3).get("inventory", _inv(high))
	high["inventory"] = Inventory.add(_inv(high), "enh_blessing_scroll", 3).get("inventory", _inv(high))
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	for i in 20:
		_apply(high, Enhancement.attempt(high, high_uid, false, false, 0.0))
	_eq("at +20", _level(high, high_uid), 20)
	var drop := Enhancement.attempt(high, high_uid, false, false, 99.9)
<<<<<<< HEAD
	_eq("a failure at +20 -> +21 drops the piece to +19", [drop["success"], drop["downgraded"], drop["level_after"]], [false, true, 19])
	_eq("...no charm was used", drop["consumed"]["protection"], 0)
	var charms: int = Inventory.count(high["inventory"], "enh_protection_charm")
	var saved := Enhancement.attempt(high, high_uid, true, false, 99.9)
	_eq("with a Protection Charm the same failure keeps +20", [saved["downgraded"], saved["protected"], saved["level_after"]], [false, true, 20])
	_apply(high, saved)
	_eq("...the charm is used up", Inventory.count(high["inventory"], "enh_protection_charm"), charms - 1)
	var won := Enhancement.attempt(high, high_uid, true, false, 0.0)
	_apply(high, won)
	_eq("a success with a charm selected does not use it up", [won["level_after"], Inventory.count(high["inventory"], "enh_protection_charm")], [21, charms - 1])
	_eq("a failure at a level where nothing would drop does not use a charm either", Enhancement.attempt(c, uid, true, false, 99.9)["consumed"]["protection"], 0)
=======
	_eq("a failure at +20 -> +21 drops the piece to +19", [drop.get("success", true), drop.get("downgraded", false), drop.get("level_after", -1)], [false, true, 19])
	var drop_consumed: Dictionary = drop.get("consumed", {}) if drop.get("consumed") is Dictionary else {}
	_eq("...no charm was used", drop_consumed.get("protection", -1), 0)
	var charms: int = Inventory.count(_inv(high), "enh_protection_charm")
	var saved := Enhancement.attempt(high, high_uid, true, false, 99.9)
	_eq("with a Protection Charm the same failure keeps +20", [saved.get("downgraded", true), saved.get("protected", false), saved.get("level_after", -1)], [false, true, 20])
	_apply(high, saved)
	_eq("...the charm is used up", Inventory.count(_inv(high), "enh_protection_charm"), charms - 1)
	var won := Enhancement.attempt(high, high_uid, true, false, 0.0)
	_apply(high, won)
	_eq("a success with a charm selected does not use it up", [won.get("level_after", -1), Inventory.count(_inv(high), "enh_protection_charm")], [21, charms - 1])
	var no_drop_consumed: Dictionary = Enhancement.attempt(c, uid, true, false, 99.9).get("consumed", {})
	_eq("a failure at a level where nothing would drop does not use a charm either", no_drop_consumed.get("protection", -1), 0)
>>>>>>> ab746e924e10ec53321581064fb982950d819202

	# Blessing Scroll: +10 success points.
	var fresh := _character()
	var fresh_uid := _uid(fresh)
<<<<<<< HEAD
	fresh["inventory"] = Inventory.add(fresh["inventory"], "enh_blessing_scroll", 3)["inventory"]
	for i in 6:
		_apply(fresh, Enhancement.attempt(fresh, fresh_uid, false, false, 0.0))
	var base := float(Enhancement.step(7)["success_percent"])
	var info := Enhancement.preview(fresh, fresh_uid, false, true)
	_eq("a Blessing Scroll adds 10 points to the chance", [info["base_success_percent"], info["success_percent"]], [base, base + 10.0])
	var between := base + 5.0
	_eq("a roll between the two chances fails without a scroll...", Enhancement.attempt(fresh, fresh_uid, false, false, between)["success"], false)
	var scrolls: int = Inventory.count(fresh["inventory"], "enh_blessing_scroll")
	var with_scroll := Enhancement.attempt(fresh, fresh_uid, false, true, between)
	_eq("...and succeeds with one", with_scroll["success"], true)
	_apply(fresh, with_scroll)
	_eq("the scroll is used up either way", Inventory.count(fresh["inventory"], "enh_blessing_scroll"), scrolls - 1)
	var sure := _character()
	sure["inventory"] = Inventory.add(sure["inventory"], "enh_blessing_scroll", 1)["inventory"]
	var wasted := Enhancement.attempt(sure, _uid(sure), false, true, 0.0)
	_eq("at 100% chance a scroll is not used up", [wasted["consumed"]["blessing"], wasted["success"]], [0, true])
	_eq("the success chance never goes above 95% with a scroll", Enhancement.preview(high, high_uid, false, true)["success_percent"] <= 95.0, true)
	var accidental_roll := Enhancement.attempt(high, high_uid, false, false, float(Enhancement.step(22)["success_percent"]))
	_eq("a roll exactly equal to the chance fails (success needs a roll below it)", accidental_roll["success"], false)
=======
	fresh["inventory"] = Inventory.add(_inv(fresh), "enh_blessing_scroll", 3).get("inventory", _inv(fresh))
	for i in 6:
		_apply(fresh, Enhancement.attempt(fresh, fresh_uid, false, false, 0.0))
	var base := float(Enhancement.step(7).get("success_percent", 0.0))
	var info := Enhancement.preview(fresh, fresh_uid, false, true)
	_eq("a Blessing Scroll adds 10 points to the chance", [info.get("base_success_percent", -1.0), info.get("success_percent", -1.0)], [base, base + 10.0])
	var between := base + 5.0
	_eq("a roll between the two chances fails without a scroll...", Enhancement.attempt(fresh, fresh_uid, false, false, between).get("success", true), false)
	var scrolls: int = Inventory.count(_inv(fresh), "enh_blessing_scroll")
	var with_scroll := Enhancement.attempt(fresh, fresh_uid, false, true, between)
	_eq("...and succeeds with one", with_scroll.get("success", false), true)
	_apply(fresh, with_scroll)
	_eq("the scroll is used up either way", Inventory.count(_inv(fresh), "enh_blessing_scroll"), scrolls - 1)
	var sure := _character()
	sure["inventory"] = Inventory.add(_inv(sure), "enh_blessing_scroll", 1).get("inventory", _inv(sure))
	var wasted := Enhancement.attempt(sure, _uid(sure), false, true, 0.0)
	var wasted_consumed: Dictionary = wasted.get("consumed", {}) if wasted.get("consumed") is Dictionary else {}
	_eq("at 100% chance a scroll is not used up", [wasted_consumed.get("blessing", -1), wasted.get("success", false)], [0, true])
	_eq("the success chance never goes above 95% with a scroll", float(Enhancement.preview(high, high_uid, false, true).get("success_percent", 999.0)) <= 95.0, true)
	var accidental_roll := Enhancement.attempt(high, high_uid, false, false, float(Enhancement.step(22).get("success_percent", 0.0)))
	_eq("a roll exactly equal to the chance fails (success needs a roll below it)", accidental_roll.get("success", true), false)
>>>>>>> ab746e924e10ec53321581064fb982950d819202


# ---------- validation ----------

func _test_validation() -> void:
	print("[enhance] --- invalid enhancement is refused and costs nothing ---")
	var c := _character(100, 500, 100000000)
	var uid := _uid(c)
	var snapshot: Dictionary = c.duplicate(true)
<<<<<<< HEAD
	_eq("an unknown piece", Enhancement.attempt(c, "no_such_uid", false, false, 0.0)["error"], "NOT_FOUND")
	c["inventory"] = Inventory.add(c["inventory"], "healing_potion", 3)["inventory"]
	c["inventory"] = Inventory.add(c["inventory"], "shadow_steed_mount", 1)["inventory"]
	var mount_uid := ""
	for entry in c["inventory"]:
		if str(entry.get("item_id", "")) == "shadow_steed_mount" and entry.has("uid"):
			mount_uid = str(entry["uid"])
	var before := c.duplicate(true)
	if mount_uid != "":
		_eq("a mount cannot be enhanced", Enhancement.attempt(c, mount_uid, false, false, 0.0)["error"], "NOT_ENHANCEABLE")
	_eq("an empty uid", Enhancement.attempt(c, "", false, false, 0.0)["error"], "NOT_FOUND")
	var poor := _character(100, 0, 100000000)
	_eq("no stones", Enhancement.attempt(poor, _uid(poor), false, false, 0.0)["error"], "NOT_ENOUGH_STONES")
	var broke := _character(100, 500, 0)
	_eq("no gold", Enhancement.attempt(broke, _uid(broke), false, false, 0.0)["error"], "NOT_ENOUGH_GOLD")
	var no_charm := _character()
	_eq("asking for a charm you do not have", Enhancement.attempt(no_charm, _uid(no_charm), true, false, 0.0)["error"], "NO_PROTECTION")
	var no_scroll := _character()
	for i in 4:
		_apply(no_scroll, Enhancement.attempt(no_scroll, _uid(no_scroll), false, false, 0.0))
	_eq("...or a scroll", Enhancement.attempt(no_scroll, _uid(no_scroll), false, true, 0.0)["error"], "NO_BLESSING")
	_eq("every refusal changed nothing (the character is exactly as it was)", c == before, true)
	_eq("the first character is unchanged too", snapshot["gold"], 100000000)
	var stone_less := Enhancement.attempt(poor, _uid(poor), false, false, 0.0)
	_eq("with too few stones the gold is not taken either", [stone_less["ok"], poor["gold"], stone_less.has("fields")], [false, 100000000, false])
	_eq("a +0 piece in the bag is found by its uid", Enhancement.find(c, uid)["where"], "inventory")
=======
	_eq("an unknown piece", Enhancement.attempt(c, "no_such_uid", false, false, 0.0).get("error", ""), "NOT_FOUND")
	c["inventory"] = Inventory.add(_inv(c), "healing_potion", 3).get("inventory", _inv(c))
	c["inventory"] = Inventory.add(_inv(c), "shadow_steed_mount", 1).get("inventory", _inv(c))
	var mount_uid := ""
	for entry in _inv(c):
		if entry is Dictionary and str(entry.get("item_id", "")) == "shadow_steed_mount" and entry.has("uid"):
			mount_uid = str(entry["uid"])
	var before := c.duplicate(true)
	if mount_uid != "":
		_eq("a mount cannot be enhanced", Enhancement.attempt(c, mount_uid, false, false, 0.0).get("error", ""), "NOT_ENHANCEABLE")
	_eq("an empty uid", Enhancement.attempt(c, "", false, false, 0.0).get("error", ""), "NOT_FOUND")
	var poor := _character(100, 0, 100000000)
	_eq("no stones", Enhancement.attempt(poor, _uid(poor), false, false, 0.0).get("error", ""), "NOT_ENOUGH_STONES")
	var broke := _character(100, 500, 0)
	_eq("no gold", Enhancement.attempt(broke, _uid(broke), false, false, 0.0).get("error", ""), "NOT_ENOUGH_GOLD")
	var no_charm := _character()
	_eq("asking for a charm you do not have", Enhancement.attempt(no_charm, _uid(no_charm), true, false, 0.0).get("error", ""), "NO_PROTECTION")
	var no_scroll := _character()
	for i in 4:
		_apply(no_scroll, Enhancement.attempt(no_scroll, _uid(no_scroll), false, false, 0.0))
	_eq("...or a scroll", Enhancement.attempt(no_scroll, _uid(no_scroll), false, true, 0.0).get("error", ""), "NO_BLESSING")
	_eq("every refusal changed nothing (the character is exactly as it was)", c == before, true)
	_eq("the first character is unchanged too", snapshot.get("gold", 0), 100000000)
	var stone_less := Enhancement.attempt(poor, _uid(poor), false, false, 0.0)
	_eq("with too few stones the gold is not taken either", [stone_less.get("ok", true), poor.get("gold", 0), stone_less.has("fields")], [false, 100000000, false])
	_eq("a +0 piece in the bag is found by its uid", Enhancement.find(c, uid).get("where", ""), "inventory")
>>>>>>> ab746e924e10ec53321581064fb982950d819202


# ---------- one change, never twice ----------

func _test_atomic_and_session() -> void:
	print("[enhance] --- one attempt is one change ---")
	var c := _character()
	var uid := _uid(c)
	var before: Dictionary = c.duplicate(true)
	var result := Enhancement.attempt(c, uid, false, false, 0.0)
	_eq("working out an attempt does not change the character", c == before, true)
<<<<<<< HEAD
	_eq("it returns stones, gold and the piece together", [result["fields"].has("inventory"), result["fields"].has("gold")], [true, true])
=======
	var fields: Dictionary = result.get("fields", {}) if result.get("fields") is Dictionary else {}
	_eq("it returns stones, gold and the piece together", [fields.has("inventory"), fields.has("gold")], [true, true])
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	Session.character = _character()
	var session_uid := _uid(Session.character)
	Session.enhance_roll_override = 0.0
	_events.clear()
	var listener := func(kind: String, data: Dictionary) -> void:
		if kind == "item_enhanced":
			_events.append(data)
	EventBus.subscribe(listener)
<<<<<<< HEAD
	var stones_before := Inventory.count(Session.character["inventory"], "enh_stone_basic")
	Session._enhance_busy = true
	_eq("a second request while one is running is refused", Session.enhance_item(session_uid)["error"], "DUPLICATE")
	_eq("...and used nothing", Inventory.count(Session.character["inventory"], "enh_stone_basic"), stones_before)
	Session._enhance_busy = false
	var first := Session.enhance_item(session_uid)
	_eq("the Session enhances", [first["ok"], first["success"], _level(Session.character, session_uid)], [true, true, 1])
	_eq("...it used exactly one stone (level 1 needs 1) and the gold", [stones_before - Inventory.count(Session.character["inventory"], "enh_stone_basic"), Session.character["gold"] == 100000000 - int(Enhancement.step(1)["gold"])], [int(Enhancement.step(1)["stones_needed"]), true])
	_eq("...an event was sent once", [_events.size(), _events[0]["to"]], [1, 1])
	_eq("...saved as one change", Session.has_unsaved_changes(), true)
	var second := Session.enhance_item(session_uid)
	_eq("pressing again is a new, separate attempt (+2), not a repeat of the first", [second["level_after"], _events.size()], [2, 2])
	EventBus.unsubscribe(listener)
	Session.enhance_roll_override = -1.0
	_eq("without a forced roll the roll is random but the result is always valid", Session.enhance_item(session_uid)["ok"], true)
=======
	var stones_before := Inventory.count(_inv(Session.character), "enh_stone_basic")
	Session._enhance_busy = true
	_eq("a second request while one is running is refused", Session.enhance_item(session_uid).get("error", ""), "DUPLICATE")
	_eq("...and used nothing", Inventory.count(_inv(Session.character), "enh_stone_basic"), stones_before)
	Session._enhance_busy = false
	var first := Session.enhance_item(session_uid)
	_eq("the Session enhances", [first.get("ok", false), first.get("success", false), _level(Session.character, session_uid)], [true, true, 1])
	_eq("...it used exactly one stone (level 1 needs 1) and the gold", [stones_before - Inventory.count(_inv(Session.character), "enh_stone_basic"), int(Session.character.get("gold", 0)) == 100000000 - int(Enhancement.step(1).get("gold", 0))], [int(Enhancement.step(1).get("stones_needed", 0)), true])
	_eq("...an event was sent once", [_events.size(), _events[0].get("to", -1) if _events.size() > 0 else -1], [1, 1])
	_eq("...saved as one change", Session.has_unsaved_changes(), true)
	var second := Session.enhance_item(session_uid)
	_eq("pressing again is a new, separate attempt (+2), not a repeat of the first", [second.get("level_after", -1), _events.size()], [2, 2])
	EventBus.unsubscribe(listener)
	Session.enhance_roll_override = -1.0
	_eq("without a forced roll the roll is random but the result is always valid", Session.enhance_item(session_uid).get("ok", false), true)
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	Session.enhance_roll_override = 0.0

	# Worn pieces.
	var worn := _character()
	var worn_uid := _uid(worn)
	Session.character = worn
	Session.equip_item(worn_uid)
<<<<<<< HEAD
	_eq("the sword is worn", Session.character["equipment"]["weapon"]["uid"], worn_uid)
	_eq("a worn piece can be enhanced", Session.enhance_item(worn_uid)["ok"], true)
	_eq("...its level is kept on the worn entry", Enhancement.level_of(Session.character["equipment"]["weapon"]), 1)
	Session.unequip_item("weapon")
	_eq("taking it off keeps the level", _level(Session.character, worn_uid), 1)
	Session.equip_item(worn_uid)
	_eq("wearing it again keeps the level", Enhancement.level_of(Session.character["equipment"]["weapon"]), 1)
=======
	var eq_map: Dictionary = Session.character.get("equipment", {}) if Session.character.get("equipment") is Dictionary else {}
	var weapon_entry: Dictionary = eq_map.get("weapon", {}) if eq_map.get("weapon") is Dictionary else {}
	_eq("the sword is worn", weapon_entry.get("uid", ""), worn_uid)
	_eq("a worn piece can be enhanced", Session.enhance_item(worn_uid).get("ok", false), true)
	eq_map = Session.character.get("equipment", {})
	weapon_entry = eq_map.get("weapon", {}) if eq_map.get("weapon") is Dictionary else {}
	_eq("...its level is kept on the worn entry", Enhancement.level_of(weapon_entry), 1)
	Session.unequip_item("weapon")
	_eq("taking it off keeps the level", _level(Session.character, worn_uid), 1)
	Session.equip_item(worn_uid)
	eq_map = Session.character.get("equipment", {})
	weapon_entry = eq_map.get("weapon", {}) if eq_map.get("weapon") is Dictionary else {}
	_eq("wearing it again keeps the level", Enhancement.level_of(weapon_entry), 1)
>>>>>>> ab746e924e10ec53321581064fb982950d819202


# ---------- the effect ----------

func _test_stats() -> void:
	print("[enhance] --- the effect on stats and weapon damage ---")
	var c := _character()
	var uid := _uid(c)
	Session.character = c
<<<<<<< HEAD
	var naked: Dictionary = Session.total_stats(false)["stats"]
	Session.equip_item(uid)
	var plain: Dictionary = Session.total_stats(false)["stats"]
=======
	var naked: Dictionary = Session.total_stats(false).get("stats", {})
	Session.equip_item(uid)
	var plain: Dictionary = Session.total_stats(false).get("stats", {})
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	var weapon_plain := CombatProfile.for_character(Session.character)
	Session.enhance_roll_override = 0.0
	for i in 10:
		Session.enhance_item(uid)
<<<<<<< HEAD
	var glowing: Dictionary = Session.total_stats(false)["stats"]
	var weapon_glowing := CombatProfile.for_character(Session.character)
	_eq("the piece is +10", Enhancement.level_of(Session.character["equipment"]["weapon"]), 10)
	var base_mods := ItemDB.stat_modifiers("iron_sword")
	var base_atk := 0.0
	for mod in base_mods:
		if str(mod["stat"]) == "atk_power":
			base_atk += float(mod["flat"])
	var gained := float(glowing["atk_power"]) - float(plain["atk_power"])
	_report("+10 adds 40%% of what the sword already gives to attack power (base %.1f, gained %.2f)" % [base_atk, gained], absf(gained - base_atk * 0.40) < 0.5, str(gained))
	_eq("weapon damage rises by the same 40%", [weapon_glowing["min"], weapon_glowing["max"]], [roundi(float(weapon_plain["min"]) * 1.4), roundi(float(weapon_plain["max"]) * 1.4)])
	for i in 20:
		Session.enhance_item(uid)
	var perfect: Dictionary = Session.total_stats(false)["stats"]
	var weapon_perfect := CombatProfile.for_character(Session.character)
	_eq("at +30 the sword gives 2.8 times its base attack bonus", absf((float(perfect["atk_power"]) - float(plain["atk_power"])) - base_atk * 1.8) < 0.8, true)
	_eq("...and 2.8 times its weapon damage", [weapon_perfect["min"], weapon_perfect["max"]], [roundi(float(weapon_plain["min"]) * 2.8), roundi(float(weapon_plain["max"]) * 2.8)])
	_eq("health and other stats the sword does not give are unchanged", [perfect["max_health"], perfect["max_mana"]], [plain["max_health"], plain["max_mana"]])
	Session.unequip_item("weapon")
	_eq("taking the +30 sword off removes all of its effect (back to the stats without it)", Session.total_stats(false)["stats"]["atk_power"], naked["atk_power"])
	_report("...and the sword really did add attack power while worn", float(plain["atk_power"]) > float(naked["atk_power"]) and float(perfect["atk_power"]) > float(plain["atk_power"]))
	# An accessory that gives health (Ring of Vigor: +50 health).
	var gear := _character()
	gear["inventory"] = Inventory.add(gear["inventory"], "ring_of_vigor", 1)["inventory"]
	Session.character = gear
	var ring_uid := _uid(gear, "ring_of_vigor")
	Session.equip_item(ring_uid)
	var ring_plain: Dictionary = Session.total_stats(false)["stats"]
	for i in 10:
		Session.enhance_item(ring_uid)
	var ring_glowing: Dictionary = Session.total_stats(false)["stats"]
	_eq("a +10 Ring of Vigor gives 40% more of its +50 health (+20)", int(ring_glowing["max_health"]) - int(ring_plain["max_health"]), 20)
	var vit_total := int(StatCalculator.attribute_totals("warrior", RebirthBook.effective_attributes(Session.character))["vit"])
	_eq("health is still the approved formula (VIT x 20) plus what the ring gives (50 x 1.4)", int(ring_glowing["max_health"]), vit_total * 20 + 70)
=======
	var glowing: Dictionary = Session.total_stats(false).get("stats", {})
	var weapon_glowing := CombatProfile.for_character(Session.character)
	var eq_map: Dictionary = Session.character.get("equipment", {})
	_eq("the piece is +10", Enhancement.level_of(eq_map.get("weapon", {})), 10)
	var base_mods := ItemDB.stat_modifiers("iron_sword")
	var base_atk := 0.0
	for mod in base_mods:
		if str(mod.get("stat", "")) == "atk_power":
			base_atk += float(mod.get("flat", 0.0))
	var gained := float(glowing.get("atk_power", 0.0)) - float(plain.get("atk_power", 0.0))
	_report("+10 adds 40%% of what the sword already gives to attack power (base %.1f, gained %.2f)" % [base_atk, gained], absf(gained - base_atk * 0.40) < 0.5, str(gained))
	_eq("weapon damage rises by the same 40%", [weapon_glowing.get("min", 0), weapon_glowing.get("max", 0)], [roundi(float(weapon_plain.get("min", 0)) * 1.4), roundi(float(weapon_plain.get("max", 0)) * 1.4)])
	for i in 20:
		Session.enhance_item(uid)
	var perfect: Dictionary = Session.total_stats(false).get("stats", {})
	var weapon_perfect := CombatProfile.for_character(Session.character)
	_eq("at +30 the sword gives 2.8 times its base attack bonus", absf((float(perfect.get("atk_power", 0.0)) - float(plain.get("atk_power", 0.0))) - base_atk * 1.8) < 0.8, true)
	_eq("...and 2.8 times its weapon damage", [weapon_perfect.get("min", 0), weapon_perfect.get("max", 0)], [roundi(float(weapon_plain.get("min", 0)) * 2.8), roundi(float(weapon_plain.get("max", 0)) * 2.8)])
	_eq("health and other stats the sword does not give are unchanged", [perfect.get("max_health", 0), perfect.get("max_mana", 0)], [plain.get("max_health", 0), plain.get("max_mana", 0)])
	Session.unequip_item("weapon")
	_eq("taking the +30 sword off removes all of its effect (back to the stats without it)", Session.total_stats(false).get("stats", {}).get("atk_power", 0), naked.get("atk_power", 0))
	_report("...and the sword really did add attack power while worn", float(plain.get("atk_power", 0.0)) > float(naked.get("atk_power", 0.0)) and float(perfect.get("atk_power", 0.0)) > float(plain.get("atk_power", 0.0)))
	# An accessory that gives health (Ring of Vigor: +50 health).
	var gear := _character()
	gear["inventory"] = Inventory.add(_inv(gear), "ring_of_vigor", 1).get("inventory", _inv(gear))
	Session.character = gear
	var ring_uid := _uid(gear, "ring_of_vigor")
	Session.equip_item(ring_uid)
	var ring_plain: Dictionary = Session.total_stats(false).get("stats", {})
	for i in 10:
		Session.enhance_item(ring_uid)
	var ring_glowing: Dictionary = Session.total_stats(false).get("stats", {})
	_eq("a +10 Ring of Vigor gives 40% more of its +50 health (+20)", int(ring_glowing.get("max_health", 0)) - int(ring_plain.get("max_health", 0)), 20)
	var vit_total := int(StatCalculator.attribute_totals("warrior", RebirthBook.effective_attributes(Session.character)).get("vit", 0))
	_eq("health is still the approved formula (VIT x 20) plus what the ring gives (50 x 1.4)", int(ring_glowing.get("max_health", 0)), vit_total * 20 + 70)
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	Session.enhance_roll_override = -1.0


# ---------- saving and loading ----------

func _test_save_and_load() -> void:
	print("[enhance] --- saving and loading ---")
	var c := _character()
	var uid := _uid(c)
	Session.character = c
	Session.enhance_roll_override = 0.0
	for i in 7:
		Session.enhance_item(uid)
	Session.equip_item(uid)
<<<<<<< HEAD
	var loaded: Dictionary = JSON.parse_string(JSON.stringify(Session.character))
	Session.character = loaded
	Session._fill_missing_fields()
	_eq("after a save and load the worn sword is still +7", Enhancement.level_of(Session.character["equipment"]["weapon"]), 7)
	var other := _character()
	other["inventory"][0]["enh"] = 12.0
	other["inventory"].append({"uid": "x1", "item_id": "healing_potion", "qty": 2, "enh": 5})
	other["inventory"].append({"uid": "x2", "item_id": "iron_helm", "enh": -4})
	other["inventory"].append({"uid": "x3", "item_id": "iron_helm", "enh": 99})
	other["inventory"].append({"uid": "x4", "item_id": "iron_helm", "enh": "lots"})
	Session.character = other
	Session._fill_missing_fields()
	var cleaned: Array = Session.character["inventory"]
	_eq("a saved level that came back as 12.0 is the whole number 12", Enhancement.level_of(cleaned[0]), 12)
	var by_uid := {}
	for entry in cleaned:
		if entry.has("uid"):
			by_uid[str(entry["uid"])] = entry
	_eq("a potion cannot carry a level (removed)", by_uid["x1"].has("enh"), false)
	_eq("a negative level becomes 0 (removed)", by_uid["x2"].has("enh"), false)
	_eq("a level above 30 is brought back to 30", by_uid["x3"]["enh"], 30)
	_eq("a level that is not a number becomes 0", by_uid["x4"].has("enh"), false)
=======
	var loaded_raw: Variant = JSON.parse_string(JSON.stringify(Session.character))
	var loaded: Dictionary = loaded_raw if loaded_raw is Dictionary else Session.character
	Session.character = loaded
	Session._fill_missing_fields()
	var eq_map: Dictionary = Session.character.get("equipment", {})
	_eq("after a save and load the worn sword is still +7", Enhancement.level_of(eq_map.get("weapon", {})), 7)
	var other := _character()
	var other_bag := _inv(other)
	if other_bag.size() > 0 and other_bag[0] is Dictionary:
		other_bag[0]["enh"] = 12.0
	other_bag.append({"uid": "x1", "item_id": "healing_potion", "qty": 2, "enh": 5})
	other_bag.append({"uid": "x2", "item_id": "iron_helm", "enh": -4})
	other_bag.append({"uid": "x3", "item_id": "iron_helm", "enh": 99})
	other_bag.append({"uid": "x4", "item_id": "iron_helm", "enh": "lots"})
	other["inventory"] = other_bag
	Session.character = other
	Session._fill_missing_fields()
	var cleaned := _inv(Session.character)
	_eq("a saved level that came back as 12.0 is the whole number 12", Enhancement.level_of(cleaned[0]) if cleaned.size() > 0 else -1, 12)
	var by_uid := {}
	for entry in cleaned:
		if entry is Dictionary and entry.has("uid"):
			by_uid[str(entry["uid"])] = entry
	_eq("a potion cannot carry a level (removed)", by_uid.get("x1", {}).has("enh"), false)
	_eq("a negative level becomes 0 (removed)", by_uid.get("x2", {}).has("enh"), false)
	_eq("a level above 30 is brought back to 30", by_uid.get("x3", {}).get("enh", -1), 30)
	_eq("a level that is not a number becomes 0", by_uid.get("x4", {}).has("enh"), false)
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	Session.enhance_roll_override = -1.0


# ---------- the screen ----------

func _test_screen() -> void:
	print("[enhance] --- the screen ---")
	var c := _character(100, 500, 100000000)
<<<<<<< HEAD
	c["inventory"] = Inventory.add(c["inventory"], "iron_helm", 1)["inventory"]
	c["inventory"] = Inventory.add(c["inventory"], "enh_protection_charm", 2)["inventory"]
=======
	c["inventory"] = Inventory.add(_inv(c), "iron_helm", 1).get("inventory", _inv(c))
	c["inventory"] = Inventory.add(_inv(c), "enh_protection_charm", 2).get("inventory", _inv(c))
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	Session.character = c
	Session.slot = 1
	Session.enhance_roll_override = 0.0
	_world = load("res://maps/world_test.tscn").instantiate()
	add_child(_world)
	await _frames(3)
	_player = _world.player
	_hud = _world.combat_hud
	_world.clear_decor()
	var sword_uid := _uid(Session.character)
	Session.equip_item(sword_uid)
	await _frames(3)
	var blacksmith: ShopNpc = null
	for npc in _world.shop_npcs:
		if npc.shop_id == "blacksmith":
			blacksmith = npc
	_eq("the Blacksmith stands in the world", blacksmith != null and blacksmith.display_name == "Blacksmith", true)
	_player.global_position = blacksmith.global_position + Vector3(0, 0.2, 2.2)
	await _frames(15)
	_eq("next to him the Talk button shows", _hud._interact_button.text, "Talk: Blacksmith")
	_hud._interact_button.pressed.emit()
	await _frames(3)
	var window := _hud.enhance_window
	_eq("pressing it opens the enhancement screen (not the shop)", [window.visible, _hud.shop_window.visible], [true, false])
	_eq("worn and carried pieces are listed (sword worn, cap in the bag)", window.row_buttons.size(), 2)
	_report("the worn sword is first and marked worn", (window.row_buttons[sword_uid] as Button).text.contains("(worn)"))
	_eq("the first piece is chosen: Iron Sword +0 -> +1", window.title_label.text, "Iron Sword   ->   +1")
	_report("it shows the cost: 1 stone, 1000... gold", window.cost_label.text.contains("Enhancement Stone") and window.cost_label.text.contains("/ 1"))
	_eq("...a 100% chance for +1", window.chance_label.text, "Chance of success: 100%")
	_eq("the Enhance button is on", window.enhance_button.disabled, false)
	window.enhance_button.pressed.emit()
	await _frames(3)
<<<<<<< HEAD
	_eq("pressing Enhance enhances it: +1", Enhancement.level_of(Session.character["equipment"]["weapon"]), 1)
=======
	var eq_map: Dictionary = Session.character.get("equipment", {})
	_eq("pressing Enhance enhances it: +1", Enhancement.level_of(eq_map.get("weapon", {})), 1)
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	_report("the screen says SUCCESS", window._result.text.begins_with("SUCCESS!") and "+1" in window._result.text, window._result.text)
	_eq("the screen moves on to +1 -> +2", window.title_label.text, "Iron Sword +1   ->   +2")
	for i in 19:
		Session.enhance_item(sword_uid)
	await _frames(3)
	_eq("at +20 the next level can drop the piece: a charm toggle appears", window.protection_toggle != null, true)
	_report("...and the failure warning explains the drop", window.fail_label.text.contains("drops one level"))
	window.protection_toggle.button_pressed = true
	await _frames(3)
	Session.enhance_roll_override = 99.9
<<<<<<< HEAD
	var charms: int = Inventory.count(Session.character["inventory"], "enh_protection_charm")
	window.enhance_button.pressed.emit()
	await _frames(3)
	_eq("a failure with the charm: the screen says it was protected, and the level stays", [window._result.text.contains("Protection Charm kept"), Enhancement.level_of(Session.character["equipment"]["weapon"]), Inventory.count(Session.character["inventory"], "enh_protection_charm")], [true, 20, charms - 1])
=======
	var charms: int = Inventory.count(_inv(Session.character), "enh_protection_charm")
	window.enhance_button.pressed.emit()
	await _frames(3)
	eq_map = Session.character.get("equipment", {})
	_eq("a failure with the charm: the screen says it was protected, and the level stays", [window._result.text.contains("Protection Charm kept"), Enhancement.level_of(eq_map.get("weapon", {})), Inventory.count(_inv(Session.character), "enh_protection_charm")], [true, 20, charms - 1])
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	await _frames(3)
	window.row_buttons[sword_uid].pressed.emit()
	await _frames(2)
	Session.character["gold"] = 0
	Session.character_changed.emit()
	await _frames(3)
	_eq("without gold the button is off and says why", [window.enhance_button.disabled, _has_text(window, "do not have enough gold")], [true, true])
	Session.character["gold"] = 100000000
	Session.enhance_roll_override = 0.0
	Session.character_changed.emit()
	await _frames(3)
	var buy_pressed := false
	_hud.shop_window.closed.connect(func() -> void: pass)
	for child in window.find_children("*", "Button", true, false):
		if (child as Button).text == "Buy stones and scrolls":
			(child as Button).pressed.emit()
			buy_pressed = true
	await _frames(3)
	_eq("'Buy stones and scrolls' opens the Blacksmith's shop", [buy_pressed, _hud.shop_window.visible], [true, true])
	_hud.close_windows()
	# From the bag and the character window.
	_hud.open_inventory()
	await _frames(3)
	var cap_uid := _uid(Session.character, "iron_helm")
<<<<<<< HEAD
	_hud.inventory_window.select(Enhancement.find(Session.character, cap_uid)["entry"])
=======
	var cap_found: Dictionary = Enhancement.find(Session.character, cap_uid)
	_hud.inventory_window.select(cap_found.get("entry", {}))
>>>>>>> ab746e924e10ec53321581064fb982950d819202
	await _frames(3)
	_eq("a piece in the bag shows an Enhance button", _hud.inventory_window._enhance_button.visible, true)
	_hud.inventory_window._enhance_button.pressed.emit()
	await _frames(3)
	_eq("it opens the screen on that piece", [window.visible, window.title_label.text], [true, "Iron Helm   ->   +1"])
	_hud.close_windows()
	_hud.open_character()
	await _frames(3)
	_hud.character_window._show_page("Equipment")
	await _frames(3)
	var weapon_row := _hud.character_window._slot_box.get_child(0) as HBoxContainer
	_eq("the Character window shows the worn sword with its level", (weapon_row.get_child(1) as Label).text, "Iron Sword +20")
	_hud.close_windows()
	Session.enhance_roll_override = -1.0


func _has_text(window: Node, needle: String) -> bool:
	for child in window.find_children("*", "Label", true, false):
		if needle in (child as Label).text:
			return true
	return false
