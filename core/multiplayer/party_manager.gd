class_name PartyManager
extends RefCounted
## Party logic, in the same pure style as QuestTracker / Progression: every
## function takes the character state and returns new state. Party membership
## lives in the character's "party" field: {"leader": uid, "members": [uids]}.
## Party EXP bonus: +2% per member beyond the first, awarded to the killer.

const EXP_BONUS_PER_MEMBER := 0.02
const MAX_PARTY_SIZE := 6


## EXP multiplier for this character's party (solo = 1.0).
static func exp_multiplier(character: Dictionary) -> float:
	var count := members(character).size()
	if count <= 1:
		return 1.0
	return 1.0 + EXP_BONUS_PER_MEMBER * (count - 1)


## The party member ids. Empty when the character is solo.
static func members(character: Dictionary) -> Array:
	var party: Dictionary = character.get("party", {})
	if party.is_empty() or not party.get("id", ""):
		return []
	return (party.get("members", []) as Array).duplicate()


static func is_leader(character: Dictionary) -> bool:
	var party: Dictionary = character.get("party", {})
	return str(party.get("leader", "")) == str(party.get("id", "")) and not party.is_empty()


## Creates a party led by this character.
static func create(character: Dictionary, uid: String) -> Dictionary:
	if str(character.get("party", {}).get("id", "")) != "":
		return _fail("ALREADY_IN_PARTY", "Leave your current party first.")
	return {"ok": true, "party": {"id": uid, "leader": uid, "members": [uid]}}


## Joins another character's party by its leader id.
static func join(character: Dictionary, uid: String, leader_id: String) -> Dictionary:
	if leader_id == "":
		return _fail("NO_LEADER", "No party to join.")
	var current: Dictionary = character.get("party", {})
	if str(current.get("id", "")) == leader_id:
		return {"ok": true, "already": true, "party": current}
	return {"ok": true, "party": {"id": leader_id, "leader": leader_id, "members": [leader_id, uid]}}


static func leave(character: Dictionary, uid: String) -> Dictionary:
	var current: Dictionary = character.get("party", {})
	if current.is_empty():
		return {"ok": true, "already": true, "party": {}}
	return {"ok": true, "party": {}}


## Applies the party EXP bonus to a reward amount. Solo players get it unchanged.
static func bonus_exp(amount: int, character: Dictionary) -> int:
	return int(round(float(amount) * exp_multiplier(character)))


static func _fail(code: String, message: String) -> Dictionary:
	return {"ok": false, "error": code, "message": message}
