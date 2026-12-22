class_name ShadowVisionOverlay
extends CanvasLayer
## Full-screen post-process for the Shadow Vision ability.
## When enabled, applies the shadow_vision.gdshader to reveal enemy silhouettes
## through walls and dim the world in purple tones.
##
## Required texture (assign before use):
##   res://Shaders/shadow_vision_noise.png  — simple grayscale noise for tendrils
## If missing, the shader falls back gracefully (noise uniform has no default).

const SHADER_PATH := "res://Shaders/shadow_vision.gdshader"

var active: bool = false
var fade_speed: float = 0.5

var _color_rect: ColorRect
var _shader_material: ShaderMaterial
var _timer_tween: Tween = null

static var _instance: ShadowVisionOverlay = null


func _ready() -> void:
	_instance = self
	layer = 99  # Above everything else
	_setup_overlay()


func _setup_overlay() -> void:
	_color_rect = ColorRect.new()
	_color_rect.name = "ShadowVisionOverlay"
	_color_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_color_rect.color = Color(1, 1, 1, 0)
	_color_rect.visible = false
	add_child(_color_rect)

	_shader_material = ShaderMaterial.new()
	var shader_res = load(SHADER_PATH)
	if shader_res != null:
		_shader_material.shader = shader_res
	else:
		push_error("[ShadowVisionOverlay] Failed to load %s" % SHADER_PATH)
		return
	_color_rect.material = _shader_material
	_activate(false)


func _process(delta: float) -> void:
	if not Session.has_character():
		return
	if active:
		# Check if still active
		if int(Session.character.get("settings", {}).get("shadow_vision", {}).get("active_until", 0)) <= Time.get_unix_time_from_system():
			active = false
	if not active and _color_rect and _color_rect.modulate.a > 0.001:
		_deactivate_fade(delta)


func activate() -> void:
	if active:
		return
	active = true
	_activate(true)


func deactivate() -> void:
	active = false
	_deactivate_fade(0.0)


func toggle_with_fade(on: bool) -> void:
	if on:
		activate()
	else:
		deactivate()


func _activate(fade_in: bool) -> void:
	if _color_rect == null or _shader_material == null:
		return
	_color_rect.visible = true
	if fade_in:
		var t := create_tween()
		t.tween_property(_color_rect, "modulate:a", 0.85, fade_speed)
		_timer_tween = t
	else:
		_color_rect.modulate.a = 0.85


func _deactivate_fade(delta: float) -> void:
	if _color_rect == null:
		return
	if _color_rect.modulate.a > 0.001:
		var new_a := clampf(_color_rect.modulate.a - delta * 2.0, 0.0, 1.0)
		_color_rect.modulate.a = new_a
		if new_a <= 0.001:
			_color_rect.visible = false
	else:
		_color_rect.visible = false
