shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 color_a : source_color = vec4(0.16, 0.92, 0.72, 1.0);
uniform vec4 color_b : source_color = vec4(0.35, 0.45, 1.0, 1.0);

void fragment() {
	float t = TIME * 0.35;
	// Layered silky sinusoidal curtains
	float w1 = sin(UV.x * 5.2 + t) * 0.09 + sin(UV.x * 11.5 - t * 1.4) * 0.04;
	float w2 = sin(UV.x * 3.8 - t * 0.8 + 1.4) * 0.11 + cos(UV.x * 8.4 + t * 1.1) * 0.04;

	float band1 = exp(-pow((UV.y - (0.28 + w1)) * 6.5, 2.0));
	float band2 = exp(-pow((UV.y - (0.48 + w2)) * 5.2, 2.0));

	// Smooth horizontal & vertical edge fade
	float edge_x = smoothstep(0.0, 0.16, UV.x) * smoothstep(1.0, 0.84, UV.x);
	float edge_y = smoothstep(0.0, 0.14, UV.y) * smoothstep(0.88, 0.52, UV.y);

	float mix_f = clamp(sin(UV.x * 4.0 + t * 0.7) * 0.5 + 0.5, 0.0, 1.0);
	vec3 col = mix(color_a.rgb, color_b.rgb, mix_f);
	float alpha = (band1 * 0.7 + band2 * 0.55) * edge_x * edge_y * intensity * 0.28;

	COLOR = vec4(col, alpha);
}
