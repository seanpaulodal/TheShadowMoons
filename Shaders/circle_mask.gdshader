shader_type canvas_item;

uniform float edge_softness : hint_range(0.0, 0.05) = 0.01;
uniform float border_width : hint_range(0.0, 0.1) = 0.01;
uniform vec4 border_color : source_color = vec4(1.0, 1.0, 1.0, 0.9);

void fragment() {
	// Center UV coordinates from -0.5 to 0.5
	vec2 centered_uv = UV - vec2(0.5);
	
	// Correct for aspect ratio so the mask stays a perfect circle 
	// even if the SubViewportContainer's dimensions change or stretch.
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	if (size.y > 0.0) {
		centered_uv.x *= size.x / size.y;
	}
	
	float dist = length(centered_uv) * 2.0; // 1.0 = edge of the circle

	float mask = 1.0 - smoothstep(1.0 - edge_softness, 1.0, dist);
	float border_mask = smoothstep(1.0 - border_width - edge_softness, 1.0 - border_width, dist);

	vec4 tex_color = texture(TEXTURE, UV);
	vec3 final_rgb = mix(tex_color.rgb, border_color.rgb, border_mask * border_color.a);

	COLOR = vec4(final_rgb, tex_color.a * mask);
}