extends Node3D

@export var max_health: int = 999999
@export var enemy_name: String = "Training Dummy"
@export var enemy_portrait: Texture2D # Exported portrait property for the Inspector

# ---- Defender stats: change these in the Inspector to test crit/block/evade/parry ----
@export_group("Test Defense Stats")
@export var def_power: float = 0.0
@export var evasion: float = 0.0          # % chance the dummy EVADES your hit
@export var block_rate: float = 0.0       # % chance to BLOCK
@export var block_mitigation: float = 0.5 # 0.5 = blocked hits do 50% less
@export var parry_rate: float = 0.0       # % chance to PARRY (no damage)

# ---- DPS meter ----
@export_group("Fight Back Test (dummy attacks YOU)")
@export var attacks_player: bool = true
@export var attack_range: float = 4.0
@export var attack_cooldown: float = 2.0
@export var atk_power: float = 15.0
@export var accuracy: float = 100.0
@export var crit_chance: float = 20.0
@export var crit_damage: float = 150.0
## "Cycle" goes through every effect, one per attack, so you can see them all on your HUD
@export_enum("None", "Cycle", "Bleed", "Burn", "Poison", "Corruption", "Soul Rot", "Frostbite", "Electrified", "Curse", "Venom", "Wither", "Burning Wound", "Shadow Plague", "Hemorrhage", "Life Drain", "Mana Burn", "Stun", "Freeze", "Petrify", "Sleep", "Fear", "Root", "Slow", "Silence", "Disarm", "Knockback", "Knockdown", "Interrupt", "Blind", "Confusion", "Taunt", "Bind", "Airborne", "Suppression", "Displacement", "Forced March", "Weakness", "Vulnerability", "Armor Break", "Magic Resistance Break", "Curse of Frailty", "Marked", "Exposed", "Attack Power Reduction", "Magic Power Reduction", "Critical Resist Red.", "Critical Chance Red.", "Critical Damage Red.", "Defense Shatter", "Elemental Vulnerability", "Healing Reduction", "Sundered", "Attack Speed Reduction", "Cast Speed Reduction", "Accuracy Reduction", "Evasion Reduction", "Movement Impairment", "Exhaustion", "Mana Drain", "Energy Drain", "Cooldown Increase", "Skill Lock", "Resource Suppression", "Slow Recovery", "Weakened Evasion", "Reduced Range", "Recovery Block", "Shield", "Damage Reduction", "Defense Up", "Magic Resistance Up", "Elemental Resist Up", "Immunity", "Status Resistance", "Cleanse Protection", "Reflect", "Parry", "Evasion Up", "Block", "Unstoppable", "Invulnerability", "Anti-Critical", "Regeneration", "Mana Regeneration", "Energy Regeneration", "Healing Amplification", "Lifesteal", "Spell Vamp", "Recovery Boost", "Purification", "Rejuvenation", "Second Wind", "Attack Power Up", "Magic Power Up", "Haste", "Attack Speed Up", "Cast Speed Up", "Critical Chance Up", "Critical Damage Up", "Accuracy Up", "Penetration Up", "Elemental Infusion", "Damage Amplifications", "Combo Boost", "Berserk", "Battle Focus", "Empowerment", "Stealth", "Reveal", "Detection Up", "Invisibility", "Target Lock", "Disguise", "Silence Field", "Anti-Heal Aura", "Shadow Mark", "Soul Link", "Soul Burn", "Death Mark", "Doom", "Soul Seal", "Time Slow", "Temporal Freeze", "Shadow Corruption", "Lunar Blessing", "Eclipse", "Moon Curse", "Life Bond", "Soul Fracture", "Death Resistance", "Resurrection Sickness", "Boss Enrage") var attack_effect: String = "Cycle"
@export var effect_chance: float = 1.0    # 1.0 = always procs (for testing)
@export var keep_player_alive: bool = true # refills your HP when it drops below 30%

