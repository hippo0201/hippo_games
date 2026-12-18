extends Area2D

signal enemy_killed(enemy: Area2D, pos: Vector2, score_val: int, kind: String, drop_chance: float, color: Color)
signal bullet_spawn_requested(pos: Vector2, vel: Vector2, dmg: int, col: Color, radius: float, opts: Dictionary)
signal hit_spark_requested(pos: Vector2, dir: float, count: int, col: Color)
signal turret_destroyed(pos: Vector2)
signal chain_lightning_requested(pos: Vector2, source_enemy: Area2D)
signal fire_splash_requested(pos: Vector2, radius: float, dmg: int, source_enemy: Area2D)
signal crit_hit_occurred(pos: Vector2, dmg: int)
signal elemental_reaction_triggered(reaction: String, pos: Vector2, source_enemy: Area2D)
signal weakpoint_executed(pos: Vector2, dmg: int)
signal splitter_burst(pos: Vector2)

const VIEW_W := 640.0
const VIEW_H := 960.0
const HEX_SHIELD_SHADER := preload("res://shaders/hex_shield.gdshader")

const KINDS := {
	"scout": {"hp": 1, "vy": 124.0, "score": 15, "col": Color(0.98, 0.35, 0.48), "drop": 0.08, "scale": 0.22, "radius": 14.0, "tex": "scout"},
	"mini_drone": {"hp": 1, "vy": 188.0, "score": 18, "col": Color(1.0, 0.55, 0.28), "drop": 0.05, "scale": 0.14, "radius": 10.0, "tex": "scout"},
	"weaver": {"hp": 2, "vy": 102.0, "score": 30, "col": Color(0.98, 0.70, 0.34), "drop": 0.14, "scale": 0.19, "radius": 17.0, "tex": "weaver"},
	"splitter": {"hp": 4, "vy": 88.0, "score": 52, "col": Color(0.96, 0.42, 0.88), "drop": 0.18, "scale": 0.21, "radius": 19.0, "tex": "splitter"},
	"gunner": {"hp": 6, "vy": 72.0, "score": 72, "col": Color(0.78, 0.49, 1.0), "drop": 0.28, "scale": 0.19, "radius": 21.0, "tex": "gunner"},
	"sniper": {"hp": 4, "vy": 86.0, "score": 65, "col": Color(0.25, 0.95, 1.0), "drop": 0.24, "scale": 0.18, "radius": 17.0, "tex": "weaver"},
	"shielded": {"hp": 6, "vy": 66.0, "score": 88, "col": Color(0.35, 0.72, 1.0), "drop": 0.32, "scale": 0.20, "radius": 22.0, "tex": "gunner"},
	"vanguard": {"hp": 10, "vy": 58.0, "score": 160, "col": Color(0.42, 0.98, 0.88), "drop": 1.0, "scale": 0.24, "radius": 24.0, "tex": "vanguard"},
	"boss": {"hp": 42, "vy": 54.0, "score": 450, "col": Color(1.0, 0.30, 0.43), "drop": 1.0, "scale": 0.36, "radius": 44.0, "tex": "boss"},
}

var kind: String = "scout"
var hp: int = 1
var max_hp: int = 1
var score_val: int = 10
var drop_chance: float = 0.08
var enemy_color: Color = Color.RED

var vx: float = 0.0
var vy: float = 130.0
var max_vy: float = 0.0
var amp: float = 0.0
var pattern: String = ""
var t_phase: float = 0.0
var fire_timer: float = 1.0
var flash_timer: float = 0.0
var squash_vec: Vector2 = Vector2.ONE
var base_scale: float = 0.2
var player_ref: Node2D = null

# Special enemy states
var front_shield_hp: int = 0
var front_shield_max: int = 0
var _shield_quad: ColorRect = null
var _shield_mat: ShaderMaterial = null
var _shield_hit_flash: float = 0.0
var sniper_state: String = "move" # move | aim | cooldown
var sniper_aim_timer: float = 0.0
var sniper_target_pos: Vector2 = Vector2.ZERO
var sniper_target_y: float = 135.0

# Boss states
var boss_dir: float = 1.0
var boss_enraged: bool = false
var turret_l_hp: int = 0
var turret_r_hp: int = 0
var turret_max_hp: int = 10
var boss_laser_cd: float = 4.5
var boss_laser_warn: float = 0.0
var boss_laser_fire: float = 0.0
var boss_laser_sweep: float = 0.0

# Elemental, Stun, Weakpoint & Bounty status
var burn_timer: float = 0.0
var burn_tick: float = 0.0
var burn_dmg: int = 1
var stun_timer: float = 0.0
var attached_element: String = "none"
var attached_timer: float = 0.0
var reaction_cd: float = 0.0

var weakpoint_active: bool = false
var weakpoint_timer: float = 2.6
var weakpoint_offset: Vector2 = Vector2(22.0, 4.0)

