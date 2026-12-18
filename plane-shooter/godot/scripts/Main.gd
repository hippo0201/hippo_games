extends Node2D

const VIEW_W := 640.0
const VIEW_H := 960.0

var BulletScene := preload("res://scenes/Bullet.tscn")
var EnemyScene := preload("res://scenes/Enemy.tscn")
var PowerupScene := preload("res://scenes/Powerup.tscn")
var RingScene := preload("res://scenes/ShockwaveRing.tscn")
var PopupScene := preload("res://scenes/PopupText.tscn")
var MeteorScene := preload("res://scenes/Meteor.tscn")
var SupplyPodScene := preload("res://scenes/SupplyPod.tscn")
var ReactionZoneScript := preload("res://scripts/ReactionZone.gd")
var CosmicAnomalyScript := preload("res://scripts/CosmicAnomaly.gd")

@onready var bg_sprite: Sprite2D = $Background
@onready var backdrop: Node2D = $SpaceBackdrop
@onready var cam: Camera2D = $Camera2D
@onready var player: Area2D = $Player
@onready var world_layer: Node2D = $WorldLayer
@onready var fx_layer: Node2D = $FxLayer
@onready var flash_rect: ColorRect = $OverlayLayer/FlashRect
@onready var overdrive_rect: ColorRect = $OverlayLayer/OverdriveRect
@onready var bullet_time_rect: ColorRect = $OverlayLayer/BulletTimeRect
@onready var hud: CanvasLayer = $HUD

var bg_time: float = 0.0
var spawn_timer: float = 0.8
var wave_timer: float = 2.6
var next_boss_kills: int = 14
var boss_warn_timer: float = 0.0
var space_event_timer: float = 6.5
var anomaly_timer: float = 11.5
var bounty_timer: float = 15.0
var _first_space_event: bool = true
var _vanguard_spawned: bool = false
var shake_phase: float = 0.0
var flash_alpha: float = 0.0
var flash_color: Color = Color.WHITE


func _ready() -> void:
	GameState.hit_flash_screen.connect(_on_screen_flash)
	GameState.overdrive_changed.connect(_on_overdrive_changed)
	GameState.bullet_time_toggled.connect(_on_bullet_time_toggled)
	player.bullet_spawn_requested.connect(_on_player_bullet)
	player.afterimage_requested.connect(_on_afterimage)
	player.muzzle_flash_requested.connect(_on_muzzle_flash)
	player.graze_happened.connect(_on_graze_happened)
	player.bullets_parried.connect(_on_bullets_parried)
	player.meteor_kicked.connect(_on_meteor_kicked)
	player.railgun_fired.connect(_on_railgun_fired)
	player.shield_nova_triggered.connect(_on_shield_nova)
	player.formation_swapped.connect(_on_formation_swapped)
	player.blade_sliced_bullet.connect(_on_blade_sliced_bullet)
	player.bomb_requested.connect(trigger_bomb)
	player.player_died.connect(_on_player_died)

	hud.start_requested.connect(start_game)
	hud.restart_requested.connect(start_game)
	hud.bomb_requested.connect(trigger_bomb)
	hud.pause_toggled.connect(toggle_pause)
	hud.upgrade_chosen.connect(_on_upgrade_chosen)
	hud.formation_requested.connect(player.cycle_wingman_formation)

	var args := OS.get_cmdline_user_args()
	if args.has("--test-meteors"):
		start_game()
		space_event_timer = 0.2
		_run_meteor_test()
	elif args.has("--test-parry"):
		start_game()
		_run_parry_test()
	elif args.has("--test-reactions"):
		start_game()
		_run_reactions_test()
	elif args.has("--test-pause"):
		start_game()
		_run_pause_test()


func _run_meteor_test() -> void:
	await get_tree().create_timer(2.5).timeout
	var count := 0
	for c in world_layer.get_children():
		if c.is_in_group("enemy") and c.kind == "meteor":
			count += 1
			print("METEOR TEST: pos=", c.global_position, " warn=", c.warn_timer, " visible=", c.sprite.visible, " scale=", c.sprite.scale)
	print("METEOR TEST TOTAL ACTIVE=", count)
	get_tree().quit(0 if count > 0 else 1)


func _run_parry_test() -> void:
	await get_tree().process_frame
	_spawn_enemy("boss", Vector2(VIEW_W * 0.5, 156.0))
	var boss: Area2D = null
	for c in world_layer.get_children():
		if c.is_in_group("enemy") and c.kind == "boss":
			boss = c
			break
	for i in 3:
		_on_enemy_bullet(player.global_position + Vector2(-18.0 + float(i) * 18.0, -16.0), Vector2(0, 120), 1, Color(1, 0.3, 0.5), 5.0, {})
	var m := MeteorScene.instantiate()
	m.add_to_group("enemy")
	world_layer.add_child(m)
	m.setup(player.global_position + Vector2(0, -24.0), Vector2(0, 180.0), 24.0, 5)
	m.warn_timer = 0.0
	m.meteor_destroyed.connect(_on_meteor_destroyed)
	m.meteor_hit_boss.connect(_on_meteor_hit_boss)
	m.meteor_hit_enemy.connect(_on_meteor_hit_enemy)
	m.afterimage_requested.connect(_on_meteor_afterimage)

	player.trigger_dash(Vector2.UP)
	Input.action_press("focus")
	await get_tree().create_timer(1.1).timeout
	var parry_ok: bool = GameState.parry_count >= 3
	var bt_ok: bool = GameState.world_time_scale < 0.65 and GameState.bullet_time_active
	var cd_ok: bool = player.dash_cooldown > 0.1
	var boss_stun_ok: bool = (not is_instance_valid(boss)) or float(boss.stun_timer) > 0.0 or int(boss.hp) < int(boss.max_hp)
	print("PARRY TEST: parried=", GameState.parry_count, " cd_left=", snappedf(player.dash_cooldown, 0.01), " world_time_scale=", GameState.world_time_scale, " bt_active=", GameState.bullet_time_active, " boss_damaged_or_stunned=", boss_stun_ok, " player_hp=", player.hp)
	Input.action_release("focus")
	get_tree().quit(0 if (parry_ok and bt_ok and cd_ok and boss_stun_ok and player.hp == player.max_hp) else 1)


func _run_reactions_test() -> void:
	await get_tree().process_frame
	# 1. Equip dual elements (Fire main + Wind sub) and test all 3 reactions!
	GameState.apply_element_upgrade("fire")
	GameState.apply_element_upgrade("wind")
	var dual_ok: bool = (GameState.bullet_element == "fire" and GameState.sub_element == "wind")

	# Spawn enemy and trigger Flame Tornado (fire + wind), Overload (fire + lightning), Storm Eye (wind + lightning)
	_spawn_enemy("gunner", Vector2(240.0, 260.0))
	var e1: Area2D = null
	for c in world_layer.get_children():
		if c.is_in_group("enemy") and c.kind == "gunner":
			e1 = c
			break
	if is_instance_valid(e1):
		e1.hp = 80
		e1.apply_element_hit("fire", 1, e1.global_position)
		e1.apply_element_hit("wind", 1, e1.global_position)
		e1.reaction_cd = 0.0
		e1.apply_element_hit("fire", 1, e1.global_position)
		e1.apply_element_hit("lightning", 1, e1.global_position)
		e1.reaction_cd = 0.0
		e1.apply_element_hit("wind", 1, e1.global_position)
		e1.apply_element_hit("lightning", 1, e1.global_position)

	# 2. Test all 3 wingman formations
	var f1 := GameState.wingman_formation
	var f2 := GameState.cycle_formation()
	var f3 := GameState.cycle_formation()
	var form_ok: bool = (f1 == "blade" and f2 == "orbit" and f3 == "drone")

	# 3. Test Cosmic Anomalies (black_hole, prism, emp_beacon) + Railgun
	_spawn_cosmic_anomaly("black_hole", Vector2(180.0, 220.0))
	_spawn_cosmic_anomaly("prism", Vector2(240.0, 320.0))
	_spawn_cosmic_anomaly("emp_beacon", Vector2(300.0, 260.0))
	_on_railgun_fired(player.global_position + Vector2(0, -28.0))

	await get_tree().create_timer(0.5).timeout
	var react_ok: bool = GameState.reaction_count >= 3 and GameState.storm_haste_timer > 0.0
	var anomalies := get_tree().get_nodes_in_group("cosmic_anomaly").size()
	print("REACTIONS TEST: dual=", dual_ok, " reactions=", GameState.reaction_count, " form_ok=", form_ok, " anomalies=", anomalies, " storm_haste=", snappedf(GameState.storm_haste_timer, 0.01))
	get_tree().quit(0 if (dual_ok and react_ok and form_ok and anomalies >= 2) else 1)


