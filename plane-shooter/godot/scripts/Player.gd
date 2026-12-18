extends Area2D

signal player_damaged(hp: int, max_hp: int)
signal player_died
signal bomb_requested
signal bullet_spawn_requested(pos: Vector2, vel: Vector2, dmg: int, col: Color, radius: float, opts: Dictionary)
signal afterimage_requested(pos: Vector2, tex: Texture2D, scale_vec: Vector2, tilt: float)
signal muzzle_flash_requested(pos: Vector2)
signal graze_happened(pos: Vector2, pts: int)
signal bullets_parried(entries: Array, is_first_burst: bool)
signal meteor_kicked(meteor: Area2D, pos: Vector2)
signal railgun_fired(origin: Vector2)
signal shield_nova_triggered(pos: Vector2)
signal formation_swapped(formation: String)
signal blade_sliced_bullet(pos: Vector2)

const VIEW_W := 640.0
const VIEW_H := 960.0
const BASE_SPEED := 390.0
const FOCUS_SPEED := 185.0
const DASH_SPEED := 980.0
const DASH_DURATION := 0.16
const PARRY_DURATION := 0.22
const PARRY_BASE_RADIUS := 54.0
const MAX_PARRY_ORBS_PER_DASH := 10
const DASH_COOLDOWN := 2.40
const RAILGUN_CHARGE_TIME := 0.85
const TEX_WINGMAN := preload("res://assets/sprites/wingman_drone.png")
const TEX_WINGMAN_OD := preload("res://assets/sprites/wingman_overdrive.png")
const HEX_SHIELD_SHADER := preload("res://shaders/hex_shield.gdshader")
const ENERGY_BARRIER_SHADER := preload("res://shaders/energy_barrier.gdshader")

var hp: int = 3
var max_hp: int = 3
var shield: int = 0
var weapon_level: int = 1
var weapon_timer: float = 0.0
const WEAPON_DURATION := 14.0

var invuln_timer: float = 0.0
var fire_cooldown: float = 0.0
var wingman_cooldown: float = 0.35
var dash_timer: float = 0.0
var dash_cooldown: float = 0.0
var dash_dir: Vector2 = Vector2.ZERO
var parry_timer: float = 0.0
var parry_flash: float = 0.0
var _parry_hits_this_dash: int = 0
var _parry_cd_refunded: float = 0.0
var _draw_anim_t: float = 0.0
var afterimage_timer: float = 0.0
var graze_pulse: float = 0.0

# Tri-formation, Shield & Railgun state
var orbit_angle: float = 0.0
var blade_slice_cd: float = 0.0
var blade_slice_max_cd: float = 0.45
var blade_block_flash: float = 0.0
var orbit_hit_cd: float = 0.0
var orbit_block_cd: float = 0.0
var shield_hit_flash: float = 0.0
var railgun_charge: float = 0.0
var _was_focused: bool = false

var _shield_quad: ColorRect = null
var _shield_mat: ShaderMaterial = null
var _parry_quad: ColorRect = null
var _parry_mat: ShaderMaterial = null
var _barrier_quad: ColorRect = null
var _barrier_mat: ShaderMaterial = null

var pointer_active: bool = false
var pointer_target: Vector2 = Vector2.ZERO
var pointer_offset: Vector2 = Vector2.ZERO
var is_focused: bool = false

var tilt_x: float = 0.0
var squash_scale: Vector2 = Vector2.ONE

# Wingman spring positions (global)
var wingman_l_pos: Vector2 = Vector2.ZERO
var wingman_r_pos: Vector2 = Vector2.ZERO

@onready var sprite: Sprite2D = $Sprite2D
@onready var wingman_l_sprite: Sprite2D = $WingmanL
@onready var wingman_r_sprite: Sprite2D = $WingmanR
@onready var graze_area: Area2D = $GrazeArea
@onready var graze_shape: CollisionShape2D = $GrazeArea/CollisionShape2D


func _ready() -> void:
	add_to_group("player")
	z_index = 2
	collision_layer = 1
	collision_mask = 4 | 8 | 16
	area_entered.connect(_on_area_entered)
	if graze_area:
		graze_area.area_entered.connect(_on_graze_area_entered)
	GameState.shield_recovery_earned.connect(_on_shield_recovery_earned)
	GameState.game_mode_changed.connect(_on_game_mode_changed)
	_setup_shield_and_barrier_nodes()
	reset_player()