var is_bounty: bool = false
var bounty_timer: float = 0.0

@onready var sprite: Sprite2D = $Sprite2D


func setup(p_kind: String, pos: Vector2, opts: Dictionary = {}, p_player: Node2D = null) -> void:
	kind = p_kind
	player_ref = p_player
	var cfg: Dictionary = KINDS.get(kind, KINDS["scout"])
	var lvl := GameState.level
	# Smooth progressive HP curve: welcoming Lv1 -> steady ramp Lv2..Lv3 -> intense Lv4+
	var hp_scale := (1.0 + float(lvl - 1) * 0.52) if kind == "boss" else (1.0 + float(lvl - 1) * 0.36)
	if GameState.risk_contract_active:
		hp_scale *= 1.25
	hp = int(ceil(float(cfg["hp"]) * hp_scale))
	max_hp = hp
	score_val = int(cfg["score"])
	drop_chance = float(cfg["drop"])
	if GameState.risk_contract_active and (kind == "gunner" or kind == "shielded" or kind == "sniper" or kind == "splitter"):
		drop_chance = 1.0
	enemy_color = cfg["col"]
	base_scale = float(cfg["scale"])
	attached_element = "none"
	attached_timer = 0.0
	reaction_cd = 0.0
	stun_timer = 0.0
	is_bounty = bool(opts.get("bounty", false))
	bounty_timer = 8.0 if is_bounty else 0.0
	weakpoint_active = false
	weakpoint_timer = randf_range(1.6, 3.0)
	weakpoint_offset = Vector2(36.0 if kind == "boss" else 18.0, 6.0)

	global_position = pos
	vx = float(opts.get("vx", 0.0))
	vy = float(opts.get("vy", float(cfg["vy"]) * (1.0 + float(lvl) * 0.05)))
	max_vy = float(opts.get("max_vy", 0.0))
	pattern = String(opts.get("pattern", ""))
	t_phase = float(opts.get("t", randf_range(0.0, TAU)))
	amp = float(opts.get("amp", randf_range(42.0, 88.0) if kind == "weaver" else 0.0))
	fire_timer = randf_range(0.6, 1.7)

	if kind == "shielded":
		front_shield_max = int(ceil(5.0 * hp_scale))
		front_shield_hp = front_shield_max
		if _shield_quad == null:
			_shield_quad = ColorRect.new()
			_shield_quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_shield_quad.size = Vector2(78.0, 78.0)
			_shield_quad.position = Vector2(-39.0, -35.0)
			_shield_mat = ShaderMaterial.new()
			_shield_mat.shader = HEX_SHIELD_SHADER
			_shield_mat.set_shader_parameter("shield_color", Color(0.32, 0.88, 1.0, 1.0))
			_shield_mat.set_shader_parameter("arc_only", 1)
			_shield_mat.set_shader_parameter("shield_layers", 1.0)
			_shield_quad.material = _shield_mat
			add_child(_shield_quad)
		_shield_quad.visible = true
		_shield_hit_flash = 0.0
	elif _shield_quad:
		_shield_quad.visible = false
	if kind == "sniper":
		sniper_target_y = randf_range(105.0, 175.0)
		sniper_state = "move"
	if kind == "boss":
		turret_max_hp = int(ceil(9.0 * hp_scale))
		turret_l_hp = turret_max_hp
		turret_r_hp = turret_max_hp
		boss_laser_cd = maxf(3.4, 5.0 - float(lvl - 1) * 0.4)
		GameState.boss_hp_changed.emit(hp, max_hp, true)

	collision_layer = 8
	collision_mask = 2 | 1
	var shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape and shape.shape is CircleShape2D:
		(shape.shape as CircleShape2D).radius = float(cfg["radius"])

	if sprite:
		var tex_name: String = cfg.get("tex", kind)
		var tex_path := "res://assets/sprites/enemy_%s.png" % tex_name
		if ResourceLoader.exists(tex_path):
			sprite.texture = load(tex_path)
		sprite.scale = Vector2(base_scale, base_scale)
		if kind == "sniper":
			sprite.modulate = Color(0.55, 0.96, 1.0)
		elif kind == "shielded":
			sprite.modulate = Color(0.65, 0.85, 1.0)
		elif kind == "mini_drone":
			sprite.modulate = Color(1.0, 0.65, 0.88)
		else:
			sprite.modulate = Color.WHITE
		if sprite.material is ShaderMaterial:
			sprite.material = sprite.material.duplicate()


func _ready() -> void:
	area_entered.connect(_on_area_entered)


func mark_as_bounty(duration: float = 8.0) -> void:
	is_bounty = true
	bounty_timer = duration
	queue_redraw()


