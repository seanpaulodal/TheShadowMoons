extends Node
## DEV ONLY. Checks parties: members and the leader, the leader's sharing rules,
## EXP, gold and item sharing (exact totals, no duplicated rewards), enemy scaling for
## a party, and that playing alone is unchanged. Live multiplayer needs the online
## backend; this runs the same rules locally with simulated members. Run with F6.

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	await get_tree().process_frame
	Session.save_enabled = false
	_test_members_and_leader()
	_test_rules()
	_test_exp_and_gold()
	_test_items()
	_test_invariants()
	_test_scaling()
	await _test_in_game()
	Session.save_enabled = true
	Session.clear()
	print("[party] RESULT: %d passed, %d failed" % [_passed, _failed])


func _eq(label: String, got: Variant, expected: Variant) -> void:
	_report(label, got == expected, "expected %s, got %s" % [str(expected), str(got)])


func _report(label: String, passed: bool, detail: String = "") -> void:
	if passed:
		_passed += 1
		print("[party] PASS  ", label)
	else:
		_failed += 1
		print("[party] FAIL  %s  (%s)" % [label, detail])


func _member(id: String, level: int = 100) -> Dictionary:
	return {"id": id, "name": id.capitalize(), "class_id": "warrior", "level": level}


func _party(count: int) -> Dictionary:
	var party := PartyBook.create(_member("a"), "p1")
	for i in range(1, count):
		party = PartyBook.add_member(party, _member(String.chr(97 + i)))["party"]
	return party


func _all_present(party: Dictionary, damage: Dictionary = {}) -> Dictionary:
	var result := {}
	for id in PartyBook.member_ids(party):
		result[id] = {"damage": float(damage.get(id, 1.0)), "nearby": true, "alive": true}
	return result


func _sum(shares: Dictionary) -> int:
	var total := 0
	for key in shares:
		total += int(shares[key])
	return total


# ---------- members ----------

func _test_members_and_leader() -> void:
	print("[party] --- members and the leader ---")
	_eq("the rules data has no errors", PartyBook.validate(), [])
	var party := PartyBook.create(_member("a"), "p1")
	_eq("a new party has one member, its leader", [PartyBook.size(party), PartyBook.is_leader(party, "a")], [1, true])
	_eq("...with the default sharing rules", [party["loot_mode"], party["exp_mode"], party["gold_mode"]], ["free_for_all", "split_equal", "split_equal"])
	for id in ["b", "c", "d", "e", "f"]:
		party = PartyBook.add_member(party, _member(id))["party"]
	_eq("six members fit", PartyBook.size(party), 6)
	_eq("a seventh is refused", PartyBook.add_member(party, _member("g"))["error"], "PARTY_FULL")
	_eq("the same player twice is refused", PartyBook.add_member(party, _member("b"))["error"], "ALREADY_IN")
	_eq("the original party is never changed by working with it", PartyBook.size(party), 6)
	_eq("only the leader can remove someone else", PartyBook.remove_member(party, "c", "b")["error"], "NOT_LEADER")
	var kicked := PartyBook.remove_member(party, "c", "a")
	_eq("the leader can remove a member", [kicked["ok"], PartyBook.has_member(kicked["party"], "c"), PartyBook.size(kicked["party"])], [true, false, 5])
	var left := PartyBook.remove_member(party, "d", "d")
	_eq("a member can leave", PartyBook.has_member(left["party"], "d"), false)
	_eq("removing someone who is not there is refused", PartyBook.remove_member(party, "zzz", "a")["error"], "NOT_IN_PARTY")
	var leaderless: Dictionary = PartyBook.remove_member(party, "a", "a")["party"]
	_eq("when the leader leaves the next member leads", [PartyBook.is_leader(leaderless, "b"), PartyBook.size(leaderless)], [true, 5])
	var alone := PartyBook.create(_member("a"))
	_eq("the last member leaving ends the party", PartyBook.remove_member(alone, "a", "a")["party"], {})


func _test_rules() -> void:
	print("[party] --- the leader's rules ---")
	var party := _party(3)
	_eq("the leader can choose round robin", PartyBook.set_rule(party, "a", "loot_mode", "round_robin")["party"]["loot_mode"], "round_robin")
	_eq("a member cannot", PartyBook.set_rule(party, "b", "loot_mode", "random")["error"], "NOT_LEADER")
	_eq("a rule that does not exist is refused", PartyBook.set_rule(party, "a", "loot_mode", "steal")["error"], "BAD_MODE")
	_eq("an unknown setting is refused", PartyBook.set_rule(party, "a", "weather", "rain")["error"], "BAD_RULE")
	_eq("EXP can be shared by damage", PartyBook.set_rule(party, "a", "exp_mode", "by_damage")["party"]["exp_mode"], "by_damage")
	_eq("the original is unchanged by that", party["exp_mode"], "split_equal")


