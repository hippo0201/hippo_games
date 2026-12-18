extends Node2D

const VIEW_W := 640.0
const VIEW_H := 960.0

const AURORA_SHADER := preload("res://shaders/aurora_weather.gdshader")

const SECTOR_TINTS := [
	Color(0.86, 0.92, 1.0),   # Lv 1: Deep indigo starlight
	Color(0.74, 0.96, 0.90),  # Lv 2: Emerald aurora sector
	Color(0.92, 0.78, 1.0),   # Lv 3: Violet nebula rift
	Color(0.98, 0.84, 0.72),  # Lv 4: Solar amber corridor
]

const BOSS_TINT := Color(1.0, 0.54, 0.62)

const PLANET_TEXTURES := [
	preload("res://assets/sprites/planet_ringed.png"),
	preload("res://assets/sprites/planet_emerald.png"),
	preload("res://assets/sprites/planet_violet.png"),
	preload("res://assets/sprites/planet_lava.png"),
]

const WEATHER_ORDER := ["solar_wind", "aurora", "ion_storm", "ember_storm"]

var _stars: Array[Dictionary] = []
var _planet: Dictionary = {}
var _wind_streaks: Array[Dictionary] = []
var _embers: Array[Dictionary] = []
var _lightning_bolts: Array[PackedVector2Array] = []

var _aurora_rect: ColorRect = null
var _aurora_mat: ShaderMaterial = null
var _aurora_intensity: float = 0.0
var _wind_alpha: float = 1.0
var _ember_alpha: float = 0.0
var _lightning_timer: float = 2.0
var _lightning_flash: float = 0.0

var sway_x: float = 0.0
var warp_factor: float = 0.0
var current_tint: Color = SECTOR_TINTS[0]
var time_acc: float = 0.0


func _ready() -> void:
	_setup_aurora()
	_init_stars()
	_init_weather_particles()
	_spawn_planet(true)


func _setup_aurora() -> void:
	_aurora_rect = ColorRect.new()
	_aurora_rect.size = Vector2(VIEW_W, VIEW_H)
	_aurora_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aurora_mat = ShaderMaterial.new()
	_aurora_mat.shader = AURORA_SHADER
	_aurora_mat.set_shader_parameter("intensity", 0.0)
	_aurora_rect.material = _aurora_mat
	add_child(_aurora_rect)


func _init_stars() -> void:
	_stars.clear()
	var layers := [
		{"count": 56, "v_min": 18.0, "v_max": 36.0, "r_min": 0.7, "r_max": 1.1, "a_min": 0.22, "a_max": 0.48, "col": Color(0.58, 0.78, 1.0)},
		{"count": 44, "v_min": 48.0, "v_max": 82.0, "r_min": 1.0, "r_max": 1.5, "a_min": 0.42, "a_max": 0.74, "col": Color(0.82, 0.92, 1.0)},
		{"count": 24, "v_min": 96.0, "v_max": 152.0, "r_min": 1.4, "r_max": 2.1, "a_min": 0.62, "a_max": 0.96, "col": Color(0.96, 0.98, 1.0)},
	]
	for idx in layers.size():
		var l: Dictionary = layers[idx]
		for i in int(l["count"]):
			_stars.append({
				"x": randf_range(0.0, VIEW_W),
				"y": randf_range(0.0, VIEW_H),
				"speed": randf_range(float(l["v_min"]), float(l["v_max"])),
				"radius": randf_range(float(l["r_min"]), float(l["r_max"])),
				"alpha": randf_range(float(l["a_min"]), float(l["a_max"])),
				"phase": randf_range(0.0, TAU),
				"layer": idx,
				"col": l["col"],
			})


func _init_weather_particles() -> void:
	_wind_streaks.clear()
	for i in 26:
		_wind_streaks.append({
			"x": randf_range(0.0, VIEW_W),
			"y": randf_range(0.0, VIEW_H),
			"speed": randf_range(260.0, 420.0),
			"len": randf_range(24.0, 48.0),
			"alpha": randf_range(0.14, 0.34),
			"gold": randf() < 0.35,
		})
	_embers.clear()
	for i in 32:
		_embers.append({
			"x": randf_range(0.0, VIEW_W),
			"y": randf_range(0.0, VIEW_H),
			"vy": randf_range(-55.0, -110.0),
			"vx": randf_range(-24.0, 24.0),
			"r": randf_range(1.2, 2.5),
			"phase": randf_range(0.0, TAU),
			"alpha": randf_range(0.35, 0.78),
		})