func apply_element_hit(elem: String, elem_lvl: int, hit_pos: Vector2) -> void:
	if elem == "none" or hp <= 0:
		return
	if attached_element != "none" and attached_element != elem and reaction_cd <= 0.0:
		var pair := [attached_element, elem]
		var reaction := ""
		if pair.has("wind") and pair.has("fire"):
			reaction = "flame_tornado"
		elif pair.has("fire") and pair.has("lightning"):
			reaction = "overload"
		elif pair.has("wind") and pair.has("lightning"):
			reaction = "storm_eye"
		if reaction != "":
			attached_element = "none"
			attached_timer = 0.0
			reaction_cd = 0.45
			elemental_reaction_triggered.emit(reaction, hit_pos, self)
			return
	attached_element = elem
	attached_timer = 4.0
	if elem == "fire":
		burn_timer = 2.6
		burn_dmg = 1 + maxi(0, elem_lvl - 1) / 2 + (1 if GameState.current_weather == "ember_storm" else 0)
		if burn_tick <= 0.0:
			burn_tick = 0.45
	elif elem == "wind" and kind != "boss":
		global_position.y = maxf(18.0, global_position.y - (7.0 + 3.5 * float(maxi(1, elem_lvl))))
		hit_spark_requested.emit(hit_pos, -PI * 0.5, 3, Color(0.32, 0.96, 0.72))
	elif elem == "lightning" and kind != "boss":
		fire_timer = minf(fire_timer + 0.22, 3.0)


func apply_stun(duration: float) -> void:
	stun_timer = maxf(stun_timer, duration)
	fire_timer = maxf(fire_timer, duration * 0.9)
	if kind == "boss":
		boss_laser_warn = 0.0
		boss_laser_fire = 0.0
		boss_laser_cd = maxf(boss_laser_cd, duration + 2.0)
	elif kind == "sniper":
		sniper_state = "cooldown"
		sniper_aim_timer = duration
	queue_redraw()


func _physics_process(delta: float) -> void:
	if GameState.mode != "playing":
		return
	var dt := delta * GameState.world_time_scale
	t_phase += dt

	if flash_timer > 0.0:
		flash_timer = maxf(0.0, flash_timer - delta)
		if sprite and sprite.material is ShaderMaterial:
			(sprite.material as ShaderMaterial).set_shader_parameter("flash_amount", clampf(flash_timer / 0.08, 0.0, 1.0))

	if _shield_quad and _shield_quad.visible:
		if _shield_hit_flash > 0.0:
			_shield_hit_flash = maxf(0.0, _shield_hit_flash - delta * 4.2)
		var sr := float(front_shield_hp) / maxf(1.0, float(front_shield_max))
		_shield_mat.set_shader_parameter("intensity", 0.55 + 0.55 * sr)
		_shield_mat.set_shader_parameter("hit_flash", _shield_hit_flash)

	if reaction_cd > 0.0:
		reaction_cd = maxf(0.0, reaction_cd - delta)
	if attached_timer > 0.0:
		attached_timer -= dt
		if attached_timer <= 0.0:
			attached_element = "none"
	if is_bounty:
		bounty_timer -= dt
		if bounty_timer <= 0.0:
			is_bounty = false

	# Weakpoint exposure cycle on Boss & Elites
	if kind == "boss" or kind == "gunner" or kind == "shielded" or kind == "vanguard":
		weakpoint_timer -= dt
		if weakpoint_timer <= 0.0:
			weakpoint_active = not weakpoint_active
			if weakpoint_active:
				weakpoint_timer = 3.2
				var side := -1.0 if randf() < 0.5 else 1.0
				weakpoint_offset = Vector2(side * (36.0 if kind == "boss" else 18.0), randf_range(-6.0, 10.0))
			else:
				weakpoint_timer = 4.2 if kind == "boss" else 5.2

	squash_vec = squash_vec.lerp(Vector2.ONE, clampf(delta * 16.0, 0.0, 1.0))
	if sprite:
		sprite.scale = Vector2(base_scale * squash_vec.x, base_scale * squash_vec.y)
		if stun_timer > 0.0:
			sprite.position = Vector2(sin(t_phase * 72.0) * 3.5, cos(t_phase * 58.0) * 2.5)
		else:
			sprite.position = Vector2.ZERO

	if burn_timer > 0.0:
		burn_timer = maxf(0.0, burn_timer - dt)
		burn_tick -= dt
		if burn_tick <= 0.0:
			burn_tick = 0.65
			hit_spark_requested.emit(global_position, -PI * 0.5, 3, Color(1.0, 0.45, 0.15))
			if hp > 0:
				take_damage(burn_dmg, global_position, true, false)
				if hp <= 0:
					return

	if stun_timer > 0.0:
		stun_timer = maxf(0.0, stun_timer - dt)
		queue_redraw()
		return

	# Movement
	if kind == "boss":
		_process_boss(dt)
	elif kind == "sniper":
		_process_sniper(dt)
	elif kind == "vanguard":
		if global_position.y < 145.0:
			global_position.y += vy * dt
		else:
			global_position.x = clampf(global_position.x + sin(t_phase * 2.0) * 95.0 * dt, 52.0, VIEW_W - 52.0)
	elif pattern == "sweep":
		global_position.x += vx * dt
		global_position.y += vy * dt
	elif pattern == "pincer":
		global_position.x += vx * dt
		vx *= pow(0.28, dt)
		vy = minf(max_vy, vy + 95.0 * dt)
		global_position.y += vy * dt
	else:
		global_position.y += vy * dt
		if kind == "weaver" and amp > 0.0:
			global_position.x += cos(t_phase * 2.8) * amp * dt
			global_position.x = clampf(global_position.x, 22.0, VIEW_W - 22.0)

	# Standard firing
	if kind != "sniper":
		fire_timer -= dt
		if fire_timer <= 0.0 and global_position.y > 18.0 and global_position.y < VIEW_H - 90.0:
			_fire_pattern()

	if global_position.y > VIEW_H + 60.0 or global_position.x < -90.0 or global_position.x > VIEW_W + 90.0:
		if kind == "boss":
			GameState.boss_hp_changed.emit(0, 1, false)
		queue_free()

	queue_redraw()