func _setup_shield_and_barrier_nodes() -> void:
	# 1. GPU Hexagonal Aegis Forcefield Dome around player ship
	_shield_quad = ColorRect.new()
	_shield_quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shield_quad.size = Vector2(76.0, 76.0)
	_shield_quad.position = Vector2(-38.0, -38.0)
	_shield_quad.z_index = 1
	_shield_mat = ShaderMaterial.new()
	_shield_mat.shader = HEX_SHIELD_SHADER
	_shield_mat.set_shader_parameter("shield_color", Color(0.24, 0.96, 0.72, 1.0))
	_shield_mat.set_shader_parameter("arc_only", 0)
	_shield_mat.set_shader_parameter("intensity", 0.92)
	_shield_quad.material = _shield_mat
	_shield_quad.visible = false
	add_child(_shield_quad)

	# 1b. GPU Hexagonal Phase Parry Field Dome (replaces flat wireframe parry circle!)
	_parry_quad = ColorRect.new()
	_parry_quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_parry_quad.z_index = 2
	_parry_mat = ShaderMaterial.new()
	_parry_mat.shader = HEX_SHIELD_SHADER
	_parry_mat.set_shader_parameter("shield_color", Color(0.38, 0.96, 1.0, 1.0))
	_parry_mat.set_shader_parameter("arc_only", 0)
	_parry_mat.set_shader_parameter("shield_layers", 2.0)
	_parry_quad.material = _parry_mat
	_parry_quad.visible = false
	add_child(_parry_quad)

	# 2. GPU Flowing Plasma Deflector Barrier between forward Blade wingmen
	_barrier_quad = ColorRect.new()
	_barrier_quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barrier_quad.size = Vector2(72.0, 34.0)
	_barrier_quad.position = Vector2(-36.0, -52.0)
	_barrier_quad.z_index = 1
	_barrier_mat = ShaderMaterial.new()
	_barrier_mat.shader = ENERGY_BARRIER_SHADER
	_barrier_mat.set_shader_parameter("barrier_color", Color(0.38, 0.96, 1.0, 1.0))
	_barrier_mat.set_shader_parameter("ready_charge", 1.0)
	_barrier_mat.set_shader_parameter("block_flash", 0.0)
	_barrier_quad.material = _barrier_mat
	_barrier_quad.visible = false
	add_child(_barrier_quad)


func _on_game_mode_changed(m: String) -> void:
	if m != "playing":
		pointer_active = false
		is_focused = false
		_was_focused = false
		railgun_charge = 0.0
		GameState.set_bullet_time_requested(false)


func reset_player() -> void:
	global_position = Vector2(VIEW_W * 0.5, VIEW_H - 108.0)
	wingman_l_pos = global_position + Vector2(-24, -26)
	wingman_r_pos = global_position + Vector2(24, -26)
	max_hp = 3
	hp = max_hp
	shield = 0
	weapon_level = 1
	weapon_timer = 0.0
	invuln_timer = 1.2
	fire_cooldown = 0.0
	wingman_cooldown = 0.35
	dash_timer = 0.0
	dash_cooldown = 0.0
	parry_timer = 0.0
	parry_flash = 0.0
	_parry_hits_this_dash = 0
	_parry_cd_refunded = 0.0
	orbit_angle = 0.0
	blade_slice_cd = 0.0
	blade_block_flash = 0.0
	orbit_hit_cd = 0.0
	orbit_block_cd = 0.0
	shield_hit_flash = 0.0
	railgun_charge = 0.0
	_was_focused = false
	graze_pulse = 0.0
	is_focused = false
	GameState.set_bullet_time_requested(false)
	GameState.update_last_stand(hp)
	pointer_active = false
	tilt_x = 0.0
	squash_scale = Vector2.ONE
	visible = true
	if wingman_l_sprite:
		wingman_l_sprite.visible = true
	if wingman_r_sprite:
		wingman_r_sprite.visible = true
	set_physics_process(true)
	update_graze_radius()
	GameState.hp_changed.emit(hp, max_hp)
	GameState.shield_changed.emit(shield)
	GameState.weapon_changed.emit(weapon_level, weapon_timer, WEAPON_DURATION)


func update_graze_radius() -> void:
	if graze_shape and graze_shape.shape is CircleShape2D:
		(graze_shape.shape as CircleShape2D).radius = 28.0 * GameState.magnet_mult


func add_shield_layer(amount: int = 1) -> void:
	var max_s := 2 + GameState.max_shield_bonus
	shield = mini(max_s, shield + amount)
	shield_hit_flash = 0.85
	GameState.shield_changed.emit(shield)


func _on_shield_recovery_earned() -> void:
	if GameState.mode == "playing" and visible:
		add_shield_layer(1)
		AudioManager.play("pickup", -2.0, 1.25)


func cycle_wingman_formation() -> void:
	var f := GameState.cycle_formation()
	AudioManager.play("formation_swap", -3.0, 1.0)
	formation_swapped.emit(f)


func _unhandled_input(event: InputEvent) -> void:
	if GameState.mode != "playing":
		return
	if event.is_action_pressed("formation_cycle"):
		cycle_wingman_formation()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				pointer_active = true
				var world_pos := get_global_mouse_position()
				pointer_offset = global_position - world_pos
				if pointer_offset.length() > 72.0:
					pointer_offset = Vector2.ZERO
				pointer_target = world_pos + pointer_offset
			else:
				pointer_active = false
	elif event is InputEventMouseMotion and pointer_active:
		pointer_target = get_global_mouse_position() + pointer_offset
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			pointer_active = true
			pointer_offset = Vector2(0, -34)
			pointer_target = st.position + pointer_offset
		else:
			pointer_active = false
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		pointer_target = sd.position + pointer_offset