func _spawn_planet(initial: bool = false, prefer_boss: bool = false) -> void:
	var on_left := randf() < 0.5
	var tex_idx := 3 if prefer_boss else ((maxi(1, GameState.level) - 1) % PLANET_TEXTURES.size())
	var sc := randf_range(0.52, 0.72) if tex_idx == 0 else randf_range(0.42, 0.58)
	_planet = {
		"active": true,
		"cooldown": 0.0,
		"tex_idx": tex_idx,
		"scale": sc,
		"x": randf_range(65.0, 140.0) if on_left else randf_range(VIEW_W - 140.0, VIEW_W - 65.0),
		"y": randf_range(140.0, 300.0) if initial else -180.0,
		"vy": randf_range(15.0, 22.0),
		"rot": randf_range(-0.18, 0.18),
		"rot_speed": randf_range(-0.025, 0.025),
		"alpha": 0.72,
	}


func _spawn_distant_lightning() -> void:
	_lightning_bolts.clear()
	var x := randf_range(60.0, VIEW_W - 60.0)
	var y := randf_range(10.0, 90.0)
	var main_pts := PackedVector2Array([Vector2(x, y)])
	var steps := randi_range(6, 9)
	for i in steps:
		x += randf_range(-34.0, 34.0)
		y += randf_range(42.0, 74.0)
		main_pts.append(Vector2(x, y))
		if i >= 1 and i <= 4 and randf() < 0.55:
			var bx := x
			var by := y
			var branch := PackedVector2Array([Vector2(bx, by)])
			var b_dir := -1.0 if randf() < 0.5 else 1.0
			for j in 3:
				bx += b_dir * randf_range(16.0, 38.0)
				by += randf_range(26.0, 48.0)
				branch.append(Vector2(bx, by))
			_lightning_bolts.append(branch)
	_lightning_bolts.append(main_pts)
	_lightning_flash = 0.24


func update_backdrop(delta: float, player_norm_x: float, is_boss_mood: bool, bg_sprite: Sprite2D) -> void:
	time_acc += delta
	var active_mult := 1.0 if GameState.mode == "playing" else 0.35

	sway_x = lerpf(sway_x, -player_norm_x * 16.0, clampf(delta * 4.5, 0.0, 1.0))
	var target_warp := 1.0 if (GameState.overdrive_active and GameState.mode == "playing") else 0.0
	warp_factor = lerpf(warp_factor, target_warp, clampf(delta * 3.8, 0.0, 1.0))

	var sector_idx := (maxi(1, GameState.level) - 1) % SECTOR_TINTS.size()
	var target_weather: String = "ember_storm" if is_boss_mood else WEATHER_ORDER[sector_idx]
	GameState.set_weather(target_weather)

	var target_tint: Color = BOSS_TINT if is_boss_mood else SECTOR_TINTS[sector_idx]
	current_tint = current_tint.lerp(target_tint, clampf(delta * 1.8, 0.0, 1.0))

	if bg_sprite:
		bg_sprite.modulate = current_tint
		bg_sprite.position = Vector2(-22.0 + sway_x * 0.7, -26.0)

	# Weather transitions
	_aurora_intensity = lerpf(_aurora_intensity, 1.0 if target_weather == "aurora" else 0.0, clampf(delta * 2.0, 0.0, 1.0))
	if _aurora_mat:
		_aurora_mat.set_shader_parameter("intensity", _aurora_intensity)

	_wind_alpha = lerpf(_wind_alpha, 1.0 if target_weather == "solar_wind" else 0.0, clampf(delta * 2.2, 0.0, 1.0))
	_ember_alpha = lerpf(_ember_alpha, 1.0 if target_weather == "ember_storm" else 0.0, clampf(delta * 2.2, 0.0, 1.0))

	if _wind_alpha > 0.02:
		for w in _wind_streaks:
			var spd := float(w["speed"]) * (0.4 + 0.6 * active_mult)
			w["x"] = float(w["x"]) - spd * 0.22 * delta
			w["y"] = float(w["y"]) + spd * delta
			if float(w["y"]) > VIEW_H + 50.0 or float(w["x"]) < -40.0:
				w["y"] = -randf_range(20.0, 80.0)
				w["x"] = randf_range(20.0, VIEW_W + 80.0)

	if _ember_alpha > 0.02:
		for e in _embers:
			e["y"] = float(e["y"]) + float(e["vy"]) * active_mult * delta
			e["x"] = float(e["x"]) + (float(e["vx"]) + sin(time_acc * 2.5 + float(e["phase"])) * 18.0) * active_mult * delta
			if float(e["y"]) < -20.0:
				e["y"] = VIEW_H + randf_range(10.0, 40.0)
				e["x"] = randf_range(0.0, VIEW_W)

	if _lightning_flash > 0.0:
		_lightning_flash = maxf(0.0, _lightning_flash - delta * 1.1)
	if target_weather == "ion_storm" and GameState.mode == "playing":
		_lightning_timer -= delta
		if _lightning_timer <= 0.0:
			_spawn_distant_lightning()
			_lightning_timer = randf_range(2.2, 4.6)

	var speed_mult := active_mult * (1.0 + warp_factor * 2.4)
	for s in _stars:
		s["y"] = float(s["y"]) + float(s["speed"]) * speed_mult * delta
		if float(s["y"]) > VIEW_H + 24.0:
			s["y"] = -20.0
			s["x"] = randf_range(0.0, VIEW_W)

	if _planet.get("active", false):
		_planet["y"] = float(_planet["y"]) + float(_planet["vy"]) * active_mult * delta
		_planet["rot"] = float(_planet["rot"]) + float(_planet["rot_speed"]) * active_mult * delta
		if float(_planet["y"]) > VIEW_H + 190.0:
			_planet["active"] = false
			_planet["cooldown"] = randf_range(8.0, 14.0)
	else:
		_planet["cooldown"] = float(_planet.get("cooldown", 8.0)) - delta * active_mult
		if float(_planet["cooldown"]) <= 0.0:
			_spawn_planet(false, is_boss_mood)

	queue_redraw()


