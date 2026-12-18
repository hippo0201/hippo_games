extends Area2D

const MAX_TRAIL := 6
const MAX_TRAIL_COUNTER := 14

var velocity: Vector2 = Vector2.ZERO
var damage: int = 1
var is_hostile: bool = false
var bullet_color: Color = Color(0.22, 0.74, 0.97)
var radius: float = 4.0

var grazed: bool = false
var captured: bool = false
var pierce_left: int = 0
var is_homing: bool = false
var is_counter: bool = false
var from_prism: bool = false
var gravity_boosted: bool = false
var homing_speed: float = 520.0
var homing_turn_rate: float = 6.2
var element: String = "none"
var element_level: int = 0
var is_crit: bool = false
var charge_timer: float = 0.0
var _launch_burst: float = 0.0
var _locked_target: Node2D = null
var _hit_ids: Array[int] = []
var _trail: Array[Vector2] = []
var _anim_t: float = 0.0


func _ready() -> void:
	queue_redraw()


func setup(pos: Vector2, vel: Vector2, dmg: int, hostile: bool, col: Color, r: float = 4.0, opts: Dictionary = {}) -> void:
	global_position = pos
	velocity = vel
	damage = dmg
	is_hostile = hostile
	bullet_color = col
	radius = r
	grazed = false
	captured = false
	pierce_left = int(opts.get("pierce", 0))
	is_homing = bool(opts.get("homing", false))
	is_counter = bool(opts.get("is_counter", false))
	from_prism = bool(opts.get("from_prism", false))
	gravity_boosted = bool(opts.get("gravity_boosted", false))
	homing_speed = float(opts.get("homing_speed", 520.0))
	homing_turn_rate = float(opts.get("homing_turn_rate", 6.2))
	element = String(opts.get("element", "none"))
	element_level = int(opts.get("element_level", 0))
	is_crit = bool(opts.get("is_crit", false))
	charge_timer = float(opts.get("charge_delay", 0.09 if is_counter else 0.0))
	_launch_burst = 0.0
	_locked_target = null
	_hit_ids.clear()
	_trail.clear()
	_trail.append(pos)
	_anim_t = randf_range(0.0, TAU)

	material = null if hostile else GameState.add_blend_mat
	modulate = Color.WHITE if hostile else Color(1.0, 1.0, 1.0, 0.76)
	z_index = 8 if hostile else (2 if is_counter else 1) # Lethal enemy bullets ALWAYS draw cleanly on top!

	collision_layer = 4 if hostile else 2
	collision_mask = 1 if hostile else (8 | 32)
	var shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape and shape.shape is CircleShape2D:
		var hit_r := r + (3.0 if (not hostile and (element == "wind" or is_counter)) else 1.5)
		(shape.shape as CircleShape2D).radius = hit_r
	queue_redraw()


func apply_gravity_boost() -> void:
	if gravity_boosted or is_hostile:
		return
	gravity_boosted = true
	damage += 1
	velocity *= 1.42
	homing_speed *= 1.25
	queue_redraw()


func can_hit(target_id: int) -> bool:
	return not _hit_ids.has(target_id)


func register_hit(target_id: int) -> bool:
	_hit_ids.append(target_id)
	if pierce_left > 0:
		pierce_left -= 1
		return false
	return true


func _physics_process(delta: float) -> void:
	var dt := delta * GameState.world_time_scale if is_hostile else delta
	_anim_t += dt

	if _launch_burst > 0.0:
		_launch_burst = maxf(0.0, _launch_burst - delta * 5.0)

	# Stage 2 of Phase Parry Counter-Orb: brief hover-charge with lock-on laser before snapping!
	if is_counter and charge_timer > 0.0:
		charge_timer -= delta
		_locked_target = _find_nearest_enemy()
		if charge_timer <= 0.0:
			_launch_burst = 1.0
			if is_instance_valid(_locked_target):
				var aim := (_locked_target.global_position - global_position).normalized()
				if aim.length_squared() > 0.01:
					velocity = aim * homing_speed
		queue_redraw()
		return

	if not is_hostile:
		_trail.append(global_position)
		var max_t := MAX_TRAIL_COUNTER if is_counter else MAX_TRAIL
		while _trail.size() > max_t:
			_trail.pop_front()

	if is_homing and not is_hostile:
		var target := _find_nearest_enemy()
		if is_instance_valid(target):
			var desired := (target.global_position - global_position).angle()
			var current := velocity.angle()
			var next_ang := rotate_toward(current, desired, homing_turn_rate * dt)
			velocity = Vector2(cos(next_ang), sin(next_ang)) * homing_speed

	global_position += velocity * dt
	if global_position.x < -60 or global_position.x > 700 or global_position.y < -60 or global_position.y > 1020:
		queue_free()
	else:
		queue_redraw()


func _find_nearest_enemy() -> Node2D:
	var best_node: Node2D = null
	var best_d2 := INF
	for e in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(e) and e is Node2D:
			var d2 := global_position.distance_squared_to((e as Node2D).global_position)
			if d2 < best_d2:
				best_d2 = d2
				best_node = e as Node2D
	return best_node


