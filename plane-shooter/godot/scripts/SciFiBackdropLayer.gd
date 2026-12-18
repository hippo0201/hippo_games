class_name SciFiBackdropLayer
extends Control

const UI_BACKDROP_SHADER := preload("res://shaders/ui_backdrop.gdshader")
const HERO_SHIP_TEX := preload("res://assets/sprites/player_ship.png")
const WINGMAN_TEX := preload("res://assets/sprites/wingman_drone.png")

# Modes: "title" | "pause" | "over"
var visual_mode: String = "title"
var best_score: int = 0
var over_stats: Array[Dictionary] = []
var _time: float = 0.0
var _shader_rect: ColorRect = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_setup_shader_bg()
	configure_mode(visual_mode)


func _setup_shader_bg() -> void:
	_shader_rect = ColorRect.new()
	_shader_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shader_rect.z_index = -1
	var mat := ShaderMaterial.new()
	mat.shader = UI_BACKDROP_SHADER
	_shader_rect.material = mat
	add_child(_shader_rect)
	_shader_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func configure_mode(m: String) -> void:
	visual_mode = m
	if _shader_rect and _shader_rect.material is ShaderMaterial:
		var mat := _shader_rect.material as ShaderMaterial
		if m == "title":
			mat.set_shader_parameter("tint_color", Color(0.01, 0.025, 0.07, 0.34))
			mat.set_shader_parameter("glow_color", Color(0.24, 0.88, 1.0, 0.22))
			mat.set_shader_parameter("vignette_strength", 0.72)
			mat.set_shader_parameter("grid_alpha", 0.025)
		elif m == "pause":
			mat.set_shader_parameter("tint_color", Color(0.01, 0.025, 0.07, 0.82))
			mat.set_shader_parameter("glow_color", Color(0.28, 0.86, 1.0, 0.16))
			mat.set_shader_parameter("vignette_strength", 0.80)
			mat.set_shader_parameter("grid_alpha", 0.04)
		else:
			mat.set_shader_parameter("tint_color", Color(0.03, 0.012, 0.04, 0.86))
			mat.set_shader_parameter("glow_color", Color(1.0, 0.26, 0.42, 0.18))
			mat.set_shader_parameter("vignette_strength", 0.85)
			mat.set_shader_parameter("grid_alpha", 0.035)
	queue_redraw()


func _process(delta: float) -> void:
	if visible:
		_time += delta
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var cx := w * 0.5
	var bfont := SciFiUI.get_bold_font()
	var mfont := SciFiUI.get_ui_font()

	if visual_mode == "title":
		_draw_title_screen(w, h, cx, bfont, mfont)
	elif visual_mode == "pause":
		_draw_pause_screen(w, h, cx, bfont, mfont)
	elif visual_mode == "over":
		_draw_over_screen(w, h, cx, bfont, mfont)


