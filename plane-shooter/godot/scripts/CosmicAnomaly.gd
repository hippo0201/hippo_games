extends Area2D

signal prism_refracted(pos: Vector2, src_bullet: Area2D)
signal emp_detonated(pos: Vector2, radius: float)

const VIEW_W := 640.0
const VIEW_H := 960.0

const TEX_BLACKHOLE := preload("res://assets/sprites/anomaly_blackhole.png")
const TEX_PRISM := preload("res://assets/sprites/anomaly_prism.png")
const TEX_EMP := preload("res://assets/sprites/anomaly_emp.png")
const VORTEX_SHADER := preload("res://shaders/vortex_field.gdshader")

var kind: String = "black_hole" # black_hole | prism | emp_beacon
var radius: float = 28.0
var field_radius: float = 132.0
var life: float = 11.0
var max_life: float = 11.0
var hp: int = 5
var max_hp: int = 5
var prism_charges: int = 12
var prism_max_charges: int = 12
var refract_cd: float = 0.0
var vy: float = 34.0
var anim_t: float = 0.0
var flash_timer: float = 0.0
var _touched_bullets: Array[int] = []
var _sprite: Sprite2D = null
var _vortex_quad: ColorRect = null
var _vortex_mat: ShaderMaterial = null
var _base_scale: float = 0.24


func setup(p_kind: String, pos: Vector2) -> void:
	kind = p_kind
	global_position = pos
	anim_t = randf_range(0.0, TAU)
	flash_timer = 0.0
	_touched_bullets.clear()
	z_index = -4 # Always sits cleanly BEHIND ships and hostile bullets!

	_sprite = Sprite2D.new()
	add_child(_sprite)

	match kind:
		"black_hole":
			radius = 28.0
			field_radius = 136.0
			life = 11.5
			max_life = 11.5
			vy = 22.0
			collision_layer = 0
			collision_mask = 0
			_sprite.texture = TEX_BLACKHOLE
			_base_scale = 0.36
			_vortex_quad = ColorRect.new()
			_vortex_quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var vsz := field_radius * 2.15
			_vortex_quad.size = Vector2(vsz, vsz)
			_vortex_quad.position = Vector2(-vsz * 0.5, -vsz * 0.5)
			_vortex_quad.z_index = -1
			_vortex_mat = ShaderMaterial.new()
			_vortex_mat.shader = VORTEX_SHADER
			_vortex_mat.set_shader_parameter("vortex_mode", 0)
			_vortex_mat.set_shader_parameter("alpha_mult", 1.0)
			_vortex_quad.material = _vortex_mat
			add_child(_vortex_quad)
		"prism":
			radius = 26.0
			field_radius = 32.0
			life = 11.0
			max_life = 11.0
			prism_max_charges = 12
			prism_charges = 12
			refract_cd = 0.0
			vy = 28.0
			collision_layer = 32
			collision_mask = 2
			_sprite.texture = TEX_PRISM
			_base_scale = 0.30
		"emp_beacon":
			radius = 24.0
			field_radius = 195.0
			hp = 5
			max_hp = 5
			life = 14.0
			max_life = 14.0
			vy = 46.0
			collision_layer = 8
			collision_mask = 2
			_sprite.texture = TEX_EMP
			_base_scale = 0.24

	_sprite.scale = Vector2(_base_scale, _base_scale)

	var cs := CollisionShape2D.new()
	var circ := CircleShape2D.new()
	circ.radius = radius
	cs.shape = circ
	add_child(cs)
	area_entered.connect(_on_area_entered)
	add_to_group("cosmic_anomaly")
	queue_redraw()


func _physics_process(delta: float) -> void:
	if GameState.mode != "playing":
		return
	var dt := delta * GameState.world_time_scale
	anim_t += delta
	life -= dt
	if flash_timer > 0.0:
		flash_timer = maxf(0.0, flash_timer - delta)
	if refract_cd > 0.0:
		refract_cd = maxf(0.0, refract_cd - delta)

	global_position.y += vy * dt
	if kind == "prism":
		global_position.x = clampf(global_position.x + sin(anim_t * 1.4) * 28.0 * dt, 54.0, VIEW_W - 54.0)

	if _sprite:
		var fade := clampf(life / 1.0, 0.0, 1.0)
		var intro := clampf((max_life - life) / 0.30, 0.0, 1.0)
		var a := fade * intro
		var rot_spd := -1.8 if kind == "black_hole" else (0.7 if kind == "prism" else 1.1)
		_sprite.rotation += rot_spd * delta
		var sc := _base_scale * (1.0 + (0.16 if flash_timer > 0.0 else 0.04 * sin(anim_t * 4.5)))
		_sprite.scale = Vector2(sc, sc)
		_sprite.modulate = Color(1.45, 1.45, 1.45, a) if flash_timer > 0.0 else Color(1.0, 1.0, 1.0, a * 0.94)
		if _vortex_mat:
			_vortex_mat.set_shader_parameter("alpha_mult", a)

	if kind == "black_hole":
		_process_black_hole(delta, dt)

	if life <= 0.0 or global_position.y > VIEW_H + 80.0:
		queue_free()
		return
	queue_redraw()