@export_group("Effects ON the dummy (test your HUD target row)")
## Applied to the dummy every time you hit it, no matter what weapon you hold
@export_enum("None", "Cycle", "Bleed", "Burn", "Poison", "Corruption", "Soul Rot", "Frostbite", "Electrified", "Curse", "Venom", "Wither", "Burning Wound", "Shadow Plague", "Hemorrhage", "Life Drain", "Mana Burn", "Stun", "Freeze", "Petrify", "Sleep", "Fear", "Root", "Slow", "Silence", "Disarm", "Knockback", "Knockdown", "Interrupt", "Blind", "Confusion", "Taunt", "Bind", "Airborne", "Suppression", "Displacement", "Forced March", "Weakness", "Vulnerability", "Armor Break", "Magic Resistance Break", "Curse of Frailty", "Marked", "Exposed", "Attack Power Reduction", "Magic Power Reduction", "Critical Resist Red.", "Critical Chance Red.", "Critical Damage Red.", "Defense Shatter", "Elemental Vulnerability", "Healing Reduction", "Sundered", "Attack Speed Reduction", "Cast Speed Reduction", "Accuracy Reduction", "Evasion Reduction", "Movement Impairment", "Exhaustion", "Mana Drain", "Energy Drain", "Cooldown Increase", "Skill Lock", "Resource Suppression", "Slow Recovery", "Weakened Evasion", "Reduced Range", "Recovery Block", "Shield", "Damage Reduction", "Defense Up", "Magic Resistance Up", "Elemental Resist Up", "Immunity", "Status Resistance", "Cleanse Protection", "Reflect", "Parry", "Evasion Up", "Block", "Unstoppable", "Invulnerability", "Anti-Critical", "Regeneration", "Mana Regeneration", "Energy Regeneration", "Healing Amplification", "Lifesteal", "Spell Vamp", "Recovery Boost", "Purification", "Rejuvenation", "Second Wind", "Attack Power Up", "Magic Power Up", "Haste", "Attack Speed Up", "Cast Speed Up", "Critical Chance Up", "Critical Damage Up", "Accuracy Up", "Penetration Up", "Elemental Infusion", "Damage Amplifications", "Combo Boost", "Berserk", "Battle Focus", "Empowerment", "Stealth", "Reveal", "Detection Up", "Invisibility", "Target Lock", "Disguise", "Silence Field", "Anti-Heal Aura", "Shadow Mark", "Soul Link", "Soul Burn", "Death Mark", "Doom", "Soul Seal", "Time Slow", "Temporal Freeze", "Shadow Corruption", "Lunar Blessing", "Eclipse", "Moon Curse", "Life Bond", "Soul Fracture", "Death Resistance", "Resurrection Sickness", "Boss Enrage") var test_effect_on_hit: String = "None"

@export_group("DPS Meter")
@export var show_dps_meter: bool = true
@export var idle_reset_time: float = 4.0  # seconds without a hit before the session ends
@export var meter_height: float = 3.3     # meter height above the dummy
@export var hit_wobble: bool = true       # little shake when hit

var health: int

# Session stats
var session_active: bool = false
var session_start_ms: int = 0
var last_hit_ms: int = 0
var total_damage: int = 0
var attacks: int = 0        # every swing, including misses
var hits: int = 0           # swings that dealt damage
var crits: int = 0
var blocks: int = 0
var procs: int = 0          # status effects triggered
var max_hit: int = 0

var _meter: Label3D
var _attack_timer: float = 1.0
var _attack_cycle: int = 0
var _hit_cycle: int = 0
const EFFECT_ORDER := ["Bleed", "Burn", "Poison", "Stun", "Freeze", "Silence", "Sundered", "Curse", "Regeneration", "Shield"]
var _wobble_tween: Tween
var _base_rot_z: float = 0.0

const FLOATING_TEXT_SCENE = preload("res://Scenes/floating_text.tscn")

# Reference to the dummy's physical collision body, so we can set its
# layer/mask to match the "enemies" collision setup used in enemy.gd.
@onready var static_body: StaticBody3D = get_node_or_null("StaticBody3D")

func _ready() -> void:
	health = max_health
	_base_rot_z = rotation.z
	add_to_group("enemy") # Allows your player's auto-attack loop to target it
	_setup_minimap_dot(Color.BLUE) # Adds a blue minimap dot
	_setup_collision_layers()
	_setup_meter()

func _process(delta: float) -> void:
	if session_active and Time.get_ticks_msec() - last_hit_ms > int(idle_reset_time * 1000.0):
		_end_session()
	if attacks_player:
		_attack_timer -= delta
		if _attack_timer <= 0.0:
			_try_attack_player()