func _draw_player_trail() -> void:
	if _trail.size() < 2:
		return
	var n := _trail.size()
	for i in range(n - 1):
		var t := float(i + 1) / float(n)
		var p0 := _trail[i] - global_position
		var p1 := _trail[i + 1] - global_position
		if is_counter:
			draw_line(p0, p1, Color(1.0, 0.84, 0.24, t * 0.62), radius * 1.65 * t, true)
			draw_line(p0, p1, Color(0.45, 0.98, 1.0, t * 0.72), radius * 0.72 * t, true)
		elif from_prism:
			draw_line(p0, p1, Color(0.55, 0.96, 1.0, t * 0.36), radius * 0.82 * t, true)
		elif gravity_boosted:
			draw_line(p0, p1, Color(0.55, 0.88, 1.0, t * 0.40), radius * 0.90 * t, true)
			draw_line(p0, p1, Color(1.0, 0.94, 0.55, t * 0.38), radius * 0.42 * t, true)
		elif is_homing:
			draw_line(p0, p1, Color(0.35, 1.0, 0.72, t * 0.30), radius * 0.75 * t, true)
		elif element == "fire":
			draw_line(p0, p1, Color(1.0, 0.62, 0.16, t * 0.32), radius * 0.85 * t, true)
		elif element == "wind":
			draw_line(p0, p1, Color(0.28, 0.96, 0.72, t * 0.30), radius * 0.82 * t, true)
		elif element == "lightning":
			var jitter := Vector2(sin(_anim_t * 60.0 + float(i) * 2.1) * 1.4, 0.0)
			draw_line(p0 + jitter, p1, Color(0.5, 0.86, 1.0, t * 0.36), radius * 0.72 * t, true)
		else:
			draw_line(p0, p1, Color(bullet_color.r, bullet_color.g, bullet_color.b, t * 0.28), radius * 0.65 * t, true)


