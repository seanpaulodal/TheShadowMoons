class_name PartyBook
extends RefCounted
## Parties as pure logic: members, the leader, the leader's sharing rules, and how a
## kill's EXP, gold and items are shared. A party is a Dictionary:
##   {"id", "leader", "members": [{"id","name","class_id","level"}...],
##    "loot_mode", "exp_mode", "gold_mode", "rr_index"}
## Nothing here talks to a network. Live parties will use the same functions with the
## online backend deciding who is in the party (see data/party/TSM_Party_Rules.json).

const MESSAGES := {
	"PARTY_FULL": "The party is full.",
	"ALREADY_IN": "That player is already in the party.",
	"NOT_IN_PARTY": "That player is not in the party.",
	"NOT_LEADER": "Only the party leader can do that.",
	"BAD_MODE": "That sharing rule is not allowed.",
	"BAD_RULE": "Unknown rule.",
}


static func rules() -> Dictionary:
	return DataRegistry.get_config("party_rules")


static func _fail(code: String) -> Dictionary:
	return {"ok": false, "error": code, "message": str(MESSAGES.get(code, "That did not work."))}


# ---------- members ----------

static func create(leader: Dictionary, party_id: String = "party") -> Dictionary:
	return {"id": party_id, "leader": str(leader["id"]), "members": [leader.duplicate(true)],
			"loot_mode": str(rules().get("default_loot_mode", "free_for_all")),
			"exp_mode": str(rules().get("default_exp_mode", "split_equal")),
			"gold_mode": str(rules().get("default_gold_mode", "split_equal")), "rr_index": 0}


static func size(party: Dictionary) -> int:
	return (party.get("members", []) as Array).size()


static func member_ids(party: Dictionary) -> Array:
	var ids: Array = []
	for member in party.get("members", []):
		ids.append(str(member["id"]))
	return ids


static func has_member(party: Dictionary, member_id: String) -> bool:
	return member_ids(party).has(member_id)


static func is_leader(party: Dictionary, member_id: String) -> bool:
	return str(party.get("leader", "")) == member_id


static func max_members() -> int:
	return int(rules().get("max_members", 6))


## Adds a member (the leader's invitation was accepted). Returns {"ok", "party"} or a failure.
static func add_member(party: Dictionary, member: Dictionary) -> Dictionary:
	if has_member(party, str(member["id"])):
		return _fail("ALREADY_IN")
	if size(party) >= max_members():
		return _fail("PARTY_FULL")
	var updated := party.duplicate(true)
	updated["members"].append(member.duplicate(true))
	return {"ok": true, "party": updated}


## A member leaves, or the leader removes a member (`by_id` is who asked).
## When the leader leaves, the next member becomes leader. An empty party is gone ({}).
static func remove_member(party: Dictionary, member_id: String, by_id: String) -> Dictionary:
	if not has_member(party, member_id):
		return _fail("NOT_IN_PARTY")
	if by_id != member_id and not is_leader(party, by_id):
		return _fail("NOT_LEADER")
	var updated := party.duplicate(true)
	var kept: Array = []
	for member in updated["members"]:
		if str(member["id"]) != member_id:
			kept.append(member)
	if kept.is_empty():
		return {"ok": true, "party": {}}
	updated["members"] = kept
	if str(updated["leader"]) == member_id:
		updated["leader"] = str(kept[0]["id"])
	updated["rr_index"] = int(updated.get("rr_index", 0)) % kept.size()
	return {"ok": true, "party": updated}


## The leader chooses how rewards are shared: key is "loot_mode", "exp_mode" or "gold_mode".
static func set_rule(party: Dictionary, by_id: String, key: String, value: String) -> Dictionary:
	if not is_leader(party, by_id):
		return _fail("NOT_LEADER")
	if not ["loot_mode", "exp_mode", "gold_mode"].has(key):
		return _fail("BAD_RULE")
	var allowed_key := "allowed_%ss" % key
	if not (rules().get(allowed_key, []) as Array).has(value):
		return _fail("BAD_MODE")
	var updated := party.duplicate(true)
	updated[key] = value
	return {"ok": true, "party": updated}


# ---------- difficulty ----------

## How much tougher enemies spawned for a party are: {"hp": x, "atk": y}. A party of one is 1.0 / 1.0.
static func enemy_scale(party_size: int) -> Dictionary:
	var extra := float(maxi(0, party_size - 1))
	return {"hp": 1.0 + float(rules().get("enemy_hp_per_extra_member", 0.35)) * extra,
			"atk": 1.0 + float(rules().get("enemy_atk_per_extra_member", 0.1)) * extra}


# ---------- sharing a kill ----------

