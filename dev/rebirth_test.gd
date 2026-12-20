extends Node
## DEV ONLY. Checks the Rebirth System (logic and Session): ranks and titles, the
## exact 5 points per Rebirth and the cap of 50, requirements, trials, materials, the
## all-at-once transaction, what is reset and what is kept, point allocation and
## redistribution, rewards given once, saving and loading, duplicate requests, and all
## nine classes. Needs no login and saves nothing. Run with F6.

var _passed: int = 0
var _failed: int = 0
var _events: Array = []


func _ready() -> void:
	await get_tree().process_frame
	Session.save_enabled = false
	_test_data()
	_test_requirements()
	_test_trials()
	_test_perform()
	_test_all_ten_ranks()
	_test_allocation()
	_test_stats_pipeline()
	_test_redistribution()
	_test_persistence_and_duplicates()
	_test_all_classes()
	Session.save_enabled = true
	Session.clear()
	print("[rebirth] RESULT: %d passed, %d failed" % [_passed, _failed])


# ---------- helpers ----------

func _eq(label: String, got: Variant, expected: Variant) -> void:
	_report(label, got == expected, "expected %s, got %s" % [str(expected), str(got)])


func _report(label: String, passed: bool, detail: String = "") -> void:
	if passed:
		_passed += 1
		print("[rebirth] PASS  ", label)
	else:
		_failed += 1
		print("[rebirth] FAIL  %s  (%s)" % [label, detail])


func _character(class_id: String = "warrior", level: int = 300, rank: int = 0) -> Dictionary:
	var c := {
		"name": "Fighter", "class_id": class_id, "level": level, "exp": 123, "rebirth": rank, "stat_points": 7, "gold": 500000,
		"attributes": {"str": 100, "vit": 80}, "inventory": [], "equipment": {},
	}
	Session.character = c
	Session.slot = 1
	Session._fill_missing_fields()
	return Session.character


## Gives a character everything the next Rebirth needs (trial done, materials in the bag).
func _prepare(c: Dictionary) -> void:
	var next := RebirthBook.rank_of(c) + 1
	var block := RebirthBook.requirement(next)
	for material in block["materials"]:
		c["inventory"] = Inventory.add(c["inventory"], str(material["item_id"]), int(material["qty"]))["inventory"]
	c["rebirth_trial"] = {"rank": next, "completed": true}


func _apply(c: Dictionary, result: Dictionary) -> void:
	if result["ok"]:
		for key in result["fields"]:
			c[key] = result["fields"][key]


# ---------- the data ----------