func _process_sniper(delta: float) -> void:
	if sniper_state == "move":
		if global_position.y < sniper_target_y:
			global_position.y += vy * delta
		else:
			sniper_state = "aim"
			sniper_aim_timer = 0.88
			AudioManager.play("warning", -11.0, 1.35)
	elif sniper_state == "aim":
		sniper_aim_timer -= delta
		# Track player until last 0.25s, then lock aim so Dash/Parry can react!
		if sniper_aim_timer > 0.25 and is_instance_valid(player_ref):
			sniper_target_pos = player_ref.global_position
		if sniper_aim_timer <= 0.0:
			var aim := (sniper_target_pos - global_position).normalized()
			if aim.length_squared() < 0.01:
				aim = Vector2.DOWN
			bullet_spawn_requested.emit(global_position + Vector2(0, 14), aim * 680.0, 1, Color(0.25, 0.96, 1.0), 5.5, {})
			AudioManager.play("laser", -5.0, 0.72)
			sniper_state = "cooldown"
			sniper_aim_timer = 1.25
	elif sniper_state == "cooldown":
		sniper_aim_timer -= delta
		global_position.y += 28.0 * delta
		if sniper_aim_timer <= 0.0:
			sniper_state = "aim"
			sniper_aim_timer = 0.88


func _process_boss(delta: float) -> void:
	if global_position.y < 168.0:
		global_position.y += vy * delta
		return

	var spd := (105.0 if boss_enraged else 72.0) + float(GameState.level) * 5.0
	if boss_laser_fire > 0.0:
		spd *= 0.45 # Slow sweep while firing main laser
	global_position.x += boss_dir * spd * delta
	if global_position.x < 68.0:
		global_position.x = 68.0
		boss_dir = 1.0
	elif global_position.x > VIEW_W - 68.0:
		global_position.x = VIEW_W - 68.0
		boss_dir = -1.0

	# Boss Phase 2 Sweeping Laser
	if boss_enraged:
		if boss_laser_warn > 0.0:
			boss_laser_warn -= delta
			if boss_laser_warn <= 0.0:
				boss_laser_fire = 1.15
				GameState.add_trauma(0.45)
				AudioManager.play("big_boom", -5.0, 1.25)
		elif boss_laser_fire > 0.0:
			boss_laser_fire -= delta
			boss_laser_sweep += delta * 2.5
			# Check player intersection with vertical beam
			if is_instance_valid(player_ref) and player_ref.visible:
				if player_ref.global_position.y > global_position.y and absf(player_ref.global_position.x - global_position.x) < 20.0:
					player_ref.take_damage()
		else:
			boss_laser_cd -= delta
			if boss_laser_cd <= 0.0:
				boss_laser_warn = maxf(0.85, 1.15 - float(GameState.level - 1) * 0.06)
				boss_laser_cd = maxf(3.4, 5.0 - float(GameState.level - 1) * 0.35)
				AudioManager.play("warning", -4.0)