# The dummy swings back at the player when in range (uses the same combat roll as real enemies)
func _try_attack_player() -> void:
	var player = get_tree().get_first_node_in_group("player")
	if player == null or not player is Node3D or player.get("is_dying") == true:
		_attack_timer = 0.5
		return
	if global_position.distance_to((player as Node3D).global_position) > attack_range:
		_attack_timer = 0.25
		return
	_attack_timer = attack_cooldown

	if keep_player_alive and float(PlayerData.health) < 0.3 * float(PlayerData.max_health):
		PlayerData.health = PlayerData.max_health

	var eff: String = _pick_effect(attack_effect, true)
	var atk := {"atk": atk_power * StatusEffects.outgoing_mult(self), "accuracy": accuracy,
		"crit_chance": crit_chance, "crit_dmg": crit_damage, "elem": "",
		"effect": eff, "effect_chance": effect_chance}
	var result: Dictionary = CombatResolver.resolve(atk, CombatResolver.player_as_defender())

	if result.outcome == "hit":
		result.damage = int(result.damage * StatusEffects.incoming_mult(player))
	CombatResolver.spawn_popups(self, (player as Node3D).global_position + Vector3(0, 2.5, 0), result, true)
	_play_hit_wobble(false)

	if result.outcome == "hit":
		if player.has_method("player_take_damage"):
			player.player_take_damage(result.damage, false)
		if result.effect != "":
			StatusEffects.apply(player, result.effect, atk_power)

func _pick_effect(mode: String, for_attack: bool) -> String:
	match mode:
		"None":
			return ""
		"Cycle":
			var i: int = _attack_cycle if for_attack else _hit_cycle
			if for_attack:
				_attack_cycle += 1
			else:
				_hit_cycle += 1
			return EFFECT_ORDER[i % EFFECT_ORDER.size()]
		_:
			return mode

func _setup_collision_layers() -> void:
	if not static_body:
		return
	
	# Same "enemies" layer used in enemy.gd (bit index 2 -> Project Settings layer 3).
	static_body.collision_layer = 1 << 2
	
	# Collide with world + player, but not with other bodies on the "enemies" layer.
	static_body.collision_mask = (1 << 0) | (1 << 1)

func _setup_minimap_dot(dot_color: Color) -> void:
	var marker_scene = load("res://Scenes/minimap_marker.tscn")
	if marker_scene:
		var marker = marker_scene.instantiate()
		add_child(marker)
		marker.position = Vector3(0, 1.8, 0) # Just above the dummy's head
		
		var mesh_instance = marker.get_child(0) as MeshInstance3D
		if mesh_instance:
			# Hide from main camera (Layer 1) and show only on minimap camera (Layer 2)
			mesh_instance.layers = 2
			
			var mat = StandardMaterial3D.new()
			mat.albedo_color = dot_color
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mesh_instance.material_override = mat

# ================== DAMAGE ==================

# Player's normal attack path (already rolled by CombatResolver)
func receive_player_hit(result: Dictionary) -> void:
	if result.outcome == "hit":
		result.damage = int(result.damage * StatusEffects.incoming_mult(self))   # Sundered
	CombatResolver.spawn_popups(self, global_position + Vector3(0, 2.0, 0), result, false)
	_start_session_if_needed()
	attacks += 1
	if result.outcome == "hit":
		_record_hit(int(result.damage), bool(result.is_crit), bool(result.is_blocked), str(result.effect) != "")
		if str(result.effect) != "":
			StatusEffects.apply(self, str(result.effect), float(result.get("atk", 0.0)))
		var forced: String = _pick_effect(test_effect_on_hit, false)
		if forced != "":
			StatusEffects.apply(self, forced, maxf(10.0, float(result.get("atk", 0.0))))
	_refresh_meter()

# Used by the player's roll so it knows the dummy's defense
func get_defender_stats() -> Dictionary:
	return {"def": def_power, "evasion": evasion, "block_rate": block_rate,
		"block_mit": block_mitigation, "parry_rate": parry_rate}

