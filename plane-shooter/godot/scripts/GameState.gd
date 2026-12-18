extends Node

signal score_changed(score: int, best: int)
signal hp_changed(hp: int, max_hp: int)
signal shield_changed(shield: int)
signal weapon_changed(level: int, time_left: float, duration: float)
signal bomb_charge_changed(charge: int, required: int)
signal combo_changed(combo: int, timer: float)
signal level_changed(level: int)
signal boss_warning_triggered(active: bool)
signal boss_hp_changed(hp: int, max_hp: int, active: bool)
signal game_mode_changed(mode: String)
signal hit_flash_screen(alpha: float, color: Color)
signal overdrive_changed(active: bool, time_left: float, duration: float)
signal graze_triggered(total_graze: int)
signal element_changed(element: String, level: int)
signal sub_element_changed(element: String, level: int)
signal formation_changed(formation: String)
signal crit_changed(chance: float, dmg_mult: float)
signal weather_changed(weather: String)
signal chrono_changed(energy: float, max_energy: float, active: bool)
signal bullet_time_toggled(active: bool)
signal risk_contract_changed(active: bool)
signal last_stand_changed(active: bool, kills_progress: int, kills_needed: int)
signal shield_recovery_earned()

const BOMB_REQUIRED_KILLS := 15
const COMBO_DURATION := 2.8
const OVERDRIVE_DURATION := 8.0
const OVERDRIVE_COMBO_REQ := 15
const BASE_CRIT_CHANCE := 0.03
const MAX_CRIT_CHANCE := 0.50
const BASE_CRIT_DAMAGE := 1.30
const MAX_CRIT_DAMAGE := 3.00
const CHRONO_MAX := 100.0
const CHRONO_MIN_ACTIVATE := 15.0
const CHRONO_DRAIN_PER_SEC := 28.0
const CHRONO_REGEN_PER_SEC := 3.5
const BULLET_TIME_WORLD_SCALE := 0.35
const SAVE_PATH := "user://plane_shooter_save.cfg"

var mode: String = "menu" # menu | playing | paused | upgrade | over

var score: int = 0
var best: int = 0
var level: int = 1
var kills: int = 0
var graze_count: int = 0
var bomb_charge: int = 0
var combo: int = 0
var max_combo: int = 0
var combo_timer: float = 0.0
var auto_fire: bool = true
var muted: bool = false

# Overdrive
var overdrive_timer: float = 0.0
var overdrive_active: bool = false
var _overdrive_cooldown_combo: int = 0

# Roguelite run upgrades
var fire_rate_mult: float = 1.0
var dash_cd_mult: float = 1.0
var magnet_mult: float = 1.0
var max_shield_bonus: int = 0
var wingman_unlocked: bool = true
var wingman_overclock_level: int = 0
var wingman_formation: String = "blade" # blade | orbit | drone
var chain_lightning_level: int = 0
var bullet_element: String = "none" # main gun element: none | wind | fire | lightning
var sub_element: String = "none"    # wingman element: none | wind | fire | lightning
var element_levels: Dictionary = {"wind": 0, "fire": 0, "lightning": 0}
var crit_chance: float = BASE_CRIT_CHANCE
var crit_damage: float = BASE_CRIT_DAMAGE
var current_weather: String = "solar_wind" # solar_wind | aurora | ion_storm | ember_storm
var parry_radius_bonus: float = 0.0
var parry_overdrive_level: int = 0
var parry_count: int = 0
var reaction_count: int = 0
var storm_haste_timer: float = 0.0
var risk_contract_active: bool = false
var last_stand_active: bool = false
var last_stand_kills: int = 0
const LAST_STAND_SHIELD_KILLS := 12

# Focus Bullet-Time (differential world dilation — player stays full speed)
var chrono_energy: float = 50.0
var bullet_time_requested: bool = false
var bullet_time_active: bool = false
var world_time_scale: float = 1.0

# Hit-stop & camera trauma
var trauma: float = 0.0
var hit_stop_timer: float = 0.0
var slowmo_timer: float = 0.0
var slowmo_scale: float = 1.0


# Shared additive material (freed cleanly in _exit_tree -> zero leak warnings)
var add_blend_mat: CanvasItemMaterial = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_blend_mat = CanvasItemMaterial.new()
	add_blend_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	load_best()


func _exit_tree() -> void:
	add_blend_mat = null