func _draw_title_screen(w: float, h: float, cx: float, bfont: Font, mfont: Font) -> void:
	# 1. Top sleek telemetry rail
	draw_line(Vector2(28.0, 36.0), Vector2(w - 28.0, 36.0), Color(0.32, 0.86, 1.0, 0.22), 1.0)
	SciFiUI.draw_glow_text(self, bfont, Vector2(30.0, 27.0), "STARFIGHTER // ZERO", HORIZONTAL_ALIGNMENT_LEFT, 220.0, 10, Color(0.52, 0.86, 1.0, 0.78))
	var best_txt := "HIGH RECORD  %d" % best_score if best_score > 0 else "SYSTEM // ONLINE"
	SciFiUI.draw_glow_text(self, bfont, Vector2(w - 230.0, 27.0), best_txt, HORIZONTAL_ALIGNMENT_RIGHT, 200.0, 10, Color(1.0, 0.88, 0.42, 0.88))

	# 2. Upper Hero Title Typography (Bold CJK + multi-layer cyan/white glow + laser underline)
	var ty := 178.0
	SciFiUI.draw_glow_text(self, bfont, Vector2(0.0, ty - 54.0), "HYPER-SPACE INTERCEPTOR", HORIZONTAL_ALIGNMENT_CENTER, w, 11, Color(0.42, 0.94, 1.0, 0.88))
	# Deep bloom layer
	draw_string(bfont, Vector2(0.0, ty + 3.0), "星 际 战 机", HORIZONTAL_ALIGNMENT_CENTER, w, 56, Color(0.08, 0.65, 1.0, 0.36))
	SciFiUI.draw_glow_text(self, bfont, Vector2(0.0, ty), "星 际 战 机", HORIZONTAL_ALIGNMENT_CENTER, w, 56, Color(0.98, 0.99, 1.0, 1.0), Color(0.24, 0.88, 1.0, 0.30))

	# Twin laser wing dividers + center diamond
	draw_line(Vector2(cx - 184.0, ty + 20.0), Vector2(cx - 22.0, ty + 20.0), Color(0.35, 0.92, 1.0, 0.72), 1.6, true)
	draw_line(Vector2(cx + 22.0, ty + 20.0), Vector2(cx + 184.0, ty + 20.0), Color(0.35, 0.92, 1.0, 0.72), 1.6, true)
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx, ty + 14.0), Vector2(cx + 7.0, ty + 20.0), Vector2(cx, ty + 26.0), Vector2(cx - 7.0, ty + 20.0)
	]), Color(0.50, 0.98, 1.0, 0.95))
	SciFiUI.draw_glow_text(self, mfont, Vector2(0.0, ty + 46.0), "相位弹反  ·  双元素共鸣  ·  三阵型僚机  ·  时缓轨炮", HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color(0.78, 0.90, 1.0, 0.88))

	# 3. Center Floating Hero Fighter + Twin Wingmen Holographic Showcase!
	var ship_c := Vector2(cx, h * 0.50 + sin(_time * 2.1) * 9.0)
	# Rotating orbital pedestal rings behind hero ship
	draw_arc(ship_c, 134.0, _time * 0.32, _time * 0.32 + PI * 1.35, 56, Color(0.32, 0.88, 1.0, 0.22), 1.5, true)
	draw_arc(ship_c, 114.0, -_time * 0.48, -_time * 0.48 + PI * 1.15, 48, Color(0.35, 0.98, 0.84, 0.18), 1.2, true)
	draw_arc(ship_c, 88.0, _time * 0.70, _time * 0.70 + PI * 0.85, 36, Color(1.0, 0.88, 0.42, 0.16), 1.1, true)
	# Subtle radial engine aura behind fighter
	var aura_p := 0.85 + 0.15 * sin(_time * 4.5)
	draw_circle(ship_c + Vector2(0.0, 48.0), 46.0 * aura_p, Color(0.20, 0.82, 1.0, 0.12))
	draw_circle(ship_c + Vector2(0.0, 52.0), 22.0 * aura_p, Color(0.55, 0.96, 1.0, 0.20))

	# Twin escort wingmen
	var wm_sz := Vector2(68.0, 68.0)
	var wm_bob := sin(_time * 2.6 + 1.2) * 6.0
	for sx in [-1.0, 1.0]:
		var wp := ship_c + Vector2(sx * 102.0, 26.0 + wm_bob)
		draw_texture_rect(WINGMAN_TEX, Rect2(wp - wm_sz * 0.5, wm_sz), false, Color(0.92, 0.98, 1.0, 0.92))

	# Centerpiece Hero Fighter
	var hero_sz := Vector2(168.0, 168.0)
	draw_texture_rect(HERO_SHIP_TEX, Rect2(ship_c - hero_sz * 0.5, hero_sz), false, Color.WHITE)

	# 4. Sleek translucent keycap strip at bottom
	var strip_y := h - 66.0
	draw_line(Vector2(42.0, strip_y - 16.0), Vector2(w - 42.0, strip_y - 16.0), Color(0.32, 0.84, 1.0, 0.22), 1.0)
	var hints := [
		["WASD / 鼠标", "移动"],
		["SPACE / 右键", "弹反"],
		["SHIFT", "时缓轨炮"],
		["Q", "切阵型"],
		["B", "核爆"],
	]
	var total_w := w - 64.0
	var col_w := total_w / float(hints.size())
	for i in hints.size():
		var hx := 32.0 + float(i) * col_w
		var kr := Rect2(hx + 6.0, strip_y - 4.0, col_w - 12.0, 19.0)
		SciFiUI.draw_chamfer_box(self, kr, 4.0, Color(0.04, 0.10, 0.22, 0.62), Color(0.35, 0.86, 1.0, 0.42), 1.0, true)
		SciFiUI.draw_glow_text(self, bfont, Vector2(kr.position.x, kr.position.y + 13.5), hints[i][0], HORIZONTAL_ALIGNMENT_CENTER, kr.size.x, 9, Color(0.84, 0.96, 1.0, 0.96))
		SciFiUI.draw_glow_text(self, mfont, Vector2(hx, strip_y + 30.0), hints[i][1], HORIZONTAL_ALIGNMENT_CENTER, col_w, 11, Color(0.70, 0.82, 0.96, 0.84))


