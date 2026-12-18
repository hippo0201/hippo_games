class_name SciFiUI
extends RefCounted

# ==============================================================================
# AAA Sci-Fi Vector Drawing Primitives, Bold CJK Typography & Iconography
# ==============================================================================

static var _font_bold: Font = null
static var _font_med: Font = null


static func get_bold_font() -> Font:
	if _font_bold == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["PingFang SC", "Hiragino Sans GB", "Heiti SC", "Helvetica Neue", "Arial"])
		sf.font_weight = 700
		sf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		_font_bold = sf
	return _font_bold


static func get_ui_font() -> Font:
	if _font_med == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["PingFang SC", "Hiragino Sans GB", "Heiti SC", "Helvetica Neue", "Arial"])
		sf.font_weight = 500
		sf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		_font_med = sf
	return _font_med


static func draw_glow_text(
	ci: CanvasItem,
	font: Font,
	pos: Vector2,
	text: String,
	align: HorizontalAlignment,
	width: float,
	size: int,
	col: Color,
	glow_col: Color = Color(0.0, 0.0, 0.0, 0.0)
) -> void:
	# Crisp dark drop-shadow for instant readability over bright starfields
	ci.draw_string(font, pos + Vector2(0.0, 1.8), text, align, width, size, Color(0.0, 0.02, 0.06, 0.78 * col.a))
	if glow_col.a > 0.01:
		ci.draw_string(font, pos + Vector2(-1.4, 0.0), text, align, width, size, glow_col)
		ci.draw_string(font, pos + Vector2(1.4, 0.0), text, align, width, size, glow_col)
		ci.draw_string(font, pos + Vector2(0.0, -1.2), text, align, width, size, glow_col)
	ci.draw_string(font, pos, text, align, width, size, col)

static func make_chamfer_poly(rect: Rect2, cut_tl: float, cut_tr: float, cut_br: float, cut_bl: float) -> PackedVector2Array:
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.position.x + rect.size.x
	var y1 := rect.position.y + rect.size.y
	var pts := PackedVector2Array()
	if cut_tl > 0.0:
		pts.append(Vector2(x0 + cut_tl, y0))
	else:
		pts.append(Vector2(x0, y0))
	if cut_tr > 0.0:
		pts.append(Vector2(x1 - cut_tr, y0))
		pts.append(Vector2(x1, y0 + cut_tr))
	else:
		pts.append(Vector2(x1, y0))
	if cut_br > 0.0:
		pts.append(Vector2(x1, y1 - cut_br))
		pts.append(Vector2(x1 - cut_br, y1))
	else:
		pts.append(Vector2(x1, y1))
	if cut_bl > 0.0:
		pts.append(Vector2(x0 + cut_bl, y1))
		pts.append(Vector2(x0, y1 - cut_bl))
	else:
		pts.append(Vector2(x0, y1))
	if cut_tl > 0.0:
		pts.append(Vector2(x0, y0 + cut_tl))
	return pts


static func draw_chamfer_box(
	ci: CanvasItem,
	rect: Rect2,
	cut: float,
	fill: Color,
	border: Color,
	border_w: float = 1.5,
	asym: bool = true
) -> void:
	var poly := make_chamfer_poly(
		rect,
		cut,
		cut * (0.28 if asym else 1.0),
		cut,
		cut * (0.28 if asym else 1.0)
	)
	ci.draw_colored_polygon(poly, fill)
	var closed := PackedVector2Array(poly)
	closed.append(poly[0])
	ci.draw_polyline(closed, border, border_w, true)


static func draw_slanted_bar(
	ci: CanvasItem,
	rect: Rect2,
	slant: float,
	col: Color
) -> void:
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	var s := clampf(slant, 0.0, rect.size.x * 0.45)
	var pts := PackedVector2Array([
		Vector2(rect.position.x + s, rect.position.y),
		Vector2(rect.position.x + rect.size.x, rect.position.y),
		Vector2(rect.position.x + rect.size.x - s, rect.position.y + rect.size.y),
		Vector2(rect.position.x, rect.position.y + rect.size.y),
	])
	ci.draw_colored_polygon(pts, col)