func _physics_process(delta: float) -> void:
	if GameState.mode != "playing":
		return

	if invuln_timer > 0.0:
		invuln_timer = maxf(0.0, invuln_timer - delta)
	if dash_cooldown > 0.0:
		dash_cooldown = maxf(0.0, dash_cooldown - delta)
	if parry_timer > 0.0:
		parry_timer = maxf(0.0, parry_timer - delta)
	if parry_flash > 0.0:
		parry_flash = maxf(0.0, parry_flash - delta * 3.8)
	if graze_pulse > 0.0:
		graze_pulse = maxf(0.0, graze_pulse - delta * 3.5)
	if blade_slice_cd > 0.0:
		blade_slice_cd = maxf(0.0, blade_slice_cd - delta)
	if blade_block_flash > 0.0:
		blade_block_flash = maxf(0.0, blade_block_flash - delta * 4.5)
	if orbit_hit_cd > 0.0:
		orbit_hit_cd = maxf(0.0, orbit_hit_cd - delta)
	if orbit_block_cd > 0.0:
		orbit_block_cd = maxf(0.0, orbit_block_cd - delta)
	if shield_hit_flash > 0.0:
		shield_hit_flash = maxf(0.0, shield_hit_flash - delta * 3.6)
	_draw_anim_t += delta
	orbit_angle += delta * 5.4

	if weapon_level > 1:
		weapon_timer -= delta
		if weapon_timer <= 0.0:
			weapon_level = 1
			weapon_timer = 0.0
		GameState.weapon_changed.emit(weapon_level, weapon_timer, WEAPON_DURATION)

	if Input.is_action_just_pressed("bomb"):
		bomb_requested.emit()

	is_focused = Input.is_action_pressed("focus")
	GameState.set_bullet_time_requested(is_focused)

	# Chrono-Release Railgun charging while holding Shift
	if is_focused:
		railgun_charge = minf(1.0, railgun_charge + delta / RAILGUN_CHARGE_TIME)
	else:
		if _was_focused and railgun_charge >= 0.92:
			railgun_charge = 0.0
			railgun_fired.emit(global_position + Vector2(0, -28))
		else:
			railgun_charge = maxf(0.0, railgun_charge - delta * 2.5)
	_was_focused = is_focused

	var kb_dir := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_down") - Input.get_action_strength("move_up")
	)
	if kb_dir.length() > 1.0:
		kb_dir = kb_dir.normalized()

	if Input.is_action_just_pressed("dash") and dash_cooldown <= 0.0 and dash_timer <= 0.0:
		if kb_dir.length_squared() > 0.01:
			dash_dir = kb_dir
		elif pointer_active and (pointer_target - global_position).length_squared() > 16.0:
			dash_dir = (pointer_target - global_position).normalized()
		else:
			dash_dir = Vector2.UP
		trigger_dash(dash_dir)

	var prev_x := global_position.x
	var crisis_spd := 1.15 if GameState.last_stand_active else 1.0

	if dash_timer > 0.0:
		dash_timer -= delta
		global_position += dash_dir * DASH_SPEED * delta
		afterimage_timer -= delta
		if afterimage_timer <= 0.0 and sprite and sprite.texture:
			afterimage_timer = 0.032
			afterimage_requested.emit(global_position, sprite.texture, sprite.scale, sprite.rotation)
	elif pointer_active and kb_dir.length_squared() < 0.01:
		var diff := pointer_target - global_position
		var speed := (FOCUS_SPEED if is_focused else BASE_SPEED * 1.45) * crisis_spd
		var max_step := speed * delta
		if diff.length() > max_step:
			global_position += diff.normalized() * max_step
		else:
			global_position = global_position.lerp(pointer_target, clampf(delta * 22.0, 0.0, 1.0))
	else:
		var spd := (FOCUS_SPEED if is_focused else BASE_SPEED) * crisis_spd
		global_position += kb_dir * spd * delta

	global_position.x = clampf(global_position.x, 22.0, VIEW_W - 22.0)
	global_position.y = clampf(global_position.y, 96.0, VIEW_H - 64.0)

	# Update Wingman Tri-Formation positions & passive melee/blade effects
	_update_wingmen_formation(delta)

	# Banking tilt & squash recovery
	var vx := (global_position.x - prev_x) / maxf(0.001, delta)
	var target_tilt := clampf(vx / 380.0, -1.0, 1.0)
	tilt_x = lerpf(tilt_x, target_tilt, clampf(delta * 14.0, 0.0, 1.0))
	squash_scale = squash_scale.lerp(Vector2.ONE, clampf(delta * 14.0, 0.0, 1.0))

	var show_wingmen := _has_wingmen() and GameState.mode == "playing"
	var w_tex := TEX_WINGMAN_OD if GameState.overdrive_active else TEX_WINGMAN
	var w_base := 0.132 if GameState.overdrive_active else 0.112
	var w_scale := Vector2(w_base * (1.0 - absf(tilt_x) * 0.1), w_base)
	var sub_tint := _get_element_tint(GameState.sub_element)
	for pair in [[wingman_l_sprite, wingman_l_pos], [wingman_r_sprite, wingman_r_pos]]:
		var ws: Sprite2D = pair[0]
		var wpos: Vector2 = pair[1]
		if ws:
			ws.visible = show_wingmen
			if show_wingmen:
				ws.texture = w_tex
				ws.position = wpos - global_position
				ws.rotation = (orbit_angle + PI * 0.5) if GameState.wingman_formation == "orbit" else tilt_x * 0.18
				ws.scale = w_scale
				ws.modulate = sub_tint

	if sprite:
		sprite.rotation = tilt_x * 0.14
		sprite.position.y = 0.0
		sprite.scale = Vector2(0.11 * (1.0 - absf(tilt_x) * 0.12) * squash_scale.x, 0.11 * squash_scale.y)
		if invuln_timer > 0.0:
			sprite.modulate.a = 0.45 if int(invuln_timer * 24.0) % 2 == 0 else 0.95
		else:
			sprite.modulate.a = 1.0
		if GameState.overdrive_active:
			sprite.modulate = Color(0.55, 0.96, 1.0, sprite.modulate.a)
		elif GameState.last_stand_active:
			sprite.modulate = Color(1.0, 0.72, 0.58, sprite.modulate.a)
		else:
			sprite.modulate = Color(1.0, 1.0, 1.0, sprite.modulate.a)

	if _shield_quad and _shield_mat:
		_shield_quad.visible = (shield > 0 and GameState.mode == "playing")
		if _shield_quad.visible:
			_shield_mat.set_shader_parameter("shield_layers", float(shield))
			_shield_mat.set_shader_parameter("hit_flash", shield_hit_flash)
			_shield_mat.set_shader_parameter("intensity", 0.82 if shield == 1 else 1.05)

	if _parry_quad and _parry_mat:
		var show_parry := (parry_timer > 0.0 or parry_flash > 0.05) and GameState.mode == "playing"
		_parry_quad.visible = show_parry
		if show_parry:
			var pr := get_parry_radius() * 2.05
			_parry_quad.size = Vector2(pr, pr)
			_parry_quad.position = Vector2(-pr * 0.5, -pr * 0.5)
			var p_alpha := clampf((parry_timer / PARRY_DURATION) * 0.85 + parry_flash * 0.65, 0.0, 1.25)
			var pcol := Color(1.0, 0.88, 0.32, 1.0) if parry_flash > 0.45 else Color(0.35, 0.96, 1.0, 1.0)
			_parry_mat.set_shader_parameter("shield_color", pcol)
			_parry_mat.set_shader_parameter("intensity", p_alpha)
			_parry_mat.set_shader_parameter("hit_flash", parry_flash)

	if _barrier_quad and _barrier_mat:
		var show_blade := _has_wingmen() and GameState.mode == "playing" and GameState.wingman_formation == "blade" and parry_timer <= 0.0
		_barrier_quad.visible = show_blade
		if show_blade:
			var mid_local := ((wingman_l_pos + wingman_r_pos) * 0.5) - global_position
			_barrier_quad.position = mid_local - Vector2(36.0, 24.0)
			var bcol := _get_element_tint(GameState.sub_element)
			if GameState.sub_element == "none":
				bcol = Color(0.38, 0.96, 1.0)
			var ready_frac := 1.0 - clampf(blade_slice_cd / maxf(0.05, blade_slice_max_cd), 0.0, 1.0)
			_barrier_mat.set_shader_parameter("barrier_color", bcol)
			_barrier_mat.set_shader_parameter("ready_charge", ready_frac)
			_barrier_mat.set_shader_parameter("block_flash", blade_block_flash)

	# Firing
	fire_cooldown -= delta
	wingman_cooldown -= delta
	var want_fire := GameState.auto_fire or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_J)
	if want_fire and dash_timer <= 0.0:
		if fire_cooldown <= 0.0:
			_fire_weapons()
		if _has_wingmen() and wingman_cooldown <= 0.0:
			_fire_wingmen()

	if parry_timer > 0.0:
		_scan_phase_parry()

	queue_redraw()


