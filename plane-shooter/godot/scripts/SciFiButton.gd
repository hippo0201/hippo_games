class_name SciFiButton
extends BaseButton

var label_text: String = ""
var sub_text: String = ""
var hotkey_text: String = ""
var icon_id: String = ""
var accent: Color = Color(0.35, 0.92, 1.0)
var primary: bool = false
var active_glow: bool = false
var fill_ratio: float = -1.0 # >= 0 renders an internal energy fill gauge
var font_size: int = 14

var _hover_t: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_on_enter)
	mouse_exited.connect(_on_exit)


func _on_enter() -> void:
	if not disabled:
		AudioManager.play("card_hover", -10.0, 1.15)
		queue_redraw()


func _on_exit() -> void:
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	var target := 1.0 if (is_hovered() and not disabled) else 0.0
	if absf(_hover_t - target) > 0.005:
		_hover_t = lerpf(_hover_t, target, clampf(delta * 16.0, 0.0, 1.0))
		queue_redraw()
	elif primary or active_glow or button_pressed:
		queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 2.0 or h <= 2.0:
		return
	var cut := minf(12.0, h * 0.28)
	var rect := Rect2(0.0, 0.0, w, h)
	var col := Color(0.42, 0.52, 0.68, 0.58) if disabled else accent
	var is_down := button_pressed and not disabled

	# Soft outer bloom for primary / active / hovered state
	if (primary or active_glow or _hover_t > 0.1) and not disabled:
		var glow_r := rect.grow(3.0)
		var ga := (0.14 if primary else 0.0) + _hover_t * 0.16 + (0.08 * sin(_time * 5.0) if active_glow else 0.0)
		SciFiUI.draw_chamfer_box(self, glow_r, cut + 2.0, Color(col.r, col.g, col.b, ga), Color.TRANSPARENT, 0.0, true)

	# Sleek glass fill
	var bg := Color(0.03, 0.06, 0.14, 0.72)
	if primary:
		bg = Color(col.r * 0.15, col.g * 0.24, col.b * 0.34, 0.88)
	if _hover_t > 0.01:
		bg = bg.lerp(Color(col.r * 0.30, col.g * 0.38, col.b * 0.48, 0.95), _hover_t)
	if is_down:
		bg = bg.lerp(Color(col.r * 0.55, col.g * 0.62, col.b * 0.72, 1.0), 0.65)

	var border_a := 0.26 if disabled else (0.68 + 0.32 * _hover_t)
	if active_glow and not disabled:
		border_a = 0.86 + 0.14 * sin(_time * 6.0)
	var border_col := Color(1.0, 0.94, 0.62, 1.0) if is_down else Color(col.r, col.g, col.b, border_a)

	SciFiUI.draw_chamfer_box(self, rect, cut, bg, border_col, 1.8 if (primary or _hover_t > 0.2 or active_glow) else 1.2, true)

	# Internal charge progress fill (Bomb / Chrono)
	if fill_ratio >= 0.0:
		var fr := clampf(fill_ratio, 0.0, 1.0)
		if fr > 0.005:
			var fw := (w - 4.0) * fr
			var fill_r := Rect2(2.0, 2.0, fw, h - 4.0)
			var fcol := Color(col.r, col.g, col.b, 0.24 if not active_glow else (0.34 + 0.12 * sin(_time * 6.0)))
			draw_rect(fill_r, fcol, true)
			draw_line(Vector2(fill_r.end.x, 3.0), Vector2(fill_r.end.x, h - 3.0), Color(col.r, col.g, col.b, 0.88), 1.6, true)

	# Dynamic metallic sheen sweep
	if (primary or active_glow) and not disabled:
		var sweep := fmod(_time * (0.52 + _hover_t * 0.55), 1.7) - 0.35
		if sweep > 0.0 and sweep < 1.0:
			var sx := w * sweep
			var sheen := PackedVector2Array([
				Vector2(sx, 2.0),
				Vector2(sx + 22.0, 2.0),
				Vector2(sx + 8.0, h - 2.0),
				Vector2(sx - 14.0, h - 2.0),
			])
			draw_colored_polygon(sheen, Color(1.0, 1.0, 1.0, 0.09 + 0.07 * _hover_t))

	# Expanding laser wings on primary or hover
	if primary or _hover_t > 0.05:
		var wing_len := (12.0 if primary else 4.0) + _hover_t * 14.0
		var wa := (0.65 if primary else 0.0) + _hover_t * 0.35
		var wcol := Color(col.r, col.g, col.b, wa)
		draw_line(Vector2(-wing_len - 5.0, h * 0.5), Vector2(-5.0, h * 0.5), wcol, 2.0, true)
		draw_line(Vector2(w + 5.0, h * 0.5), Vector2(w + 5.0 + wing_len, h * 0.5), wcol, 2.0, true)

	# Top specular highlight hairline
	draw_line(Vector2(cut + 2.0, 1.5), Vector2(w - cut * 0.4 - 2.0, 1.5), Color(1.0, 1.0, 1.0, 0.22 + 0.22 * _hover_t), 1.0, true)

	var bfont := SciFiUI.get_bold_font()
	var mfont := SciFiUI.get_ui_font()
	var text_col := Color(0.50, 0.60, 0.75, 0.62) if disabled else (Color(0.98, 1.0, 1.0) if (primary or _hover_t > 0.3 or active_glow) else Color(0.88, 0.95, 1.0))

	if icon_id != "" and label_text == "":
		SciFiUI.draw_vector_icon(self, icon_id, Vector2(w * 0.5, h * 0.5), minf(w, h) * 0.30, text_col if not active_glow else col)
	else:
		var left_pad := 10.0
		if icon_id != "":
			SciFiUI.draw_vector_icon(self, icon_id, Vector2(18.0, h * 0.5), minf(9.5, h * 0.28), col)
			left_pad = 32.0
		var right_pad := 10.0
		if hotkey_text != "":
			var hk_w := float(hotkey_text.length()) * 6.8 + 10.0
			var hk_r := Rect2(w - hk_w - 6.0, (h - 17.0) * 0.5, hk_w, 17.0)
			draw_rect(hk_r, Color(col.r, col.g, col.b, 0.14), true)
			draw_rect(hk_r, Color(col.r, col.g, col.b, 0.45), false, 1.0)
			draw_string(bfont, Vector2(hk_r.position.x, hk_r.position.y + 12.5), hotkey_text, HORIZONTAL_ALIGNMENT_CENTER, hk_r.size.x, 9, Color(0.86, 0.96, 1.0, 0.95))
			right_pad = hk_w + 12.0

		var avail_w := w - left_pad - right_pad
		var align := HORIZONTAL_ALIGNMENT_CENTER if (icon_id == "" and hotkey_text == "") else HORIZONTAL_ALIGNMENT_LEFT
		var tx := left_pad if align == HORIZONTAL_ALIGNMENT_LEFT else 0.0
		var tw := avail_w if align == HORIZONTAL_ALIGNMENT_LEFT else w
		var glow := Color(col.r, col.g, col.b, 0.28) if (primary or active_glow) and not disabled else Color.TRANSPARENT
		if sub_text == "":
			SciFiUI.draw_glow_text(self, bfont, Vector2(tx, h * 0.5 + float(font_size) * 0.36), label_text, align, tw, font_size, text_col, glow)
		else:
			SciFiUI.draw_glow_text(self, bfont, Vector2(tx, h * 0.46), label_text, align, tw, font_size, text_col, glow)
			draw_string(mfont, Vector2(tx, h * 0.80), sub_text, align, tw, 10, Color(col.r, col.g, col.b, 0.88))
