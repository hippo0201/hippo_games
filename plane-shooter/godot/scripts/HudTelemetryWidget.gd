class_name HudTelemetryWidget
extends Control

var target_score: int = 0
var display_score: float = 0.0
var best_score: int = 0
var crit_pct: int = 3
var risk_active: bool = false
var weather_id: String = "solar_wind"
var weather_res: bool = false

var level_num: int = 1
var combo_count: int = 0
var combo_ratio: float = 0.0
var _combo_pop: float = 0.0

var banner_text: String = ""
var banner_col: Color = Color(0.35, 1.0, 0.90)

var _time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_score(s: int, b: int) -> void:
	target_score = s
	best_score = b
	if s == 0:
		display_score = 0.0
	queue_redraw()


func set_crit_and_risk(pct: int, risk: bool) -> void:
	crit_pct = pct
	risk_active = risk
	queue_redraw()


func set_weather(w_id: String, res: bool) -> void:
	weather_id = w_id
	weather_res = res
	queue_redraw()


func set_level(lvl: int) -> void:
	level_num = lvl
	queue_redraw()


func set_combo(c: int, ratio: float) -> void:
	if c > combo_count and c >= 2:
		_combo_pop = 1.0
	combo_count = c
	combo_ratio = clampf(ratio, 0.0, 1.0)
	queue_redraw()


func set_status_banner(txt: String, col: Color) -> void:
	banner_text = txt
	banner_col = col
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	var dirty := false
	if absf(display_score - float(target_score)) > 0.5:
		display_score = lerpf(display_score, float(target_score), clampf(delta * 14.0, 0.0, 1.0))
		if absf(display_score - float(target_score)) < 1.0:
			display_score = float(target_score)
		dirty = true
	if _combo_pop > 0.0:
		_combo_pop = maxf(0.0, _combo_pop - delta * 4.5)
		dirty = true
	if combo_count >= 2 or banner_text != "" or weather_res:
		dirty = true
	if dirty:
		queue_redraw()


func _format_score(val: int) -> String:
	var s := str(maxi(0, val))
	var out := ""
	var n := s.length()
	for i in n:
		if i > 0 and (n - i) % 3 == 0:
			out += ","
		out += s[i]
	return out


func _weather_meta() -> Dictionary:
	match weather_id:
		"aurora": return {"name": "极光幕 · 风共鸣" if weather_res else "极光幕 · 风系+", "col": Color(0.28, 0.98, 0.76)}
		"ion_storm": return {"name": "离子雷暴 · 雷共鸣" if weather_res else "离子雷暴 · 雷系+", "col": Color(0.45, 0.88, 1.0)}
		"ember_storm": return {"name": "余烬风暴 · 火共鸣" if weather_res else "余烬风暴 · 火系+", "col": Color(1.0, 0.50, 0.22)}
		_: return {"name": "太阳风 · 暴击+5%", "col": Color(1.0, 0.86, 0.36)}