# Fallback for skills/other scripts that just call take_damage(amount)
func take_damage(amount: int, show_text: bool = true) -> void:
	if show_text:
		spawn_damage_text(amount, Color(1, 0.8, 0.2))
	_start_session_if_needed()
	attacks += 1
	_record_hit(amount, false, false, false)
	_refresh_meter()

func spawn_damage_text(value: float, color: Color) -> void:
	if FLOATING_TEXT_SCENE:
		var text_instance = FLOATING_TEXT_SCENE.instantiate()
		text_instance.text = str(int(value))
		text_instance.modulate = color
		get_parent().add_child(text_instance)
		text_instance.global_position = global_position + Vector3(0, 2.0, 0)

func _record_hit(dmg: int, is_crit: bool, is_blocked: bool, proc: bool) -> void:
	hits += 1
	total_damage += dmg
	max_hit = maxi(max_hit, dmg)
	if is_crit: crits += 1
	if is_blocked: blocks += 1
	if proc: procs += 1
	last_hit_ms = Time.get_ticks_msec()
	_play_hit_wobble(is_crit)

# ================== SESSION / DPS ==================

func _start_session_if_needed() -> void:
	if session_active:
		return
	session_active = true
	total_damage = 0
	attacks = 0
	hits = 0
	crits = 0
	blocks = 0
	procs = 0
	max_hit = 0
	session_start_ms = Time.get_ticks_msec()
	last_hit_ms = session_start_ms
	if _meter:
		_meter.modulate = Color.WHITE

func get_dps() -> float:
	if hits == 0:
		return 0.0
	var end_ms: int = Time.get_ticks_msec() if session_active else last_hit_ms
	var elapsed: float = maxf(1.0, float(end_ms - session_start_ms) / 1000.0)
	return float(total_damage) / elapsed

func _end_session() -> void:
	session_active = false
	if hits > 0:
		print("[Dummy] Session: %s dmg | %.1f DPS | %d/%d hits | %d crits | max %d" % [
			_fmt(total_damage), get_dps(), hits, attacks, crits, max_hit])
	if _meter:
		_meter.modulate = Color(1, 1, 1, 0.55) # dim = finished, kept on screen until next hit
		_refresh_meter()

func _refresh_meter() -> void:
	if not _meter:
		return
	var avg: int = int(float(total_damage) / hits) if hits > 0 else 0
	var crit_pct: float = (float(crits) / hits * 100.0) if hits > 0 else 0.0
	var t := "DPS: %.1f%s\n" % [get_dps(), "" if session_active else "  (final)"]
	t += "Total: %s   Max: %s   Avg: %s\n" % [_fmt(total_damage), _fmt(max_hit), _fmt(avg)]
	t += "Hits: %d/%d   Crit: %d (%.1f%%)   Block: %d" % [hits, attacks, crits, crit_pct, blocks]
	if procs > 0:
		t += "\nEffects: %d" % procs
	_meter.text = t

func _setup_meter() -> void:
	if not show_dps_meter:
		return
	_meter = Label3D.new()
	_meter.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_meter.no_depth_test = true
	_meter.shaded = false
	_meter.pixel_size = 0.005
	_meter.font_size = 40
	_meter.outline_size = 10
	_meter.modulate = Color(1, 1, 1, 0.0) # hidden until the first hit
	_meter.position = Vector3(0, meter_height, 0)
	add_child(_meter)

func _play_hit_wobble(is_crit: bool) -> void:
	if not hit_wobble:
		return
	if _wobble_tween:
		_wobble_tween.kill()
	var amt: float = deg_to_rad(7.0 if is_crit else 4.0)
	_wobble_tween = create_tween()
	_wobble_tween.tween_property(self, "rotation:z", _base_rot_z + amt, 0.05)
	_wobble_tween.tween_property(self, "rotation:z", _base_rot_z - amt * 0.6, 0.08)
	_wobble_tween.tween_property(self, "rotation:z", _base_rot_z, 0.12)

func _fmt(n: float) -> String:
	var s := str(int(n))
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return out

func reset_enemy() -> void:
	health = max_health
	StatusEffects.clear_all(self)
	session_active = false
	hits = 0
	attacks = 0
	total_damage = 0
	if _meter:
		_meter.modulate = Color(1, 1, 1, 0.0)