func _process_black_hole(delta: float, wdt: float) -> void:
	var r2 := field_radius * field_radius
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or not (e is Node2D):
			continue
		if e.kind == "boss":
			continue
		var diff: Vector2 = global_position - (e as Node2D).global_position
		var d2 := diff.length_squared()
		if d2 < r2 and d2 > 400.0:
			(e as Node2D).global_position += diff.normalized() * (88.0 * wdt)

	for b in get_tree().get_nodes_in_group("player_bullet"):
		if not is_instance_valid(b) or b.is_hostile:
			continue
		var d2 := global_position.distance_squared_to(b.global_position)
		if d2 <= r2:
			var bid := b.get_instance_id()
			if not _touched_bullets.has(bid):
				_touched_bullets.append(bid)
				if _touched_bullets.size() > 90:
					_touched_bullets.pop_front()
				if b.has_method("apply_gravity_boost"):
					b.apply_gravity_boost()
			var target := _find_nearest_enemy_for_sling(b.global_position)
			if is_instance_valid(target):
				var b_pos: Vector2 = (b as Node2D).global_position
				var desired: float = (target.global_position - b_pos).angle()
				var b_vel: Vector2 = b.velocity
				var cur: float = b_vel.angle()
				var spd: float = b_vel.length()
				var next_a: float = rotate_toward(cur, desired, 5.2 * delta)
				b.velocity = Vector2(cos(next_a), sin(next_a)) * spd


func _find_nearest_enemy_for_sling(from_pos: Vector2) -> Node2D:
	var best: Node2D = null
	var best_d2 := INF
	for e in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(e) and e is Node2D:
			var d2 := from_pos.distance_squared_to((e as Node2D).global_position)
			if d2 < best_d2:
				best_d2 = d2
				best = e as Node2D
	return best


func _on_area_entered(area: Area2D) -> void:
	if kind == "prism":
		if area.is_in_group("player_bullet") and not area.is_hostile:
			if area.get("from_prism") or refract_cd > 0.0 or prism_charges <= 0:
				return
			var bid := area.get_instance_id()
			if _touched_bullets.has(bid):
				return
			_touched_bullets.append(bid)
			if _touched_bullets.size() > 80:
				_touched_bullets.pop_front()
			refract_cd = 0.18
			prism_charges -= 1
			flash_timer = 0.14
			prism_refracted.emit(global_position, area)
			area.queue_free()
			if prism_charges <= 0:
				queue_free()
	elif kind == "emp_beacon":
		if area.is_in_group("player_bullet") and not area.is_hostile:
			var bid := get_instance_id()
			if not area.can_hit(bid):
				return
			var should_free: bool = area.register_hit(bid)
			if should_free:
				area.queue_free()
			take_emp_hit(area.damage)
		elif area.is_in_group("reflected_meteor"):
			take_emp_hit(99)


func take_emp_hit(dmg: int) -> void:
	if kind != "emp_beacon":
		return
	hp -= dmg
	flash_timer = 0.10
	if hp <= 0:
		emp_detonated.emit(global_position, field_radius)
		queue_free()
	else:
		AudioManager.play("shield_hit", -7.0, 1.35)


func _draw() -> void:
	var fade := clampf(life / 1.0, 0.0, 1.0)
	var intro := clampf((max_life - life) / 0.30, 0.0, 1.0)
	var a := fade * intro

	# ZERO giant wireframe circles — clean compact micro-bars under Prism & EMP only!
	if kind == "prism":
		var charge_ratio := clampf(float(prism_charges) / maxf(1.0, float(prism_max_charges)), 0.0, 1.0)
		draw_rect(Rect2(-18.0, radius + 8.0, 36.0, 4.0), Color(0.04, 0.08, 0.16, 0.85 * a))
		draw_rect(Rect2(-17.0, radius + 9.0, 34.0 * charge_ratio, 2.0), Color(0.45, 0.96, 1.0, 0.95 * a))
	elif kind == "emp_beacon":
		var hp_ratio := clampf(float(hp) / maxf(1.0, float(max_hp)), 0.0, 1.0)
		draw_rect(Rect2(-18.0, radius + 8.0, 36.0, 4.0), Color(0.04, 0.08, 0.16, 0.85 * a))
		draw_rect(Rect2(-17.0, radius + 9.0, 34.0 * hp_ratio, 2.0), Color(1.0, 0.86, 0.30, 0.95 * a))
