class_name ShadowVision
extends RefCounted
## Shadow Vision (redesigned): a short-lived scan that reveals the target's
## element, its weaknesses, resistances and immunities, plus level — the data
## you need to pick the next attack. It reads the same elemental rules the
## damage formula uses, so what it shows is exactly what combat applies.
##
## State lives in the character's "settings.shadow_vision" so it persists:
##   {"active_until": unix, "cooldown_until": unix}

const UNLOCK_LEVEL := 50

## Tunable defaults. Can be overridden by a "vision_rules" config file
## (data/TSM_Vision_Rules.json) loaded through DataRegistry.
const DEFAULTS := {
	"mana_cost": 25.0,
	"duration": 15.0,        # seconds the scan stays active
	"cooldown": 60.0,       # seconds between scans
	"reveal_radius": 25.0,  # meters: enemies in range are revealed
}


static func rules() -> Dictionary:
	var r := DEFAULTS.duplicate()
	# vision_rules is optional: an empty result just means defaults stand.
	var file := "res://data/TSM_Vision_Rules.json"
	if FileAccess.file_exists(file):
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(file)) == OK and json.data is Dictionary:
			r.merge(json.data, false)
	return r


static func is_unlocked(character: Dictionary) -> bool:
	return int(character.get("level", 1)) >= UNLOCK_LEVEL


## The scan result for one enemy: its elements, what it is weak to / resists /
## immune to, its level, and the best elements to hit it with.
static func reveal_enemy(enemy_id: String, level: int) -> Dictionary:
	var profile := ElementalSystem.profile_for_enemy(enemy_id)
	var weak: Array = profile.get("weak", [])
	var resist: Array = profile.get("resist", [])
	var immune: Array = profile.get("immune", [])
	var multipliers: Dictionary = DataRegistry.get_config("element_rules").get("multipliers", {})
	return {
		"enemy_id": enemy_id,
		"level": level,
		"elements": profile.get("elements", []),
		"weak": weak,
		"resist": resist,
		"immune": immune,
		"weak_multiplier": float(multipliers.get("weak", 1.5)),
		"resist_multiplier": float(multipliers.get("resist", 0.5)),
		"best_attacks": _best_elements(weak, resist),
	}


## Strongest options first: exploit weaknesses; otherwise pick elements the
## target does not resist (up to three).
static func _best_elements(weak: Array, resist: Array) -> Array:
	if not weak.is_empty():
		return weak.duplicate()
	var known: Array = (DataRegistry.get_config("element_rules").get("elements", {}) as Dictionary).keys()
	var out: Array = []
	for element in known:
		if str(element) == "physical" or resist.has(element):
			continue
		out.append(element)
		if out.size() >= 3:
			break
	return out


## Should the vision be active right now? `now` is unix seconds (-1 = real clock).
static func is_active(character: Dictionary, now: int = -1) -> bool:
	var t := now if now >= 0 else int(Time.get_unix_time_from_system())
	var vision: Dictionary = character.get("settings", {}).get("shadow_vision", {})
	return int(vision.get("active_until", 0)) > t


## Can the player start a scan? Unlock level, mana and cooldown must all hold.
static func can_activate(character: Dictionary, current_mana: float, now: int = -1) -> Dictionary:
	if not is_unlocked(character):
		return _fail("LOCKED", "Shadow Vision unlocks at level %d (you are %d)." %
				[UNLOCK_LEVEL, int(character.get("level", 1))])
	var r := rules()
	if current_mana < float(r["mana_cost"]):
		return _fail("NOT_ENOUGH_MANA", "Need %.0f mana (have %.0f)." % [float(r["mana_cost"]), current_mana])
	var t := now if now >= 0 else int(Time.get_unix_time_from_system())
	if seconds_left(character, "cooldown", t) > 0:
		return _fail("COOLDOWN", "Scan on cooldown (%d s left)." % seconds_left(character, "cooldown", t))
	return {"ok": true, "mana_cost": float(r["mana_cost"])}


## Starts a scan. The caller drains the mana and commits the returned settings.
static func activate(character: Dictionary, now: int = -1) -> Dictionary:
	var t := now if now >= 0 else int(Time.get_unix_time_from_system())
	var r := rules()
	var settings: Dictionary = character.get("settings", {}).duplicate(true)
	var vision: Dictionary = settings.get("shadow_vision", {})
	# While active, refreshing extends the window from now instead of stacking.
	var active_until := maxi(int(vision.get("active_until", 0)), 0)
	if active_until > t:
		active_until = t
	settings["shadow_vision"] = {
		"active_until": active_until + int(r["duration"]),
		"cooldown_until": maxi(int(vision.get("cooldown_until", 0)), t) + int(r["cooldown"]),
	}
	return {"ok": true, "settings": settings, "duration": int(r["duration"])}


static func seconds_left(character: Dictionary, kind: String, now: int = -1) -> int:
	var t := now if now >= 0 else int(Time.get_unix_time_from_system())
	var vision: Dictionary = character.get("settings", {}).get("shadow_vision", {})
	return maxi(0, int(vision.get(kind + "_until", 0)) - t)


static func _fail(code: String, message: String) -> Dictionary:
	return {"ok": false, "error": code, "message": message}
