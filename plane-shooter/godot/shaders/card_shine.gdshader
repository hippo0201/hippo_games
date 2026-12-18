shader_type canvas_item;

uniform vec4 shine_color : source_color = vec4(1.0, 1.0, 1.0, 0.25);
uniform float hover_boost : hint_range(0.0, 1.0) = 0.0;
uniform float speed = 0.65;
uniform float phase = 0.0;

void fragment() {
	// Subtle horizontal sci-fi scanlines
	float scan = sin(UV.y * 120.0 + TIME * 4.0) * 0.5 + 0.5;
	float scan_alpha = scan * (0.04 + hover_boost * 0.05);

	// Diagonal holographic shimmer sweep
	float sweep = fract(TIME * speed + phase);
	float band_pos = (UV.x * 0.7 + UV.y * 0.45) - (sweep * 2.2 - 0.55);
	float band = exp(-band_pos * band_pos * 46.0);

	// Subtle top-edge highlight
	float top_edge = smoothstep(0.18, 0.0, UV.y) * (0.06 + hover_boost * 0.14);

	float alpha = clamp(scan_alpha + band * (0.28 + hover_boost * 0.45) + top_edge, 0.0, 0.85);
	COLOR = vec4(shine_color.rgb, alpha * shine_color.a);
}