func _draw() -> void:
	# 1. Distant Flow planet sprite
	if _planet.get("active", false):
		var px := float(_planet["x"]) + sway_x * 0.45
		var py := float(_planet["y"])
		var ppos := Vector2(px, py)
		var sc := float(_planet["scale"])
		var tex: Texture2D = PLANET_TEXTURES[int(_planet["tex_idx"]) % PLANET_TEXTURES.size()]
		draw_set_transform(ppos, float(_planet["rot"]), Vector2(sc, sc))
		draw_texture(tex, -tex.get_size() * 0.5, Color(1.0, 1.0, 1.0, float(_planet["alpha"])))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. Three-layer parallax stars & Overdrive warp streaks
	for s in _stars:
		var layer := int(s["layer"])
		var parallax := 0.25 if layer == 0 else (0.6 if layer == 1 else 1.0)
		var sx := wrapf(float(s["x"]) + sway_x * parallax, 0.0, VIEW_W)
		var sy := float(s["y"])
		var twinkle := 0.78 + 0.22 * sin(time_acc * (2.2 + float(layer)) + float(s["phase"]))
		var col: Color = s["col"]
		var a := float(s["alpha"]) * twinkle
		var draw_col := Color(col.r, col.g, col.b, a)
		var r := float(s["radius"])

		if warp_factor > 0.05 and layer >= 1:
			var streak := warp_factor * float(s["speed"]) * 0.16
			draw_line(Vector2(sx, sy - streak), Vector2(sx, sy), Color(0.55, 0.92, 1.0, a * 0.9), r * 1.25, true)
		else:
			draw_circle(Vector2(sx, sy), r, draw_col)
			if layer == 2 and twinkle > 0.92:
				draw_line(Vector2(sx - r * 2.2, sy), Vector2(sx + r * 2.2, sy), Color(col.r, col.g, col.b, a * 0.45), 1.0)
				draw_line(Vector2(sx, sy - r * 2.2), Vector2(sx, sy + r * 2.2), Color(col.r, col.g, col.b, a * 0.45), 1.0)

	# 3. Weather: Solar Wind fine streaks
	if _wind_alpha > 0.02:
		for w in _wind_streaks:
			var p := Vector2(float(w["x"]) + sway_x * 0.7, float(w["y"]))
			var l := float(w["len"])
			var wa := float(w["alpha"]) * _wind_alpha
			var wcol := Color(1.0, 0.88, 0.55, wa) if bool(w["gold"]) else Color(0.42, 0.9, 1.0, wa)
			draw_line(p, p + Vector2(l * 0.22, -l), wcol, 1.1, true)

	# 4. Weather: Ion Storm distant forked lightning
	if _lightning_flash > 0.01:
		draw_rect(Rect2(0.0, 0.0, VIEW_W, VIEW_H), Color(0.52, 0.68, 1.0, _lightning_flash * 0.26))
		var bolt_a := clampf(_lightning_flash / 0.24, 0.0, 1.0)
		for pts in _lightning_bolts:
			draw_polyline(pts, Color(0.45, 0.65, 1.0, bolt_a * 0.45), 4.5, true)
			draw_polyline(pts, Color(0.88, 0.96, 1.0, bolt_a * 0.92), 1.6, true)

	# 5. Weather: Ember Storm glowing embers
	if _ember_alpha > 0.02:
		for e in _embers:
			var ex := wrapf(float(e["x"]) + sway_x * 0.8, 0.0, VIEW_W)
			var ey := float(e["y"])
			var ea := float(e["alpha"]) * _ember_alpha * (0.65 + 0.35 * sin(time_acc * 6.0 + float(e["phase"])))
			var er := float(e["r"])
			draw_line(Vector2(ex, ey), Vector2(ex + 2.5, ey + er * 3.8), Color(1.0, 0.42, 0.14, ea * 0.65), er * 0.9, true)
			draw_circle(Vector2(ex, ey), er, Color(1.0, 0.82, 0.38, ea))