func _draw() -> void:
	if is_hostile:
		# Shmup gold-standard enemy bullet: strictly isolated neon crimson/magenta polarity + jet-black contrast rim + blinding white core!
		var dir := velocity.normalized() if velocity.length_squared() > 1.0 else Vector2.DOWN
		var danger_col := Color(1.0, 0.14, 0.42, 1.0)
		if bullet_color.b > 0.65 and bullet_color.r > 0.55:
			danger_col = Color(0.96, 0.18, 0.82, 1.0)
		var pulse := 1.0 + 0.09 * sin(_anim_t * 18.0)
		# Soft crimson danger halo
		draw_circle(Vector2.ZERO, radius * 1.85 * pulse, Color(danger_col.r, danger_col.g, danger_col.b, 0.24))
		# Crisp directional tail
		draw_line(Vector2.ZERO, -dir * (radius * 2.1), Color(danger_col.r, danger_col.g, danger_col.b, 0.46), radius * 0.85, true)
		# Jet-black contrast isolation ring (separates from any bright player beam!)
		draw_circle(Vector2.ZERO, radius * 1.52, Color(0.02, 0.01, 0.05, 0.96))
		# Saturated neon danger body
		draw_circle(Vector2.ZERO, radius * 1.22, danger_col)
		# Blinding pure-white hot core
		draw_circle(Vector2.ZERO, radius * 0.62, Color(1.0, 1.0, 1.0, 1.0))
		return

	# Lock-on laser line during Counter-Orb hover-charge
	if is_counter and charge_timer > 0.0:
		var prog := 1.0 - clampf(charge_timer / 0.09, 0.0, 1.0)
		if is_instance_valid(_locked_target):
			var rel := _locked_target.global_position - global_position
			draw_line(Vector2.ZERO, rel, Color(1.0, 0.88, 0.32, 0.32 + 0.55 * prog), 1.6, true)
			draw_arc(rel, lerpf(24.0, 9.0, prog), 0.0, TAU, 18, Color(1.0, 0.90, 0.35, 0.85), 1.8, true)
		var ring_r := lerpf(radius * 3.4, radius * 1.2, prog)
		draw_arc(Vector2.ZERO, ring_r, 0.0, TAU, 20, Color(0.45, 0.98, 1.0, 0.9), 2.2, true)
		draw_circle(Vector2.ZERO, radius * (1.2 + prog * 0.8), Color(1.0, 0.92, 0.45, 0.85))
		draw_circle(Vector2.ZERO, radius * 0.65, Color.WHITE)
		return

	_draw_player_trail()

	if _launch_burst > 0.0:
		draw_arc(Vector2.ZERO, radius * (1.8 + (1.0 - _launch_burst) * 3.2), 0.0, TAU, 18, Color(1.0, 0.92, 0.42, _launch_burst * 0.85), 2.0, true)

	var ang := velocity.angle() + PI * 0.5
	draw_set_transform(Vector2.ZERO, ang, Vector2.ONE)

	if gravity_boosted:
		draw_arc(Vector2.ZERO, radius * 1.65, 0.0, TAU, 16, Color(0.52, 0.92, 1.0, 0.55), 1.4, true)

	if is_crit:
		var pulse := 1.0 + 0.10 * sin(_anim_t * 28.0)
		draw_circle(Vector2.ZERO, radius * 1.65 * pulse, Color(1.0, 0.90, 0.38, 0.24))
		var flare := radius * 1.9 * pulse
		draw_line(Vector2(-flare, 0), Vector2(flare, 0), Color(1.0, 0.96, 0.72, 0.52), 1.2, true)
		draw_line(Vector2(0, -flare), Vector2(0, flare), Color(1.0, 0.96, 0.72, 0.52), 1.2, true)

	if is_counter:
		var pulse := 1.0 + 0.14 * sin(_anim_t * 36.0)
		draw_circle(Vector2.ZERO, radius * 2.1 * pulse, Color(1.0, 0.88, 0.30, 0.32))
		draw_arc(Vector2.ZERO, radius * 1.55 * pulse, 0.0, TAU, 18, Color(0.45, 0.98, 1.0, 0.92), 2.0, true)
		draw_colored_polygon(PackedVector2Array([
			Vector2(0, -radius * 2.5),
			Vector2(radius * 0.90, 0),
			Vector2(0, radius * 2.0),
			Vector2(-radius * 0.90, 0),
		]), Color(1.0, 0.94, 0.42, 0.95))
		draw_circle(Vector2.ZERO, radius * 0.65, Color.WHITE)
	elif from_prism:
		# Sleek ice-cyan needle beam (never cycles into red/magenta!)
		draw_rect(Rect2(-radius * 0.55, -radius * 2.8, radius * 1.1, radius * 5.6), Color(0.42, 0.96, 1.0, 0.42))
		draw_rect(Rect2(-radius * 0.26, -radius * 2.3, radius * 0.52, radius * 4.6), Color(0.92, 1.0, 1.0, 0.92))
	elif is_homing:
		draw_circle(Vector2.ZERO, radius * 1.55, Color(bullet_color.r, bullet_color.g, bullet_color.b, 0.22))
		draw_colored_polygon(PackedVector2Array([
			Vector2(0, -radius * 2.2),
			Vector2(radius * 0.82, radius * 1.3),
			Vector2(0, radius * 0.65),
			Vector2(-radius * 0.82, radius * 1.3),
		]), bullet_color)
		draw_circle(Vector2(0, radius * 1.2), radius * 0.52, Color(1.0, 0.94, 0.62, 0.88))
	elif element == "wind":
		var w_r := radius * 2.05
		draw_arc(Vector2(0, w_r * 0.35), w_r, -PI * 0.88, -PI * 0.12, 18, Color(0.25, 0.95, 0.68, 0.42), 4.6, true)
		draw_arc(Vector2(0, w_r * 0.35), w_r, -PI * 0.85, -PI * 0.15, 18, Color(0.84, 1.0, 0.94, 0.92), 2.2, true)
	elif element == "fire":
		# Sleek amber-gold lance flame (elongated shape, zero red-orb confusion with enemy bullets!)
		var flicker := 1.0 + 0.12 * sin(_anim_t * 36.0)
		draw_colored_polygon(PackedVector2Array([
			Vector2(0, -radius * 2.4),
			Vector2(radius * 0.85, -radius * 0.1),
			Vector2(0, radius * 3.0 * flicker),
			Vector2(-radius * 0.85, -radius * 0.1),
		]), Color(1.0, 0.62, 0.14, 0.78))
		draw_colored_polygon(PackedVector2Array([
			Vector2(0, -radius * 1.8),
			Vector2(radius * 0.42, 0),
			Vector2(0, radius * 1.4),
			Vector2(-radius * 0.42, 0),
		]), Color(1.0, 0.96, 0.68, 0.95))
	elif element == "lightning":
		var h := radius * 2.5
		var w := radius * 1.0
		var s1 := sin(_anim_t * 58.0) * w * 0.45
		var s2 := cos(_anim_t * 47.0) * w * 0.45
		var bolt := PackedVector2Array([
			Vector2(0, -h),
			Vector2(-w + s1, -h * 0.3),
			Vector2(w * 0.7 + s2, h * 0.05),
			Vector2(-w * 0.6 + s1, h * 0.45),
			Vector2(0, h),
		])
		draw_polyline(bolt, Color(0.55, 0.68, 1.0, 0.5), 5.5, true)
		draw_polyline(bolt, Color(0.92, 0.98, 1.0, 1.0), 2.2, true)
	else:
		draw_rect(Rect2(-radius * 0.75, -radius * 2.5, radius * 1.5, radius * 5.0), Color(bullet_color.r, bullet_color.g, bullet_color.b, 0.4))
		draw_rect(Rect2(-radius * 0.42, -radius * 2.0, radius * 0.84, radius * 4.0), bullet_color)
		draw_rect(Rect2(-radius * 0.22, -radius * 1.6, radius * 0.44, radius * 3.0), Color.WHITE)