func _fire_pattern() -> void:
	var lvl := GameState.level
	var aim := Vector2.DOWN
	if is_instance_valid(player_ref):
		aim = (player_ref.global_position - global_position).normalized()

	match kind:
		"scout":
			fire_timer = maxf(0.95, 2.55 - float(lvl - 1) * 0.24)
			if randf() < minf(0.65, 0.38 + float(lvl - 1) * 0.07):
				var v := (Vector2.DOWN if lvl <= 1 else aim) * (215.0 + float(lvl - 1) * 18.0)
				bullet_spawn_requested.emit(global_position + Vector2(0, 14), v, 1, Color(1.0, 0.42, 0.54), 5.0, {})
		"weaver":
			fire_timer = maxf(0.85, 1.95 - float(lvl - 1) * 0.16)
			var w_spread := [0.0] if lvl <= 1 else [-8.0, 8.0]
			for ang_deg in w_spread:
				bullet_spawn_requested.emit(global_position + Vector2(0, 14), aim.rotated(deg_to_rad(ang_deg)) * (225.0 + float(lvl - 1) * 18.0), 1, Color(1.0, 0.72, 0.34), 5.0, {})
		"gunner", "shielded", "vanguard":
			fire_timer = maxf(0.80, 1.72 - float(lvl - 1) * 0.14)
			var spread_arr := [-16.0, 0.0, 16.0] if lvl <= 2 else [-22.0, -7.5, 7.5, 22.0]
			for ang_deg in spread_arr:
				var v := aim.rotated(deg_to_rad(ang_deg)) * (230.0 + float(lvl - 1) * 14.0)
				var bcol := Color(0.38, 0.98, 0.88) if kind == "vanguard" else Color(0.86, 0.52, 1.0)
				bullet_spawn_requested.emit(global_position + Vector2(0, 18), v, 1, bcol, 5.5, {})
		"splitter":
			fire_timer = maxf(0.95, 1.85 - float(lvl - 1) * 0.14)
			var s_spread := [-14.0, 14.0] if lvl <= 2 else [-18.0, 0.0, 18.0]
			for ang_deg in s_spread:
				bullet_spawn_requested.emit(global_position + Vector2(0, 14), aim.rotated(deg_to_rad(ang_deg)) * (225.0 + float(lvl - 1) * 14.0), 1, Color(1.0, 0.45, 0.88), 5.0, {})
		"mini_drone":
			fire_timer = 1.45
			if randf() < 0.35:
				bullet_spawn_requested.emit(global_position + Vector2(0, 10), aim * (240.0 + float(lvl - 1) * 14.0), 1, Color(1.0, 0.58, 0.82), 4.5, {})
		"boss":
			var enrage_ratio := 0.50 if lvl <= 1 else 0.58
			if not boss_enraged and hp <= int(float(max_hp) * enrage_ratio):
				boss_enraged = true
				GameState.add_trauma(0.45)
				AudioManager.play("warning", -3.0)
			fire_timer = maxf(0.50, (0.72 if boss_enraged else 1.02) - float(lvl - 1) * 0.06)
			var active_turrets := (1 if turret_l_hp > 0 else 0) + (1 if turret_r_hp > 0 else 0)
			var base_cnt := 4 + mini(3, lvl - 1)
			var count := (base_cnt + 1 + active_turrets * 2) if boss_enraged else (base_cnt + active_turrets)
			var base_ang := t_phase * (1.25 + float(lvl - 1) * 0.1)
			var b_spd := (205.0 if boss_enraged else 178.0) + float(lvl - 1) * 14.0
			for i in count:
				var a := base_ang + (TAU * float(i) / float(count))
				var v := Vector2(cos(a), sin(a)) * b_spd
				bullet_spawn_requested.emit(global_position + Vector2(0, 18), v, 1, Color(1.0, 0.32, 0.48), 5.5, {})
			if boss_enraged:
				var aim_spread := [-12.0, 12.0] if lvl <= 1 else [-16.0, 0.0, 16.0]
				for ang_deg in aim_spread:
					bullet_spawn_requested.emit(global_position + Vector2(0, 24), aim.rotated(deg_to_rad(ang_deg)) * (255.0 + float(lvl - 1) * 16.0), 1, Color(1.0, 0.85, 0.35), 5.2, {})


func take_damage(dmg: int, hit_pos: Vector2 = Vector2.ZERO, bypass_shield: bool = false, trigger_chain: bool = false) -> void:
	if stun_timer > 0.0:
		dmg = int(ceil(float(dmg) * 1.5))
	# Shielded Elite front shield check
	if kind == "shielded" and front_shield_hp > 0 and not bypass_shield and hit_pos.y >= global_position.y - 6.0:
		front_shield_hp = maxi(0, front_shield_hp - dmg)
		_shield_hit_flash = 1.0
		hit_spark_requested.emit(hit_pos, PI * 0.5, 5, Color(0.35, 0.85, 1.0))
		AudioManager.play("shield_hit", -5.5, 1.05)
		if front_shield_hp <= 0:
			if _shield_quad:
				_shield_quad.visible = false
			hit_spark_requested.emit(global_position, 0.0, 14, Color(0.45, 0.92, 1.0))
			AudioManager.play("kill", -6.0, 1.4)
		return

	# Boss destructible wing turrets check
	if kind == "boss" and hit_pos != Vector2.ZERO:
		var local_x := hit_pos.x - global_position.x
		if local_x < -22.0 and turret_l_hp > 0:
			turret_l_hp = maxi(0, turret_l_hp - dmg)
			flash_timer = 0.06
			hit_spark_requested.emit(hit_pos, PI * 0.5, 4, Color(1.0, 0.78, 0.3))
			if turret_l_hp <= 0:
				turret_destroyed.emit(global_position + Vector2(-42, 14))
				dmg = 4
			else:
				AudioManager.play("thock", -9.0)
				return
		elif local_x > 22.0 and turret_r_hp > 0:
			turret_r_hp = maxi(0, turret_r_hp - dmg)
			flash_timer = 0.06
			hit_spark_requested.emit(hit_pos, PI * 0.5, 4, Color(1.0, 0.78, 0.3))
			if turret_r_hp <= 0:
				turret_destroyed.emit(global_position + Vector2(42, 14))
				dmg = 4
			else:
				AudioManager.play("thock", -9.0)
				return

	hp -= dmg
	flash_timer = 0.08
	squash_vec = Vector2(1.22, 0.82)
	if hit_pos != Vector2.ZERO:
		hit_spark_requested.emit(hit_pos, PI * 0.5, 4, enemy_color)

	if trigger_chain and GameState.chain_lightning_level > 0:
		chain_lightning_requested.emit(global_position, self)

	if kind == "boss":
		GameState.boss_hp_changed.emit(maxi(0, hp), max_hp, hp > 0)

	if hp <= 0:
		if kind == "splitter":
			splitter_burst.emit(global_position)
		enemy_killed.emit(self, global_position, score_val, kind, drop_chance, enemy_color)
		queue_free()
	else:
		AudioManager.play("thock", -9.0)


