extends PanelContainer

signal card_hovered(idx: int)
signal card_clicked(idx: int)

const SHINE_SHADER := preload("res://shaders/card_shine.gdshader")

var card_index: int = 0
var _accent: Color = Color(0.35, 0.85, 1.0)
var _icon_id: String = ""
var _style: StyleBoxFlat = null
var _hover_tween: Tween = null
var _built: bool = false
var _focused: bool = false
var _time: float = 0.0

var _shine_rect: ColorRect
var _shine_mat: ShaderMaterial
var _top_bar: ColorRect
var _tag_lbl: Label
var _key_lbl: Label
var _emblem_ctrl: Control
var _title_lbl: Label
var _stat_lbl: Label
var _desc_lbl: Label


class EmblemCanvas extends Control:
	var icon_id: String = ""
	var accent: Color = Color(0.35, 0.90, 1.0)
	var focused: bool = false
	var time_acc: float = 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(72, 72)

	func _process(delta: float) -> void:
		time_acc += delta
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := 28.0
		var rot := time_acc * (1.2 if focused else 0.45)
		# Outer orbital tick ring
		draw_arc(c, r + 4.0, rot, rot + PI * 1.4, 28, Color(accent.r, accent.g, accent.b, 0.55 if focused else 0.28), 1.4, true)
		draw_arc(c, r + 4.0, rot + PI * 1.55, rot + PI * 1.88, 12, Color(1.0, 1.0, 1.0, 0.45 if focused else 0.18), 1.2, true)
		# Hexagonal energy socket
		SciFiUI.draw_hex(self, c, r, Color(accent.r * 0.16, accent.g * 0.18, accent.b * 0.24, 0.88), Color(accent.r, accent.g, accent.b, 0.92 if focused else 0.65), 1.8)
		# Pure vector icon
		SciFiUI.draw_vector_icon(self, icon_id, c, 15.5, accent)


func _ready() -> void:
	_ensure_built()
	mouse_entered.connect(_on_mouse_entered)


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	custom_minimum_size = Vector2(166, 268)
	pivot_offset = Vector2(83, 134)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_contents = true

	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.03, 0.05, 0.12, 0.94)
	_style.border_width_left = 1
	_style.border_width_top = 2
	_style.border_width_right = 1
	_style.border_width_bottom = 2
	_style.corner_radius_top_left = 4
	_style.corner_radius_top_right = 14
	_style.corner_radius_bottom_right = 4
	_style.corner_radius_bottom_left = 14
	_style.shadow_size = 14
	add_theme_stylebox_override("panel", _style)

	_shine_rect = ColorRect.new()
	_shine_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shine_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shine_mat = ShaderMaterial.new()
	_shine_mat.shader = SHINE_SHADER
	_shine_rect.material = _shine_mat
	add_child(_shine_rect)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	_top_bar = ColorRect.new()
	_top_bar.custom_minimum_size = Vector2(0, 3)
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_top_bar)

	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(top_row)

	_tag_lbl = Label.new()
	_tag_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tag_lbl.add_theme_font_size_override("font_size", 10)
	top_row.add_child(_tag_lbl)

	_key_lbl = Label.new()
	_key_lbl.add_theme_font_size_override("font_size", 11)
	_key_lbl.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0, 0.90))
	top_row.add_child(_key_lbl)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(center)

	_emblem_ctrl = EmblemCanvas.new()
	center.add_child(_emblem_ctrl)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 16)
	_title_lbl.add_theme_color_override("font_color", Color(0.96, 0.99, 1.0))
	vbox.add_child(_title_lbl)

	_stat_lbl = Label.new()
	_stat_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stat_lbl.add_theme_font_size_override("font_size", 11)
	vbox.add_child(_stat_lbl)

	_desc_lbl = Label.new()
	_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_desc_lbl.add_theme_font_size_override("font_size", 11)
	_desc_lbl.add_theme_color_override("font_color", Color(0.74, 0.84, 0.96, 0.90))
	vbox.add_child(_desc_lbl)


func configure(idx: int, item: Dictionary, accent: Color, tag: String, _icon: String, stat_text: String) -> void:
	_ensure_built()
	card_index = idx
	_accent = accent
	_icon_id = String(item.get("id", ""))

	_style.border_color = Color(accent.r, accent.g, accent.b, 0.78)
	_style.shadow_color = Color(accent.r, accent.g, accent.b, 0.30)
	_top_bar.color = accent
	if _emblem_ctrl is EmblemCanvas:
		(_emblem_ctrl as EmblemCanvas).icon_id = _icon_id
		(_emblem_ctrl as EmblemCanvas).accent = accent

	_tag_lbl.text = tag
	_tag_lbl.add_theme_color_override("font_color", accent)
	_key_lbl.text = "KEY %d" % (idx + 1)
	_title_lbl.text = String(item.get("short_title", item.get("title", "")))
	_stat_lbl.visible = stat_text != ""
	_stat_lbl.text = stat_text
	_stat_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.42) if stat_text != "" else accent)
	_desc_lbl.text = String(item.get("desc", ""))

	_shine_mat.set_shader_parameter("shine_color", Color(accent.r, accent.g, accent.b, 0.85))
	_shine_mat.set_shader_parameter("phase", float(idx) * 0.31)
	_shine_mat.set_shader_parameter("hover_boost", 0.0)


func set_focused_visual(focused: bool, dimmed: bool) -> void:
	_ensure_built()
	_focused = focused
	if _emblem_ctrl is EmblemCanvas:
		(_emblem_ctrl as EmblemCanvas).focused = focused
	if _hover_tween and _hover_tween.is_valid():
		_hover_tween.kill()
	_hover_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)

	if focused:
		z_index = 2
		_style.border_color = Color(minf(1.0, _accent.r + 0.25), minf(1.0, _accent.g + 0.25), minf(1.0, _accent.b + 0.25), 1.0)
		_style.shadow_color = Color(_accent.r, _accent.g, _accent.b, 0.72)
		_shine_mat.set_shader_parameter("hover_boost", 1.0)
		_hover_tween.tween_property(self, "scale", Vector2(1.07, 1.07), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_hover_tween.tween_property(self, "modulate", Color(1.08, 1.08, 1.10, 1.0), 0.14)
	elif dimmed:
		z_index = 0
		_style.border_color = Color(_accent.r, _accent.g, _accent.b, 0.48)
		_style.shadow_color = Color(_accent.r, _accent.g, _accent.b, 0.14)
		_shine_mat.set_shader_parameter("hover_boost", 0.0)
		_hover_tween.tween_property(self, "scale", Vector2(0.95, 0.95), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_hover_tween.tween_property(self, "modulate", Color(0.66, 0.70, 0.80, 0.90), 0.14)
	else:
		z_index = 0
		_style.border_color = Color(_accent.r, _accent.g, _accent.b, 0.78)
		_style.shadow_color = Color(_accent.r, _accent.g, _accent.b, 0.30)
		_shine_mat.set_shader_parameter("hover_boost", 0.0)
		_hover_tween.tween_property(self, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_hover_tween.tween_property(self, "modulate", Color.WHITE, 0.14)


func _on_mouse_entered() -> void:
	card_hovered.emit(card_index)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			card_clicked.emit(card_index)
