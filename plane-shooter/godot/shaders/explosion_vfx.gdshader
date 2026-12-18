shader_type canvas_item;
render_mode blend_add;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint_color : source_color = vec4(1.0, 0.55, 0.2, 1.0);
uniform float seed = 0.0;
uniform int vfx_mode = 0; // 0: organic plasma explosion, 1: hex energy wave, 2: anamorphic starburst

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * noise(p);
		p = p * 2.05 + vec2(17.1, 31.7);
		a *= 0.5;
	}
	return v;
}

float hex_dist(vec2 p) {
	p = abs(p);
	return max(dot(p, normalize(vec2(1.0, 1.7320508))), p.x);
}

float hex_grid(vec2 uv) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(uv, r) - h;
	vec2 b = mod(uv - h, r) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	return 0.5 - hex_dist(gv);
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float ang = atan(uv.y, uv.x);
	float t = clamp(progress, 0.0, 1.0);
	float ease = 1.0 - pow(1.0 - t, 2.8);
	float fade = pow(1.0 - t, 1.35);

	// Soft circular clip so quad edges are 100% invisible
	float edge_mask = smoothstep(1.0, 0.72, r);
	vec3 col = vec3(0.0);
	float alpha = 0.0;

	if (vfx_mode == 0) {
		// Organic turbulent plasma fireball + ionized shock crest
		float n = fbm(uv * 3.8 + vec2(seed * 7.3, -t * 3.2));
		float n2 = fbm(vec2(ang * 2.5 + seed, r * 4.5 - t * 4.0));
		float turb_r = r - (n - 0.5) * 0.24 * (0.35 + 0.65 * ease);

		// Incandescent white-hot inner flash
		float core = exp(-r * r * (14.0 + t * 28.0)) * (1.0 - t * 0.85);
		// Expanding turbulent plasma billow
		float wave_pos = mix(0.08, 0.74, ease);
		float wave_w = mix(0.24, 0.14, t);
		float billow = exp(-pow((turb_r - wave_pos) / wave_w, 2.0)) * (0.45 + 0.85 * n2);
		// Crisp high-energy outer shock crest
		float crest_pos = mix(0.14, 0.86, ease);
		float crest = exp(-pow((r - crest_pos) / 0.045, 2.0)) * 0.55;

		vec3 hot_core = vec3(1.0, 0.96, 0.88);
		vec3 mid_plasma = mix(tint_color.rgb, vec3(1.0, 0.85, 0.45), 0.35);
		vec3 deep_ember = tint_color.rgb * 0.65;

		col = hot_core * core * 1.45 + mix(deep_ember, mid_plasma, clamp(n * 1.4, 0.0, 1.0)) * billow * 1.15 + mix(tint_color.rgb, hot_core, 0.55) * crest;
		alpha = (core * 1.1 + billow * 0.85 + crest * 0.65) * fade;
	} else if (vfx_mode == 1) {
		// Sci-fi hexagonal forcefield / EMP / Parry energy wave
		float wave_pos = mix(0.12, 0.86, ease);
		float band = exp(-pow((r - wave_pos) / 0.095, 2.0));
		float inner_wash = smoothstep(wave_pos + 0.04, wave_pos - 0.28, r) * smoothstep(wave_pos - 0.36, wave_pos - 0.06, r);
		float hg = hex_grid(uv * 5.2 + vec2(seed * 3.1));
		float hex_edge = smoothstep(0.08, 0.015, hg);
		float n = fbm(uv * 4.0 + vec2(seed, t * 2.5));

		float energy = band * (0.65 + 0.75 * hex_edge) + inner_wash * hex_edge * 0.55 + band * n * 0.35;
		vec3 c_hot = mix(tint_color.rgb, vec3(1.0, 0.98, 0.95), 0.65);
		col = mix(tint_color.rgb, c_hot, clamp(band + hex_edge * 0.45, 0.0, 1.0)) * energy;
		alpha = energy * fade * 0.92;
	} else {
		// Anamorphic sci-fi lens flare starburst (Crit / Weakpoint / Meteor kick)
		float core = exp(-r * r * (16.0 + t * 22.0));
		float ray_h = exp(-abs(uv.y) * (24.0 + t * 18.0)) * exp(-abs(uv.x) * (2.6 + t * 2.5));
		float ray_v = exp(-abs(uv.x) * (24.0 + t * 18.0)) * exp(-abs(uv.y) * (2.6 + t * 2.5));
		vec2 ruv = vec2(uv.x * 0.707 - uv.y * 0.707, uv.x * 0.707 + uv.y * 0.707);
		float diag = (exp(-abs(ruv.y) * 32.0) * exp(-abs(ruv.x) * 4.2) + exp(-abs(ruv.x) * 32.0) * exp(-abs(ruv.y) * 4.2)) * 0.55;
		float n = fbm(uv * 4.5 + vec2(seed, -t * 3.0));
		float crest = exp(-pow((r - mix(0.10, 0.78, ease)) / 0.06, 2.0)) * (0.4 + 0.6 * n);

		float glow = core * 1.35 + (ray_h + ray_v + diag) * 0.95 + crest * 0.75;
		col = mix(tint_color.rgb, vec3(1.0, 0.97, 0.88), clamp(core + (ray_h + ray_v) * 0.5, 0.0, 1.0)) * glow;
		alpha = glow * fade * 0.95;
	}

	COLOR = vec4(col, clamp(alpha * edge_mask * tint_color.a, 0.0, 1.0));
}
