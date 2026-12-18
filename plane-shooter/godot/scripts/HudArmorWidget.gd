class_name HudArmorWidget
extends Control

var hp: int = 3
var max_hp: int = 3
var shield: int = 0
var weapon_lvl: int = 1
var weapon_ratio: float = 0.0
var main_elem: String = "none"
var main_elem_lvl: int = 0
var sub_elem: String = "none"
var sub_elem_lvl: int = 0

var _time: float = 0.0
var _hit_flash: float = 0.0
var _shield_flash: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_vitals(new_hp: int, new_max: int) -> void:
	if new_hp < hp:
		_hit_flash = 1.0
	hp = new_hp
	max_hp = maxi(1, new_max)
	queue_redraw()


func set_shield(new_shield: int) -> void:
	if new_shield != shield:
		_shield_flash = 1.0
	shield = maxi(0, new_shield)
	queue_redraw()


func set_weapon(lvl: int, time_left: float, dur: float) -> void:
	weapon_lvl = lvl
	weapon_ratio = clampf(time_left / maxf(0.01, dur), 0.0, 1.0) if lvl > 1 else 0.0
	queue_redraw()


func set_elements(m_elem: String, m_lvl: int, s_elem: String, s_lvl: int) -> void:
	main_elem = m_elem
	main_elem_lvl = m_lvl
	sub_elem = s_elem
	sub_elem_lvl = s_lvl
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	var dirty := false
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 3.8)
		dirty = true
	if _shield_flash > 0.0:
		_shield_flash = maxf(0.0, _shield_flash - delta * 3.2)
		dirty = true
	if hp == 1 or shield > 0 or weapon_lvl > 1:
		dirty = true
	if dirty:
		queue_redraw()


func _elem_color(e: String) -> Color:
	match e:
		"wind": return Color(0.24, 0.96, 0.72)
		"fire": return Color(1.0, 0.56, 0.18)
		"lightning": return Color(0.45, 0.88, 1.0)
		_: return Color(0.55, 0.65, 0.82)


func _elem_name(e: String) -> String:
	match e:
		"wind": return "风"
		"fire": return "火"
		"lightning": return "雷"
		_: return ""