func _draw_pause_screen(w: float, h: float, cx: float, bfont: Font, _mfont: Font) -> void:
	# Clean cinematic floating pause header (no cluttered corners!)
	var box := Rect2(cx - 196.0, h * 0.5 - 165.0, 392.0, 330.0)
	SciFiUI.draw_chamfer_box(self, box, 18.0, Color(0.02, 0.05, 0.12, 0.90), Color(0.35, 0.90, 1.0, 0.72), 1.8, true)
	draw_rect(Rect2(box.position.x + 22.0, box.position.y + 2.0, box.size.x - 44.0, 2.5), Color(0.38, 0.94, 1.0, 0.92), true)
	draw_line(Vector2(box.position.x + 32.0, box.position.y + 84.0), Vector2(box.end.x - 32.0, box.position.y + 84.0), Color(0.35, 0.88, 1.0, 0.26), 1.0)
	SciFiUI.draw_glow_text(self, bfont, Vector2(box.position.x, box.position.y + 34.0), "SYSTEM // STANDBY", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 10, Color(0.48, 0.90, 1.0, 0.82))
	SciFiUI.draw_glow_text(self, bfont, Vector2(box.position.x, box.position.y + 68.0), "战 术 暂 停", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 28, Color(0.97, 0.99, 1.0), Color(0.25, 0.86, 1.0, 0.26))


func _draw_over_screen(w: float, h: float, cx: float, bfont: Font, mfont: Font) -> void:
	var box := Rect2(cx - 228.0, h * 0.5 - 226.0, 456.0, 452.0)
	SciFiUI.draw_chamfer_box(self, box, 18.0, Color(0.03, 0.03, 0.10, 0.92), Color(1.0, 0.32, 0.46, 0.78), 1.8, true)

	draw_rect(Rect2(box.position.x + 22.0, box.position.y + 2.0, box.size.x - 44.0, 2.5), Color(1.0, 0.32, 0.46, 0.95), true)
	SciFiUI.draw_glow_text(self, bfont, Vector2(box.position.x, box.position.y + 34.0), "SIGNAL LOST // AFTER-ACTION REPORT", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 10, Color(1.0, 0.50, 0.60, 0.85))
	SciFiUI.draw_glow_text(self, bfont, Vector2(box.position.x, box.position.y + 68.0), "任 务 终 止", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 30, Color(1.0, 0.94, 0.95), Color(1.0, 0.26, 0.42, 0.32))
	draw_line(Vector2(box.position.x + 28.0, box.position.y + 84.0), Vector2(box.end.x - 28.0, box.position.y + 84.0), Color(1.0, 0.38, 0.50, 0.28), 1.0)

	# 2x3 high-contrast telemetry matrix
	var gx0 := box.position.x + 26.0
	var gy0 := box.position.y + 100.0
	var cw := 196.0
	var ch := 64.0
	var gap_x := 12.0
	var gap_y := 10.0
	for i in mini(6, over_stats.size()):
		var col_i := i % 2
		var row_i := i / 2
		var cr := Rect2(gx0 + float(col_i) * (cw + gap_x), gy0 + float(row_i) * (ch + gap_y), cw, ch)
		var item: Dictionary = over_stats[i]
		var ac: Color = item.get("accent", Color(0.38, 0.88, 1.0))
		SciFiUI.draw_chamfer_box(self, cr, 8.0, Color(0.04, 0.07, 0.16, 0.84), Color(ac.r, ac.g, ac.b, 0.38), 1.1, true)
		draw_rect(Rect2(cr.position.x, cr.position.y + 10.0, 2.8, cr.size.y - 20.0), ac, true)
		draw_string(mfont, Vector2(cr.position.x + 12.0, cr.position.y + 21.0), String(item.get("label", "")), HORIZONTAL_ALIGNMENT_LEFT, cr.size.x - 18.0, 10, Color(0.70, 0.80, 0.95, 0.85))
		SciFiUI.draw_glow_text(self, bfont, Vector2(cr.position.x + 12.0, cr.position.y + 49.0), String(item.get("value", "0")), HORIZONTAL_ALIGNMENT_LEFT, cr.size.x - 18.0, 22, ac, Color(ac.r, ac.g, ac.b, 0.22))
