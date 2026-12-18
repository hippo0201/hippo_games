extends Area2D

signal meteor_destroyed(pos: Vector2, score_val: int)
signal meteor_hit_boss(pos: Vector2, boss: Area2D, dmg: int)
signal meteor_hit_enemy(pos: Vector2, enemy: Area2D)
signal afterimage_requested(pos: Vector2, tex: Texture2D, scale_vec: Vector2, rot: float)

const VIEW_W := 640.0
const VIEW_H := 960.0

var kind: String = "meteor"
var hp: int = 3
var velocity: Vector2 = Vector2(60, 260)
var radius: float = 18.0
var warn_timer: float = 1.05
var rot_speed: float = 2.4
var flash_timer: float = 0.0
var base_scale: float = 0.18
var squash_vec: Vector2 = Vector2.ONE
var reflected: bool = false
var _hit_ids: Array[int] = []
var _anim_t: float = 0.0
var _afterimage_cd: float = 0.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var trail: CPUParticles2D = $Trail


func setup(pos: Vector2, vel: Vector2, p_radius: float = 18.0, p_hp: int = 3) -> void:
	global_position = pos
	velocity = vel
	radius = p_radius
	hp = p_hp
	warn_timer = 1.05
	rot_speed = randf_range(-3.2, 3.2)
	base_scale = (radius * 2.15) / 220.0
	reflected = false
	_hit_ids.clear()
	_anim_t = 0.0
	collision_layer = 8
	collision_mask = 2 | 1

	var shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape and shape.shape is CircleShape2D:
		(shape.shape as CircleShape2D).radius = radius

	if sprite:
		sprite.visible = false
		sprite.scale = Vector2(base_scale, base_scale)
		if sprite.material is ShaderMaterial:
			sprite.material = sprite.material.duplicate()
	if trail:
		trail.emitting = false
		trail.direction = -velocity.normalized()
	queue_redraw()


func _ready() -> void:
	area_entered.connect(_on_area_entered)


func launch_reflected(dir: Vector2) -> void:
	if reflected:
		return
	reflected = true
	_hit_ids.clear()
	if is_in_group("enemy"):
		remove_from_group("enemy")
	add_to_group("reflected_meteor")
	set_deferred("collision_layer", 2)
	set_deferred("collision_mask", 8)
	var d := dir.normalized() if dir.length_squared() > 0.01 else Vector2.UP
	velocity = d * 660.0
	rot_speed = (1.0 if rot_speed >= 0.0 else -1.0) * 11.5
	flash_timer = 0.10
	squash_vec = Vector2(1.35, 0.72)
	if sprite:
		sprite.modulate = Color(1.15, 1.02, 0.72)
	if trail:
		trail.emitting = true
		trail.direction = -d
		trail.color = Color(0.45, 0.96, 1.0, 0.95)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if GameState.mode != "playing":
		return
	var dt := delta if reflected else delta * GameState.world_time_scale
	_anim_t += dt

	if flash_timer > 0.0:
		flash_timer = maxf(0.0, flash_timer - delta)
		if sprite and sprite.material is ShaderMaterial:
			(sprite.material as ShaderMaterial).set_shader_parameter("flash_amount", clampf(flash_timer / 0.08, 0.0, 1.0))

	squash_vec = squash_vec.lerp(Vector2.ONE, clampf(delta * 16.0, 0.0, 1.0))

	if warn_timer > 0.0:
		warn_timer -= dt
		if warn_timer <= 0.0:
			if sprite:
				sprite.visible = true
			if trail:
				trail.emitting = true
		queue_redraw()
		return

	global_position += velocity * dt
	if sprite:
		sprite.rotation += rot_speed * dt
		sprite.scale = Vector2(base_scale * squash_vec.x, base_scale * squash_vec.y)

	if reflected:
		_afterimage_cd -= delta
		if _afterimage_cd <= 0.0 and sprite and sprite.texture:
			_afterimage_cd = 0.028
			afterimage_requested.emit(global_position, sprite.texture, sprite.scale, sprite.rotation)
		queue_redraw()
		if global_position.y < -90.0 or global_position.y > VIEW_H + 90.0 or global_position.x < -90.0 or global_position.x > VIEW_W + 90.0:
			queue_free()
	elif global_position.y > VIEW_H + 60.0 or global_position.x < -80.0 or global_position.x > VIEW_W + 80.0:
		queue_free()


func take_damage(dmg: int, _hit_pos: Vector2 = Vector2.ZERO, _bypass: bool = false, _chain: bool = false) -> void:
	if warn_timer > 0.0 or reflected:
		return
	hp -= dmg
	flash_timer = 0.08
	squash_vec = Vector2(1.18, 0.85)
	if hp <= 0:
		meteor_destroyed.emit(global_position, 45)
		queue_free()
	else:
		AudioManager.play("thock", -9.0, 0.85)