# ---------- EXP and gold ----------

func _test_exp_and_gold() -> void:
	print("[party] --- EXP and gold ---")
	var solo := PartyBook.create(_member("a"))
	var solo_result := PartyBook.distribute(solo, {"exp": 1000, "gold": 500, "items": []}, _all_present(solo))
	_eq("alone: the whole EXP and gold, as before", [solo_result["exp"]["a"], solo_result["gold"]["a"]], [ExpRules.exp_for_kill(1000, 1), 500])
	var party := _party(4)
	var shared := PartyBook.distribute(party, {"exp": 1000, "gold": 500, "items": []}, _all_present(party))
	var pool := ExpRules.exp_for_kill(1000, 4)
	_eq("4 members: the pool has the party bonus (6%)", pool, 1060)
	_eq("...split equally: 265 each", [shared["exp"]["a"], shared["exp"]["b"], shared["exp"]["c"], shared["exp"]["d"]], [265, 265, 265, 265])
	_eq("...gold 125 each", shared["gold"]["a"], 125)
	var three := _party(3)
	var odd := PartyBook.distribute(three, {"exp": 1000, "gold": 100, "items": []}, _all_present(three))
	_eq("a pool that does not divide evenly still adds up exactly", [_sum(odd["exp"]), _sum(odd["gold"])], [ExpRules.exp_for_kill(1000, 3), 100])
	var by_damage: Dictionary = PartyBook.set_rule(three, "a", "exp_mode", "by_damage")["party"]
	by_damage = PartyBook.set_rule(by_damage, "a", "gold_mode", "by_damage")["party"]
	var weighted := PartyBook.distribute(by_damage, {"exp": 1000, "gold": 1000, "items": []}, _all_present(by_damage, {"a": 300.0, "b": 100.0, "c": 0.0}))
	_eq("by damage: the biggest hitter gets the most", weighted["exp"]["a"] > weighted["exp"]["b"] and weighted["exp"]["b"] > weighted["exp"]["c"], true)
	_eq("...and the totals are still exact", [_sum(weighted["exp"]), _sum(weighted["gold"])], [ExpRules.exp_for_kill(1000, 3), 1000])
	_eq("...75% / 25% / 0% of the gold", [weighted["gold"]["a"], weighted["gold"]["b"], weighted["gold"]["c"]], [750, 250, 0])
	var nobody_hit := PartyBook.distribute(by_damage, {"exp": 100, "gold": 90, "items": []}, _all_present(by_damage, {"a": 0.0, "b": 0.0, "c": 0.0}))
	_eq("with no damage recorded it falls back to equal shares", [nobody_hit["gold"]["a"], nobody_hit["gold"]["b"], nobody_hit["gold"]["c"]], [30, 30, 30])
	var away := _all_present(party)
	away["c"] = {"damage": 0.0, "nearby": false, "alive": true}
	away["d"] = {"damage": 5.0, "nearby": true, "alive": false}
	var some := PartyBook.distribute(party, {"exp": 1000, "gold": 100, "items": []}, away)
	_eq("a member who is far away and did nothing, or who is dead, gets no share", [some["eligible"], some["exp"].has("c"), some["exp"].has("d")], [["a", "b"], false, false])
	_eq("...the others share it all", _sum(some["exp"]), pool)
	var none := PartyBook.distribute(party, {"exp": 1000, "gold": 100, "items": [{"item_id": "healing_potion", "qty": 1}]}, {})
	_eq("if nobody is eligible nothing is lost: items stay on the ground", [none["eligible"], none["ground"].size()], [[], 1])


# ---------- items ----------