func _draw() -> void:
	var w := size.x
	var bfont := SciFiUI.get_bold_font()
	var mfont := SciFiUI.get_ui_font()
	var rx := w - 8.0

	# FRAMELESS TOP-RIGHT ARMOR & AEGIS (Zero clunky box!)
	var header_txt := "AEGIS x%d  //  ARMOR" % shield if shield > 0 else "HULL INTEGRITY"
	var header_col := Color(0.32, 0.98, 0.80, 0.92) if shield > 0 else Color(0.66, 0.80, 0.96, 0.76)
	SciFiUI.draw_glow_text(self, bfont, Vector2(rx - 170.0, 14.0), header_txt, HORIZONTAL_ALIGNMENT_RIGHT, 170.0, 9, header_col)

	# Right-aligned slanted glowing armor cells
	var cell_w := 36.0
	var cell_h := 12.0
	var gap := 6.0
	var bar_y := 21.0
	var total_w := float(max_hp) * cell_w + float(max_hp - 1) * gap
	var start_x := rx - total_w

	for i in max_hp:
		var r := Rect2(start_x + float(i) * (cell_w + gap), bar_y, cell_w, cell_h)
		if i < hp:
			var base_col := Color(0.98, 0.28, 0.44, 0.96)
			if hp == 1:
				var pulse := 0.70 + 0.30 * sin(_time * 10.0)
				base_col = Color(1.0, 0.20, 0.28, pulse)
			if _hit_flash > 0.0:
				base_col = base_col.lerp(Color.WHITE, _hit_flash * 0.75)
			# Soft outer neon glow
			SciFiUI.draw_slanted_bar(self, r.grow(1.8), 5.0, Color(base_col.r, base_col.g, base_col.b, 0.26))
			SciFiUI.draw_slanted_bar(self, r, 5.0, base_col)
			# Crisp top white specular strip
			SciFiUI.draw_slanted_bar(self, Rect2(r.position.x + 2.5, r.position.y + 1.0, r.size.x - 5.0, 2.5), 1.2, Color(1.0, 0.90, 0.94, 0.65))
		else:
			SciFiUI.draw_slanted_bar(self, r, 5.0, Color(0.06, 0.10, 0.18, 0.55))
			SciFiUI.draw_slanted_outline(self, r, 5.0, Color(0.45, 0.58, 0.78, 0.36), 1.0)

	# Floating hexagonal Aegis shield chips to the left of armor cells
	if shield > 0:
		var hex_y := bar_y + cell_h * 0.5
		var shown := mini(shield, 3)
		for s in shown:
			var hx := start_x - 14.0 - float(s) * 16.0
			var pulse := 0.85 + 0.15 * sin(_time * 5.0 + float(s))
			var sc := Color(0.24, 0.98, 0.80, pulse)
			if _shield_flash > 0.0:
				sc = sc.lerp(Color.WHITE, _shield_flash * 0.7)
			SciFiUI.draw_hex(self, Vector2(hx, hex_y), 7.2, Color(sc.r, sc.g, sc.b, 0.25), sc, 1.5)
			SciFiUI.draw_hex(self, Vector2(hx, hex_y), 3.0, sc, Color.TRANSPARENT, 0.0)

	# Sleek weapon overdrive hairline
	var wy := 40.0
	if weapon_lvl > 1:
		var ww := 138.0
		var wx := rx - ww
		draw_rect(Rect2(wx, wy, ww, 3.0), Color(0.06, 0.14, 0.26, 0.70), true)
		var fw := ww * weapon_ratio
		draw_rect(Rect2(rx - fw, wy, fw, 3.0), Color(0.35, 0.94, 1.0, 0.96), true)
		draw_rect(Rect2(rx - fw - 1.5, wy - 1.0, 3.0, 5.0), Color(0.96, 1.0, 1.0, 0.95), true)

	# Right-aligned Dual-Element Vector Cores
	var ey := 56.0
	if main_elem == "none" and sub_elem == "none":
		SciFiUI.draw_glow_text(self, mfont, Vector2(rx - 160.0, ey + 3.0), "核心待觉醒 · 击破先锋", HORIZONTAL_ALIGNMENT_RIGHT, 160.0, 10, Color(0.60, 0.74, 0.92, 0.62))
	else:
		var cur_x := rx
		if sub_elem != "none":
			var pair := [main_elem, sub_elem]
			var rtag := "烈焰龙卷" if (pair.has("wind") and pair.has("fire")) else ("超载核爆" if (pair.has("fire") and pair.has("lightning")) else "磁暴风眼")
			var badge_r := Rect2(cur_x - 60.0, ey - 9.0, 60.0, 16.0)
			SciFiUI.draw_slanted_bar(self, badge_r, 4.0, Color(1.0, 0.84, 0.28, 0.20))
			SciFiUI.draw_slanted_outline(self, badge_r, 4.0, Color(1.0, 0.88, 0.36, 0.82), 1.0)
			SciFiUI.draw_glow_text(self, bfont, Vector2(badge_r.position.x + 1.0, ey + 3.0), rtag, HORIZONTAL_ALIGNMENT_CENTER, badge_r.size.x - 2.0, 10, Color(1.0, 0.92, 0.48))
			cur_x -= 68.0

			var sc := _elem_color(sub_elem)
			SciFiUI.draw_glow_text(self, bfont, Vector2(cur_x - 24.0, ey + 3.0), "%s%d" % [_elem_name(sub_elem), sub_elem_lvl], HORIZONTAL_ALIGNMENT_RIGHT, 24.0, 11, sc)
			SciFiUI.draw_vector_icon(self, sub_elem, Vector2(cur_x - 32.0, ey - 1.0), 6.2, sc)
			cur_x -= 44.0

		var mc := _elem_color(main_elem)
		SciFiUI.draw_glow_text(self, bfont, Vector2(cur_x - 24.0, ey + 3.0), "%s%d" % [_elem_name(main_elem), main_elem_lvl], HORIZONTAL_ALIGNMENT_RIGHT, 24.0, 11, mc)
		SciFiUI.draw_vector_icon(self, main_elem, Vector2(cur_x - 32.0, ey - 1.0), 6.2, mc)