func _test_data() -> void:
	print("[rebirth] --- the data ---")
	var report := RebirthBook.validate()
	_eq("the rebirth data has no errors", report["errors"], [])
	for problem in report["errors"]:
		print("[rebirth] ERROR ", problem)
	_eq("the player's maximum level is 300", Progression.max_level(), 300)
	_eq("the maximum Rebirth Rank is 10", [RebirthBook.max_rank(), Progression.max_rebirth()], [10, 10])
	_eq("5 points per Rebirth", RebirthBook.points_per_rebirth(), 5)
	var titles: Array = []
	for rank in 11:
		titles.append(RebirthBook.title_for(rank))
	_eq("the rank titles", titles, ["Mortal", "Awakened", "Ascendant", "Elite", "Exalted", "Champion", "Veteran", "Legendary", "Mythic", "Celestial", "Eternal"])
	var totals: Array = []
	for rank in 11:
		totals.append(RebirthBook.total_points(rank))
	_eq("total points = rank x 5 (0, 5, 10 ... 50)", totals, [0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50])
	_eq("never more than 50 points", RebirthBook.total_points(11), 50)
	_eq("...and never negative", RebirthBook.total_points(-3), 0)
	_eq("the 8 attributes", RebirthBook.attribute_ids(), ["str", "vit", "int", "dex", "wis", "lck", "agi", "cha"])
	var trial_names: Array = []
	for rank in range(1, 11):
		trial_names.append(RebirthBook.requirement(rank)["trial"]["name"])
	_eq("the ten trials, each harder than the last", trial_names, ["Basic Rebirth Trial", "Enhanced Rebirth Trial", "Advanced Rebirth Trial", "Elite Rebirth Trial", "Champion Rebirth Trial", "Veteran Rebirth Trial", "Legendary Rebirth Trial", "Mythic Rebirth Trial", "Celestial Rebirth Trial", "Eternal Rebirth Trial"])
	var all_300 := true
	var enemy_levels: Array = []
	for rank in range(1, 11):
		if int(RebirthBook.requirement(rank)["required_level"]) != 300:
			all_300 = false
		enemy_levels.append(int(DataRegistry.get_enemy(str(RebirthBook.requirement(rank)["trial"]["enemies"][0]["enemy_id"]))["enemy_level"]))
	_eq("every Rebirth needs level 300", all_300, true)
	var rising := true
	for i in range(1, enemy_levels.size()):
		if enemy_levels[i] < enemy_levels[i - 1]:
			rising = false
	_eq("the trial enemies get stronger with each rank", rising, true)
	_eq("a warrior's recommended build", [RebirthBook.rules()["recommended_builds"]["warrior"]["primary"], RebirthBook.rules()["recommended_builds"]["warrior"]["secondary"]], [["str", "vit"], ["agi", "dex"]])
	_eq("a healer's", RebirthBook.rules()["recommended_builds"]["healer"]["primary"], ["wis", "int"])
	_eq("a necromancer's", [RebirthBook.rules()["recommended_builds"]["necromancer"]["primary"], RebirthBook.rules()["recommended_builds"]["necromancer"]["secondary"]], [["int", "wis"], ["vit", "lck"]])
	_eq("all nine classes have a build", RebirthBook.rules()["recommended_builds"].size(), 9)


# ---------- requirements ----------

func _test_requirements() -> void:
	print("[rebirth] --- requirements ---")
	var c := _character("warrior", 299)
	_eq("level 299 is not enough", RebirthBook.rebirth_error(c), "LEVEL_TOO_LOW")
	_eq("...state LEVEL", RebirthBook.state_of(c), "LEVEL")
	c["level"] = 300
	_eq("level 300 without the trial", RebirthBook.rebirth_error(c), "TRIAL_INCOMPLETE")
	_eq("...state TRIAL", RebirthBook.state_of(c), "TRIAL")
	c["rebirth_trial"] = {"rank": 1, "completed": true}
	_eq("trial done, no materials", RebirthBook.rebirth_error(c), "MATERIALS_MISSING")
	_eq("...state MATERIALS", RebirthBook.state_of(c), "MATERIALS")
	var mats := RebirthBook.materials(c)
	_eq("it needs 2 sigils and the Relic of the Awakened", [mats[0]["need"], mats[1]["item_id"]], [2, "relic_r01_awakened"])
	_prepare(c)
	_eq("with everything, a Rebirth can be done", RebirthBook.rebirth_error(c), "")
	_eq("...state READY", RebirthBook.state_of(c), "READY")
	c["inventory"] = Inventory.remove(c["inventory"], "rebirth_sigil", 1)["inventory"]
	_eq("one sigil short is still not enough", RebirthBook.rebirth_error(c), "MATERIALS_MISSING")
	var maxed := _character("warrior", 300, 10)
	_eq("at Rebirth 10 there is no next Rebirth", [RebirthBook.rebirth_error(maxed), RebirthBook.state_of(maxed)], ["MAX_REBIRTH", "MAX"])
	var over := _character("warrior", 300, 25)
	_eq("a Rebirth rank above 10 in a save is brought back to 10", over["rebirth"], 10)
	_eq("the trial for another rank does not count", RebirthBook.trial_record({"level": 300, "rebirth": 0, "rebirth_trial": {"rank": 4, "completed": true}})["completed"], false)


# ---------- trials ----------

