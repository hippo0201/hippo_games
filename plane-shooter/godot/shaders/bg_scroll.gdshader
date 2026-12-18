shader_type canvas_item;

uniform float scroll_speed = 0.06;
uniform float time_offset = 0.0;

void fragment() {
	vec2 uv = vec2(UV.x, fract(UV.y - time_offset * scroll_speed));
	COLOR = texture(TEXTURE, uv) * COLOR;
}