func _get_element_tint(elem: String) -> Color:
	match elem:
		"wind":
			return Color(0.55, 1.0, 0.82)
		"fire":
			return Color(1.0, 0.68, 0.48)
		"lightning":
			return Color(0.68, 0.90, 1.0)
		_:
			return Color.WHITE


func _find_priority_drone_target() -> Node2D:
	var best: Node2D = null
	var best_score := -INF
	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or not (e is Node2D):
			continue
		if e.kind == "meteor":
			continue
		var pos: Vector2 = (e as Node2D).global_position
		if pos.y < 10.0 or pos.y > VIEW_H - 40.0:
			continue
		var prio := 0.0
		match e.kind:
			"boss": prio = 500.0
			"sniper": prio = 320.0
			"shielded", "gunner", "vanguard": prio = 220.0
			_: prio = 80.0
		if e.get("is_bounty"):
			prio += 260.0
		var score := prio - global_position.distance_to(pos) * 0.22
		if score > best_score:
			best_score = score
			best = e as Node2D
	return best


func _update_wingmen_formation(delta: float) -> void:
	var form := GameState.wingman_formation
	var target_l := global_position + Vector2(-34.0, 10.0)
	var target_r := global_position + Vector2(34.0, 10.0)
	var lerp_spd := 12.0

	if form == "blade":
		# Forward plasma deflector barrier right in front of nose
		target_l = global_position + Vector2(-24.0, -28.0)
		target_r = global_position + Vector2(24.0, -28.0)
		lerp_spd = 16.0
		blade_slice_max_cd = maxf(0.18, 0.45 - float(GameState.wingman_overclock_level) * 0.06)
		# Deflect hostile bullets crossing the plasma barrier (yield to Phase Parry so player gets full parry rewards!)
		if blade_slice_cd <= 0.0 and parry_timer <= 0.0:
			var blade_center := (wingman_l_pos + wingman_r_pos) * 0.5 + Vector2(0, -6.0)
			for b in get_tree().get_nodes_in_group("enemy_bullet"):
				if not is_instance_valid(b) or b.captured:
					continue
				if blade_center.distance_to(b.global_position) <= 30.0:
					b.captured = true
					b.queue_free()
					blade_slice_cd = blade_slice_max_cd
					blade_block_flash = 1.0
					GameState.add_chrono(4.0)
					GameState.add_score(15, false)
					blade_sliced_bullet.emit(b.global_position)
					AudioManager.play("shield_hit", -6.5, 1.38)
					break
	elif form == "orbit":
		# High-speed orbiting guard shredders + spinning drone bullet-deflection
		var rad := 60.0
		target_l = global_position + Vector2(cos(orbit_angle), sin(orbit_angle)) * rad
		target_r = global_position + Vector2(cos(orbit_angle + PI), sin(orbit_angle + PI)) * rad
		lerp_spd = 24.0
		if orbit_block_cd <= 0.0 and parry_timer <= 0.0:
			for b in get_tree().get_nodes_in_group("enemy_bullet"):
				if not is_instance_valid(b) or b.captured:
					continue
				var bp: Vector2 = (b as Node2D).global_position
				if bp.distance_to(wingman_l_pos) <= 22.0 or bp.distance_to(wingman_r_pos) <= 22.0:
					b.captured = true
					b.queue_free()
					orbit_block_cd = maxf(0.24, 0.50 - float(GameState.wingman_overclock_level) * 0.06)
					GameState.add_chrono(4.0)
					blade_sliced_bullet.emit(bp)
					AudioManager.play("shield_hit", -7.5, 1.48)
					break
		if orbit_hit_cd <= 0.0:
			var hit_any := false
			var dmg := 2 + GameState.wingman_overclock_level
			for e in get_tree().get_nodes_in_group("enemy"):
				if not is_instance_valid(e) or not (e is Node2D):
					continue
				var ep: Vector2 = (e as Node2D).global_position
				if ep.distance_to(wingman_l_pos) <= 30.0 or ep.distance_to(wingman_r_pos) <= 30.0:
					if e.has_method("apply_element_hit") and GameState.sub_element != "none":
						e.apply_element_hit(GameState.sub_element, GameState.get_sub_element_level(), ep)
					if e.has_method("take_damage"):
						e.take_damage(dmg, ep, true, false)
					hit_any = true
			if hit_any:
				orbit_hit_cd = 0.22
	else: # drone — autonomous hunter-seekers flanking priority targets!
		var tgt := _find_priority_drone_target()
		if is_instance_valid(tgt):
			var tp := tgt.global_position
			var flank_r := 76.0 if tgt.kind == "boss" else 56.0
			target_l = Vector2(clampf(tp.x - flank_r, 28.0, VIEW_W - 28.0), clampf(tp.y + 42.0 + sin(_draw_anim_t * 3.5) * 14.0, 96.0, VIEW_H - 96.0))
			target_r = Vector2(clampf(tp.x + flank_r, 28.0, VIEW_W - 28.0), clampf(tp.y + 42.0 - sin(_draw_anim_t * 3.5) * 14.0, 96.0, VIEW_H - 96.0))
			lerp_spd = 7.5
		else:
			target_l = global_position + Vector2(-42.0, -8.0)
			target_r = global_position + Vector2(42.0, -8.0)
			lerp_spd = 10.0

	wingman_l_pos = wingman_l_pos.lerp(target_l, clampf(delta * lerp_spd, 0.0, 1.0))
	wingman_r_pos = wingman_r_pos.lerp(target_r, clampf(delta * lerp_spd, 0.0, 1.0))


