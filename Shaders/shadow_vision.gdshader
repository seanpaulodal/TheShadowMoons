// ============================================================
// SHADOW VISION — full-screen post-process shader for Godot 4
// ============================================================
// Usage:
//   1. Add a CanvasLayer > ColorRect that covers the full viewport
//      (anchor to Full Rect), sitting above your game world.
//   2. Create a new ShaderMaterial on the ColorRect, load this file.
//   3. Assign shadow_vision_noise.png to the `noise_tex` uniform.
//   4. Toggle the effect by showing/hiding the ColorRect, or by
//      tweening `fade` from 0 -> 1 when the ability activates.
//   5. Feed elapsed time into `time` from a script (see bottom notes)
//      OR just rely on Godot's built-in TIME (already used below).
// ============================================================

shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D noise_tex : source_color, filter_linear, repeat_enable;

// Overall strength, drive this from GDScript (0 = off, 1 = full vision)
uniform float fade : hint_range(0.0, 1.0) = 1.0;

// Color grading
uniform vec3 shadow_tint : source_color = vec3(0.45, 0.15, 0.65);   // purple-black core tone
uniform vec3 edge_glow_color : source_color = vec3(0.65, 0.95, 1.0); // cyan-white rim light
uniform float desaturate : hint_range(0.0, 1.0) = 0.7;
uniform float darken : hint_range(0.0, 1.0) = 0.4;

// Vignette (procedural fallback — see overlay_tex below for the richer option)
uniform float vignette_strength : hint_range(0.0, 3.0) = 1.6;
uniform float vignette_softness : hint_range(0.1, 2.0) = 0.8;

// Optional: a pre-baked 4K screen overlay (shadow_vision_screen_overlay_4k.png)
// with real alpha, richer smoke detail, and edge-hugging vignette shape.
// If assigned, it REPLACES the procedural vignette math below rather than
// stacking with it, so you don't get double-darkened edges.
uniform sampler2D overlay_tex : source_color, filter_linear, hint_default_transparent;
uniform float overlay_strength : hint_range(0.0, 1.0) = 1.0;

// Shadow tendrils (the drifting smoke texture)
uniform float noise_scale : hint_range(0.5, 6.0) = 2.0;
uniform float noise_speed : hint_range(0.0, 0.5) = 0.04;
uniform float noise_strength : hint_range(0.0, 1.0) = 0.35;

// Enemy highlight: fed by a separate mask camera (see mask_camera_sync.gd)
// that renders ONLY enemies, unshaded, on a black background. White pixels
// in this texture = "there is an enemy here".
uniform sampler2D enemy_mask : hint_default_black, filter_linear;
uniform float reveal_strength : hint_range(0.0, 1.0) = 1.0;   // how much true color shows through on enemies
uniform float aura_radius : hint_range(1.0, 24.0) = 10.0;     // how far the black aura spreads, in pixels
uniform float aura_strength : hint_range(0.0, 3.0) = 1.8;     // how dark/opaque the aura gets
uniform vec3 aura_color : source_color = vec3(0.04, 0.0, 0.07);
uniform vec2 aura_direction = vec2(0.0, 1.0);                 // screen-space direction the aura trails toward (0,1 = downward/behind)
uniform float aura_offset : hint_range(0.0, 60.0) = 24.0;     // how far the trail extends behind the silhouette
uniform float mask_sharpness : hint_range(0.0, 0.5) = 0.15;   // wider = crisper cutoff between "real color" and "world"
uniform float rim_strength : hint_range(0.0, 3.0) = 1.5;      // crisp glowing outline right at the silhouette edge

// Edge detection (subtle, still used lightly on the world itself)
uniform float edge_threshold : hint_range(0.0, 1.0) = 0.2;
uniform float edge_strength : hint_range(0.0, 3.0) = 0.5;