func _draw() -> void:
	var w := size.x
	var bfont := SciFiUI.get_bold_font()
	var mfont := SciFiUI.get_ui_font()

	# Ultra-clean top gradient scrim (Frameless! Makes floating white/cyan HUD crisp without boxy panels)
	for s in 8:
		var t0 := float(s) / 8.0
		var y0 := t0 * 88.0
		var sh := 88.0 / 8.0 + 1.0
		var a := (1.0 - t0) * (1.0 - t0) * 0.48
		draw_rect(Rect2(0.0, y0, w, sh), Color(0.01, 0.02, 0.06, a), true)

	# 1. TOP-LEFT FRAMELESS TELEMETRY (Floating bold score + laser underline + weather)
	var x0 := 18.0
	var score_str := _format_score(int(round(display_score)))
	SciFiUI.draw_glow_text(self, bfont, Vector2(x0, 34.0), score_str, HORIZONTAL_ALIGNMENT_LEFT, 210.0, 26, Color(0.97, 0.99, 1.0), Color(0.22, 0.82, 1.0, 0.24))

	# Sleek cyan-to-transparent laser hairline under score
	draw_line(Vector2(x0, 41.0), Vector2(x0 + 132.0, 41.0), Color(0.35, 0.92, 1.0, 0.75), 1.6, true)
	draw_line(Vector2(x0 + 132.0, 41.0), Vector2(x0 + 188.0, 41.0), Color(0.35, 0.92, 1.0, 0.16), 1.0, true)

	var crit_col := Color(1.0, 0.58, 0.24) if risk_active else Color(1.0, 0.88, 0.42)
	SciFiUI.draw_glow_text(self, mfont, Vector2(x0, 56.0), "BEST %s" % _format_score(best_score), HORIZONTAL_ALIGNMENT_LEFT, 110.0, 10, Color(0.68, 0.80, 0.96, 0.85))
	SciFiUI.draw_glow_text(self, bfont, Vector2(x0 + 96.0, 56.0), "CRIT %d%%" % crit_pct, HORIZONTAL_ALIGNMENT_LEFT, 90.0, 10, crit_col)

	# Weather diamond indicator
	var wm := _weather_meta()
	var wc: Color = wm["col"]
	var dp := Vector2(x0 + 4.5, 70.0)
	var dr := 4.0 + (0.9 * sin(_time * 6.0) if weather_res else 0.0)
	draw_colored_polygon(PackedVector2Array([
		dp + Vector2(0, -dr), dp + Vector2(dr, 0), dp + Vector2(0, dr), dp + Vector2(-dr, 0)
	]), wc)
	SciFiUI.draw_glow_text(self, mfont, Vector2(x0 + 14.0, 74.0), String(wm["name"]), HORIZONTAL_ALIGNMENT_LEFT, 175.0, 10, wc)

	# 2. TOP-CENTER FLOATING STAGE INSIGNIA + DYNAMIC COMBO GAUGE
	var cx := w * 0.5
	draw_line(Vector2(cx - 56.0, 20.0), Vector2(cx - 34.0, 20.0), Color(0.35, 0.90, 1.0, 0.48), 1.2, true)
	draw_line(Vector2(cx + 34.0, 20.0), Vector2(cx + 56.0, 20.0), Color(0.35, 0.90, 1.0, 0.48), 1.2, true)
	SciFiUI.draw_glow_text(self, bfont, Vector2(cx - 42.0, 24.0), "STAGE %02d" % level_num, HORIZONTAL_ALIGNMENT_CENTER, 84.0, 11, Color(0.84, 0.96, 1.0, 0.94))

	if combo_count >= 2:
		var combo_col := Color(0.38, 0.96, 1.0)
		if combo_count >= 25:
			combo_col = Color(1.0, 0.36, 0.48)
		elif combo_count >= 12:
			combo_col = Color(1.0, 0.84, 0.26)
		var pop_sz := int(round(20.0 + _combo_pop * 7.0))
		SciFiUI.draw_glow_text(self, bfont, Vector2(cx - 70.0, 52.0), "%dx COMBO" % combo_count, HORIZONTAL_ALIGNMENT_CENTER, 140.0, pop_sz, combo_col, Color(combo_col.r, combo_col.g, combo_col.b, 0.28))
		var bar_r := Rect2(cx - 48.0, 58.0, 96.0, 4.0)
		SciFiUI.draw_slanted_bar(self, bar_r, 2.5, Color(0.06, 0.12, 0.24, 0.72))
		if combo_ratio > 0.01:
			SciFiUI.draw_slanted_bar(self, Rect2(bar_r.position, Vector2(bar_r.size.x * combo_ratio, bar_r.size.y)), 2.5, combo_col)

	# 3. OVERDRIVE / LAST STAND FLOATING STATUS PILL
	if banner_text != "":
		var br := Rect2(cx - 134.0, 76.0, 268.0, 22.0)
		var pulse := 0.80 + 0.20 * sin(_time * 8.0)
		var bc := Color(banner_col.r, banner_col.g, banner_col.b, pulse)
		SciFiUI.draw_chamfer_box(self, br, 6.0, Color(0.02, 0.05, 0.12, 0.72), bc, 1.2, true)
		SciFiUI.draw_glow_text(self, bfont, Vector2(br.position.x, br.position.y + 15.0), banner_text, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, 11, bc)