func _test_items() -> void:
	print("[party] --- items ---")
	var party := _party(3)
	var drops: Array = [{"item_id": "iron_sword", "qty": 1}, {"item_id": "healing_potion", "qty": 2}, {"item_id": "mana_potion", "qty": 1}, {"item_id": "leather_cap", "qty": 1}]
	var free := PartyBook.distribute(party, {"exp": 0, "gold": 0, "items": drops}, _all_present(party))
	_eq("free for all: everything stays on the ground", [free["ground"].size(), _sum_items(free["items"])], [4, 0])
	var rr_party: Dictionary = PartyBook.set_rule(party, "a", "loot_mode", "round_robin")["party"]
	var rr := PartyBook.distribute(rr_party, {"exp": 0, "gold": 0, "items": drops}, _all_present(rr_party))
	_eq("round robin: a, b, c, a", [rr["items"]["a"].size(), rr["items"]["b"].size(), rr["items"]["c"].size()], [2, 1, 1])
	_eq("...each item once (nothing duplicated or lost)", [_sum_items(rr["items"]), rr["ground"].size()], [4, 0])
	_eq("...the first item went to a, the second to b", [rr["items"]["a"][0]["item_id"], rr["items"]["b"][0]["item_id"]], ["iron_sword", "healing_potion"])
	var next_kill := PartyBook.distribute(rr["party"], {"exp": 0, "gold": 0, "items": [{"item_id": "iron_sword", "qty": 1}]}, _all_present(rr_party))
	_eq("...and it carries on from there on the next kill (b is next)", next_kill["items"]["b"].size(), 1)
	var leader_party: Dictionary = PartyBook.set_rule(party, "a", "loot_mode", "leader")["party"]
	var to_leader := PartyBook.distribute(leader_party, {"exp": 0, "gold": 0, "items": drops}, _all_present(leader_party))
	_eq("leader: everything goes to the leader", to_leader["items"]["a"].size(), 4)
	var random_party: Dictionary = PartyBook.set_rule(party, "a", "loot_mode", "random")["party"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var random_result := PartyBook.distribute(random_party, {"exp": 0, "gold": 0, "items": drops}, _all_present(random_party), rng)
	_eq("random: each item goes to exactly one member", [_sum_items(random_result["items"]), random_result["ground"].size()], [4, 0])
	var quest_drop: Array = [{"item_id": "quest_sealed_letter", "qty": 1}]
	var copies := PartyBook.distribute(leader_party, {"exp": 0, "gold": 0, "items": quest_drop}, _all_present(leader_party))
	_eq("a quest item is personal: every member gets their own, whatever the rule", [copies["items"]["a"].size(), copies["items"]["b"].size(), copies["items"]["c"].size()], [1, 1, 1])
	var absent := _all_present(rr_party)
	absent["b"] = {"damage": 0.0, "nearby": false, "alive": true}
	var skipping := PartyBook.distribute(rr_party, {"exp": 0, "gold": 0, "items": drops}, absent)
	_eq("a member who is not eligible gets no items", skipping["items"].has("b"), false)
	_eq("...and every item still goes to someone", _sum_items(skipping["items"]), 4)


func _sum_items(assigned: Dictionary) -> int:
	var count := 0
	for key in assigned:
		count += (assigned[key] as Array).size()
	return count


func _test_invariants() -> void:
	print("[party] --- nothing is ever created or lost (300 random kills) ---")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ok := true
	var modes := ["free_for_all", "round_robin", "random", "leader"]
	var share_modes := ["split_equal", "by_damage"]
	for round in 300:
		var party := _party(rng.randi_range(1, 6))
		party["loot_mode"] = modes[rng.randi() % 4]
		party["exp_mode"] = share_modes[rng.randi() % 2]
		party["gold_mode"] = share_modes[rng.randi() % 2]
		var damage := {}
		for id in PartyBook.member_ids(party):
			damage[id] = float(rng.randi_range(0, 500))
		var drops: Array = []
		for i in rng.randi_range(0, 5):
			drops.append({"item_id": "healing_potion", "qty": rng.randi_range(1, 3)})
		var exp_base := rng.randi_range(0, 100000)
		var gold := rng.randi_range(0, 5000)
		var result := PartyBook.distribute(party, {"exp": exp_base, "gold": gold, "items": drops}, _all_present(party, damage), rng)
		if _sum(result["exp"]) != ExpRules.exp_for_kill(exp_base, PartyBook.size(party)) or _sum(result["gold"]) != gold:
			ok = false
		if _sum_items(result["items"]) + (result["ground"] as Array).size() != drops.size():
			ok = false
		for member_id in result["exp"]:
			if int(result["exp"][member_id]) < 0 or int(result["gold"][member_id]) < 0:
				ok = false
	_eq("EXP and gold always add up exactly, items are never duplicated or lost, nothing is negative", ok, true)


# ---------- difficulty ----------

func _test_scaling() -> void:
	print("[party] --- party difficulty ---")
	_eq("alone: no change", PartyBook.enemy_scale(1), {"hp": 1.0, "atk": 1.0})
	_eq("two players: enemies have 35% more health and hit 10% harder", [snappedf(PartyBook.enemy_scale(2)["hp"], 0.001), snappedf(PartyBook.enemy_scale(2)["atk"], 0.001)], [1.35, 1.1])
	_eq("six players: 175% more health", snappedf(PartyBook.enemy_scale(6)["hp"], 0.001), 2.75)
	var helps := true
	var not_trivial := true
	for members in range(2, 7):
		var advantage := float(members) / float(PartyBook.enemy_scale(members)["hp"])          # damage grows with members, health grows slower
		if advantage <= 1.0:
			helps = false
		if advantage >= float(members):
			not_trivial = false
	_eq("a bigger party always has an advantage over one player (more damage than the extra health)", helps, true)
	_eq("...but never as much as the extra players alone would give (it does not become trivial)", not_trivial, true)
	_eq("a bigger party has a bigger advantage", float(6) / PartyBook.enemy_scale(6)["hp"] > float(3) / PartyBook.enemy_scale(3)["hp"], true)


# ---------- in the game ----------

func _test_in_game() -> void:
	print("[party] --- in the game ---")
	Session.character = {"name": "Fighter", "class_id": "warrior", "level": 50, "exp": 0, "rebirth": 0, "stat_points": 0, "gold": 0,
			"attributes": {}, "inventory": [], "equipment": {}}
	Session.slot = 1
	Session._fill_missing_fields()
	Session.party = {}
	_eq("playing alone the party size is 1", [Session.party_size(), ExpRules.current_party_size()], [1, 1])
	_eq("...and the EXP bonus is 1.0", ExpRules.party_multiplier(ExpRules.current_party_size()), 1.0)
	_eq("you cannot add to a party you are not in", Session.party_add_member(_member("x"))["error"], "NO_PARTY")
	_eq("you can start one", Session.create_party()["ok"], true)
	_eq("...and not a second", Session.create_party()["error"], "ALREADY_IN")
	_eq("...you are its leader", PartyBook.is_leader(Session.party, "local"), true)
	Session.party_add_member(_member("b"))
	Session.party_add_member(_member("c"))
	_eq("three in the party: the game uses that size", [Session.party_size(), ExpRules.current_party_size()], [3, 3])
	_eq("the leader sets the rules (round robin loot)", Session.party_set_rule("loot_mode", "round_robin")["ok"], true)

	var root := Node3D.new()
	add_child(root)
	var player_stub := Node3D.new()
	root.add_child(player_stub)
	var enemy := Enemy.new()
	enemy.setup("green_goblin", Vector3.ZERO, root)
	root.add_child(enemy)
	await get_tree().process_frame
	var row := DataRegistry.get_enemy("green_goblin")
	_eq("an enemy that appears for a party of 3 has 70% more health", enemy.combatant.max_health(), roundi(float(int(float(row["max_health"]))) * 1.7))
	_report("...and hits 20% harder", float(enemy.combatant.stats["atk_power"]) > float(row["atk_power"]) * 1.19, str(enemy.combatant.stats["atk_power"]))
	enemy.set_physics_process(false)
	enemy.test_loot_rolls = {}
	var exp_before: int = Session.character["exp"]
	var gold_before: int = Session.character["gold"]
	enemy.combatant.last_attacker = Combatant.new()
	enemy.combatant.last_attacker.team = "player"
	var rewards_exp := int(float(row["xp_reward"]))
	enemy.combatant.take_damage(enemy.combatant.hp)
	await get_tree().process_frame
	var expected_pool := ExpRules.exp_for_kill(rewards_exp, 3)
	var got_exp: int = int(Session.character["exp"]) - exp_before + (int(Session.character["level"]) - 50) * 0
	_report("killing it gives the local player ONE THIRD of the pool, not all of it (about %d of %d)" % [expected_pool / 3, expected_pool], got_exp <= expected_pool / 3 + 1 and got_exp >= expected_pool / 3 - 1, "got %d" % got_exp)
	_report("gold is shared too", int(Session.character["gold"]) - gold_before <= int(float(row["gold_max"])) / 3 + 1)

	Session.leave_party()
	_eq("leaving the party makes you the only one again (the others lead on)", [Session.party_size() >= 1, PartyBook.has_member(Session.party, "local")], [true, false])
	Session.party = {}
	_eq("with no party the size is 1 again", [Session.party_size(), ExpRules.current_party_size()], [1, 1])
	var solo := Enemy.new()
	solo.setup("green_goblin", Vector3(5, 0, 0), root)
	root.add_child(solo)
	await get_tree().process_frame
	_eq("an enemy for a solo player is exactly as before", solo.combatant.max_health(), int(float(row["max_health"])))
	root.queue_free()
