shader_type canvas_item;

// Rounded-box mask with per-corner radii.
// Order: x = top-left, y = top-right, z = bottom-right, w = bottom-left
//
// When the rect is square and every radius == half the width, this is a
// perfect circle — so the collapsed minimap looks exactly like it does now.
// Driving the radii down turns it into a rounded rectangle.

uniform vec2 rect_size = vec2(128.0, 128.0);
uniform vec4 corner_radius = vec4(64.0);
uniform float softness : hint_range(0.0, 8.0) = 1.25;

float rounded_box_sdf(vec2 p, vec2 half_size, vec4 radii) {
	// Pick the radius belonging to the quadrant this pixel is in.
	float r = (p.x > 0.0)
		? ((p.y > 0.0) ? radii.z : radii.y)
		: ((p.y > 0.0) ? radii.w : radii.x);

	r = min(r, min(half_size.x, half_size.y));
	vec2 q = abs(p) - half_size + vec2(r);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 half_size = rect_size * 0.5;
	vec2 p = UV * rect_size - half_size;

	float dist = rounded_box_sdf(p, half_size, corner_radius);
	float alpha = 1.0 - smoothstep(-softness, softness, dist);

	COLOR = texture(TEXTURE, UV);
	COLOR.a *= alpha;
}
