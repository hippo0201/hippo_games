extends Node2D

const EXPLOSION_SHADER := preload("res://shaders/explosion_vfx.gdshader")

var max_radius: float = 120.0
var life: float = 0.4
var max_life: float = 0.4
var ring_color: Color = Color(0.49, 0.83, 0.99, 0.9)
var style: String = "ring" # ring (plasma explosion) | hex (hex energy wave) | star (anamorphic starburst)

var _quad: ColorRect = null
var _mat: ShaderMaterial = null
var _sparks: Array[Dictionary] = []


func setup(pos: Vector2, p_max_r: float, p_life: float, col: Color, _lw: float = 3.0, p_style: String = "ring") -> void:
	global_position = pos
	max_radius = maxf(24.0, p_max_r)
	life = maxf(0.08, p_life)
	max_life = life
	ring_color = col
	style = p_style
	z_index = 2

	var mode_id := 0
	if style == "hex":
		mode_id = 1
	elif style == "star":
		mode_id = 2

	_quad = ColorRect.new()
	_quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sz := max_radius * 2.25
	_quad.size = Vector2(sz, sz)
	_quad.position = Vector2(-sz * 0.5, -sz * 0.5)
	_mat = ShaderMaterial.new()
	_mat.shader = EXPLOSION_SHADER
	_mat.set_shader_parameter("progress", 0.0)
	_mat.set_shader_parameter("tint_color", Color(col.r, col.g, col.b, minf(0.88, col.a)))
	_mat.set_shader_parameter("seed", randf_range(0.0, 100.0))
	_mat.set_shader_parameter("vfx_mode", mode_id)
	_quad.material = _mat
	add_child(_quad)

	# Add subtle fast radial kinetic spark streaks for larger blasts
	_sparks.clear()
	if max_radius >= 40.0:
		var spark_n := mini(10, int(max_radius / 20.0) + 3)
		for i in spark_n:
			var a := (TAU * float(i) / float(spark_n)) + randf_range(-0.28, 0.28)
			_sparks.append({
				"dir": Vector2(cos(a), sin(a)),
				"spd": randf_range(0.75, 1.25),
				"len": randf_range(8.0, 18.0),
			})


func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	var t := 1.0 - clampf(life / max_life, 0.0, 1.0)
	if _mat:
		_mat.set_shader_parameter("progress", t)
	if _sparks.size() > 0:
		queue_redraw()


func _draw() -> void:
	if _sparks.is_empty():
		return
	var frac := clampf(life / max_life, 0.0, 1.0)
	var t := 1.0 - frac
	var ease_out := 1.0 - pow(1.0 - t, 2.5)
	var s_col := Color(lerpf(ring_color.r, 1.0, 0.55), lerpf(ring_color.g, 1.0, 0.55), lerpf(ring_color.b, 1.0, 0.55), frac * 0.78)
	for sp in _sparks:
		var dir: Vector2 = sp["dir"]
		var dist := max_radius * (0.16 + 0.88 * ease_out) * float(sp["spd"])
		var slen := float(sp["len"]) * (0.3 + 0.7 * frac)
		draw_line(dir * dist, dir * maxf(0.0, dist - slen), s_col, 1.6, true)