func _test_trials() -> void:
	print("[rebirth] --- trials ---")
	var c := _character("mage", 299)
	_eq("a trial needs level 300", RebirthBook.trial_start_error(c), "LEVEL_TOO_LOW")
	c["level"] = 300
	_eq("at level 300 it can start", RebirthBook.trial_start_error(c), "")
	_eq("the wrong rank is refused", RebirthBook.complete_trial(c, 2)["error"], "WRONG_TRIAL")
	var done := RebirthBook.complete_trial(c, 1)
	_eq("completing it works", done["ok"], true)
	_eq("...and gives the relic", done["relic"], "relic_r01_awakened")
	_apply(c, done)
	_eq("the relic is in the bag", Inventory.count(c["inventory"], "relic_r01_awakened"), 1)
	_eq("the trial is recorded", RebirthBook.trial_done(c), true)
	_eq("it can't be completed twice", RebirthBook.complete_trial(c, 1)["error"], "TRIAL_DONE")
	var full := _character("mage", 300)
	for i in Inventory.max_slots():
		full["inventory"] = Inventory.add(full["inventory"], "iron_sword", 1)["inventory"]
	_eq("with a full bag the relic cannot be given, and the trial stays open", [RebirthBook.complete_trial(full, 1)["error"], RebirthBook.trial_done(full)], ["INVENTORY_FULL", false])


# ---------- the Rebirth itself ----------

func _test_perform() -> void:
	print("[rebirth] --- performing a Rebirth ---")
	var c := _character("warrior", 300)
	c["inventory"] = Inventory.add(c["inventory"], "healing_potion", 5)["inventory"]
	c["inventory"] = Inventory.add(c["inventory"], "iron_sword", 1)["inventory"]
	c["equipment"] = {"weapon": {"item_id": "wooden_sword", "uid": "u1"}}
	c["skills"]["learned"]["WAR_01_02"] = 3
	_prepare(c)
	var before: Dictionary = c.duplicate(true)
	var result := RebirthBook.perform(c, 1700000000)
	_eq("the Rebirth works", result["ok"], true)
	_eq("the character itself was not changed by working it out", c == before, true)
	var fields: Dictionary = result["fields"]
	_eq("the level goes back to 1", fields["level"], 1)
	_eq("EXP goes back to 0", fields["exp"], 0)
	_eq("the rank rises by one", fields["rebirth"], 1)
	_eq("exactly 5 points are awarded", result["points"], 5)
	_eq("the title is Awakened", result["title"], "Awakened")
	_eq("the sigils and the relic are used up", [Inventory.count(fields["inventory"], "rebirth_sigil"), Inventory.count(fields["inventory"], "relic_r01_awakened")], [0, 0])
	_eq("other items are kept", [Inventory.count(fields["inventory"], "healing_potion"), Inventory.count(fields["inventory"], "iron_sword")], [5, 1])
	_eq("the reward (the Awakened title) is unlocked", (fields["unlocks"]["titles"] as Array).has("title_awakened"), true)
	_eq("the reward is marked as claimed", fields["rebirth_claimed"], [1])
	_eq("the history remembers it", [fields["rebirth_history"].size(), fields["rebirth_history"][0]["rank"], fields["rebirth_history"][0]["level_before"], fields["rebirth_history"][0]["at"]], [1, 1, 300, 1700000000])
	_eq("the next trial starts fresh", fields["rebirth_trial"], {"rank": 2, "completed": false})
	for key in ["equipment", "gold", "skills", "attributes", "stat_points", "name", "class_id", "rebirth_attributes"]:
		_eq("%s is not touched by the Rebirth" % key, fields.has(key), false)
	_apply(c, result)
	_eq("after it: the character is level 1, rank 1", [c["level"], c["rebirth"]], [1, 1])
	_eq("...with 5 points to spend", RebirthBook.available_points(c), 5)
	_eq("...and permanent progress kept: gold, equipment, skills, attributes", [c["gold"], c["equipment"]["weapon"]["item_id"], c["skills"]["learned"]["WAR_01_02"], c["attributes"]["str"]], [500000, "wooden_sword", 3, 100])
	_eq("a second request is refused (the character is level 1)", RebirthBook.perform(c, 1700000100)["error"], "LEVEL_TOO_LOW")

	# Skills stay usable and paid for after the level goes back to 1.
	Session.character = c
	var points_before := SkillBook.available_points(before)
	_eq("skill points after a Rebirth are not negative (the earlier life counts)", SkillBook.available_points(c) >= 0, true)
	_eq("...and the points are the same as before plus the new level's", SkillBook.available_points(c), points_before + 3 * 299 * 1 - 3 * (300 - 1))
	_eq("the special attack and the ultimate stay unlocked at level 1 after a Rebirth", [SkillBook.ability_unlocked(c, "WAR_SPC_001"), SkillBook.ability_unlocked(c, "WAR_ULT_001")], [true, true])
	var fresh := _character("warrior", 1, 0)
	_eq("a character who never reborn still needs the level (level 1: locked)", [SkillBook.ability_unlocked(fresh, "WAR_SPC_001"), SkillBook.ability_unlocked(fresh, "WAR_ULT_001")], [false, false])
	_eq("...and gains nothing from the old accounting (3 points a level)", SkillBook.earned_points(10), 30)

	# A bag too full for the reward leaves everything as it was.
	var tight := _character("warrior", 300, 5)          # Rebirth 6 gives reward items
	var six_rewards: Array = RebirthBook.requirement(6)["rewards"]["items"]
	six_rewards.append({"item_id": "token_boss_veteran", "qty": 1})          # one more than the materials free up
	_prepare(tight)
	for i in Inventory.max_slots() - tight["inventory"].size():
		tight["inventory"] = Inventory.add(tight["inventory"], "iron_sword", 1)["inventory"]
	var snapshot: Dictionary = tight.duplicate(true)
	var refused := RebirthBook.perform(tight, 1)
	six_rewards.pop_back()
	_eq("a Rebirth whose rewards do not fit is refused", [refused["ok"], refused["error"]], [false, "INVENTORY_FULL"])
	_eq("...and nothing changed", tight == snapshot, true)

	# Rewards are given once.
	var again := _character("warrior", 300, 5)
	again["rebirth_claimed"] = [6]
	_prepare(again)
	var second := RebirthBook.perform(again, 1)
	_eq("a reward already claimed for a rank is not given again", Inventory.count(second["fields"]["inventory"], "token_boss_elite"), 0)


