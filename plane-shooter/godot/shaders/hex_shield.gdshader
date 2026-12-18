shader_type canvas_item;
render_mode blend_add;

uniform vec4 shield_color : source_color = vec4(0.25, 0.96, 0.72, 1.0);
uniform float intensity : hint_range(0.0, 2.0) = 1.0;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float shield_layers = 1.0;
uniform int arc_only = 0; // 0: full 360 player Aegis dome, 1: curved lower-front enemy shield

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
	if (r > 1.0) {
		discard;
	}

	// Spherical bulge mapping so honeycomb curves naturally over a 3D dome
	float z = sqrt(max(0.0, 1.0 - r * r));
	vec2 sph_uv = uv / (0.65 + 0.55 * z);

	// Honeycomb hex lattice
	float grid_scale = mix(4.6, 5.8, clamp(shield_layers - 1.0, 0.0, 1.0));
	float hd = hex_grid(sph_uv * grid_scale + vec2(0.0, -TIME * 0.35));
	float hex_line = smoothstep(0.085, 0.018, hd);

	// Smooth Fresnel rim (keeps center clean so the ship sprite stays razor-sharp!)
	float fresnel = pow(r, 2.35);
	float rim_ring = exp(-pow((r - 0.90) / 0.065, 2.0));
	float outer_cut = smoothstep(1.0, 0.91, r);

	// Animated holographic scanwave sweeping across dome
	float scan = exp(-pow((uv.y - sin(TIME * 2.1) * 0.85) / 0.18, 2.0));

	// Impact ripple when taking a hit
	float ripple = exp(-pow((r - (1.0 - hit_flash)) / 0.14, 2.0)) * hit_flash * 1.4;

	float arc_mask = 1.0;
	if (arc_only == 1) {
		// Front downward crescent barrier for Shielded Elites
		float ang = atan(uv.y, uv.x); // downward is +PI/2
		float front = smoothstep(0.10, 0.45, uv.y);
		float band = smoothstep(0.42, 0.72, r);
		arc_mask = front * band;
		fresnel = max(fresnel, band * 0.72);
	}

	float grid_vis = hex_line * (0.28 + 0.82 * fresnel + scan * 0.45 + hit_flash * 0.85);
	float fill_vis = fresnel * 0.24 + rim_ring * 0.88 + scan * fresnel * 0.22 + ripple;

	vec3 base_col = shield_color.rgb;
	if (shield_layers >= 1.5 && arc_only == 0) {
		// 2+ shield layers gain subtle golden weave highlights along rim
		base_col = mix(base_col, vec3(1.0, 0.88, 0.38), rim_ring * 0.45 + scan * 0.22);
	}
	vec3 hot_col = mix(base_col, vec3(0.96, 1.0, 1.0), clamp(rim_ring * 0.55 + hit_flash * 0.7, 0.0, 1.0));
	vec3 final_col = mix(base_col, hot_col, clamp(hex_line * 0.5 + rim_ring * 0.6, 0.0, 1.0));

	float alpha = (grid_vis * 0.72 + fill_vis) * outer_cut * arc_mask * intensity;
	COLOR = vec4(final_col * (0.85 + hit_flash * 0.8), clamp(alpha, 0.0, 0.95));
}