func _process(delta: float) -> void:
	var real_dt := delta / maxf(0.05, Engine.time_scale)
	if hit_stop_timer > 0.0:
		hit_stop_timer = maxf(0.0, hit_stop_timer - real_dt)
		if hit_stop_timer <= 0.0:
			Engine.time_scale = slowmo_scale if slowmo_timer > 0.0 else 1.0
	elif slowmo_timer > 0.0:
		slowmo_timer = maxf(0.0, slowmo_timer - real_dt)
		if slowmo_timer <= 0.0:
			slowmo_scale = 1.0
			Engine.time_scale = 1.0

	if trauma > 0.0:
		trauma = maxf(0.0, trauma - real_dt * 3.6)

	if mode == "playing":
		if combo > 0:
			combo_timer -= delta
			if combo_timer <= 0.0:
				combo = 0
				_overdrive_cooldown_combo = 0
				combo_changed.emit(0, 0.0)
			else:
				combo_changed.emit(combo, combo_timer)
		if overdrive_active:
			overdrive_timer -= delta
			if overdrive_timer <= 0.0:
				overdrive_timer = 0.0
				overdrive_active = false
				overdrive_changed.emit(false, 0.0, OVERDRIVE_DURATION)
			else:
				overdrive_changed.emit(true, overdrive_timer, OVERDRIVE_DURATION)

		if storm_haste_timer > 0.0:
			storm_haste_timer = maxf(0.0, storm_haste_timer - delta)

		# Focus Bullet-Time state & energy
		var prev_bt := bullet_time_active
		if bullet_time_requested:
			if bullet_time_active:
				if chrono_energy <= 0.0:
					bullet_time_active = false
			elif chrono_energy >= CHRONO_MIN_ACTIVATE:
				bullet_time_active = true
		else:
			bullet_time_active = false

		if bullet_time_active != prev_bt:
			bullet_time_toggled.emit(bullet_time_active)

		if bullet_time_active:
			chrono_energy = maxf(0.0, chrono_energy - CHRONO_DRAIN_PER_SEC * real_dt)
			if chrono_energy <= 0.0:
				bullet_time_active = false
				bullet_time_toggled.emit(false)
		else:
			chrono_energy = minf(CHRONO_MAX, chrono_energy + CHRONO_REGEN_PER_SEC * real_dt)
		chrono_changed.emit(chrono_energy, CHRONO_MAX, bullet_time_active)

		var target_ws := BULLET_TIME_WORLD_SCALE if bullet_time_active else 1.0
		world_time_scale = lerpf(world_time_scale, target_ws, clampf(real_dt * 12.0, 0.0, 1.0))
	else:
		if bullet_time_active:
			bullet_time_active = false
			bullet_time_toggled.emit(false)
		world_time_scale = 1.0


func reset_run() -> void:
	score = 0
	level = 1
	kills = 0
	graze_count = 0
	bomb_charge = 0
	combo = 0
	max_combo = 0
	combo_timer = 0.0
	overdrive_timer = 0.0
	overdrive_active = false
	_overdrive_cooldown_combo = 0

	fire_rate_mult = 1.0
	dash_cd_mult = 1.0
	magnet_mult = 1.0
	max_shield_bonus = 0
	wingman_unlocked = true
	wingman_overclock_level = 0
	wingman_formation = "blade"
	chain_lightning_level = 0
	bullet_element = "none"
	sub_element = "none"
	element_levels = {"wind": 0, "fire": 0, "lightning": 0}
	crit_chance = BASE_CRIT_CHANCE
	crit_damage = BASE_CRIT_DAMAGE
	current_weather = "solar_wind"
	parry_radius_bonus = 0.0
	parry_overdrive_level = 0
	parry_count = 0
	reaction_count = 0
	storm_haste_timer = 0.0
	risk_contract_active = false
	last_stand_active = false
	last_stand_kills = 0
	chrono_energy = 50.0

	bullet_time_requested = false
	bullet_time_active = false
	world_time_scale = 1.0

	trauma = 0.0
	hit_stop_timer = 0.0
	slowmo_timer = 0.0
	slowmo_scale = 1.0
	Engine.time_scale = 1.0
	mode = "playing"
	get_tree().paused = false
	game_mode_changed.emit(mode)
	score_changed.emit(score, best)
	level_changed.emit(level)
	bomb_charge_changed.emit(bomb_charge, BOMB_REQUIRED_KILLS)
	combo_changed.emit(0, 0.0)
	overdrive_changed.emit(false, 0.0, OVERDRIVE_DURATION)
	element_changed.emit(bullet_element, get_active_element_level())
	sub_element_changed.emit(sub_element, get_sub_element_level())
	formation_changed.emit(wingman_formation)
	crit_changed.emit(crit_chance, crit_damage)
	weather_changed.emit(current_weather)
	chrono_changed.emit(chrono_energy, CHRONO_MAX, false)
	risk_contract_changed.emit(risk_contract_active)
	last_stand_changed.emit(last_stand_active, last_stand_kills, LAST_STAND_SHIELD_KILLS)
	boss_hp_changed.emit(0, 1, false)
	boss_warning_triggered.emit(false)