## Members who share in a kill: they dealt damage, or were nearby, and are alive.
## `participants` is {member_id: {"damage": float, "nearby": bool, "alive": bool}}.
static func eligible_ids(party: Dictionary, participants: Dictionary) -> Array:
	var result: Array = []
	for member_id in member_ids(party):
		var entry: Dictionary = participants.get(member_id, {})
		if entry.is_empty() or not bool(entry.get("alive", true)):
			continue
		if float(entry.get("damage", 0.0)) > 0.0 or bool(entry.get("nearby", false)):
			result.append(member_id)
	return result


## Splits a whole number between members: equally, or by damage dealt. The shares always
## add up to exactly `total` (the largest remainders get the leftover points).
static func split(total: int, ids: Array, participants: Dictionary, mode: String) -> Dictionary:
	var shares := {}
	if ids.is_empty() or total <= 0:
		for member_id in ids:
			shares[member_id] = 0
		return shares
	var weights := {}
	var weight_sum := 0.0
	for member_id in ids:
		var weight := 1.0
		if mode == "by_damage":
			weight = maxf(0.0, float(participants.get(member_id, {}).get("damage", 0.0)))
		weights[member_id] = weight
		weight_sum += weight
	if weight_sum <= 0.0:
		for member_id in ids:
			weights[member_id] = 1.0
		weight_sum = float(ids.size())
	var given := 0
	var remainders: Array = []
	for member_id in ids:
		var exact := float(total) * float(weights[member_id]) / weight_sum
		shares[member_id] = int(floor(exact))
		given += int(shares[member_id])
		remainders.append([exact - floor(exact), member_id])
	remainders.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var left := total - given
	var index := 0
	while left > 0:
		shares[remainders[index % remainders.size()][1]] = int(shares[remainders[index % remainders.size()][1]]) + 1
		left -= 1
		index += 1
	return shares


## Shares a kill's rewards ({"exp", "gold", "items": [{"item_id", "qty"}]}).
## Returns {"exp": {id: n}, "gold": {id: n}, "items": {id: [entries]}, "ground": [entries],
## "eligible": [ids], "party": the party with its round-robin position moved on}.
## "ground" items are left on the ground for anyone to pick up (free for all).
static func distribute(party: Dictionary, rewards: Dictionary, participants: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var updated := party.duplicate(true)
	var ids := eligible_ids(party, participants)
	var result := {"exp": {}, "gold": {}, "items": {}, "ground": [], "eligible": ids, "party": updated}
	if ids.is_empty():
		result["ground"] = (rewards.get("items", []) as Array).duplicate(true)
		return result
	var pool_exp := ExpRules.exp_for_kill(int(rewards.get("exp", 0)), size(party))
	result["exp"] = split(pool_exp, ids, participants, str(party.get("exp_mode", "split_equal")))
	result["gold"] = split(int(rewards.get("gold", 0)), ids, participants, str(party.get("gold_mode", "split_equal")))
	for member_id in ids:
		result["items"][member_id] = []
	var copy_types: Array = rules().get("shared_copy_types", [])
	var mode := str(party.get("loot_mode", "free_for_all"))
	var rolls := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		rolls.randomize()
	for entry in rewards.get("items", []):
		var item_type := str(ItemDB.row(str(entry["item_id"])).get("item_type", ""))
		if copy_types.has(item_type):
			for member_id in ids:                      # personal items: one for each member
				result["items"][member_id].append(entry.duplicate())
			continue
		match mode:
			"round_robin":
				var turn := int(updated.get("rr_index", 0)) % ids.size()
				result["items"][ids[turn]].append(entry.duplicate())
				updated["rr_index"] = (turn + 1) % maxi(1, size(party))
			"random":
				result["items"][ids[rolls.randi() % ids.size()]].append(entry.duplicate())
			"leader":
				var leader_id := str(party.get("leader", ""))
				result["items"][leader_id if ids.has(leader_id) else ids[0]].append(entry.duplicate())
			_:
				result["ground"].append(entry.duplicate())
	result["party"] = updated
	return result


## Problems with the rules data.
static func validate() -> Array:
	var errors: Array = []
	var data := rules()
	if int(data.get("max_members", 0)) < 2:
		errors.append("max_members must be at least 2")
	for key in ["loot", "exp", "gold"]:
		var allowed: Array = data.get("allowed_%s_modes" % key, [])
		if allowed.is_empty():
			errors.append("allowed_%s_modes is empty" % key)
		if not allowed.has(str(data.get("default_%s_mode" % key, ""))):
			errors.append("default_%s_mode is not an allowed mode" % key)
	if float(data.get("enemy_hp_per_extra_member", 0.0)) < 0.0 or float(data.get("enemy_atk_per_extra_member", 0.0)) < 0.0:
		errors.append("enemy scaling cannot be negative")
	return errors