// Pulse (slow heartbeat-like breathing so it doesn't feel static)
uniform float pulse_speed : hint_range(0.0, 5.0) = 1.2;
uniform float pulse_amount : hint_range(0.0, 0.5) = 0.08;

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 base = texture(screen_tex, uv).rgb;

	// --- desaturate + darken the world so the shadow-vision reads as its own state
	float g = luma(base);
	vec3 col = mix(base, vec3(g), desaturate);
	col = mix(col, col * (1.0 - darken), 1.0);
	col *= mix(vec3(1.0), shadow_tint, 0.55);

	// --- drifting shadow tendrils, two layers moving opposite directions
	vec2 n_uv1 = uv * noise_scale + vec2(TIME * noise_speed, TIME * noise_speed * 0.6);
	vec2 n_uv2 = uv * noise_scale * 1.7 - vec2(TIME * noise_speed * 0.7, TIME * noise_speed * 0.3);
	float n1 = texture(noise_tex, n_uv1).r;
	float n2 = texture(noise_tex, n_uv2).r;
	float tendrils = clamp(n1 * 0.65 + n2 * 0.55 - 0.4, 0.0, 1.0);
	col = mix(col, shadow_tint * 0.5, tendrils * noise_strength);

	// --- enemy silhouette: sample and sharpen the mask so the reveal snaps to a crisp edge
	float mask_raw = texture(enemy_mask, uv).r;
	float mask = smoothstep(0.5 - mask_sharpness, 0.5 + mask_sharpness, mask_raw);

	// small-radius ring, used only for the crisp rim right at the silhouette boundary
	float rim_ring = 0.0;
	const int RIM_SAMPLES = 8;
	for (int i = 0; i < RIM_SAMPLES; i++) {
		float ang = (float(i) / float(RIM_SAMPLES)) * 6.2831853;
		vec2 offset = vec2(cos(ang), sin(ang)) * 3.0 * SCREEN_PIXEL_SIZE;
		rim_ring += texture(enemy_mask, uv + offset).r;
	}
	rim_ring /= float(RIM_SAMPLES);

	// directional trail: samples pushed only toward aura_direction, so the aura
	// reads as a shadow cast/trailing behind the enemy rather than a full halo
	vec2 dir = normalize(aura_direction + vec2(0.00001));
	float trail = 0.0;
	const int TRAIL_SAMPLES = 6;
	for (int i = 1; i <= TRAIL_SAMPLES; i++) {
		float t = float(i) / float(TRAIL_SAMPLES);
		vec2 offset = dir * aura_offset * t * SCREEN_PIXEL_SIZE;
		trail += texture(enemy_mask, uv + offset).r * (1.0 - t * 0.5);
	}
	trail /= float(TRAIL_SAMPLES);

	// reveal true, undesaturated color on the enemy's own silhouette (sharpened mask = crisp cutoff)
	col = mix(col, base, mask * reveal_strength);

	// dark aura trailing behind the enemy only, not surrounding them on all sides
	float aura = clamp(trail - mask * 0.6, 0.0, 1.0) * aura_strength;
	col = mix(col, aura_color, aura);

	// crisp glowing rim traced exactly at the silhouette boundary, all the way around
	float rim = clamp(rim_ring - mask, 0.0, 1.0) * rim_strength;
	col += edge_glow_color * rim * 0.6;

	// --- simple screen-space edge glow (Sobel on luma), kept faint for the world itself
	vec2 texel = SCREEN_PIXEL_SIZE;
	float tl = luma(texture(screen_tex, uv + texel * vec2(-1.0, -1.0)).rgb);
	float tr = luma(texture(screen_tex, uv + texel * vec2( 1.0, -1.0)).rgb);
	float bl = luma(texture(screen_tex, uv + texel * vec2(-1.0,  1.0)).rgb);
	float br = luma(texture(screen_tex, uv + texel * vec2( 1.0,  1.0)).rgb);
	float gx = (tr + br) - (tl + bl);
	float gy = (bl + br) - (tl + tr);
	float edge = clamp((length(vec2(gx, gy)) - edge_threshold) * edge_strength, 0.0, 1.0);
	col += edge_glow_color * edge * 0.9;

	// --- vignette: use the baked 4K overlay if its alpha has any content, otherwise
	// fall back to the cheap procedural circular vignette
	vec4 overlay = texture(overlay_tex, uv);
	if (overlay.a > 0.001) {
		col = mix(col, overlay.rgb, overlay.a * overlay_strength);
	} else {
		vec2 centered = uv - 0.5;
		float vig = 1.0 - smoothstep(0.2, 0.9 * vignette_softness, length(centered) * vignette_strength);
		col = mix(shadow_tint * 0.35, col, vig);
	}

	// --- slow pulse so the effect feels alive rather than a flat filter
	float pulse = 1.0 + sin(TIME * pulse_speed) * pulse_amount;
	col *= pulse;

	// --- blend against the untouched screen using `fade` so you can tween it in/out
	vec3 final_col = mix(base, col, fade);

	COLOR = vec4(final_col, 1.0);
}