func is_parrying() -> bool:
	return parry_timer > 0.0


func get_parry_radius() -> float:
	return PARRY_BASE_RADIUS + GameState.parry_radius_bonus


func trigger_dash(dir: Vector2 = Vector2.UP) -> void:
	dash_dir = dir.normalized() if dir.length_squared() > 0.01 else Vector2.UP
	dash_timer = DASH_DURATION
	parry_timer = PARRY_DURATION
	parry_flash = 0.45
	_parry_hits_this_dash = 0
	_parry_cd_refunded = 0.0
	dash_cooldown = DASH_COOLDOWN * GameState.dash_cd_mult
	invuln_timer = maxf(invuln_timer, PARRY_DURATION + 0.12)
	squash_scale = Vector2(0.76, 1.32)
	AudioManager.play("dash", -3.0)


func _refund_dash_cd(fraction: float) -> void:
	var max_cd := DASH_COOLDOWN * GameState.dash_cd_mult
	var max_refund := max_cd * 0.40
	var can_refund := maxf(0.0, max_refund - _parry_cd_refunded)
	var refund := minf(max_cd * fraction, can_refund)
	if refund > 0.0:
		_parry_cd_refunded += refund
		dash_cooldown = maxf(0.0, dash_cooldown - refund)


func _scan_phase_parry() -> void:
	var pr := get_parry_radius()
	var pr2 := pr * pr
	var captured_entries: Array = []

	for b in get_tree().get_nodes_in_group("enemy_bullet"):
		if not is_instance_valid(b) or b.captured:
			continue
		if global_position.distance_squared_to(b.global_position) <= pr2:
			b.captured = true
			b.grazed = true
			var can_spawn_orb := _parry_hits_this_dash < MAX_PARRY_ORBS_PER_DASH
			_parry_hits_this_dash += 1
			captured_entries.append({
				"pos": b.global_position,
				"color": b.bullet_color,
				"spawn_orb": can_spawn_orb,
			})
			b.queue_free()

	if captured_entries.size() > 0:
		var is_first := (_parry_hits_this_dash == captured_entries.size())
		_refund_dash_cd(0.12 * float(captured_entries.size()))
		parry_flash = 1.0
		bullets_parried.emit(captured_entries, is_first)

	for e in get_tree().get_nodes_in_group("enemy"):
		if not is_instance_valid(e) or e.kind != "meteor":
			continue
		if e.warn_timer > 0.0 or e.reflected:
			continue
		var kick_r := maxf(pr, e.radius + 44.0)
		if global_position.distance_squared_to(e.global_position) <= kick_r * kick_r:
			_refund_dash_cd(0.30)
			parry_flash = 1.0
			meteor_kicked.emit(e, e.global_position)