func _test_all_ten_ranks() -> void:
	print("[rebirth] --- all ten ranks ---")
	var c := _character("necromancer", 300)
	var awarded := 0
	for expected_rank in range(1, 11):
		c["level"] = 300
		var points_before := RebirthBook.total_points(RebirthBook.rank_of(c))
		_prepare(c)
		var result := RebirthBook.perform(c, 1000 + expected_rank)
		_apply(c, result)
		if not result["ok"]:
			_report("rank %d" % expected_rank, false, str(result))
			return
		awarded += RebirthBook.total_points(RebirthBook.rank_of(c)) - points_before
		_eq("Rebirth %d: rank %d, title %s, %d points" % [expected_rank, expected_rank, RebirthBook.title_for(expected_rank), expected_rank * 5], [c["rebirth"], RebirthBook.total_points(c["rebirth"])], [expected_rank, expected_rank * 5])
	_eq("every Rebirth gave exactly 5 (10 x 5)", awarded, 50)
	_eq("the maximum is 50 points and rank 10", [RebirthBook.total_points(c["rebirth"]), c["rebirth"]], [50, 10])
	c["level"] = 300
	_eq("there is no Rebirth 11", RebirthBook.perform(c, 1)["error"], "MAX_REBIRTH")
	_eq("the history holds all ten", c["rebirth_history"].size(), 10)
	_eq("the Eternal rewards are all there", [(c["unlocks"]["titles"] as Array).has("title_eternal"), (c["unlocks"]["auras"] as Array).has("aura_eternal"), (c["unlocks"]["cosmetics"] as Array).has("cosmetic_eternal_crown")], [true, true, true])
	_eq("the milestone access flags are recorded", [(c["unlocks"]["access"] as Array).has("access_advanced_dungeons"), (c["unlocks"]["access"] as Array).has("access_mythic_bosses")], [true, true])
	_eq("the Rebirth 6 reward items were given once", Inventory.count(c["inventory"], "token_boss_elite"), 5)
	_eq("rewards were claimed once each", c["rebirth_claimed"].size(), 10)
	var capped := _character("warrior", 300, 10)
	Session.character = capped
	Session.grant_exp(999999999)
	_eq("the player never goes above level 300, even at Rebirth 10", Session.character["level"], 300)


