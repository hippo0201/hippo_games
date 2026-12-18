shader_type canvas_item;
render_mode blend_add;

uniform vec4 barrier_color : source_color = vec4(0.35, 0.96, 1.0, 1.0);
uniform float ready_charge : hint_range(0.0, 1.0) = 1.0;
uniform float block_flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// UV.x in [0,1] spans left wingman to right wingman; UV.y in [0,1] spans top to bottom
	vec2 p = UV * 2.0 - 1.0; // x: -1..1, y: -1..1

	// Sleek forward-bowed parabolic energy arc (bows upward toward -y)
	float arc_y = -0.35 + p.x * p.x * 0.72;
	float dist = abs(p.y - arc_y);

	// Taper ends cleanly right at the two wingman emitters
	float x_mask = smoothstep(1.0, 0.82, abs(p.x));

	// Flowing plasma wave along the arc
	float flow1 = sin(p.x * 11.0 - TIME * 12.0) * 0.5 + 0.5;
	float flow2 = sin(p.x * 19.0 + TIME * 17.0) * 0.5 + 0.5;
	float plasma = 0.62 + 0.28 * flow1 + 0.18 * flow2;

	// Razor core + soft plasma halo
	float thick = mix(0.06, 0.11, ready_charge) + block_flash * 0.10;
	float core = exp(-pow(dist / (thick * 0.42), 2.0));
	float halo = exp(-pow(dist / (thick * 1.9), 2.0)) * 0.55;

	// Emitter anchor flares at left/right tips
	float e_l = exp(-length(p - vec2(-0.84, 0.16)) * 6.5);
	float e_r = exp(-length(p - vec2(0.84, 0.16)) * 6.5);
	float emitters = (e_l + e_r) * 0.85;

	// Recharge sweep visibility when recharging after a block
	float charge_vis = mix(0.24, 1.0, smoothstep(0.0, 1.0, ready_charge));
	float energy = ((core * 1.25 + halo) * plasma * x_mask + emitters) * charge_vis + (core + halo) * x_mask * block_flash * 1.4;

	vec3 col = mix(barrier_color.rgb, vec3(0.96, 1.0, 1.0), clamp(core * 0.65 + block_flash * 0.85, 0.0, 1.0));
	COLOR = vec4(col, clamp(energy * 0.92, 0.0, 0.96));
}