func _on_area_entered(area: Area2D) -> void:
	if area.is_in_group("player_bullet"):
		var id := get_instance_id()
		if not area.can_hit(id):
			return
		var hit_pos := area.global_position
		var dmg: int = area.damage
		var elem: String = area.element
		var elem_lvl: int = area.element_level
		var bypass: bool = area.is_homing or area.is_counter or elem == "lightning"
		var trigger_chain: bool = (not area.is_homing) and (elem == "lightning" or GameState.chain_lightning_level > 0)
		var should_free: bool = area.register_hit(id)
		var is_crit_shot: bool = area.is_crit
		if should_free:
			area.queue_free()
		# Weakpoint Execution check (2.5x damage + bullet clear ripple!)
		if weakpoint_active and hit_pos.distance_to(global_position + weakpoint_offset) <= (24.0 if kind == "boss" else 19.0):
			weakpoint_active = false
			weakpoint_timer = 4.6
			dmg = int(ceil(float(dmg) * 2.5)) + 3
			bypass = true
			weakpoint_executed.emit(hit_pos, dmg)
		elif is_crit_shot:
			crit_hit_occurred.emit(hit_pos, dmg)
		take_damage(dmg, hit_pos, bypass, trigger_chain)

		if elem == "fire":
			var ember_boost := GameState.current_weather == "ember_storm"
			fire_splash_requested.emit(hit_pos, 48.0 + 14.0 * float(elem_lvl) + (25.0 if ember_boost else 0.0), 1, self)

		if hp > 0 and elem != "none":
			apply_element_hit(elem, elem_lvl, hit_pos)


