extends Node2D

const VORTEX_SHADER := preload("res://shaders/vortex_field.gdshader")

var kind: String = "flame_tornado" # flame_tornado | storm_eye
var radius: float = 115.0
var duration: float = 2.6
var time_left: float = 2.6
var tick_timer: float = 0.08
var tick_interval: float = 0.30
var damage: int = 3
var anim_t: float = 0.0
var _active_bolts: Array[Dictionary] = []
var _vortex_quad: ColorRect = null
var _vortex_mat: ShaderMaterial = null


func setup(p_kind: String, pos: Vector2, p_radius: float, p_duration: float, p_damage: int, p_tick: float = 0.30) -> void:
	kind = p_kind
	global_position = pos
	radius = p_radius
	duration = p_duration
	time_left = p_duration
	damage = p_damage
	tick_interval = p_tick
	tick_timer = 0.05
	z_index = -5

	_vortex_quad = ColorRect.new()
	_vortex_quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sz := radius * 2.15
	_vortex_quad.size = Vector2(sz, sz)
	_vortex_quad.position = Vector2(-sz * 0.5, -sz * 0.5)
	_vortex_mat = ShaderMaterial.new()
	_vortex_mat.shader = VORTEX_SHADER
	_vortex_mat.set_shader_parameter("vortex_mode", 1 if kind == "flame_tornado" else 2)
	_vortex_mat.set_shader_parameter("alpha_mult", 1.0)
	_vortex_quad.material = _vortex_mat
	add_child(_vortex_quad)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if GameState.mode != "playing":
		return
	anim_t += delta
	time_left -= delta
	if time_left <= 0.0:
		queue_free()
		return

	var fade := clampf(time_left / minf(0.55, duration), 0.0, 1.0)
	var intro := clampf((duration - time_left) / 0.18, 0.0, 1.0)
	if _vortex_mat:
		_vortex_mat.set_shader_parameter("alpha_mult", fade * intro)

	for i in range(_active_bolts.size() - 1, -1, -1):
		_active_bolts[i]["life"] = float(_active_bolts[i]["life"]) - delta
		if float(_active_bolts[i]["life"]) <= 0.0:
			_active_bolts.remove_at(i)

	if kind == "flame_tornado":
		var core_r2 := (radius * 0.62) * (radius * 0.62)
		var pull_r2 := radius * radius
		for e in get_tree().get_nodes_in_group("enemy"):
			if not is_instance_valid(e) or not (e is Node2D):
				continue
			if e.kind == "boss":
				continue
			var diff: Vector2 = global_position - (e as Node2D).global_position
			var d2 := diff.length_squared()
			if d2 < pull_r2 and d2 > 64.0:
				var pull := diff.normalized() * (135.0 * delta * GameState.world_time_scale)
				(e as Node2D).global_position += pull
		for b in get_tree().get_nodes_in_group("enemy_bullet"):
			if not is_instance_valid(b) or b.captured:
				continue
			if global_position.distance_squared_to(b.global_position) <= core_r2:
				b.captured = true
				b.queue_free()

	tick_timer -= delta
	if tick_timer <= 0.0:
		tick_timer = tick_interval
		_apply_tick()

	if _active_bolts.size() > 0:
		queue_redraw()


func _apply_tick() -> void:
	var r2 := radius * radius
	if kind == "flame_tornado":
		for e in get_tree().get_nodes_in_group("enemy"):
			if not is_instance_valid(e) or not (e is Node2D):
				continue
			if global_position.distance_squared_to((e as Node2D).global_position) <= r2:
				if e.has_method("take_damage"):
					e.take_damage(damage, (e as Node2D).global_position, true, false)
	elif kind == "storm_eye":
		var hits := 0
		for e in get_tree().get_nodes_in_group("enemy"):
			if not is_instance_valid(e) or not (e is Node2D):
				continue
			var epos: Vector2 = (e as Node2D).global_position
			if global_position.distance_squared_to(epos) <= r2:
				if e.has_method("take_damage"):
					e.take_damage(damage, epos, true, false)
				var local_t := epos - global_position
				var mid := local_t * 0.5 + Vector2(randf_range(-16.0, 16.0), randf_range(-16.0, 16.0))
				_active_bolts.append({
					"pts": PackedVector2Array([Vector2.ZERO, mid, local_t]),
					"life": 0.14,
				})
				hits += 1
				if hits >= 3:
					break
		if hits > 0:
			AudioManager.play("chain_zap", -7.5, randf_range(1.05, 1.35))


func _draw() -> void:
	# Vortex body is rendered cleanly by the GPU vortex_field.gdshader — only draw crisp lightning bolts here!
	for bolt in _active_bolts:
		var ba := clampf(float(bolt["life"]) / 0.14, 0.0, 1.0)
		var pts: PackedVector2Array = bolt["pts"]
		draw_polyline(pts, Color(0.35, 0.85, 1.0, 0.48 * ba), 4.2, true)
		draw_polyline(pts, Color(0.92, 0.99, 1.0, 0.92 * ba), 1.6, true)