func _has_wingmen() -> bool:
	return GameState.wingman_unlocked


func _fire_weapons() -> void:
	var elem := GameState.bullet_element
	var elem_lvl := GameState.get_active_element_level()
	var wind_aurora := (elem == "wind" and GameState.current_weather == "aurora")
	var wind_rate := 1.30 if wind_aurora else (1.15 if elem == "wind" else 1.0)
	var base_rate := 0.135 if weapon_level >= 3 else 0.155
	var od_mult := 1.65 if GameState.overdrive_active else 1.0
	var haste_mult := GameState.get_storm_haste_mult()
	fire_cooldown = base_rate / (GameState.fire_rate_mult * od_mult * wind_rate * haste_mult)
	var laser_sfx := "laser"
	if elem == "wind":
		laser_sfx = "laser_wind"
	elif elem == "fire":
		laser_sfx = "laser_fire"
	elif elem == "lightning":
		laser_sfx = "laser_lightning"
	AudioManager.play(laser_sfx, -10.5, 1.15 if GameState.overdrive_active else 1.0)
	muzzle_flash_requested.emit(global_position + Vector2(0, -24))

	var cyan := Color(0.32, 0.85, 1.0)
	var gold := Color(0.98, 0.82, 0.25)
	var hyper := Color(0.45, 1.0, 0.92)

	var speed_mult := 1.0
	var r_bonus := 0.0
	var elem_col := cyan
	if elem == "wind":
		speed_mult = 1.22
		r_bonus = 1.0
		elem_col = Color(0.32, 0.96, 0.72)
	elif elem == "fire":
		r_bonus = 1.2
		elem_col = Color(1.0, 0.44, 0.16)
	elif elem == "lightning":
		speed_mult = 1.18
		r_bonus = 0.5
		elem_col = Color(0.55, 0.85, 1.0)

	var pierce := (2 if GameState.overdrive_active else 0) + (elem_lvl + (1 if wind_aurora else 0) if elem == "wind" else 0)
	var opts := {"pierce": pierce, "element": elem, "element_level": elem_lvl}
	var spread_inner := 26.0 if is_focused else 75.0
	var spread_outer := 48.0 if is_focused else 115.0

	var center_col := elem_col if elem != "none" else (hyper if GameState.overdrive_active else cyan)
	var center_gold := elem_col if elem != "none" else (hyper if GameState.overdrive_active else gold)
	var side_col := elem_col if elem != "none" else cyan

	match weapon_level:
		1:
			_emit_player_bullet(global_position + Vector2(0, -22), Vector2(0, -680) * speed_mult, center_col, 4.0 + r_bonus, opts)
		2:
			_emit_player_bullet(global_position + Vector2(-9, -18), Vector2(0, -700) * speed_mult, center_col, 3.8 + r_bonus, opts)
			_emit_player_bullet(global_position + Vector2(9, -18), Vector2(0, -700) * speed_mult, center_col, 3.8 + r_bonus, opts)
		3:
			_emit_player_bullet(global_position + Vector2(0, -24), Vector2(0, -720) * speed_mult, center_gold, 4.2 + r_bonus, opts)
			_emit_player_bullet(global_position + Vector2(-11, -16), Vector2(-spread_inner, -700) * speed_mult, side_col, 3.6 + r_bonus, opts)
			_emit_player_bullet(global_position + Vector2(11, -16), Vector2(spread_inner, -700) * speed_mult, side_col, 3.6 + r_bonus, opts)
		_:
			_emit_player_bullet(global_position + Vector2(-6, -24), Vector2(0, -740) * speed_mult, center_gold, 4.0 + r_bonus, opts)
			_emit_player_bullet(global_position + Vector2(6, -24), Vector2(0, -740) * speed_mult, center_gold, 4.0 + r_bonus, opts)
			_emit_player_bullet(global_position + Vector2(-14, -14), Vector2(-spread_outer, -690) * speed_mult, side_col, 3.6 + r_bonus, opts)
			_emit_player_bullet(global_position + Vector2(14, -14), Vector2(spread_outer, -690) * speed_mult, side_col, 3.6 + r_bonus, opts)


func _emit_player_bullet(pos: Vector2, vel: Vector2, col: Color, rad: float, base_opts: Dictionary, base_dmg: int = 1) -> void:
	var res := GameState.roll_crit_damage(base_dmg)
	var b_opts := base_opts.duplicate()
	var final_rad := rad
	if res["is_crit"]:
		b_opts["is_crit"] = true
		final_rad += 0.8
	bullet_spawn_requested.emit(pos, vel, int(res["dmg"]), col, final_rad, b_opts)