static func draw_slanted_outline(
	ci: CanvasItem,
	rect: Rect2,
	slant: float,
	col: Color,
	width: float = 1.2
) -> void:
	var s := clampf(slant, 0.0, rect.size.x * 0.45)
	var pts := PackedVector2Array([
		Vector2(rect.position.x + s, rect.position.y),
		Vector2(rect.position.x + rect.size.x, rect.position.y),
		Vector2(rect.position.x + rect.size.x - s, rect.position.y + rect.size.y),
		Vector2(rect.position.x, rect.position.y + rect.size.y),
		Vector2(rect.position.x + s, rect.position.y),
	])
	ci.draw_polyline(pts, col, width, true)


static func draw_hex(ci: CanvasItem, center: Vector2, r: float, fill: Color, border: Color, bw: float = 1.4) -> void:
	var pts := PackedVector2Array()
	for i in 6:
		var a := -PI * 0.5 + float(i) * TAU / 6.0
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	if fill.a > 0.005:
		ci.draw_colored_polygon(pts, fill)
	if border.a > 0.005 and bw > 0.0:
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		ci.draw_polyline(closed, border, bw, true)


static func draw_vector_icon(ci: CanvasItem, icon_id: String, c: Vector2, r: float, col: Color) -> void:
	var hi := Color(minf(1.0, col.r + 0.35), minf(1.0, col.g + 0.35), minf(1.0, col.b + 0.35), col.a)
	var dim := Color(col.r, col.g, col.b, col.a * 0.32)
	match icon_id:
		"elem_wind", "wind":
			# Triple sleek wind-blade arcs
			for i in 3:
				var a0 := float(i) * TAU / 3.0 - 0.5
				ci.draw_arc(c, r * 0.72, a0, a0 + 1.35, 16, col, maxf(1.6, r * 0.14), true)
				var tip := c + Vector2(cos(a0 + 1.35), sin(a0 + 1.35)) * (r * 0.72)
				ci.draw_circle(tip, maxf(1.4, r * 0.11), hi)
			ci.draw_circle(c, r * 0.22, hi)
		"elem_fire", "fire":
			# Layered sharp plasma flame
			var outer := PackedVector2Array([
				c + Vector2(0, -r * 0.92),
				c + Vector2(r * 0.62, r * 0.18),
				c + Vector2(0, r * 0.85),
				c + Vector2(-r * 0.62, r * 0.18),
			])
			ci.draw_colored_polygon(outer, col)
			var inner := PackedVector2Array([
				c + Vector2(0, -r * 0.45),
				c + Vector2(r * 0.30, r * 0.22),
				c + Vector2(0, r * 0.55),
				c + Vector2(-r * 0.30, r * 0.22),
			])
			ci.draw_colored_polygon(inner, Color(1.0, 0.94, 0.68, col.a))
		"elem_lightning", "lightning":
			# Crisp high-voltage bolt
			var bolt := PackedVector2Array([
				c + Vector2(r * 0.18, -r * 0.92),
				c + Vector2(-r * 0.46, r * 0.05),
				c + Vector2(r * 0.06, r * 0.05),
				c + Vector2(-r * 0.22, r * 0.92),
				c + Vector2(r * 0.48, -r * 0.12),
				c + Vector2(-r * 0.04, -r * 0.12),
			])
			ci.draw_colored_polygon(bolt, col)
			var closed := PackedVector2Array(bolt)
			closed.append(bolt[0])
			ci.draw_polyline(closed, hi, maxf(1.1, r * 0.08), true)
		"fire_rate":
			# Dual upward chevron overdrive
			for k in 2:
				var oy := float(k) * r * 0.48 - r * 0.22
				var pts := PackedVector2Array([
					c + Vector2(-r * 0.64, oy + r * 0.34),
					c + Vector2(0.0, oy - r * 0.36),
					c + Vector2(r * 0.64, oy + r * 0.34),
				])
				ci.draw_polyline(pts, col if k == 1 else hi, maxf(2.0, r * 0.18), true)
		"dash_cd":
			# Phase-shift triple speed chevrons (right)
			for k in 3:
				var ox := (float(k) - 1.0) * r * 0.44
				var a_col := Color(col.r, col.g, col.b, col.a * (0.45 + float(k) * 0.27))
				var pts := PackedVector2Array([
					c + Vector2(ox - r * 0.24, -r * 0.52),
					c + Vector2(ox + r * 0.28, 0.0),
					c + Vector2(ox - r * 0.24, r * 0.52),
				])
				ci.draw_polyline(pts, a_col, maxf(1.8, r * 0.16), true)
		"parry_overdrive":
			# 4-point star + reflector arc
			var star := PackedVector2Array()
			for i in 8:
				var a := float(i) * PI * 0.25
				var rad := r * (0.86 if i % 2 == 0 else 0.30)
				star.append(c + Vector2(cos(a), sin(a)) * rad)
			ci.draw_colored_polygon(star, col)
			ci.draw_arc(c, r * 0.92, -PI * 0.85, -PI * 0.15, 16, hi, maxf(1.6, r * 0.12), true)
		"magnet":
			# Gravity field concentric arcs + core
			ci.draw_arc(c, r * 0.82, 0.2, PI - 0.2, 16, dim, maxf(1.4, r * 0.12), true)
			ci.draw_arc(c, r * 0.82, PI + 0.2, TAU - 0.2, 16, col, maxf(1.8, r * 0.14), true)
			ci.draw_arc(c, r * 0.48, 0.0, TAU, 20, hi, maxf(1.4, r * 0.10), true)
			ci.draw_circle(c, r * 0.18, hi)
		"shield_cap":
			# Nested hexagonal aegis
			draw_hex(ci, c, r * 0.86, dim, col, maxf(1.8, r * 0.14))
			draw_hex(ci, c, r * 0.46, Color(hi.r, hi.g, hi.b, hi.a * 0.45), hi, maxf(1.2, r * 0.09))
		"wingman":
			# Twin wingman fighter silhouettes
			for s in [-1.0, 1.0]:
				var wc := c + Vector2(s * r * 0.44, 0.0)
				var ship := PackedVector2Array([
					wc + Vector2(0, -r * 0.68),
					wc + Vector2(r * 0.30, r * 0.42),
					wc + Vector2(0, r * 0.18),
					wc + Vector2(-r * 0.30, r * 0.42),
				])
				ci.draw_colored_polygon(ship, col)
			ci.draw_line(c + Vector2(-r * 0.28, -r * 0.1), c + Vector2(r * 0.28, -r * 0.1), hi, maxf(1.2, r * 0.09), true)
		"crit_rate":
			# Tactical sniper reticle
			ci.draw_arc(c, r * 0.68, 0.0, TAU, 24, col, maxf(1.6, r * 0.12), true)
			for i in 4:
				var a := float(i) * PI * 0.5
				var d := Vector2(cos(a), sin(a))
				ci.draw_line(c + d * (r * 0.36), c + d * (r * 0.94), hi, maxf(1.6, r * 0.12), true)
			ci.draw_circle(c, r * 0.14, hi)
		"crit_dmg":
			# Shatter burst diamond
			var burst := PackedVector2Array()
			for i in 12:
				var a := float(i) * TAU / 12.0
				var rad := r * (0.90 if i % 2 == 0 else 0.42)
				burst.append(c + Vector2(cos(a), sin(a)) * rad)
			ci.draw_colored_polygon(burst, col)
			ci.draw_circle(c, r * 0.24, Color(1.0, 0.96, 0.78, col.a))
		"bomb":
			# Nova core with 3 radiation fins
			ci.draw_circle(c, r * 0.26, hi)
			for i in 3:
				var a0 := float(i) * TAU / 3.0 - 0.35
				ci.draw_arc(c, r * 0.72, a0, a0 + 0.72, 10, col, maxf(2.0, r * 0.24), true)
		"blade":
			# Forward twin plasma blades
			for s in [-1.0, 1.0]:
				var b := PackedVector2Array([
					c + Vector2(s * r * 0.18, -r * 0.85),
					c + Vector2(s * r * 0.62, r * 0.65),
					c + Vector2(s * r * 0.22, r * 0.35),
				])
				ci.draw_colored_polygon(b, col)
		"orbit":
			# Dual orbital rings + 2 nodes
			ci.draw_arc(c, r * 0.72, 0.0, TAU, 22, col, maxf(1.4, r * 0.13), true)
			ci.draw_circle(c + Vector2(r * 0.72, 0.0), r * 0.22, hi)
			ci.draw_circle(c + Vector2(-r * 0.72, 0.0), r * 0.22, hi)
			ci.draw_circle(c, r * 0.20, dim)
		"drone":
			# 3 autonomous diamond drones
			for p: Vector2 in [Vector2(0, -r * 0.56), Vector2(-r * 0.54, r * 0.42), Vector2(r * 0.54, r * 0.42)]:
				var dc: Vector2 = c + p
				var dr := r * 0.28
				ci.draw_colored_polygon(PackedVector2Array([
					dc + Vector2(0, -dr), dc + Vector2(dr, 0), dc + Vector2(0, dr), dc + Vector2(-dr, 0)
				]), col)
		"autofire":
			# Triple ascending bolts
			for ox in [-r * 0.48, 0.0, r * 0.48]:
				var h := r * (0.72 if ox == 0.0 else 0.46)
				ci.draw_line(c + Vector2(ox, h * 0.6), c + Vector2(ox, -h * 0.8), col, maxf(1.8, r * 0.20), true)
		"sound_on":
			var spk := PackedVector2Array([
				c + Vector2(-r * 0.62, -r * 0.28),
				c + Vector2(-r * 0.22, -r * 0.28),
				c + Vector2(r * 0.18, -r * 0.64),
				c + Vector2(r * 0.18, r * 0.64),
				c + Vector2(-r * 0.22, r * 0.28),
				c + Vector2(-r * 0.62, r * 0.28),
			])
			ci.draw_colored_polygon(spk, col)
			ci.draw_arc(c + Vector2(r * 0.18, 0), r * 0.38, -0.7, 0.7, 8, hi, 1.5, true)
			ci.draw_arc(c + Vector2(r * 0.18, 0), r * 0.66, -0.8, 0.8, 10, col, 1.4, true)
		"sound_off":
			var spk := PackedVector2Array([
				c + Vector2(-r * 0.62, -r * 0.28),
				c + Vector2(-r * 0.22, -r * 0.28),
				c + Vector2(r * 0.18, -r * 0.64),
				c + Vector2(r * 0.18, r * 0.64),
				c + Vector2(-r * 0.22, r * 0.28),
				c + Vector2(-r * 0.62, r * 0.28),
			])
			ci.draw_colored_polygon(spk, dim)
			ci.draw_line(c + Vector2(r * 0.34, -r * 0.34), c + Vector2(r * 0.82, r * 0.34), col, 1.8, true)
			ci.draw_line(c + Vector2(r * 0.82, -r * 0.34), c + Vector2(r * 0.34, r * 0.34), col, 1.8, true)
		"pause":
			var bw := r * 0.26
			var bh := r * 0.68
			ci.draw_rect(Rect2(c + Vector2(-r * 0.44, -bh), Vector2(bw, bh * 2.0)), col, true)
			ci.draw_rect(Rect2(c + Vector2(r * 0.18, -bh), Vector2(bw, bh * 2.0)), col, true)
		_:
			draw_hex(ci, c, r * 0.65, dim, col, 1.5)
