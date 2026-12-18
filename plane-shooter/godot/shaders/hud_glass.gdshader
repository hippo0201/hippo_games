shader_type canvas_item;

uniform vec4 bg_tint : source_color = vec4(0.03, 0.06, 0.15, 0.86);
uniform vec4 border_tint : source_color = vec4(0.28, 0.84, 1.0, 0.72);
uniform float sheen_strength : hint_range(0.0, 0.5) = 0.12;
uniform float scanline_strength : hint_range(0.0, 0.2) = 0.06;

void fragment() {
	vec2 uv = UV;
	// Subtle vertical cockpit glass gradient
	vec3 base = mix(bg_tint.rgb * 1.18, bg_tint.rgb * 0.78, uv.y);

	// Fine holographic micro-scanlines
	float scan = sin(uv.y * 160.0) * 0.5 + 0.5;
	base += border_tint.rgb * scan * scanline_strength;

	// Soft moving diagonal sheen
	float diag = uv.x * 0.85 + uv.y * 0.45 - fract(TIME * 0.14) * 2.4 + 0.6;
	float sheen = exp(-pow(diag / 0.14, 2.0)) * sheen_strength;
	base += border_tint.rgb * sheen;

	// Crisp glowing edge highlight near top/bottom/sides
	float edge_x = min(uv.x, 1.0 - uv.x);
	float edge_y = min(uv.y, 1.0 - uv.y);
	float rim = smoothstep(0.035, 0.0, min(edge_x, edge_y));
	vec3 col = mix(base, border_tint.rgb, rim * 0.55);

	COLOR = vec4(col, clamp(bg_tint.a + rim * 0.12, 0.0, 0.96));
}