# ---------- allocation ----------

func _test_allocation() -> void:
	print("[rebirth] --- allocating Rebirth Points ---")
	var c := _character("warrior", 1, 2)       # 10 points
	_eq("a Rebirth 2 character owns 10 points", [RebirthBook.total_points(2), RebirthBook.available_points(c)], [10, 10])
	var first := RebirthBook.allocate(c, "str", 4)
	_eq("spending 4 on STR", first["ok"], true)
	_apply(c, first)
	_eq("...6 are left", RebirthBook.available_points(c), 6)
	_eq("more than you own is refused", RebirthBook.allocate(c, "vit", 7)["error"], "NOT_ENOUGH_POINTS")
	_eq("zero is refused", RebirthBook.allocate(c, "vit", 0)["error"], "BAD_AMOUNT")
	_eq("a negative amount is refused", RebirthBook.allocate(c, "vit", -2)["error"], "BAD_AMOUNT")
	_eq("an unknown attribute is refused", RebirthBook.allocate(c, "luck", 1)["error"], "BAD_ATTRIBUTE")
	for attribute in ["vit", "int", "dex", "wis", "lck"]:
		_apply(c, RebirthBook.allocate(c, attribute, 1))
	_eq("one point each on 5 more attributes", RebirthBook.allocated_points(c), 9)
	_apply(c, RebirthBook.allocate(c, "cha", 1))
	_eq("all 10 spent: none available", [RebirthBook.available_points(c), RebirthBook.allocated_points(c)], [0, 10])
	_eq("with none left, spending is refused", RebirthBook.allocate(c, "agi", 1)["error"], "NO_POINTS")
	_eq("the total never goes above the earned points", RebirthBook.allocated_points(c) <= RebirthBook.total_points(2), true)
	var spent: Dictionary = c["rebirth_attributes"]
	_eq("every one of the 8 attributes can hold points", [spent["str"], spent["vit"], spent["cha"]], [4, 1, 1])
	_eq("a rank 0 character has none to spend", RebirthBook.allocate(_character("warrior", 1, 0), "str", 1)["error"], "NO_POINTS")
	_eq("hand-edited negative points in a save are cleaned up", RebirthBook.normalize_attributes({"str": -5, "vit": 3})["str"], 0)


func _test_stats_pipeline() -> void:
	print("[rebirth] --- Rebirth Points in the stats (once, original formulas) ---")
	var c := _character("warrior", 1, 3)
	var base_vit := int(StatCalculator.attribute_totals("warrior", c["attributes"])["vit"])
	var without: Dictionary = Session.total_stats(false)["stats"]
	_eq("without Rebirth Points health is the original formula: VIT x 20", int(without["max_health"]), base_vit * 20)
	_apply(c, RebirthBook.allocate(c, "vit", 6))
	var with_points: Dictionary = Session.total_stats(false)["stats"]
	_eq("6 Rebirth Points in VIT: health +120 (6 x 20), exactly once", int(with_points["max_health"]) - int(without["max_health"]), 120)
	var again: Dictionary = Session.total_stats(false)["stats"]
	_eq("calculating again does not add them twice", int(again["max_health"]), int(with_points["max_health"]))
	_apply(c, RebirthBook.allocate(c, "int", 4))
	_apply(c, RebirthBook.allocate(c, "wis", 3))
	var totals := StatCalculator.attribute_totals("warrior", RebirthBook.effective_attributes(c))
	var stats: Dictionary = Session.total_stats(false)["stats"]
	_eq("MP follows INT x 15 + WIS x 5 with the Rebirth Points counted", int(stats["max_mana"]), maxi(int(totals["int"]) * 15 + int(totals["wis"]) * 5, 100))
	_eq("the level-up attributes are not overwritten", [c["attributes"]["str"], c["attributes"]["vit"]], [100, 80])
	_eq("the effective attributes are the sum", [RebirthBook.effective_attributes(c)["vit"], RebirthBook.effective_attributes(c)["str"]], [86, 100])
	_apply(c, RebirthBook.allocate(c, "dex", 2))
	_eq("SP follows 125 + DEX x 5 + WIS x 2", int(Session.total_stats(false)["stats"]["max_stamina"]), 125 + int(StatCalculator.attribute_totals("warrior", RebirthBook.effective_attributes(c))["dex"]) * 5 + int(StatCalculator.attribute_totals("warrior", RebirthBook.effective_attributes(c))["wis"]) * 2)


