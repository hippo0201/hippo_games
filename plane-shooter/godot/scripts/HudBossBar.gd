class_name HudBossBar
extends Control

var boss_name: String = "无畏母舰首领"
var hp: float = 100.0
var max_hp: float = 100.0
var _display_ratio: float = 1.0
var _ghost_ratio: float = 1.0
var _hit_flash: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func set_boss_hp(cur_hp: int, m_hp: int, active: bool) -> void:
	var was_visible := visible
	visible = active
	if not active:
		return
	var new_ratio := clampf(float(cur_hp) / maxf(1.0, float(m_hp)), 0.0, 1.0)
	if not was_visible:
		_display_ratio = new_ratio
		_ghost_ratio = new_ratio
	elif new_ratio < _display_ratio:
		_hit_flash = 0.9
	hp = float(cur_hp)
	max_hp = float(maxi(1, m_hp))
	_display_ratio = new_ratio
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if _ghost_ratio > _display_ratio:
		_ghost_ratio = maxf(_display_ratio, _ghost_ratio - delta * 0.42)
	else:
		_ghost_ratio = _display_ratio
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 4.5)
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var font := SciFiUI.get_bold_font()

	# Boss Callsign + HP Percentage
	var pct := int(round(_display_ratio * 100.0))
	SciFiUI.draw_glow_text(self, font, Vector2(18.0, 12.0), "WARNING // %s" % boss_name, HORIZONTAL_ALIGNMENT_LEFT, w - 90.0, 11, Color(1.0, 0.45, 0.56, 0.98))
	SciFiUI.draw_glow_text(self, font, Vector2(w - 76.0, 12.0), "%d%%" % pct, HORIZONTAL_ALIGNMENT_RIGHT, 58.0, 11, Color(1.0, 0.88, 0.52, 0.96))

	# Outer chamfered housing
	var bar_rect := Rect2(14.0, 17.0, w - 28.0, 13.0)
	SciFiUI.draw_slanted_bar(self, bar_rect, 7.0, Color(0.04, 0.02, 0.08, 0.82))

	# Side caution chevron accents
	var pulse := 0.55 + 0.45 * sin(_time * 7.5)
	var warn_col := Color(1.0, 0.25, 0.38, pulse)
	draw_line(Vector2(2.0, 29.0), Vector2(8.0, 18.0), warn_col, 2.2, true)
	draw_line(Vector2(w - 8.0, 29.0), Vector2(w - 2.0, 18.0), warn_col, 2.2, true)

	var inner := Rect2(bar_rect.position.x + 2.0, bar_rect.position.y + 2.0, bar_rect.size.x - 4.0, bar_rect.size.y - 4.0)

	# 1. Delayed white/gold damage ghost trail
	if _ghost_ratio > 0.002:
		var gw := inner.size.x * _ghost_ratio
		SciFiUI.draw_slanted_bar(self, Rect2(inner.position, Vector2(gw, inner.size.y)), 5.0, Color(1.0, 0.92, 0.72, 0.82))

	# 2. Live crimson-to-amber HP bar
	if _display_ratio > 0.002:
		var fw := inner.size.x * _display_ratio
		var fill_col := Color(1.0, 0.24, 0.40, 0.96).lerp(Color(1.0, 0.58, 0.20, 0.96), 1.0 - _display_ratio)
		if _hit_flash > 0.0:
			fill_col = fill_col.lerp(Color.WHITE, _hit_flash * 0.65)
		SciFiUI.draw_slanted_bar(self, Rect2(inner.position, Vector2(fw, inner.size.y)), 5.0, fill_col)
		# Top specular laser highlight
		SciFiUI.draw_slanted_bar(self, Rect2(inner.position.x + 2.0, inner.position.y, maxf(0.0, fw - 3.0), 2.5), 1.5, Color(1.0, 0.88, 0.90, 0.55))

	# 3. 5-segment armor notch dividers
	for i in range(1, 5):
		var nx := inner.position.x + inner.size.x * (float(i) / 5.0)
		draw_line(Vector2(nx + 2.0, inner.position.y), Vector2(nx - 2.0, inner.position.y + inner.size.y), Color(0.04, 0.02, 0.08, 0.78), 1.6, true)

	# Outer crisp border
	var b_col := Color(1.0, 0.38, 0.50, 0.85) if _hit_flash <= 0.0 else Color(1.0, 0.92, 0.94, 1.0)
	SciFiUI.draw_slanted_outline(self, bar_rect, 7.0, b_col, 1.4)