func _draw() -> void:
	# Sniper holographic lock-on & converging scissor guide
	if kind == "sniper" and sniper_state == "aim":
		var rel := sniper_target_pos - global_position
		var dir := rel.normalized() if rel.length_squared() > 0.01 else Vector2.DOWN
		var locked := sniper_aim_timer <= 0.28
		var progress := clampf(1.0 - (sniper_aim_timer / 1.05), 0.0, 1.0)
		var pulse := 0.5 + 0.5 * absf(sin(sniper_aim_timer * 24.0))

		# Outer glow + crisp inner beam
		draw_line(Vector2.ZERO, dir * 1080.0, Color(1.0, 0.18, 0.34, 0.42 if locked else 0.22), 7.0 if locked else 4.5, true)
		if locked:
			draw_line(Vector2.ZERO, dir * 1080.0, Color(1.0, 0.92, 0.95, 0.98), 2.4, true)
		else:
			draw_dashed_line(Vector2.ZERO, dir * 1080.0, Color(1.0, 0.38, 0.48, 0.82), 1.6, 12.0)
			var scissor := deg_to_rad(14.0 * (1.0 - progress))
			draw_line(Vector2.ZERO, dir.rotated(scissor) * 1060.0, Color(1.0, 0.32, 0.45, 0.35), 1.2, true)
			draw_line(Vector2.ZERO, dir.rotated(-scissor) * 1060.0, Color(1.0, 0.32, 0.45, 0.35), 1.2, true)

		# Rotating target reticle at locked/tracked player position
		var ret_r := lerpf(32.0, 14.0, progress)
		var ret_col := Color(1.0, 0.92, 0.55, 0.95) if locked else Color(1.0, 0.32, 0.45, 0.65 + 0.3 * pulse)
		draw_arc(rel, ret_r * 0.72, 0.0, TAU, 24, Color(ret_col.r, ret_col.g, ret_col.b, 0.28), 1.2, true)
		for seg in 4:
			var a0 := t_phase * 3.5 + float(seg) * PI * 0.5 - 0.32
			draw_arc(rel, ret_r, a0, a0 + 0.64, 10, ret_col, 2.2, true)
		if locked:
			draw_circle(rel, 4.0, Color(1.0, 0.95, 0.85, 0.95))

		# Muzzle charge glint
		draw_circle(Vector2.ZERO, 4.0 + progress * 5.5, Color(1.0, 0.45, 0.55, 0.7))
		draw_circle(Vector2.ZERO, 2.2 + progress * 2.5, Color.WHITE)

	# (Shielded Elite front barrier is now rendered by the GPU Hex-Shield shader quad)

	# Burn status — sleek rising flame sparks (no flat orange circle)
	if burn_timer > 0.0:
		var b_alpha := 0.55 + 0.35 * absf(sin(t_phase * 14.0))
		for i in 3:
			var fx := (float(i) - 1.0) * 10.0 + sin(t_phase * 10.0 + float(i) * 2.1) * 3.0
			var fy := -fmod(t_phase * 28.0 + float(i) * 9.0, 22.0)
			draw_line(Vector2(fx, fy), Vector2(fx, fy - 6.0), Color(1.0, 0.52, 0.16, b_alpha), 2.0, true)

	# Armor-break Stun — crackling electric arcs only (no flat circle)
	if stun_timer > 0.0:
		var s_rad := 52.0 if kind == "boss" else 24.0
		for seg in 4:
			var a0 := t_phase * 6.5 + float(seg) * (TAU / 4.0)
			var p0 := Vector2(cos(a0), sin(a0)) * (s_rad * 0.48)
			var p1 := Vector2(cos(a0 + 0.42), sin(a0 + 0.42)) * (s_rad * 1.05)
			var mid := (p0 + p1) * 0.5 + Vector2(sin(t_phase * 40.0 + float(seg)) * 7.0, cos(t_phase * 36.0 + float(seg)) * 7.0)
			draw_polyline(PackedVector2Array([p0, mid, p1]), Color(1.0, 0.90, 0.35, 0.92), 2.0, true)

	# Vanguard sleek 4-corner tactical brackets (no flat circles)
	if kind == "vanguard":
		var vp := 0.65 + 0.35 * sin(t_phase * 7.0)
		var vcol := Color(0.35, 0.98, 0.88, 0.82 * vp)
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var c := Vector2(sx * 26.0, sy * 22.0)
				draw_polyline(PackedVector2Array([c + Vector2(-sx * 8.0, 0), c, c + Vector2(0, -sy * 8.0)]), vcol, 2.0, true)

	# Sleek compact HP bar for Elites / Vanguard when damaged (or always for Vanguard)
	if kind != "boss" and max_hp >= 3 and (hp < max_hp or kind == "vanguard"):
		var bw := 36.0 if kind == "vanguard" else 28.0
		var by := -30.0 if kind == "vanguard" else -22.0
		var hr := clampf(float(hp) / maxf(1.0, float(max_hp)), 0.0, 1.0)
		draw_rect(Rect2(-bw * 0.5, by, bw, 4.0), Color(0.04, 0.07, 0.16, 0.85))
		var bar_col := Color(0.35, 0.98, 0.88, 0.95) if kind == "vanguard" else Color(1.0, 0.45, 0.52, 0.92)
		draw_rect(Rect2(-bw * 0.5 + 0.5, by + 0.5, (bw - 1.0) * hr, 3.0), bar_col)

	# Bounty 4-corner golden lock-on brackets + compact timer bar (no flat circle)
	if is_bounty and bounty_timer > 0.0:
		var br := 24.0
		var bcol := Color(1.0, 0.88, 0.25, 0.95)
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var c := Vector2(sx * br, sy * br)
				draw_polyline(PackedVector2Array([c + Vector2(-sx * 8.0, 0), c, c + Vector2(0, -sy * 8.0)]), bcol, 2.2, true)
		var b_ratio := clampf(bounty_timer / 8.0, 0.0, 1.0)
		draw_rect(Rect2(-16.0, br + 4.0, 32.0, 3.5), Color(0.04, 0.07, 0.14, 0.85))
		draw_rect(Rect2(-15.5, br + 4.5, 31.0 * b_ratio, 2.5), bcol)

	# Attached element diamond crystal pip above enemy (no flat circle)
	if attached_element != "none":
		var ec := Color(0.32, 0.96, 0.72) if attached_element == "wind" else (Color(1.0, 0.45, 0.16) if attached_element == "fire" else Color(0.48, 0.86, 1.0))
		var ey := -48.0 if kind == "boss" else -28.0
		var d := 5.5 + 1.0 * sin(t_phase * 12.0)
		var dia := PackedVector2Array([Vector2(0, ey - d), Vector2(d, ey), Vector2(0, ey + d), Vector2(-d, ey)])
		draw_colored_polygon(dia, ec)
		draw_polyline(PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]]), Color.WHITE, 1.2, true)

	# Exposed Weakpoint Core — crisp rotating diamond target lock (no flat circle)
	if weakpoint_active:
		var wp_p := 1.0 + 0.15 * sin(t_phase * 18.0)
		var wr := 10.5 * wp_p
		var wpts := PackedVector2Array()
		for i in 5:
			var a := t_phase * 3.5 + float(i) * (PI * 0.5)
			wpts.append(weakpoint_offset + Vector2(cos(a), sin(a)) * wr)
		draw_polyline(wpts, Color(1.0, 0.86, 0.28, 0.96), 2.2, true)
		draw_line(weakpoint_offset + Vector2(-5, 0), weakpoint_offset + Vector2(5, 0), Color(1.0, 0.96, 0.82), 1.6, true)
		draw_line(weakpoint_offset + Vector2(0, -5), weakpoint_offset + Vector2(0, 5), Color(1.0, 0.96, 0.82), 1.6, true)

	# Boss turrets — compact segmented HP micro-bars (no flat circles) & holographic laser
	if kind == "boss":
		for t_info in [[-42.0, turret_l_hp], [42.0, turret_r_hp]]:
			var tx: float = t_info[0]
			var thp: int = t_info[1]
			if thp > 0:
				var tr := clampf(float(thp) / maxf(1.0, float(turret_max_hp)), 0.0, 1.0)
				draw_rect(Rect2(tx - 11.0, 26.0, 22.0, 4.0), Color(0.04, 0.07, 0.16, 0.85))
				draw_rect(Rect2(tx - 10.5, 26.5, 21.0 * tr, 3.0), Color(1.0, 0.84, 0.30, 0.96))
		if boss_laser_warn > 0.0:
			var ratio := clampf(boss_laser_warn / 1.05, 0.0, 1.0)
			var progress := 1.0 - ratio
			var pulse := 0.5 + 0.5 * absf(sin(boss_laser_warn * 26.0))
			# Lethal zone corridor
			draw_rect(Rect2(-18.0, 24.0, 36.0, 960.0), Color(1.0, 0.16, 0.32, 0.10 + 0.12 * progress))
			# Inward-converging twin energy borders
			var edge_x := 18.0 + ratio * 30.0
			draw_dashed_line(Vector2(-edge_x, 24.0), Vector2(-edge_x, 984.0), Color(1.0, 0.38, 0.5, 0.78), 2.0, 16.0)
			draw_dashed_line(Vector2(edge_x, 24.0), Vector2(edge_x, 984.0), Color(1.0, 0.38, 0.5, 0.78), 2.0, 16.0)
			draw_line(Vector2(0.0, 24.0), Vector2(0.0, 984.0), Color(1.0, 0.75, 0.82, 0.55 + 0.4 * pulse), 1.5 + progress * 3.0, true)
			# Scrolling downward warning chevrons
			for i in 7:
				var cy := fmod(progress * 520.0 + float(i) * 130.0, 860.0) + 52.0
				var chev := PackedVector2Array([Vector2(-11, cy - 8), Vector2(0, cy + 4), Vector2(11, cy - 8)])
				draw_polyline(chev, Color(1.0, 0.55, 0.65, 0.4 + 0.45 * pulse), 2.0, true)
			# Charging plasma orb
			var muzzle := Vector2(0.0, 24.0)
			draw_circle(muzzle, 12.0 + progress * 16.0, Color(1.0, 0.22, 0.38, 0.32 + 0.25 * pulse))
			for seg in 3:
				var a0 := -t_phase * 5.0 + float(seg) * (TAU / 3.0)
				draw_arc(muzzle, 16.0 + ratio * 10.0, a0, a0 + 1.1, 12, Color(1.0, 0.78, 0.45, 0.9), 2.2, true)
			draw_circle(muzzle, 4.0 + progress * 8.0, Color(1.0, 0.96, 0.85, 0.98))
		elif boss_laser_fire > 0.0:
			var pulse := 18.0 + sin(boss_laser_sweep * 14.0) * 4.0
			draw_rect(Rect2(-pulse, 22, pulse * 2.0, 980), Color(1.0, 0.25, 0.42, 0.35))
			draw_rect(Rect2(-pulse * 0.55, 22, pulse * 1.1, 980), Color(1.0, 0.55, 0.65, 0.85))
			draw_rect(Rect2(-4.0, 22, 8.0, 980), Color.WHITE)
			draw_circle(Vector2(0.0, 24.0), pulse * 1.35, Color(1.0, 0.55, 0.65, 0.55))
			draw_circle(Vector2(0.0, 24.0), 10.0, Color.WHITE)
			for i in 5:
				var ry := fmod(t_phase * 560.0 + float(i) * 180.0, 900.0) + 40.0
				draw_arc(Vector2(0.0, ry), pulse * 0.9, -0.2 * PI, 1.2 * PI, 16, Color(1.0, 0.88, 0.92, 0.65), 2.0, true)