func _test_redistribution() -> void:
	print("[rebirth] --- redistributing ---")
	var c := _character("healer", 1, 3)
	c["gold"] = 1000
	_eq("nothing allocated: nothing to reset", RebirthBook.reset_allocation(c)["error"], "NOTHING_TO_RESET")
	_apply(c, RebirthBook.allocate(c, "wis", 15))
	_eq("the price is 2,000 gold per rank (6,000 at rank 3)", RebirthBook.reset_price(c), 6000)
	_eq("too little gold is refused", RebirthBook.reset_allocation(c)["error"], "NOT_ENOUGH_GOLD")
	_eq("...and nothing was lost", RebirthBook.allocated_points(c), 15)
	c["gold"] = 10000
	var reset := RebirthBook.reset_allocation(c)
	_apply(c, reset)
	_eq("a reset gives the points back", [RebirthBook.allocated_points(c), RebirthBook.available_points(c)], [0, 15])
	_eq("...costs the gold", c["gold"], 4000)
	_eq("...and changes neither rank nor total points", [c["rebirth"], RebirthBook.total_points(c["rebirth"])], [3, 15])
	_eq("a reset never gives extra points", RebirthBook.available_points(c) <= RebirthBook.total_points(3), true)


# ---------- saving, loading, duplicates ----------

