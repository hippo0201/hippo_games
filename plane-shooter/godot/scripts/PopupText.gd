extends Node2D

var text: String = ""
var text_color: Color = Color.WHITE
var font_size: int = 16
var life: float = 0.85
var max_life: float = 0.85
var velocity: Vector2 = Vector2(0, -76)


func setup(pos: Vector2, p_text: String, col: Color = Color.WHITE, size: int = 16) -> void:
	global_position = pos + Vector2(randf_range(-10.0, 10.0), 0.0)
	text = p_text
	text_color = col
	font_size = size
	life = 0.62
	max_life = 0.62
	velocity = Vector2(randf_range(-14.0, 14.0), -68.0)
	scale = Vector2(1.26, 1.26)
	z_index = 5


func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	global_position += velocity * delta
	velocity *= pow(0.16, delta)
	scale = scale.lerp(Vector2.ONE, clampf(delta * 16.0, 0.0, 1.0))
	queue_redraw()


func _draw() -> void:
	var frac := clampf(life / max_life, 0.0, 1.0)
	var alpha := clampf(frac * 1.45, 0.0, 1.0)
	var font := ThemeDB.fallback_font
	var col := Color(text_color.r, text_color.g, text_color.b, alpha)
	var outline := Color(0.02, 0.03, 0.08, alpha * 0.92)
	var str_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	var offset := Vector2(-str_size.x * 0.5, 0.0)
	# Crisp 4-way dark stroke for instant legibility over bright explosions
	for d in [Vector2(-1.2, 0), Vector2(1.2, 0), Vector2(0, -1.2), Vector2(0, 1.2)]:
		draw_string(font, offset + d, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline)
	draw_string(font, offset, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