func _on_area_entered(area: Area2D) -> void:
	if warn_timer > 0.0:
		return
	if reflected:
		if area.is_in_group("enemy"):
			var id := area.get_instance_id()
			if _hit_ids.has(id):
				return
			_hit_ids.append(id)
			if area.kind == "boss":
				var boss_dmg := 35 + GameState.level * 6
				meteor_hit_boss.emit(global_position, area, boss_dmg)
				queue_free()
			else:
				meteor_hit_enemy.emit(global_position, area)
				area.take_damage(28, global_position, true, false)
		return
	if area.is_in_group("player_bullet"):
		var id := get_instance_id()
		if not area.can_hit(id):
			return
		var should_free: bool = area.register_hit(id)
		if should_free:
			area.queue_free()
		take_damage(area.damage, area.global_position)
	elif area.is_in_group("player"):
		if area.has_method("is_parrying") and area.is_parrying():
			return
		area.take_damage()


func _draw() -> void:
	if reflected:
		var pulse := 1.0 + 0.16 * sin(_anim_t * 36.0)
		var fwd := velocity.normalized()
		var perp := Vector2(-fwd.y, fwd.x)
		# Blazing Mach plasma shock cone in front of meteor!
		var tip := fwd * (radius * 1.95)
		var w1 := -fwd * (radius * 1.1) + perp * (radius * 1.85)
		var w2 := -fwd * (radius * 1.1) - perp * (radius * 1.85)
		draw_polyline(PackedVector2Array([w1, tip, w2]), Color(0.45, 0.98, 1.0, 0.95), 4.2, true)
		draw_polyline(PackedVector2Array([w1 * 0.85, tip * 1.05, w2 * 0.85]), Color(1.0, 0.96, 0.72, 0.95), 2.0, true)
		draw_circle(Vector2.ZERO, radius * 1.7 * pulse, Color(1.0, 0.84, 0.28, 0.30))
		draw_arc(Vector2.ZERO, radius * 1.35 * pulse, 0.0, TAU, 28, Color(0.42, 0.96, 1.0, 0.95), 3.0, true)
		# Long tapered comet wake
		draw_line(Vector2.ZERO, -fwd * (radius * 4.8), Color(1.0, 0.78, 0.22, 0.58), radius * 1.15, true)
		draw_line(Vector2.ZERO, -fwd * (radius * 3.4), Color(0.55, 0.98, 1.0, 0.88), radius * 0.55, true)
		draw_line(Vector2.ZERO, -fwd * (radius * 2.0), Color(1.0, 1.0, 1.0, 0.92), radius * 0.25, true)
		return
	if warn_timer > 0.0:
		var dir := velocity.normalized()
		var perp := Vector2(-dir.y, dir.x)
		var length := 1120.0
		var half_w := radius * 0.95
		var progress := 1.0 - clampf(warn_timer / 1.05, 0.0, 1.0)
		var pulse := 0.55 + 0.45 * absf(sin(warn_timer * 20.0))

		# Translucent sci-fi danger corridor
		var lane := PackedVector2Array([
			-perp * half_w,
			perp * half_w,
			perp * half_w + dir * length,
			-perp * half_w + dir * length,
		])
		draw_colored_polygon(lane, Color(1.0, 0.36, 0.14, 0.08 + 0.07 * pulse))

		# Twin dashed corridor borders
		var border_col := Color(1.0, 0.58, 0.22, 0.45 + 0.38 * pulse)
		draw_dashed_line(-perp * half_w, -perp * half_w + dir * length, border_col, 1.6, 14.0)
		draw_dashed_line(perp * half_w, perp * half_w + dir * length, border_col, 1.6, 14.0)

		# Marching directional chevrons
		var chev_w := half_w * 0.55
		for i in 7:
			var dist := fmod(progress * 520.0 + float(i) * 130.0, 920.0) + 45.0
			var fade := clampf(1.0 - dist / 980.0, 0.1, 1.0) * (0.45 + 0.45 * pulse)
			var c_center := dir * dist
			var chev := PackedVector2Array([
				c_center - dir * 7.0 - perp * chev_w,
				c_center + dir * 4.0,
				c_center - dir * 7.0 + perp * chev_w,
			])
			draw_polyline(chev, Color(1.0, 0.72, 0.32, fade), 2.0, true)

		# Entry hazard beacon & shrinking countdown arc
		var beacon := dir * 32.0
		draw_circle(beacon, 12.0, Color(1.0, 0.45, 0.16, 0.22 * pulse))
		draw_arc(beacon, 11.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(warn_timer / 1.05, 0.0, 1.0), 24, Color(1.0, 0.8, 0.35, 0.92), 2.2, true)
		var diamond := PackedVector2Array([
			beacon + Vector2(0, -4.5),
			beacon + Vector2(4.5, 0),
			beacon + Vector2(0, 4.5),
			beacon + Vector2(-4.5, 0),
		])
		draw_colored_polygon(diamond, Color(1.0, 0.9, 0.5, 0.95))