func _test_persistence_and_duplicates() -> void:
	print("[rebirth] --- saving, loading and duplicate requests ---")
	var c := _character("archer", 300, 1)
	_apply(c, RebirthBook.allocate(c, "dex", 3))
	c["rebirth_history"] = [{"rank": 1, "at": 5, "level_before": 300, "title": "Awakened"}]
	c["rebirth_claimed"] = [1]
	var saved := JSON.stringify(c)
	var loaded: Dictionary = JSON.parse_string(saved)
	Session.character = loaded
	Session._fill_missing_fields()
	var after: Dictionary = Session.character
	_eq("after saving and loading the rank is the same", after["rebirth"], 1)
	_eq("...the points spent are the same", after["rebirth_attributes"]["dex"], 3)
	_eq("...no extra points appeared (still 5 in total, 2 available)", [RebirthBook.total_points(after["rebirth"]), RebirthBook.available_points(after)], [5, 2])
	_eq("...the history and claims are kept", [after["rebirth_history"].size(), after["rebirth_claimed"]], [1, [1]])
	Session._fill_missing_fields()
	Session._fill_missing_fields()
	_eq("loading again and again never adds points", RebirthBook.available_points(Session.character), 2)

	# An old character with none of the fields gets safe defaults.
	Session.character = {"name": "Old", "class_id": "mage", "level": 10, "exp": 0, "rebirth": 0, "stat_points": 0, "gold": 0, "attributes": {}, "inventory": [], "equipment": {}}
	Session.slot = 1
	Session._fill_missing_fields()
	_eq("an older character gets zero Rebirth Points and no history", [RebirthBook.allocated_points(Session.character), Session.character["rebirth_history"], RebirthBook.available_points(Session.character)], [0, [], 0])

	# Session: the whole Rebirth as one change, and duplicate protection.
	var s := _character("rogue", 300, 0)
	_prepare(s)
	_events.clear()
	var listener := func(kind: String, data: Dictionary) -> void:
		if kind == "rebirth_completed":
			_events.append(data)
	_eq("subscribing once works", EventBus.subscribe(listener), true)
	_eq("subscribing the same listener twice is refused", EventBus.subscribe(listener), false)
	Session._rebirth_busy = true
	_eq("a request while one is running is refused", Session.perform_rebirth()["error"], "DUPLICATE")
	_eq("...and changed nothing", [Session.character["level"], Session.character["rebirth"]], [300, 0])
	Session._rebirth_busy = false
	var done := Session.perform_rebirth()
	_eq("the Session Rebirth works", done["ok"], true)
	_eq("...level 1, rank 1, 5 points, title unlocked", [Session.character["level"], Session.character["rebirth"], RebirthBook.available_points(Session.character), (Session.character["unlocks"]["titles"] as Array).has("title_awakened")], [1, 1, 5, true])
	_eq("...saved as one change", Session.has_unsaved_changes(), true)
	_eq("...an event was sent once", [_events.size(), _events[0]["rank"]], [1, 1])
	_eq("a second request straight after is refused", Session.perform_rebirth()["ok"], false)
	_eq("...no second event", _events.size(), 1)
	EventBus.unsubscribe(listener)
	_eq("unsubscribing works once", EventBus.unsubscribe(listener), false)

	# Allocation and reset through the Session.
	_eq("spending through the Session", Session.allocate_rebirth_points("agi", 2)["ok"], true)
	_eq("...is kept in the character", Session.character["rebirth_attributes"]["agi"], 2)
	Session.character["gold"] = 100000
	_eq("redistribution through the Session costs 2,000 for rank 1", [Session.reset_rebirth_allocation()["price"], Session.character["gold"]], [2000, 98000])

	# The trial through the Session.
	var t := _character("gunner", 300, 0)
	_eq("the trial through the Session gives the relic", [Session.complete_rebirth_trial(1)["ok"], Inventory.count(Session.character["inventory"], "relic_r01_awakened")], [true, 1])
	_eq("...and cannot be repeated", Session.complete_rebirth_trial(1)["ok"], false)
	_eq("selling sigils: the Session can buy them (15,000 each)", [Session.buy_rebirth_sigils(2)["ok"], Inventory.count(Session.character["inventory"], "rebirth_sigil"), Session.character["gold"]], [true, 2, 500000 - 30000])


# ---------- all nine classes ----------

func _test_all_classes() -> void:
	print("[rebirth] --- all nine classes ---")
	var classes := ["warrior", "mage", "archer", "rogue", "gunner", "healer", "extreme", "brawler", "necromancer"]
	_eq("there are exactly nine classes", DataRegistry.get_ids("classes").size(), 9)
	var all_ok := true
	for class_id in classes:
		var c := _character(class_id, 300, 0)
		_prepare(c)
		var result := RebirthBook.perform(c, 1)
		_apply(c, result)
		var allocated := RebirthBook.allocate(c, str(RebirthBook.rules()["recommended_builds"][class_id]["primary"][0]), 5)
		_apply(c, allocated)
		var stats: Dictionary = Session.total_stats(false)["stats"]
		var totals := StatCalculator.attribute_totals(class_id, RebirthBook.effective_attributes(c))
		if not (result["ok"] and c["rebirth"] == 1 and c["level"] == 1 and c["class_id"] == class_id and allocated["ok"]
				and int(stats["max_health"]) == int(totals["vit"]) * 20 and RebirthBook.available_points(c) == 0):
			all_ok = false
			print("[rebirth] class problem: ", class_id)
	_eq("every class can Rebirth, spend its 5 points, keep its class, and keeps HP = VIT x 20", all_ok, true)
	_eq("Mage stays Mage and Healer stays Healer", [DataRegistry.get_ids("classes").has("mage"), DataRegistry.get_ids("classes").has("healer"), DataRegistry.get_ids("classes").has("magician")], [true, true, false])