func set_mode(new_mode: String) -> void:
	mode = new_mode
	get_tree().paused = (mode == "paused" or mode == "upgrade")
	game_mode_changed.emit(mode)


func add_score(base_points: int, add_kill: bool = true) -> int:
	if add_kill:
		kills += 1
		combo += 1
		max_combo = maxi(max_combo, combo)
		combo_timer = COMBO_DURATION
		combo_changed.emit(combo, combo_timer)
		if bomb_charge < BOMB_REQUIRED_KILLS:
			bomb_charge = mini(BOMB_REQUIRED_KILLS, bomb_charge + 1)
			bomb_charge_changed.emit(bomb_charge, BOMB_REQUIRED_KILLS)
		if combo >= OVERDRIVE_COMBO_REQ and combo >= _overdrive_cooldown_combo + OVERDRIVE_COMBO_REQ:
			_overdrive_cooldown_combo = combo
			activate_overdrive()
		if last_stand_active:
			last_stand_kills += 1
			if last_stand_kills >= LAST_STAND_SHIELD_KILLS:
				last_stand_kills = 0
				shield_recovery_earned.emit()
			last_stand_changed.emit(true, last_stand_kills, LAST_STAND_SHIELD_KILLS)

	var mult := 1.0 + minf(2.5, float(maxi(0, combo - 1)) * 0.1)
	if overdrive_active:
		mult *= 1.25
	if risk_contract_active:
		mult *= 1.50
	var gained := int(round(float(base_points) * mult))
	score += gained
	if score > best:
		best = score
		save_best()
	score_changed.emit(score, best)

	var new_level := 1 + kills / 18
	if new_level > level:
		level = new_level
		level_changed.emit(level)
	return gained


func add_graze() -> int:
	graze_count += 1
	if combo > 0:
		combo_timer = minf(COMBO_DURATION, combo_timer + 0.65)
		combo_changed.emit(combo, combo_timer)
	var pts := int(round(15.0 * magnet_mult))
	score += pts
	if score > best:
		best = score
		save_best()
	score_changed.emit(score, best)
	if graze_count % 3 == 0 and bomb_charge < BOMB_REQUIRED_KILLS:
		bomb_charge = mini(BOMB_REQUIRED_KILLS, bomb_charge + 1)
		bomb_charge_changed.emit(bomb_charge, BOMB_REQUIRED_KILLS)
	add_chrono(12.0)
	graze_triggered.emit(graze_count)
	return pts


func add_chrono(amount: float) -> void:
	chrono_energy = clampf(chrono_energy + amount, 0.0, CHRONO_MAX)
	chrono_changed.emit(chrono_energy, CHRONO_MAX, bullet_time_active)


func set_bullet_time_requested(wants_bt: bool) -> void:
	bullet_time_requested = wants_bt


func register_parry(bullet_count: int) -> int:
	if bullet_count <= 0:
		return 0
	var prev_total := parry_count
	parry_count += bullet_count
	# Refresh and boost combo (up to +3 per parry burst)
	var combo_add := mini(3, bullet_count)
	combo += combo_add
	max_combo = maxi(max_combo, combo)
	combo_timer = COMBO_DURATION
	combo_changed.emit(combo, combo_timer)
	if combo >= OVERDRIVE_COMBO_REQ and combo >= _overdrive_cooldown_combo + OVERDRIVE_COMBO_REQ:
		_overdrive_cooldown_combo = combo
		activate_overdrive()
	# +1 bomb charge per 2 parried bullets
	var bomb_gain := (parry_count / 2) - (prev_total / 2)
	if bomb_gain > 0 and bomb_charge < BOMB_REQUIRED_KILLS:
		bomb_charge = mini(BOMB_REQUIRED_KILLS, bomb_charge + bomb_gain)
		bomb_charge_changed.emit(bomb_charge, BOMB_REQUIRED_KILLS)
	add_chrono(16.0 * float(bullet_count))
	return add_score(25 * bullet_count, false)


