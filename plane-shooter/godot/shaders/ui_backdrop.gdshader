shader_type canvas_item;

uniform vec4 tint_color : source_color = vec4(0.015, 0.03, 0.08, 0.78);
uniform vec4 glow_color : source_color = vec4(0.24, 0.86, 1.0, 0.14);
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.65;
uniform float grid_alpha : hint_range(0.0, 0.2) = 0.035;

void fragment() {
	vec2 uv = UV;
	vec2 centered = uv - vec2(0.5);
	float dist = length(centered * vec2(1.0, 1.25));

	// Subtle radial vignette + soft center ambient glow
	float vig = smoothstep(0.25, 0.95, dist) * vignette_strength;
	float center_glow = exp(-dist * dist * 4.2);

	// Ultra-fine holographic micro-grid
	vec2 g = abs(fract(uv * vec2(26.0, 39.0) - 0.5) - 0.5) / max(fwidth(uv * vec2(26.0, 39.0)), vec2(0.001));
	float grid_line = 1.0 - min(min(g.x, g.y), 1.0);

	// Subtle slow horizontal scan wave
	float scan = exp(-pow(fract(uv.y - TIME * 0.08) - 0.5, 2.0) * 180.0) * 0.06;

	vec3 col = tint_color.rgb + glow_color.rgb * (center_glow * 0.45 + scan + grid_line * grid_alpha);
	float alpha = clamp(tint_color.a + vig * 0.25, 0.0, 0.94);
	COLOR = vec4(col, alpha);
}
