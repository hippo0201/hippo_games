shader_type canvas_item;
render_mode blend_add;

uniform int vortex_mode = 0; // 0: Black Hole gravitational field, 1: Flame Tornado, 2: Storm Eye
uniform float alpha_mult : hint_range(0.0, 1.5) = 1.0;

float hash(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * noise(p);
		p = p * 2.04 + vec2(13.7, 29.3);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	if (r > 1.0) {
		discard;
	}
	float ang = atan(uv.y, uv.x);
	float edge_fade = smoothstep(1.0, 0.55, r);

	vec3 col = vec3(0.0);
	float a = 0.0;

	if (vortex_mode == 0) {
		// Black Hole: gravitational lensing filaments spiraling inward toward event horizon
		float swirl = ang + 3.4 / (r + 0.24) - TIME * 2.4;
		float streaks = sin(swirl * 3.0) * 0.5 + 0.5;
		float n = fbm(vec2(cos(swirl), sin(swirl)) * (2.2 + r * 2.5) + vec2(r * 3.0 + TIME * 1.4, 0.0));
		float hole_cut = smoothstep(0.16, 0.26, r);
		float inner_ring = exp(-pow((r - 0.25) / 0.055, 2.0));
		float arms = pow(streaks * n, 1.35) * smoothstep(0.95, 0.22, r) * hole_cut;
		// Subtle gravitational lensing shimmer near outer pull boundary
		float lens_wave = exp(-pow((r - fract(-TIME * 0.35) * 0.78 - 0.2) / 0.08, 2.0)) * 0.22 * hole_cut;

		vec3 violet = vec3(0.62, 0.26, 1.0);
		vec3 cyan = vec3(0.28, 0.88, 1.0);
		vec3 hot = vec3(0.95, 0.88, 1.0);
		col = mix(violet, cyan, clamp(n * 1.3, 0.0, 1.0)) * (arms * 1.15 + lens_wave) + mix(cyan, hot, 0.65) * inner_ring * 0.95;
		a = (arms * 0.82 + inner_ring * 0.85 + lens_wave) * edge_fade * 0.72;
	} else if (vortex_mode == 1) {
		// Flame Tornado: roaring helical orange-emerald plasma vortex
		float swirl = ang - r * 5.2 - TIME * 5.8;
		float n = fbm(vec2(cos(swirl), sin(swirl)) * 2.4 + vec2(0.0, r * 3.6 - TIME * 2.5));
		float bands = pow(0.5 + 0.5 * sin(swirl * 3.0 + n * 2.5), 1.6);
		float core = exp(-r * r * 14.0);
		float body = bands * smoothstep(0.98, 0.14, r) * (0.45 + 0.85 * n);

		vec3 fire_c = vec3(1.0, 0.42, 0.12);
		vec3 wind_c = vec3(0.24, 0.96, 0.68);
		vec3 hot_c = vec3(1.0, 0.92, 0.55);
		col = mix(fire_c, wind_c, clamp(sin(swirl * 2.0) * 0.5 + 0.5, 0.0, 1.0) * 0.45) * body + hot_c * core * 0.95;
		a = (body * 0.68 + core * 0.72) * edge_fade * 0.70;
	} else {
		// Storm Eye: crackling ionized cyan-indigo plasma cyclone
		float swirl = ang + r * 4.4 + TIME * 4.6;
		float n = fbm(vec2(cos(swirl), sin(swirl)) * 3.0 + vec2(TIME * 2.2, r * 4.0));
		float eye_ring = exp(-pow((r - 0.34) / 0.14, 2.0)) * (0.55 + 0.75 * n);
		float wisps = pow(n, 1.8) * smoothstep(0.96, 0.15, r);
		float core = exp(-r * r * 18.0);

		vec3 electric = vec3(0.32, 0.88, 1.0);
		vec3 deep_b = vec3(0.38, 0.52, 1.0);
		col = mix(deep_b, electric, n) * (eye_ring * 0.95 + wisps * 0.75) + vec3(0.92, 0.98, 1.0) * core * 0.85;
		a = (eye_ring * 0.65 + wisps * 0.55 + core * 0.7) * edge_fade * 0.68;
	}

	COLOR = vec4(col, clamp(a * alpha_mult, 0.0, 0.92));
}