func _fire_wingmen() -> void:
	var od_mult := 1.45 if GameState.overdrive_active else 1.0
	var oc_mult := 1.0 + float(GameState.wingman_overclock_level) * 0.45
	var base_cd := 0.52 if GameState.wingman_formation == "drone" else (0.58 if GameState.wingman_formation == "blade" else 0.72)
	wingman_cooldown = base_cd / (GameState.fire_rate_mult * od_mult * oc_mult * GameState.get_storm_haste_mult())

	var elem := GameState.sub_element
	var elem_lvl := GameState.get_sub_element_level()
	var missile_col := Color(0.35, 0.96, 0.85)
	var h_speed := 560.0
	var m_pierce := 0
	if elem == "wind":
		missile_col = Color(0.32, 0.96, 0.72)
		h_speed = 650.0
		m_pierce = maxi(1, elem_lvl)
	elif elem == "fire":
		missile_col = Color(1.0, 0.46, 0.16)
		h_speed = 540.0
	elif elem == "lightning":
		missile_col = Color(0.55, 0.86, 1.0)
		h_speed = 600.0

	var form := GameState.wingman_formation
	if form == "blade":
		# Concentrated high-velocity forward twin-blade bolts
		var b_opts := {"pierce": m_pierce + 1, "element": elem, "element_level": elem_lvl}
		_emit_player_bullet(wingman_l_pos + Vector2(0, -10), Vector2(0, -760), missile_col, 4.4, b_opts, 1 + (1 if GameState.wingman_overclock_level > 0 else 0))
		_emit_player_bullet(wingman_r_pos + Vector2(0, -10), Vector2(0, -760), missile_col, 4.4, b_opts, 1 + (1 if GameState.wingman_overclock_level > 0 else 0))
	elif form == "orbit":
		# Homing missiles fanning outward from orbiting guards
		var o_opts := {"homing": true, "homing_speed": h_speed, "pierce": m_pierce, "element": elem, "element_level": elem_lvl}
		var dir_l := (wingman_l_pos - global_position).normalized()
		var dir_r := (wingman_r_pos - global_position).normalized()
		_emit_player_bullet(wingman_l_pos, (dir_l + Vector2(0, -1.2)).normalized() * 520.0, missile_col, 4.3, o_opts)
		_emit_player_bullet(wingman_r_pos, (dir_r + Vector2(0, -1.2)).normalized() * 520.0, missile_col, 4.3, o_opts)
	else: # drone — direct aimed shots at locked target!
		var tgt := _find_priority_drone_target()
		var d_opts := {"homing": true, "homing_speed": h_speed + 60.0, "homing_turn_rate": 9.5, "pierce": m_pierce, "element": elem, "element_level": elem_lvl}
		var shots := 2 if GameState.wingman_overclock_level > 0 else 1
		for wp in [wingman_l_pos, wingman_r_pos]:
			var aim := Vector2.UP
			if is_instance_valid(tgt):
				aim = (tgt.global_position - wp).normalized()
			for s in shots:
				var spread := (float(s) - float(shots - 1) * 0.5) * 0.16
				_emit_player_bullet(wp, aim.rotated(spread) * 600.0, missile_col, 4.2, d_opts)


func apply_powerup(kind: String) -> void:
	AudioManager.play("pickup", -4.0)
	match kind:
		"weapon":
			weapon_level = mini(4, weapon_level + 1)
			weapon_timer = WEAPON_DURATION
			GameState.weapon_changed.emit(weapon_level, weapon_timer, WEAPON_DURATION)
		"shield":
			add_shield_layer(1)
		"heal":
			hp = mini(max_hp, hp + 1)
			GameState.hp_changed.emit(hp, max_hp)
			GameState.update_last_stand(hp)
		"bomb":
			GameState.bomb_charge = GameState.BOMB_REQUIRED_KILLS
			GameState.bomb_charge_changed.emit(GameState.bomb_charge, GameState.BOMB_REQUIRED_KILLS)


func take_damage() -> void:
	if invuln_timer > 0.0 or GameState.mode != "playing":
		return
	if shield > 0:
		shield -= 1
		shield_hit_flash = 1.0
		invuln_timer = 1.05
		GameState.shield_changed.emit(shield)
		GameState.add_trauma(0.45)
		GameState.trigger_hit_stop(0.055)
		GameState.trigger_screen_flash(0.28, Color(0.2, 0.92, 0.65))
		AudioManager.play("emp_blast", -4.0, 1.25)
		shield_nova_triggered.emit(global_position)
		return

	hp -= 1
	invuln_timer = 1.5
	weapon_level = maxi(1, weapon_level - 1)
	GameState.hp_changed.emit(hp, max_hp)
	GameState.update_last_stand(hp)
	GameState.weapon_changed.emit(weapon_level, weapon_timer, WEAPON_DURATION)
	GameState.add_trauma(0.7)
	GameState.trigger_hit_stop(0.08)
	GameState.trigger_screen_flash(0.42, Color(0.98, 0.25, 0.35))
	AudioManager.play("hurt", -2.0)
	player_damaged.emit(hp, max_hp)

	if hp <= 0:
		visible = false
		set_physics_process(false)
		GameState.set_bullet_time_requested(false)
		GameState.update_last_stand(0)
		player_died.emit()