func _run_pause_test() -> void:
	await get_tree().process_frame
	toggle_pause()
	await get_tree().process_frame
	print("PAUSE TEST: mode=", GameState.mode, " paused=", get_tree().paused, " vp=", get_viewport().get_visible_rect())
	for c in hud.get_children():
		if c is Control and c.visible:
			print("  HUD CHILD: ", c.name, " class=", c.get_class(), " rect=", (c as Control).get_global_rect())
			for sc in c.get_children():
				if sc is Control and sc.visible:
					print("    SUB: ", sc.name, " class=", sc.get_class(), " rect=", (sc as Control).get_global_rect())
					for ssc in sc.get_children():
						if ssc is Control and ssc.visible:
							print("      SUB2: ", ssc.name, " class=", ssc.get_class(), " rect=", (ssc as Control).get_global_rect())
	get_tree().quit(0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if GameState.mode == "playing" or GameState.mode == "paused":
			toggle_pause()
	elif event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_M:
			GameState.muted = not GameState.muted
			hud.update_mute_button()
		elif kc == KEY_F:
			GameState.auto_fire = not GameState.auto_fire
			hud.update_autofire_button()
		elif kc == KEY_R and (GameState.mode == "playing" or GameState.mode == "paused" or GameState.mode == "over"):
			start_game()
		elif (kc == KEY_ENTER or kc == KEY_KP_ENTER) and (GameState.mode == "menu" or GameState.mode == "over"):
			start_game()


func start_game() -> void:
	AudioManager.play("ui_click", -4.0)
	_clear_world()
	GameState.reset_run()
	player.reset_player()
	spawn_timer = 0.6
	wave_timer = 2.4
	next_boss_kills = 14
	boss_warn_timer = 0.0
	space_event_timer = 6.5
	anomaly_timer = 11.5
	bounty_timer = 15.0
	_first_space_event = true
	_vanguard_spawned = false
	if overdrive_rect:
		overdrive_rect.color.a = 0.0
	if bullet_time_rect:
		bullet_time_rect.color.a = 0.0


func toggle_pause() -> void:
	AudioManager.play("ui_click", -6.0)
	if GameState.mode == "playing":
		GameState.set_mode("paused")
	elif GameState.mode == "paused":
		GameState.set_mode("playing")


func _clear_world() -> void:
	for c in world_layer.get_children():
		c.queue_free()
	for c in fx_layer.get_children():
		c.queue_free()


func _process(delta: float) -> void:
	var scroll_mult := 2.8 if GameState.overdrive_active else (1.8 if GameState.mode == "playing" else 0.5)
	bg_time += delta * scroll_mult * GameState.world_time_scale
	if bg_sprite and bg_sprite.material is ShaderMaterial:
		(bg_sprite.material as ShaderMaterial).set_shader_parameter("time_offset", bg_time)

	var p_norm_x := clampf((player.global_position.x - VIEW_W * 0.5) / (VIEW_W * 0.5), -1.0, 1.0)
	var boss_mood := _has_active_boss() or boss_warn_timer > 0.0
	if backdrop:
		backdrop.update_backdrop(delta * GameState.world_time_scale, p_norm_x, boss_mood, bg_sprite)

	var real_dt := delta / maxf(0.05, Engine.time_scale)
	shake_phase += real_dt * 48.0
	if cam:
		var t2 := GameState.trauma * GameState.trauma
		cam.offset = Vector2(
			sin(shake_phase * 1.1) * 5.5 * t2,
			cos(shake_phase * 1.37) * 5.5 * t2
		)
		cam.rotation = 0.0

	if flash_alpha > 0.0:
		flash_alpha = maxf(0.0, flash_alpha - real_dt * 2.8)
		if flash_rect:
			flash_rect.color = Color(flash_color.r, flash_color.g, flash_color.b, flash_alpha)

	if overdrive_rect and GameState.overdrive_active:
		overdrive_rect.color = Color(0.15, 0.85, 1.0, 0.08 + 0.05 * sin(bg_time * 4.0))

	if bullet_time_rect:
		var target_bt_a := 0.17 + 0.03 * sin(shake_phase * 0.18) if GameState.bullet_time_active else 0.0
		bullet_time_rect.color.a = lerpf(bullet_time_rect.color.a, target_bt_a, clampf(real_dt * 10.0, 0.0, 1.0))

	if GameState.mode != "playing":
		return

	var wdt := delta * GameState.world_time_scale
	var has_boss := _has_active_boss()
	_process_endless(wdt, has_boss)


func _process_endless(wdt: float, has_boss: bool) -> void:
	# Early Element Vanguard elite at 6 kills so dual-element fun starts within ~20s!
	if not _vanguard_spawned and not has_boss and GameState.kills >= 6:
		_vanguard_spawned = true
		hud.show_event_banner("✦ 元素先锋出现！击破开启双元素构筑 ✦", Color(0.38, 1.0, 0.86))
		AudioManager.play("warning", -5.0, 1.25)
		_spawn_enemy("vanguard", Vector2(VIEW_W * 0.5, -38.0))

	if boss_warn_timer > 0.0:
		boss_warn_timer -= wdt
		if boss_warn_timer <= 0.0:
			GameState.boss_warning_triggered.emit(false)
			_spawn_enemy("boss", Vector2(VIEW_W * 0.5, -60.0))
			hud.set_boss_name("无畏母舰首领")
	elif not has_boss:
		if GameState.kills >= next_boss_kills:
			next_boss_kills += 18 + GameState.level * 2
			boss_warn_timer = 2.0
			GameState.boss_warning_triggered.emit(true)
			AudioManager.play("warning", -3.0)
		else:
			spawn_timer -= wdt
			if spawn_timer <= 0.0:
				spawn_timer = maxf(0.38, 1.38 - float(GameState.level - 1) * 0.16)
				_spawn_enemy(_pick_enemy_kind(), Vector2(randf_range(34.0, VIEW_W - 34.0), -30.0))
			wave_timer -= wdt
			if wave_timer <= 0.0:
				wave_timer = maxf(2.6, 6.2 - float(GameState.level - 1) * 0.58)
				_spawn_formation()

	# Space events (Meteors & Supply Pods)
	if boss_warn_timer <= 0.0:
		var ev_mult := 1.35 if GameState.risk_contract_active else 1.0
		space_event_timer -= wdt * ev_mult
		if space_event_timer <= 0.0:
			space_event_timer = randf_range(11.0, 15.0)
			if _first_space_event or has_boss or randf() < 0.6:
				_first_space_event = false
				_trigger_meteor_shower()
			else:
				_trigger_supply_pod()

		# Interactive Cosmic Anomalies (Black Hole / Prism Refractor / EMP Beacon)
		anomaly_timer -= wdt * ev_mult
		if anomaly_timer <= 0.0:
			anomaly_timer = randf_range(14.5, 19.5)
			_trigger_random_anomaly()

		# Dynamic Timed Bounty Target Hunt
		bounty_timer -= wdt
		if bounty_timer <= 0.0:
			bounty_timer = randf_range(17.0, 22.0)
			_try_mark_bounty_target()


func _has_active_boss() -> bool:
	for c in world_layer.get_children():
		if c.is_in_group("enemy") and c.kind == "boss":
			return true
	return false


func _pick_enemy_kind() -> String:
	var lvl := GameState.level
	var r := randf()
	if lvl <= 1:
		# Welcoming Lv1: scouts & weavers only so players get into flow
		return "scout" if r < 0.72 else "weaver"
	if lvl == 2:
		# Lv2 introduces Splitters & Gunners as you unlock your first element
		if r < 0.44: return "scout"
		if r < 0.70: return "weaver"
		if r < 0.86: return "splitter"
		return "gunner"
	if lvl == 3:
		# Lv3 unlocks Snipers & Shielded Elites for full tactical play
		if r < 0.28: return "scout"
		if r < 0.48: return "weaver"
		if r < 0.64: return "splitter"
		if r < 0.78: return "gunner"
		return "sniper" if randf() < 0.55 else "shielded"
	# Lv4+: Intense late-game escalation
	if r < 0.18: return "scout"
	if r < 0.34: return "weaver"
	if r < 0.52: return "splitter"
	if r < 0.70: return "gunner"
	if r < 0.85: return "sniper"
	return "shielded"


func _spawn_enemy(kind: String, pos: Vector2, opts: Dictionary = {}) -> void:
	var e := EnemyScene.instantiate()
	e.add_to_group("enemy")
	world_layer.add_child(e)
	e.setup(kind, pos, opts, player)
	e.enemy_killed.connect(_on_enemy_killed)
	e.bullet_spawn_requested.connect(_on_enemy_bullet)
	e.hit_spark_requested.connect(_on_hit_spark)
	e.turret_destroyed.connect(_on_turret_destroyed)
	e.chain_lightning_requested.connect(_on_chain_lightning)
	e.fire_splash_requested.connect(_on_fire_splash)
	e.crit_hit_occurred.connect(_on_crit_hit)
	e.elemental_reaction_triggered.connect(_on_elemental_reaction)
	e.weakpoint_executed.connect(_on_weakpoint_executed)
	e.splitter_burst.connect(_on_splitter_burst)


func _spawn_formation() -> void:
	var lvl := GameState.level
	var pool := ["v", "sweep", "pincer", "escort"] if lvl >= 3 else ["v", "sweep", "pincer"]
	var ftype: String = pool[randi() % pool.size()]
	match ftype:
		"v":
			var cx := randf_range(110.0, VIEW_W - 110.0)
			var vy := 115.0 + float(lvl) * 5.0
			for i in range(-2, 3):
				var k := ("gunner" if lvl >= 3 else ("splitter" if lvl >= 2 else "scout")) if i == 0 else "scout"
				_spawn_enemy(k, Vector2(cx + float(i) * 40.0, -28.0 - absf(float(i)) * 32.0), {"vy": vy, "amp": 0.0})
		"sweep":
			var dir := 1.0 if randf() < 0.5 else -1.0
			var sy := randf_range(60.0, 145.0)
			var count := 5 if lvl >= 3 else 4
			var vx := dir * (155.0 + float(lvl) * 8.0)
			for i in count:
				var k := "weaver" if (lvl >= 3 and i == 0) else "scout"
				var sx := (-24.0 - float(i) * 44.0) if dir > 0.0 else (VIEW_W + 24.0 + float(i) * 44.0)
				_spawn_enemy(k, Vector2(sx, sy - float(i) * 22.0), {"vx": vx, "vy": 52.0, "pattern": "sweep", "amp": 0.0})
		"pincer":
			var pairs := 3 if lvl >= 3 else 2
			var spx := 190.0 + float(lvl) * 7.0
			var max_vy := 145.0 + float(lvl) * 6.0
			for k_idx in pairs:
				var k := "splitter" if (lvl >= 2 and k_idx == pairs - 1) else "scout"
				for s in [-1.0, 1.0]:
					var sx := (-24.0 - float(k_idx) * 34.0) if s < 0.0 else (VIEW_W + 24.0 + float(k_idx) * 34.0)
					_spawn_enemy(k, Vector2(sx, 55.0 + float(k_idx) * 42.0), {"vx": -s * spx, "vy": 62.0, "max_vy": max_vy, "pattern": "pincer", "amp": 0.0})
		"escort":
			var cx := randf_range(105.0, VIEW_W - 105.0)
			var vy := 82.0 + float(lvl) * 4.0
			_spawn_enemy("shielded" if lvl >= 3 else "gunner", Vector2(cx, -48.0), {"vy": vy})
			for s in [-1.0, 1.0]:
				_spawn_enemy("scout", Vector2(cx + s * 44.0, -22.0), {"vy": vy})
				_spawn_enemy("weaver", Vector2(cx + s * 64.0, -76.0), {"vy": vy, "amp": 24.0, "t": 0.0 if s > 0.0 else PI})


func trigger_bomb() -> void:
	if GameState.mode != "playing" or GameState.bomb_charge < GameState.BOMB_REQUIRED_KILLS:
		return
	GameState.bomb_charge = 0
	GameState.bomb_charge_changed.emit(0, GameState.BOMB_REQUIRED_KILLS)
	AudioManager.play("bomb", -1.0)
	GameState.add_trauma(0.85)
	GameState.trigger_hit_stop(0.09)
	GameState.trigger_screen_flash(0.55, Color(0.55, 0.9, 1.0))
	_spawn_ring(player.global_position, 420.0, 0.5, Color(0.45, 0.88, 1.0, 0.95), 6.0, "hex")

	for c in world_layer.get_children():
		if c.is_in_group("enemy_bullet"):
			_spawn_particles(c.global_position, 4, Color(0.5, 0.9, 1.0), 110.0)
			c.queue_free()
		elif c.is_in_group("enemy"):
			c.take_damage(18, c.global_position, true, false)


func _on_player_bullet(pos: Vector2, vel: Vector2, dmg: int, col: Color, radius: float, opts: Dictionary) -> void:
	var b := BulletScene.instantiate()
	b.add_to_group("player_bullet")
	world_layer.add_child(b)
	b.setup(pos, vel, dmg, false, col, radius, opts)


func _on_enemy_bullet(pos: Vector2, vel: Vector2, dmg: int, col: Color, radius: float, opts: Dictionary) -> void:
	var b := BulletScene.instantiate()
	b.add_to_group("enemy_bullet")
	world_layer.add_child(b)
	b.setup(pos, vel, dmg, true, col, radius, opts)


func _on_graze_happened(pos: Vector2, pts: int) -> void:
	_spawn_particles(pos, 4, Color(0.45, 0.95, 1.0), 120.0)
	_spawn_popup(pos + Vector2(0, -10), "擦弹 +%d" % pts, Color(0.45, 0.95, 1.0), 12)


func _spawn_tether_beam(p0: Vector2, p1: Vector2, col: Color, width: float = 2.8, dur: float = 0.12) -> void:
	var line := Line2D.new()
	line.width = width
	line.default_color = col
	var mid := (p0 + p1) * 0.5 + Vector2(randf_range(-10.0, 10.0), randf_range(-10.0, 10.0))
	line.points = PackedVector2Array([p0, mid, p1])
	fx_layer.add_child(line)
	var tw := line.create_tween()
	tw.tween_property(line, "modulate:a", 0.0, dur)
	tw.tween_callback(line.queue_free)


func _on_bullets_parried(entries: Array, is_first_burst: bool) -> void:
	var count := entries.size()
	if count <= 0:
		return
	GameState.register_parry(count)
	var orb_copies := 2 if GameState.parry_overdrive_level > 0 else 1
	var base_dmg := 4 + GameState.level
	var scaled_dmg := maxi(base_dmg + 2, int(round(float(base_dmg) * GameState.crit_damage)))

	for item in entries:
		var p: Vector2 = item["pos"]
		# Stage 1 VFX: Hexagonal deflect burst + glowing energy tether to ship core!
		_spawn_ring(p, 30.0, 0.18, Color(0.45, 0.98, 1.0, 0.92), 2.5, "hex")
		_spawn_tether_beam(p, player.global_position, Color(1.0, 0.90, 0.35, 0.92), 3.0, 0.11)
		_spawn_particles(p, 7, Color(1.0, 0.88, 0.32), 185.0)
		if bool(item.get("spawn_orb", true)):
			for c_idx in orb_copies:
				var spread_ang := -PI * 0.5 + (float(c_idx) - float(orb_copies - 1) * 0.5) * 0.34 + randf_range(-0.18, 0.18)
				var vel := Vector2(cos(spread_ang), sin(spread_ang)) * 740.0
				_on_player_bullet(p, vel, scaled_dmg, Color(1.0, 0.88, 0.32), 5.6, {
					"homing": true,
					"is_counter": true,
					"is_crit": true,
					"charge_delay": 0.09,
					"homing_speed": 740.0,
					"homing_turn_rate": 12.5,
				})

	if is_first_burst:
		AudioManager.play("parry", -2.0, 1.0 + minf(0.25, float(count - 1) * 0.04))
		GameState.trigger_hit_stop(0.065)
		GameState.add_trauma(0.26)
		GameState.trigger_screen_flash(0.22, Color(0.55, 0.96, 1.0))
		_spawn_ring(player.global_position, player.get_parry_radius() * 1.6, 0.28, Color(1.0, 0.88, 0.32, 0.95), 4.2, "hex")
		_spawn_ring(player.global_position, player.get_parry_radius() * 1.15, 0.20, Color(0.45, 0.98, 1.0, 0.95), 2.8, "star")
		var label_text := "完美弹反!" if count == 1 else "噬弹反击 x%d!" % count
		_spawn_popup(player.global_position + Vector2(0, -36), label_text, Color(1.0, 0.92, 0.35), 17)


func _pick_meteor_reflect_dir(origin: Vector2) -> Vector2:
	for c in world_layer.get_children():
		if is_instance_valid(c) and c is Node2D and c.is_in_group("enemy") and c.kind == "boss":
			var b_pos: Vector2 = (c as Node2D).global_position
			var d: Vector2 = (b_pos - origin).normalized()
			if d.length_squared() > 0.01:
				return d
	var best_pos := Vector2.ZERO
	var best_score := -INF
	for c in world_layer.get_children():
		if is_instance_valid(c) and c is Node2D and c.is_in_group("enemy") and c.kind != "meteor":
			var e_pos: Vector2 = (c as Node2D).global_position
			var dy: float = origin.y - e_pos.y
			if dy > -40.0:
				var val: float = float(c.hp) * 18.0 - origin.distance_to(e_pos) * 0.25
				if val > best_score:
					best_score = val
					best_pos = e_pos
	if best_score > -INF:
		var d2: Vector2 = (best_pos - origin).normalized()
		if d2.length_squared() > 0.01:
			return d2
	return Vector2.UP


func _on_meteor_kicked(meteor: Area2D, pos: Vector2) -> void:
	if not is_instance_valid(meteor) or meteor.reflected:
		return
	var aim_dir := _pick_meteor_reflect_dir(pos)
	meteor.launch_reflected(aim_dir)
	GameState.add_chrono(30.0)
	GameState.add_score(60, false)
	AudioManager.play("meteor_kick", -1.0, 1.0)
	GameState.trigger_hit_stop(0.085)
	GameState.add_trauma(0.40)
	GameState.trigger_screen_flash(0.28, Color(1.0, 0.85, 0.32))
	# Directional impact burst cone + dual shockwaves
	_spawn_ring(pos, 96.0, 0.30, Color(1.0, 0.86, 0.32, 0.95), 4.8, "hex")
	_spawn_ring(pos + aim_dir * 26.0, 58.0, 0.22, Color(0.45, 0.98, 1.0, 0.95), 3.2, "star")
	_spawn_directional_sparks(pos, aim_dir, 22, Color(1.0, 0.86, 0.32), 340.0)
	_spawn_popup(pos + Vector2(0, -24), "☄ 陨石反击!", Color(1.0, 0.90, 0.35), 17)


func _on_meteor_afterimage(pos: Vector2, tex: Texture2D, scale_vec: Vector2, rot: float) -> void:
	var g := Sprite2D.new()
	g.texture = tex
	g.global_position = pos
	g.scale = scale_vec * 1.05
	g.rotation = rot
	g.modulate = Color(0.45, 0.96, 1.0, 0.55)
	fx_layer.add_child(g)
	var tw := g.create_tween()
	tw.tween_property(g, "modulate", Color(1.0, 0.82, 0.25, 0.0), 0.18)
	tw.tween_callback(g.queue_free)


func _on_meteor_hit_enemy(pos: Vector2, enemy: Area2D) -> void:
	AudioManager.play("kill", -3.0, 0.85)
	GameState.add_trauma(0.24)
	_spawn_ring(pos, 68.0, 0.24, Color(1.0, 0.84, 0.28, 0.92), 3.6, "star")
	_spawn_particles(pos, 16, Color(1.0, 0.72, 0.28), 220.0)
	if GameState.parry_overdrive_level > 0:
		_on_fire_splash(pos, 82.0, 4 + GameState.parry_overdrive_level * 2, enemy)


func _on_meteor_hit_boss(pos: Vector2, boss: Area2D, dmg: int) -> void:
	AudioManager.play("big_boom", -0.5, 1.05)
	GameState.trigger_hit_stop(0.11)
	GameState.trigger_slowmo(0.42, 0.42)
	GameState.add_trauma(0.85)
	GameState.trigger_screen_flash(0.42, Color(1.0, 0.84, 0.32))
	# Triple staggered armor-break shockwaves
	_spawn_ring(pos, 210.0, 0.48, Color(1.0, 0.86, 0.32, 0.98), 6.0, "hex")
	_spawn_ring(pos, 145.0, 0.36, Color(0.42, 0.96, 1.0, 0.95), 4.2, "star")
	_spawn_ring(pos, 95.0, 0.26, Color(1.0, 1.0, 1.0, 0.9), 3.0, "ring")
	_spawn_particles(pos, 38, Color(1.0, 0.78, 0.28), 300.0)
	if is_instance_valid(boss):
		boss.take_damage(dmg, pos, true, false)
		if is_instance_valid(boss) and boss.hp > 0:
			boss.apply_stun(2.4)
	_spawn_popup(pos + Vector2(0, -16), "⚡ 破防硬直！易伤+50%", Color(1.0, 0.92, 0.35), 16)
	_spawn_powerup(pos)


func _on_elemental_reaction(reaction: String, pos: Vector2, source_enemy: Area2D) -> void:
	GameState.reaction_count += 1
	GameState.add_score(75, false)
	var f_lvl := maxi(1, int(GameState.element_levels.get("fire", 1)))
	var w_lvl := maxi(1, int(GameState.element_levels.get("wind", 1)))
	var l_lvl := maxi(1, int(GameState.element_levels.get("lightning", 1)))

	if reaction == "flame_tornado":
		var ember_res := GameState.current_weather == "ember_storm"
		var rad := 155.0 if ember_res else 115.0
		var dur := 3.5 if ember_res else 2.6
		var dmg := 2 + (f_lvl + w_lvl)
		var zone := Node2D.new()
		zone.set_script(ReactionZoneScript)
		world_layer.add_child(zone)
		zone.setup("flame_tornado", pos, rad, dur, dmg, 0.30)
		AudioManager.play("react_tornado", -2.0, 1.0)
		GameState.add_trauma(0.32)
		_spawn_ring(pos, rad, 0.35, Color(1.0, 0.48, 0.16, 0.92), 4.0, "hex")
		var txt := "🌪🔥 烈焰龙卷·天象共鸣!" if ember_res else "🌪🔥 烈焰龙卷!"
		_spawn_popup(pos + Vector2(0, -24), txt, Color(1.0, 0.58, 0.22), 16)

	elif reaction == "overload":
		var ion_res := GameState.current_weather == "ion_storm"
		var rad := 135.0 if ion_res else 115.0
		var dmg := 10 + (f_lvl + l_lvl) * 4
		AudioManager.play("react_overload", -1.0, 1.0)
		GameState.trigger_hit_stop(0.06)
		GameState.add_trauma(0.28)
		GameState.trigger_screen_flash(0.30, Color(0.92, 0.35, 1.0))
		_spawn_ring(pos, rad, 0.36, Color(0.95, 0.32, 0.85, 0.98), 5.5, "star")
		_spawn_ring(pos, rad * 0.72, 0.24, Color(1.0, 0.88, 0.38, 0.95), 3.5, "hex")
		_spawn_particles(pos, 28, Color(1.0, 0.45, 0.88), 260.0)
		for c in world_layer.get_children():
			if is_instance_valid(c) and c is Node2D and c.is_in_group("enemy"):
				var epos: Vector2 = (c as Node2D).global_position
				if pos.distance_to(epos) <= rad:
					c.take_damage(dmg, epos, true, false)
					if is_instance_valid(c) and c.hp > 0 and c.kind != "boss":
						var push := (epos - pos).normalized()
						if push.length_squared() < 0.01:
							push = Vector2.UP
						(c as Node2D).global_position += push * 26.0
						if c.has_method("apply_stun"):
							c.apply_stun(0.85)
		if ion_res:
			_on_chain_lightning(pos, source_enemy)
		var txt := "🔥⚡ 超载核爆·雷暴共鸣!" if ion_res else "🔥⚡ 超载核爆!"
		_spawn_popup(pos + Vector2(0, -24), txt, Color(1.0, 0.45, 0.92), 17)

	elif reaction == "storm_eye":
		var aur_res := GameState.current_weather == "aurora"
		var rad := 175.0 if aur_res else 155.0
		var dur := 3.6 if aur_res else 2.4
		var tick := 0.16 if aur_res else 0.28
		var dmg := 3 + (w_lvl + l_lvl)
		var zone := Node2D.new()
		zone.set_script(ReactionZoneScript)
		world_layer.add_child(zone)
		zone.setup("storm_eye", pos, rad, dur, dmg, tick)
		GameState.storm_haste_timer = maxf(GameState.storm_haste_timer, 2.8)
		AudioManager.play("react_storm", -2.0, 1.0)
		GameState.add_trauma(0.30)
		_spawn_ring(pos, rad * 0.85, 0.32, Color(0.38, 0.96, 1.0, 0.95), 4.0, "hex")
		var txt := "🌪⚡ 磁暴风眼·极光共鸣!" if aur_res else "🌪⚡ 磁暴风眼! 射速+25%"
		_spawn_popup(pos + Vector2(0, -24), txt, Color(0.45, 0.96, 1.0), 16)


func _on_railgun_fired(origin: Vector2) -> void:
	AudioManager.play("railgun", -0.5, 1.0)
	GameState.trigger_hit_stop(0.075)
	GameState.add_trauma(0.32)
	GameState.trigger_screen_flash(0.36, Color(0.52, 0.96, 1.0))
	_spawn_ring(origin, 72.0, 0.26, Color(1.0, 0.92, 0.42, 0.98), 4.5, "star")

	# Multi-layered blazing vertical railgun beam
	var top_p := Vector2(origin.x, -40.0)
	for layer_cfg in [[28.0, Color(0.32, 0.85, 1.0, 0.42)], [14.0, Color(1.0, 0.92, 0.45, 0.88)], [5.0, Color(1.0, 1.0, 1.0, 0.98)]]:
		var beam := Line2D.new()
		beam.width = float(layer_cfg[0])
		beam.default_color = layer_cfg[1]
		beam.points = PackedVector2Array([origin, top_p])
		fx_layer.add_child(beam)
		var tw := beam.create_tween()
		tw.tween_property(beam, "width", 0.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(beam, "modulate:a", 0.0, 0.34)
		tw.tween_callback(beam.queue_free)

	# Vaporize hostile bullets & blast every enemy/meteor in beam corridor!
	for b in get_tree().get_nodes_in_group("enemy_bullet"):
		if is_instance_valid(b) and absf(b.global_position.x - origin.x) <= 36.0 and b.global_position.y <= origin.y:
			_spawn_particles(b.global_position, 3, Color(0.55, 0.96, 1.0), 110.0)
			b.queue_free()

	var rail_dmg := 16 + GameState.level * 4
	var elem := GameState.bullet_element
	var elem_lvl := GameState.get_active_element_level()
	for e in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(e) and e is Node2D:
			var ep: Vector2 = (e as Node2D).global_position
			if absf(ep.x - origin.x) <= 44.0 and ep.y <= origin.y + 12.0:
				_spawn_particles(ep, 12, Color(1.0, 0.92, 0.42), 220.0)
				if e.has_method("apply_element_hit") and elem != "none":
					e.apply_element_hit(elem, elem_lvl, ep)
				if e.has_method("take_damage"):
					e.take_damage(rail_dmg, ep, true, false)

	_spawn_popup(origin + Vector2(0, -32), "⚡ 聚能轨炮贯穿!", Color(1.0, 0.94, 0.45), 16)


func _on_shield_nova(pos: Vector2) -> void:
	_spawn_ring(pos, 170.0, 0.36, Color(0.28, 0.98, 0.72, 0.96), 5.0, "hex")
	_spawn_particles(pos, 24, Color(0.35, 0.98, 0.72), 230.0)
	for b in get_tree().get_nodes_in_group("enemy_bullet"):
		if is_instance_valid(b) and pos.distance_to(b.global_position) <= 170.0:
			_spawn_particles(b.global_position, 3, Color(0.35, 0.98, 0.72), 110.0)
			b.queue_free()
	for e in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(e) and e is Node2D and e.kind != "boss":
			if pos.distance_to((e as Node2D).global_position) <= 170.0 and e.has_method("apply_stun"):
				e.apply_stun(0.95)
	_spawn_popup(pos + Vector2(0, -28), "🛡 护盾爆裂清弹!", Color(0.35, 0.98, 0.72), 15)


func _on_formation_swapped(form: String) -> void:
	var txt := ""
	var col := Color(0.45, 0.96, 1.0)
	match form:
		"blade":
			txt = "⚔ 尖刀阵 · 光刃切弹"
			col = Color(0.45, 0.98, 1.0)
		"orbit":
			txt = "🌀 环卫阵 · 公转绞杀"
			col = Color(0.35, 0.98, 0.72)
		_:
			txt = "🎯 浮游炮 · 自主索敌"
			col = Color(1.0, 0.86, 0.35)
	_spawn_ring(player.global_position, 52.0, 0.22, col, 3.0, "hex")
	_spawn_popup(player.global_position + Vector2(0, -34), txt, col, 14)


func _on_blade_sliced_bullet(pos: Vector2) -> void:
	_spawn_directional_sparks(pos, Vector2.UP, 9, Color(0.55, 0.98, 1.0), 220.0)
	_spawn_ring(pos, 28.0, 0.16, Color(0.55, 0.96, 1.0, 0.92), 2.2, "star")


func _on_weakpoint_executed(pos: Vector2, dmg: int) -> void:
	AudioManager.play("crit", -1.5, 1.2)
	AudioManager.play("parry", -4.0, 1.35)
	GameState.trigger_hit_stop(0.055)
	GameState.add_trauma(0.32)
	GameState.add_chrono(15.0)
	_spawn_ring(pos, 96.0, 0.28, Color(1.0, 0.86, 0.28, 0.96), 4.0, "star")
	_spawn_particles(pos, 18, Color(1.0, 0.88, 0.32), 230.0)
	for b in get_tree().get_nodes_in_group("enemy_bullet"):
		if is_instance_valid(b) and pos.distance_to(b.global_position) <= 96.0:
			b.queue_free()
	_spawn_popup(pos + Vector2(0, -18), "🎯 弱点处决 %d!" % dmg, Color(1.0, 0.90, 0.28), 16)


func _on_splitter_burst(pos: Vector2) -> void:
	call_deferred("_spawn_splitter_children", pos)


func _spawn_splitter_children(pos: Vector2) -> void:
	if not is_inside_tree() or GameState.mode != "playing":
		return
	for s in [-1.0, 1.0]:
		_spawn_enemy("mini_drone", pos + Vector2(s * 16.0, 4.0), {"vx": s * 90.0, "vy": 185.0, "pattern": "sweep"})


func _trigger_random_anomaly() -> void:
	var pool := ["black_hole", "prism", "emp_beacon"]
	var pick: String = pool[randi() % pool.size()]
	var pos := Vector2(randf_range(84.0, VIEW_W - 84.0), -34.0)
	_spawn_cosmic_anomaly(pick, pos)
	match pick:
		"black_hole":
			hud.show_event_banner("🕳 奇点黑洞出现！子弹穿行获引力弯曲+45%增伤", Color(0.75, 0.48, 1.0))
		"prism":
			hud.show_event_banner("💎 光棱折射塔出现！射击分裂 3 道折射激光（12次充能）", Color(0.45, 0.96, 1.0))
		"emp_beacon":
			hud.show_event_banner("⚡ EMP 充能信标！击爆清除大范围敌弹并瘫痪敌军", Color(0.45, 0.92, 1.0))


func _spawn_cosmic_anomaly(kind: String, pos: Vector2) -> void:
	var a := Area2D.new()
	a.set_script(CosmicAnomalyScript)
	world_layer.add_child(a)
	a.setup(kind, pos)
	a.prism_refracted.connect(_on_prism_refracted)
	a.emp_detonated.connect(_on_emp_detonated)


func _on_prism_refracted(pos: Vector2, src_bullet: Area2D) -> void:
	AudioManager.play("prism_split", -5.5, randf_range(0.95, 1.2))
	_spawn_ring(pos, 42.0, 0.18, Color(0.65, 0.96, 1.0, 0.85), 2.5, "star")
	var dmg := maxi(1, int(ceil(float(src_bullet.damage) * 0.8)))
	var elem: String = src_bullet.element
	var elem_lvl: int = src_bullet.element_level
	var crit_flag: bool = src_bullet.is_crit
	call_deferred("_spawn_prism_beams", pos, dmg, elem, elem_lvl, crit_flag)


func _spawn_prism_beams(pos: Vector2, dmg: int, elem: String, elem_lvl: int, crit_flag: bool) -> void:
	if not is_inside_tree() or GameState.mode != "playing":
		return
	var pierce_val := 1 if elem == "wind" else 0
	for deg in [-24.0, 0.0, 24.0]:
		var ang := -PI * 0.5 + deg_to_rad(deg)
		var vel := Vector2(cos(ang), sin(ang)) * 720.0
		var pcol := Color.from_hsv(fmod((deg + 40.0) / 100.0, 1.0), 0.65, 1.0)
		_on_player_bullet(pos, vel, dmg, pcol, 4.0, {
			"from_prism": true,
			"pierce": pierce_val,
			"element": elem,
			"element_level": elem_lvl,
			"is_crit": crit_flag,
		})


func _on_emp_detonated(pos: Vector2, rad: float) -> void:
	AudioManager.play("emp_blast", -1.0, 1.0)
	GameState.trigger_hit_stop(0.07)
	GameState.add_trauma(0.58)
	GameState.trigger_screen_flash(0.32, Color(0.45, 0.92, 1.0))
	_spawn_ring(pos, rad, 0.40, Color(0.42, 0.96, 1.0, 0.98), 5.5, "hex")
	_spawn_ring(pos, rad * 0.65, 0.28, Color(1.0, 0.90, 0.35, 0.95), 3.2, "star")
	_spawn_particles(pos, 26, Color(0.45, 0.96, 1.0), 250.0)
	var cleared := 0
	for b in get_tree().get_nodes_in_group("enemy_bullet"):
		if is_instance_valid(b) and pos.distance_to(b.global_position) <= rad:
			_spawn_particles(b.global_position, 3, Color(1.0, 0.88, 0.32), 120.0)
			b.queue_free()
			cleared += 1
	if cleared > 0:
		GameState.add_score(cleared * 20, false)
		GameState.add_chrono(minf(45.0, float(cleared) * 4.0))
	for e in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(e) and e is Node2D and pos.distance_to((e as Node2D).global_position) <= rad:
			if e.has_method("apply_stun"):
				e.apply_stun(1.5)
			if e.has_method("take_damage"):
				e.take_damage(8, (e as Node2D).global_position, true, false)
	var txt := "⚡ EMP 震爆！转星尘 x%d" % cleared if cleared > 0 else "⚡ EMP 瘫痪震爆!"
	_spawn_popup(pos + Vector2(0, -18), txt, Color(0.55, 0.96, 1.0), 16)


func _try_mark_bounty_target() -> void:
	for c in world_layer.get_children():
		if is_instance_valid(c) and c.is_in_group("enemy") and c.kind != "meteor" and c.kind != "boss" and c.kind != "vanguard":
			if not c.is_bounty and (c as Node2D).global_position.y > 40.0 and (c as Node2D).global_position.y < 320.0:
				c.mark_as_bounty(8.0)
				hud.show_event_banner("🎯 悬赏目标锁定！8秒内击杀赢超频+双倍补给", Color(1.0, 0.88, 0.30))
				AudioManager.play("warning", -7.0, 1.45)
				return


func _on_bullet_time_toggled(active: bool) -> void:
	if active:
		AudioManager.play("bullet_time", -3.0, 1.0)
	else:
		AudioManager.play("bullet_time", -8.0, 1.45)


func _on_turret_destroyed(pos: Vector2) -> void:
	AudioManager.play("kill", -2.0, 0.85)
	GameState.add_trauma(0.4)
	_spawn_ring(pos, 75.0, 0.32, Color(1.0, 0.78, 0.3), 3.5, "star")
	_spawn_particles(pos, 22, Color(1.0, 0.78, 0.3), 210.0)
	_spawn_popup(pos, "副炮击毁!", Color(1.0, 0.85, 0.35), 14)
	_spawn_powerup(pos)


func _on_chain_lightning(pos: Vector2, source_enemy: Area2D) -> void:
	var storm_boost := GameState.current_weather == "ion_storm"
	var jumps := maxi(1, GameState.chain_lightning_level + 1) + (1 if storm_boost else 0)
	var chain_range := 225.0 if storm_boost else 185.0
	var targets: Array[Area2D] = []
	for c in world_layer.get_children():
		if c.is_in_group("enemy") and c != source_enemy and is_instance_valid(c):
			if pos.distance_to(c.global_position) <= chain_range:
				targets.append(c)
				if targets.size() >= jumps:
					break
	if targets.size() > 0:
		AudioManager.play("chain_zap", -4.5, 1.0)
	for t in targets:
		_spawn_tether_beam(pos, t.global_position, Color(0.55, 0.88, 1.0, 0.98), 3.2, 0.16)
		t.take_damage(1, t.global_position, true, false)


func _on_fire_splash(pos: Vector2, radius: float, dmg: int, source_enemy: Area2D) -> void:
	_spawn_ring(pos, radius, 0.24, Color(1.0, 0.48, 0.18, 0.85), 3.0, "ring")
	_spawn_particles(pos, 10, Color(1.0, 0.52, 0.18), 160.0)
	for c in world_layer.get_children():
		if c.is_in_group("enemy") and c != source_enemy and is_instance_valid(c):
			if pos.distance_to(c.global_position) <= radius:
				c.take_damage(dmg, c.global_position, true, false)


func _on_crit_hit(pos: Vector2, dmg: int) -> void:
	AudioManager.play("crit", -3.5, 1.0)
	_spawn_ring(pos, 26.0, 0.16, Color(1.0, 0.88, 0.32, 0.9), 2.2, "star")
	_spawn_particles(pos, 6, Color(1.0, 0.88, 0.3), 170.0)
	_spawn_popup(pos + Vector2(0, -12), "暴击 %d!" % dmg, Color(1.0, 0.86, 0.25), 14)


func _open_upgrade_draft_later(elem_only: bool) -> void:
	if GameState.mode == "playing":
		hud.show_upgrade_draft(elem_only)
		GameState.set_mode("upgrade")


func _on_enemy_killed(enemy: Area2D, pos: Vector2, score_val: int, kind: String, drop_chance: float, col: Color) -> void:
	var was_bounty := bool(enemy.get("is_bounty"))
	var gained := GameState.add_score(score_val * (2 if was_bounty else 1), true)
	# Keep screen uncluttered: only show score popups on big kills or high-combo milestones
	if kind == "boss" or kind == "vanguard" or kind == "gunner" or kind == "shielded" or was_bounty or GameState.combo % 5 == 0:
		_spawn_popup(pos, "+%d" % gained, Color(1.0, 0.9, 0.45) if GameState.combo >= 5 else Color.WHITE, 16 if kind == "boss" else 12)

	if was_bounty:
		AudioManager.play("bounty_clear", -1.0, 1.0)
		GameState.activate_overdrive()
		_spawn_ring(pos, 120.0, 0.36, Color(1.0, 0.88, 0.28, 0.98), 4.5, "star")
		_spawn_popup(pos + Vector2(0, -24), "🎯 悬赏达成！超频+双倍补给!", Color(1.0, 0.92, 0.32), 16)
		_spawn_powerup(pos + Vector2(-18, 0))
		_spawn_powerup(pos + Vector2(18, 0))
		call_deferred("_spawn_cosmic_anomaly", "prism" if randf() < 0.5 else "emp_beacon", Vector2(clampf(pos.x, 70.0, VIEW_W - 70.0), maxf(80.0, pos.y - 20.0)))

	if kind == "boss":
		AudioManager.play("big_boom", -1.0)
		GameState.add_trauma(0.9)
		GameState.trigger_hit_stop(0.14)
		GameState.trigger_slowmo(0.35, 0.75)
		GameState.trigger_screen_flash(0.45, Color(1.0, 0.75, 0.45))
		_spawn_ring(pos, 220.0, 0.5, Color(1.0, 0.45, 0.55, 0.95), 5.2, "hex")
		_spawn_ring(pos, 140.0, 0.36, Color(1.0, 0.88, 0.35, 0.92), 3.6, "star")
		_spawn_particles(pos, 42, col, 280.0)
		GameState.boss_hp_changed.emit(0, 1, false)
		GameState.apply_boss_clear_crit_bonus()
		_spawn_popup(pos + Vector2(0, 26), "暴击率+5%  暴伤+15%", Color(1.0, 0.88, 0.32), 14)
		for c in world_layer.get_children():
			if c.is_in_group("enemy_bullet"):
				c.queue_free()
		var tw := create_tween()
		tw.tween_interval(0.65)
		tw.tween_callback(_open_upgrade_draft_later.bind(false))
	elif kind == "vanguard":
		AudioManager.play("bounty_clear", -1.5, 1.05)
		GameState.add_trauma(0.35)
		GameState.trigger_hit_stop(0.08)
		_spawn_ring(pos, 130.0, 0.36, Color(0.38, 1.0, 0.88, 0.96), 4.5, "hex")
		_spawn_particles(pos, 28, Color(0.42, 0.98, 0.88), 240.0)
		_spawn_popup(pos + Vector2(0, -22), "元素核心解锁", Color(0.42, 1.0, 0.88), 16)
		var tw := create_tween()
		tw.tween_interval(0.42)
		tw.tween_callback(_open_upgrade_draft_later.bind(true))
	else:
		AudioManager.play("kill", -4.0, 1.0 + minf(0.4, float(GameState.combo) * 0.02))
		if kind == "gunner" or kind == "shielded":
			GameState.add_trauma(0.16)
			GameState.trigger_hit_stop(0.03)
		_spawn_ring(pos, 46.0 if kind == "scout" else 68.0, 0.28, col, 2.5, "ring")
		_spawn_particles(pos, 16 if kind == "scout" else 24, col, 200.0)

	if randf() < drop_chance:
		_spawn_powerup(pos)


func _on_upgrade_chosen(upgrade_id: String) -> void:
	match upgrade_id:
		"fire_rate":
			GameState.fire_rate_mult += 0.25
		"dash_cd":
			GameState.dash_cd_mult *= 0.65
			GameState.parry_radius_bonus += 14.0
		"parry_overdrive":
			GameState.parry_overdrive_level += 1
		"magnet":
			GameState.magnet_mult += 0.55
			player.update_graze_radius()
		"shield_cap":
			GameState.max_shield_bonus += 1
			player.add_shield_layer(1)
		"wingman":
			GameState.wingman_overclock_level += 1
		"elem_wind":
			GameState.apply_element_upgrade("wind")
		"elem_fire":
			GameState.apply_element_upgrade("fire")
		"elem_lightning":
			GameState.apply_element_upgrade("lightning")
		"crit_rate":
			GameState.add_crit_chance(0.10)
		"crit_dmg":
			GameState.add_crit_damage(0.35)
	GameState.set_mode("playing")


func _spawn_powerup(pos: Vector2) -> void:
	call_deferred("_spawn_powerup_deferred", pos)


func _spawn_powerup_deferred(pos: Vector2) -> void:
	if not is_inside_tree():
		return
	var pool := ["weapon", "weapon", "shield", "heal", "bomb"]
	var k: String = pool[randi() % pool.size()]
	var p := PowerupScene.instantiate()
	p.add_to_group("powerup")
	world_layer.add_child(p)
	var safe_pos := Vector2(clampf(pos.x, 32.0, VIEW_W - 32.0), pos.y)
	p.setup(safe_pos, k, player)


func _on_player_died() -> void:
	AudioManager.play("big_boom", 0.0)
	GameState.add_trauma(1.0)
	GameState.trigger_hit_stop(0.16)
	GameState.trigger_slowmo(0.3, 1.1)
	GameState.trigger_screen_flash(0.55, Color(0.5, 0.85, 1.0))
	_spawn_ring(player.global_position, 190.0, 0.55, Color(0.49, 0.83, 0.99, 0.9), 5.0, "hex")
	_spawn_particles(player.global_position, 48, Color(0.49, 0.83, 0.99), 260.0)
	GameState.set_mode("over")


func _on_hit_spark(pos: Vector2, _dir: float, count: int, col: Color) -> void:
	_spawn_particles(pos, count, col, 180.0)


func _spawn_ring(pos: Vector2, max_r: float, life: float, col: Color, lw: float, style: String = "ring") -> void:
	var r := RingScene.instantiate()
	fx_layer.add_child(r)
	r.setup(pos, max_r, life, col, lw, style)


func _spawn_popup(pos: Vector2, txt: String, col: Color, size: int) -> void:
	var p := PopupScene.instantiate()
	fx_layer.add_child(p)
	p.setup(pos, txt, col, size)


func _spawn_particles(pos: Vector2, count: int, col: Color, speed: float) -> void:
	var p := CPUParticles2D.new()
	p.global_position = pos
	p.emitting = true
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = maxi(3, int(round(float(count) * 0.65)))
	p.lifetime = 0.30
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.scale_amount_min = 1.6
	p.scale_amount_max = 3.4
	p.color = Color(col.r, col.g, col.b, 0.85)
	fx_layer.add_child(p)
	var tw := p.create_tween()
	tw.tween_interval(0.42)
	tw.tween_callback(p.queue_free)


func _spawn_directional_sparks(pos: Vector2, dir: Vector2, count: int, col: Color, speed: float) -> void:
	var p := CPUParticles2D.new()
	p.global_position = pos
	p.emitting = true
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = count
	p.lifetime = 0.34
	p.direction = dir.normalized()
	p.spread = 42.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.scale_amount_min = 2.2
	p.scale_amount_max = 5.0
	p.color = col
	fx_layer.add_child(p)
	var tw := p.create_tween()
	tw.tween_interval(0.50)
	tw.tween_callback(p.queue_free)


func _on_afterimage(pos: Vector2, tex: Texture2D, scale_vec: Vector2, tilt: float) -> void:
	var g := Sprite2D.new()
	g.texture = tex
	g.global_position = pos
	g.scale = scale_vec
	g.rotation = tilt
	g.modulate = Color(0.35, 0.88, 1.0, 0.55)
	fx_layer.add_child(g)
	var tw := g.create_tween()
	tw.tween_property(g, "modulate:a", 0.0, 0.18)
	tw.tween_callback(g.queue_free)


func _on_muzzle_flash(pos: Vector2) -> void:
	var r := RingScene.instantiate()
	fx_layer.add_child(r)
	r.setup(pos, 18.0, 0.08, Color(0.65, 0.95, 1.0, 0.8), 2.5, "ring")


func _on_screen_flash(alpha: float, col: Color) -> void:
	# Restrained flash cap so bright bursts never wash out enemy bullets
	flash_alpha = maxf(flash_alpha, minf(0.28, alpha * 0.58))
	flash_color = col
	if flash_rect:
		flash_rect.color = Color(flash_color.r, flash_color.g, flash_color.b, flash_alpha)


func _on_overdrive_changed(active: bool, _left: float, _dur: float) -> void:
	if not active and overdrive_rect:
		overdrive_rect.color.a = 0.0


func _trigger_meteor_shower() -> void:
	hud.show_event_banner("☄ 陨石带突袭！冲刺可将陨石反砸 Boss ☄", Color(1.0, 0.58, 0.25))
	AudioManager.play("warning", -5.0, 1.15)
	var dir_x := randf_range(-95.0, 95.0)
	var count := 4 + mini(3, GameState.level / 2) + (1 if GameState.risk_contract_active else 0)
	for i in count:
		var m := MeteorScene.instantiate()
		m.add_to_group("enemy")
		world_layer.add_child(m)
		var sx := randf_range(50.0, VIEW_W - 50.0)
		var sy := 14.0
		var vy := randf_range(220.0, 285.0)
		m.setup(Vector2(sx, sy), Vector2(dir_x, vy), randf_range(22.0, 30.0), 4 + GameState.level)
		m.meteor_destroyed.connect(_on_meteor_destroyed)
		m.meteor_hit_boss.connect(_on_meteor_hit_boss)
		m.meteor_hit_enemy.connect(_on_meteor_hit_enemy)
		m.afterimage_requested.connect(_on_meteor_afterimage)


func _trigger_supply_pod() -> void:
	hud.show_event_banner("📦 金色补给舱出现！击破抢夺双倍补给", Color(1.0, 0.86, 0.28))
	AudioManager.play("pickup", -5.0, 0.9)
	var pod := SupplyPodScene.instantiate()
	pod.add_to_group("enemy")
	world_layer.add_child(pod)
	pod.setup(randf() < 0.5, randf_range(100.0, 165.0), 10 + GameState.level * 3)
	pod.pod_destroyed.connect(_on_pod_destroyed)


func _on_meteor_destroyed(pos: Vector2, score_val: int) -> void:
	var gained := GameState.add_score(score_val, false)
	AudioManager.play("kill", -5.0, 0.78)
	GameState.add_trauma(0.10)
	_spawn_ring(pos, 48.0, 0.26, Color(1.0, 0.55, 0.22), 2.5, "ring")
	_spawn_particles(pos, 16, Color(1.0, 0.58, 0.25), 190.0)
	_spawn_popup(pos, "+%d" % gained, Color(1.0, 0.72, 0.35), 14)
	if randf() < 0.25:
		_spawn_powerup(pos)


func _on_pod_destroyed(pos: Vector2, score_val: int) -> void:
	var gained := GameState.add_score(score_val, true)
	AudioManager.play("pickup", -1.0, 1.15)
	GameState.add_trauma(0.32)
	_spawn_ring(pos, 92.0, 0.36, Color(1.0, 0.86, 0.28), 3.5, "star")
	_spawn_particles(pos, 28, Color(1.0, 0.88, 0.32), 240.0)
	_spawn_popup(pos, "补给 +%d!" % gained, Color(1.0, 0.92, 0.38), 16)
	_spawn_powerup(pos + Vector2(-18, 0))
	_spawn_powerup(pos + Vector2(18, 0))