func activate_overdrive() -> void:
	overdrive_active = true
	overdrive_timer = OVERDRIVE_DURATION
	overdrive_changed.emit(true, overdrive_timer, OVERDRIVE_DURATION)
	trigger_screen_flash(0.32, Color(0.25, 0.92, 1.0))


func get_active_element_level() -> int:
	if bullet_element == "none":
		return 0
	return int(element_levels.get(bullet_element, 0))


func get_sub_element_level() -> int:
	if sub_element == "none":
		return 0
	return int(element_levels.get(sub_element, 0))


func has_element_equipped(elem: String) -> bool:
	return bullet_element == elem or sub_element == elem


func apply_element_upgrade(elem: String) -> void:
	var next_lvl := int(element_levels.get(elem, 0)) + 1
	element_levels[elem] = next_lvl
	if bullet_element == "none" or bullet_element == elem:
		bullet_element = elem
	elif sub_element == "none" or sub_element == elem:
		sub_element = elem
	else:
		# Both slots full and picked the 3rd element -> swap into sub slot while preserving history level
		sub_element = elem
	var l_lvl := int(element_levels.get("lightning", 0)) if has_element_equipped("lightning") else 0
	chain_lightning_level = l_lvl
	element_changed.emit(bullet_element, get_active_element_level())
	sub_element_changed.emit(sub_element, get_sub_element_level())


func cycle_formation() -> String:
	match wingman_formation:
		"blade":
			wingman_formation = "orbit"
		"orbit":
			wingman_formation = "drone"
		_:
			wingman_formation = "blade"
	formation_changed.emit(wingman_formation)
	return wingman_formation


func set_risk_contract(active: bool) -> void:
	if risk_contract_active != active:
		risk_contract_active = active
		risk_contract_changed.emit(active)


func update_last_stand(cur_hp: int) -> void:
	var should_active := (cur_hp == 1 and mode == "playing")
	if should_active != last_stand_active:
		last_stand_active = should_active
		if not should_active:
			last_stand_kills = 0
		last_stand_changed.emit(last_stand_active, last_stand_kills, LAST_STAND_SHIELD_KILLS)


func get_storm_haste_mult() -> float:
	return 1.25 if storm_haste_timer > 0.0 else 1.0


func add_crit_chance(amount: float) -> void:
	crit_chance = clampf(crit_chance + amount, 0.0, MAX_CRIT_CHANCE)
	crit_changed.emit(crit_chance, crit_damage)


func add_crit_damage(amount: float) -> void:
	crit_damage = clampf(crit_damage + amount, BASE_CRIT_DAMAGE, MAX_CRIT_DAMAGE)
	crit_changed.emit(crit_chance, crit_damage)


func apply_boss_clear_crit_bonus() -> void:
	crit_chance = clampf(crit_chance + 0.05, 0.0, MAX_CRIT_CHANCE)
	crit_damage = clampf(crit_damage + 0.15, BASE_CRIT_DAMAGE, MAX_CRIT_DAMAGE)
	crit_changed.emit(crit_chance, crit_damage)


func set_weather(w: String) -> void:
	if w != current_weather:
		current_weather = w
		weather_changed.emit(w)


func roll_crit_damage(base_dmg: int) -> Dictionary:
	var bonus_crit := 0.0
	if current_weather == "solar_wind":
		bonus_crit += 0.05
	if risk_contract_active:
		bonus_crit += 0.12
	if last_stand_active:
		bonus_crit += 0.15
	var eff_chance := minf(0.85, crit_chance + bonus_crit)
	if randf() >= eff_chance:
		return {"is_crit": false, "dmg": base_dmg}
	var scaled := float(base_dmg) * crit_damage
	var whole := int(floor(scaled))
	var extra := 1 if randf() < (scaled - float(whole)) else 0
	var final_dmg := maxi(base_dmg + 1, whole + extra)
	return {"is_crit": true, "dmg": final_dmg}


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


func trigger_hit_stop(duration: float) -> void:
	if duration > hit_stop_timer:
		hit_stop_timer = duration
		Engine.time_scale = 0.05


func trigger_slowmo(scale: float, duration: float) -> void:
	slowmo_scale = scale
	slowmo_timer = maxf(slowmo_timer, duration)
	if hit_stop_timer <= 0.0:
		Engine.time_scale = scale


func trigger_screen_flash(alpha: float, color: Color = Color.WHITE) -> void:
	hit_flash_screen.emit(alpha, color)


func save_best() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "best_score", best)
	cfg.save(SAVE_PATH)


func load_best() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best = int(cfg.get_value("stats", "best_score", 0))