func _on_area_entered(area: Area2D) -> void:
	if area.is_in_group("powerup"):
		apply_powerup(area.kind)
		area.queue_free()
	elif area.is_in_group("enemy_bullet"):
		if is_parrying():
			return
		area.queue_free()
		take_damage()
	elif area.is_in_group("enemy"):
		if is_parrying() and area.kind == "meteor":
			return
		take_damage()


func _on_graze_area_entered(area: Area2D) -> void:
	if GameState.mode != "playing" or (invuln_timer > 0.0 and dash_timer > 0.0):
		return
	if area.is_in_group("enemy_bullet") and not area.grazed:
		area.grazed = true
		graze_pulse = 1.0
		var pts := GameState.add_graze()
		AudioManager.play("graze", -6.5, 1.0 + minf(0.35, float(GameState.combo) * 0.015))
		graze_happened.emit(area.global_position, pts)


func _draw() -> void:
	# Last Stand Crisis Wing Chevrons (1 HP — sleek angled brackets, no flat circle!)
	if GameState.last_stand_active and GameState.mode == "playing":
		var ls_p := 0.65 + 0.35 * sin(_draw_anim_t * 18.0)
		var lcol := Color(1.0, 0.38, 0.22, 0.82 * ls_p)
		draw_polyline(PackedVector2Array([Vector2(-24, -8), Vector2(-32, 0), Vector2(-24, 8)]), lcol, 2.0, true)
		draw_polyline(PackedVector2Array([Vector2(24, -8), Vector2(32, 0), Vector2(24, 8)]), lcol, 2.0, true)

	# Wingman Orbit spinning plasma cutter blades tightly hugging each drone
	if _has_wingmen() and GameState.mode == "playing" and GameState.wingman_formation == "orbit":
		var wl := wingman_l_pos - global_position
		var wr := wingman_r_pos - global_position
		var sub_col := _get_element_tint(GameState.sub_element)
		if GameState.sub_element == "none":
			sub_col = Color(0.42, 0.96, 1.0)
		for wp in [wl, wr]:
			var a0 := _draw_anim_t * 10.0
			draw_arc(wp, 17.0, a0, a0 + 1.3, 12, Color(sub_col.r, sub_col.g, sub_col.b, 0.82), 2.2, true)
			draw_arc(wp, 17.0, a0 + PI, a0 + PI + 1.3, 12, Color(1.0, 1.0, 1.0, 0.72), 1.4, true)

	# Graze 4-corner holographic spark brackets (no flat ring)
	if graze_pulse > 0.0:
		var gr := 26.0 * GameState.magnet_mult
		var gcol := Color(0.45, 0.96, 1.0, graze_pulse * 0.82)
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var c := Vector2(sx * gr * 0.72, sy * gr * 0.72)
				draw_polyline(PackedVector2Array([c + Vector2(-sx * 7.0, 0), c, c + Vector2(0, -sy * 7.0)]), gcol, 1.8, true)

	# Focus diamond hitbox reticle & Railgun nose core
	if is_focused and GameState.mode == "playing":
		var d_r := 7.5
		var dia := PackedVector2Array([Vector2(0, -d_r), Vector2(d_r, 0), Vector2(0, d_r), Vector2(-d_r, 0), Vector2(0, -d_r)])
		draw_polyline(dia, Color(0.55, 0.96, 1.0, 0.92), 1.6, true)
		draw_rect(Rect2(-2.0, -2.0, 4.0, 4.0), Color.WHITE)
		if railgun_charge > 0.08:
			var nose := Vector2(0, -28.0)
			var ready := railgun_charge >= 0.92
			var r_col := Color(1.0, 0.92, 0.35, 0.95) if ready else Color(0.42, 0.92, 1.0, 0.82)
			var ch_len := 14.0 * railgun_charge
			draw_line(nose + Vector2(-ch_len, 0), nose + Vector2(ch_len, 0), r_col, 2.2, true)
			draw_line(nose + Vector2(0, -ch_len), nose + Vector2(0, ch_len), r_col, 2.2, true)
			if ready:
				draw_line(nose, Vector2(0, -980.0), Color(1.0, 0.94, 0.55, 0.24 + 0.14 * sin(_draw_anim_t * 32.0)), 1.8, true)

	# Diegetic Chrono vertical cockpit side-bracket on right flank when holding Shift
	if (is_focused or GameState.bullet_time_active) and GameState.mode == "playing":
		var c_ratio := GameState.chrono_energy / GameState.CHRONO_MAX
		var c_col := Color(0.55, 0.94, 1.0, 0.95) if GameState.bullet_time_active else Color(0.45, 0.72, 0.95, 0.55)
		draw_rect(Rect2(28.0, -18.0, 3.5, 36.0), Color(0.04, 0.08, 0.18, 0.75))
		var fill_h := 34.0 * c_ratio
		draw_rect(Rect2(28.5, 17.0 - fill_h, 2.5, fill_h), c_col)

	# Sleek horizontal Dash/Parry cooldown micro-bar below thruster (no small circle!)
	if dash_cooldown > 0.0:
		var max_cd := DASH_COOLDOWN * GameState.dash_cd_mult
		var ratio := 1.0 - (dash_cooldown / maxf(0.01, max_cd))
		draw_rect(Rect2(-15.0, 26.0, 30.0, 3.5), Color(0.04, 0.08, 0.18, 0.80))
		draw_rect(Rect2(-14.5, 26.5, 29.0 * ratio, 2.5), Color(0.42, 0.90, 1.0, 0.88))
