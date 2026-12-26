# Colours, theme, and every picture of the game drawn from plain shapes.
extends RefCounted
const Data := preload("res://rules/data.gd")

const TITLE := "Continuous Steel"                          # the title, only here (and as window title in project.godot)
const BG0 := Color("#0c3a44")
const BG1 := Color("#06222a")
const BG2 := Color("#020c10")
const TEXT := Color("#e6fffd")
const MUTED := Color("#7fb8bd")
const ACCENT := Color("#5ff3ff")
const PANEL := Color("#0d3c47")
const LINE := Color("#2fd0e0")
const DANGER := Color("#ff6a6a")
const OK := Color("#7dffcf")
const WARM := Color("#ffb14a")
const GOLD := Color("#ffd98a")
const INK := Color("#04141a")
const FOE := Color("#ff4d5e")
const STATE_COLOR: Array[Color] = [Color("#7dffcf"), Color("#ffd257"), Color("#ff9a3c"), Color("#ff6a6a"), Color("#8fa9ad")]
const STATE_NAME: Array[String] = ["works", "waits", "is full", "has no power", "has no order"]

const ITEM_COLOR: Array[Color] = [Color.WHITE, Color("#8fa6b5"), Color("#6b5f94"), Color("#d9793a"), Color("#d6f5ff"), Color("#6fcf5a"), Color("#f0a531"), Color("#b0655c"), Color("#59616b"), Color("#b3202e"),
	Color("#dfeaf2"), Color("#ff9d52"), Color("#7e6bd0"), Color("#ffb070"), Color("#7de8ff"), Color("#ff5a4d"), Color("#3fe6ff"), Color("#c4ccd4"), Color("#8ec5ff"), Color("#e9e2c4"), Color("#8ff0b4"), Color("#ffd257"), Color("#ff7fa0"), Color("#ffe27a")]
const BODY: Array[Color] = [Color.WHITE, Color("#1b3a45"), Color("#1b3a45"), Color("#1b3a45"), Color("#1b3a45"), Color("#2e6f7c"), Color("#5b7584"), Color("#3f7a4a"), Color("#8a5a3c"), Color("#a34b2a"), Color("#3e6f9a"), Color("#1f8a9a"),
	Color("#74589c"), Color("#2f86a8"), Color("#1d5a70"), Color("#8c7a4a"), Color("#4e5fa8"), Color("#6b7f8a")]

static func box(bg: Color, border: Color, cut := 8, width := 1, pad := 10) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg; b.border_color = border
	b.set_border_width_all(width); b.set_content_margin_all(pad)
	b.corner_detail = 1; b.corner_radius_top_left = cut; b.corner_radius_bottom_right = cut
	b.anti_aliasing = true
	return b

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "PanelContainer", box(Color(PANEL, 0.93), Color(LINE, 0.55), 10))
	t.set_stylebox("panel", "Panel", box(Color(PANEL, 0.93), Color(LINE, 0.55), 10))
	t.set_stylebox("normal", "Button", box(Color(0.05, 0.26, 0.31, 0.95), Color(LINE, 0.5), 7, 1, 8))
	t.set_stylebox("hover", "Button", box(Color(0.08, 0.38, 0.45, 1), ACCENT, 7, 1, 8))
	t.set_stylebox("pressed", "Button", box(Color(0.12, 0.52, 0.6, 1), ACCENT, 7, 2, 8))
	t.set_stylebox("disabled", "Button", box(Color(0.03, 0.14, 0.17, 0.9), Color(LINE, 0.18), 7, 1, 8))
	var focus := box(Color(0, 0, 0, 0), ACCENT, 7, 2, 8); focus.draw_center = false
	t.set_stylebox("focus", "Button", focus)
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]: t.set_color(c, "Button", TEXT)
	t.set_color("font_disabled_color", "Button", Color(MUTED, 0.6))
	for c in ["CheckButton", "CheckBox"]:
		for k in ["normal", "hover", "pressed", "hover_pressed", "disabled"]: t.set_stylebox(k, c, StyleBoxEmpty.new())
		t.set_color("font_color", c, TEXT); t.set_color("font_hover_color", c, ACCENT); t.set_color("font_pressed_color", c, TEXT); t.set_color("font_hover_pressed_color", c, ACCENT)
	var rail := box(Color(0.01, 0.09, 0.11), Color(LINE, 0.4), 2, 1, 3)
	t.set_stylebox("slider", "HSlider", rail)
	t.set_stylebox("grabber_area", "HSlider", box(Color(LINE, 0.6), LINE, 2, 0, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT, LINE, 2, 0, 3))
	t.set_stylebox("panel", "TooltipPanel", box(Color(BG2, 0.96), LINE, 6, 1, 8))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_constant("separation", "HBoxContainer", 8); t.set_constant("separation", "VBoxContainer", 6)
	return t

static var least := 0                                      # smallest letters, raised for fingers

static func fs(size: int) -> int: return maxi(size, least)

static func label(text: String, size := 16, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text; l.add_theme_font_size_override("font_size", fs(size)); l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func button(text: String, call_: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text; b.tooltip_text = tip; b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(call_)
	return b

# ---------- pictures ----------

static func _shape(ci: CanvasItem, pts: PackedVector2Array, col: Color, o: Vector2, k: float, edge := INK, w := 0.05) -> void:
	var p := PackedVector2Array()
	for v in pts: p.append(o + v * k)
	ci.draw_colored_polygon(p, col)
	p.append(p[0])
	ci.draw_polyline(p, edge, maxf(1.0, w * k), true)

static func _p(a: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in range(0, a.size(), 2): p.append(Vector2(a[i], a[i + 1]))
	return p

static func _disc(ci: CanvasItem, c: Vector2, r: float, col: Color, o: Vector2, k: float) -> void:
	ci.draw_circle(o + c * k, (r + 0.025) * k, INK, true, -1, true); ci.draw_circle(o + c * k, (r - 0.02) * k, col, true, -1, true)

static func item(ci: CanvasItem, id: int, o: Vector2, k: float) -> void:       # o = top left corner, k = size
	var c := ITEM_COLOR[id]
	match id:
		Data.IRON_SAND, Data.BLACK_SAND:
			_shape(ci, _p([0.08, 0.82, 0.3, 0.42, 0.5, 0.24, 0.72, 0.45, 0.92, 0.82]), c, o, k)
			for v in [[0.35, 0.62], [0.52, 0.45], [0.62, 0.68], [0.48, 0.72]]: ci.draw_circle(o + Vector2(v[0], v[1]) * k, 0.045 * k, c.lightened(0.55))
		Data.COPPER_ORE:
			_shape(ci, _p([0.1, 0.6, 0.25, 0.3, 0.55, 0.22, 0.85, 0.42, 0.9, 0.7, 0.6, 0.85, 0.25, 0.82]), Color("#7a5a4c"), o, k)
			for v in [[0.35, 0.5, 0.09], [0.6, 0.42, 0.08], [0.68, 0.66, 0.09], [0.42, 0.7, 0.06]]: ci.draw_circle(o + Vector2(v[0], v[1]) * k, v[2] * k, c)
		Data.QUARTZ:
			_shape(ci, _p([0.2, 0.85, 0.14, 0.5, 0.3, 0.32, 0.42, 0.55, 0.42, 0.85]), c.darkened(0.25), o, k)
			_shape(ci, _p([0.4, 0.88, 0.36, 0.35, 0.55, 0.1, 0.72, 0.36, 0.7, 0.88]), c, o, k)
		Data.BAMBOO:
			for x in [0.2, 0.44, 0.68]:
				_shape(ci, _p([x, 0.1, x + 0.16, 0.1, x + 0.16, 0.9, x, 0.9]), c, o, k)
				for y in [0.36, 0.64]: ci.draw_line(o + Vector2(x, y) * k, o + Vector2(x + 0.16, y) * k, INK, 0.05 * k)
		Data.SAP: _shape(ci, _p([0.5, 0.08, 0.7, 0.42, 0.78, 0.64, 0.68, 0.85, 0.5, 0.92, 0.32, 0.85, 0.22, 0.64, 0.3, 0.42]), c, o, k); ci.draw_circle(o + Vector2(0.42, 0.62) * k, 0.07 * k, c.lightened(0.6))
		Data.SALVAGE:
			_shape(ci, _p([0.1, 0.7, 0.4, 0.2, 0.55, 0.45, 0.88, 0.25, 0.8, 0.8, 0.45, 0.88]), c, o, k)
			ci.draw_line(o + Vector2(0.35, 0.72) * k, o + Vector2(0.7, 0.5) * k, Color("#ffd98a"), 0.07 * k)
		Data.CHARCOAL:
			_shape(ci, _p([0.12, 0.62, 0.3, 0.4, 0.52, 0.55, 0.48, 0.85, 0.2, 0.86]), c.darkened(0.35), o, k, Color("#aab4bd"))
			_shape(ci, _p([0.42, 0.36, 0.62, 0.16, 0.88, 0.34, 0.84, 0.7, 0.56, 0.72]), c.darkened(0.15), o, k, Color("#aab4bd"))
		Data.LACQUER:
			_shape(ci, _p([0.2, 0.36, 0.8, 0.36, 0.88, 0.62, 0.72, 0.9, 0.28, 0.9, 0.12, 0.62]), c, o, k)
			_shape(ci, _p([0.3, 0.18, 0.7, 0.18, 0.74, 0.36, 0.26, 0.36]), GOLD, o, k)
		Data.JEWEL_STEEL, Data.COPPER_BAR:
			_shape(ci, _p([0.08, 0.72, 0.24, 0.36, 0.76, 0.36, 0.92, 0.72]), c, o, k)
			_shape(ci, _p([0.24, 0.36, 0.34, 0.24, 0.66, 0.24, 0.76, 0.36]), c.lightened(0.4), o, k)
			if id == Data.JEWEL_STEEL: _shape(ci, _p([0.5, 0.42, 0.6, 0.54, 0.5, 0.66, 0.4, 0.54]), ACCENT, o, k)
		Data.TITAN_PLATE:
			_shape(ci, _p([0.14, 0.26, 0.86, 0.14, 0.86, 0.76, 0.14, 0.88]), c, o, k)
			ci.draw_line(o + Vector2(0.24, 0.7) * k, o + Vector2(0.76, 0.3) * k, c.lightened(0.5), 0.06 * k)
		Data.COPPER_WIRE:
			for r in [0.36, 0.24, 0.12]: ci.draw_arc(o + Vector2(0.5, 0.5) * k, r * k, 0, TAU, 32, INK, 0.13 * k, true); ci.draw_arc(o + Vector2(0.5, 0.5) * k, r * k, 0, TAU, 32, c, 0.07 * k, true)
		Data.LENS: _disc(ci, Vector2(0.5, 0.5), 0.38, c, o, k); ci.draw_arc(o + Vector2(0.5, 0.5) * k, 0.26 * k, PI * 1.05, PI * 1.6, 16, Color.WHITE, 0.08 * k, true)
		Data.SEAL:
			_shape(ci, _p([0.24, 0.08, 0.76, 0.08, 0.76, 0.92, 0.24, 0.92]), Color("#fff3d6"), o, k)
			_shape(ci, _p([0.34, 0.2, 0.66, 0.2, 0.66, 0.5, 0.34, 0.5]), c, o, k, c)
			for y in [0.62, 0.76]: ci.draw_line(o + Vector2(0.34, y) * k, o + Vector2(0.66, y) * k, Color("#c88a1e"), 0.05 * k)
		Data.CELL:
			_shape(ci, _p([0.26, 0.2, 0.74, 0.2, 0.74, 0.92, 0.26, 0.92]), Color("#25424c"), o, k)
			_shape(ci, _p([0.4, 0.08, 0.6, 0.08, 0.6, 0.2, 0.4, 0.2]), Color("#b9c6cc"), o, k)
			_shape(ci, _p([0.34, 0.36, 0.66, 0.36, 0.66, 0.82, 0.34, 0.82]), c, o, k, c)
		Data.IRON_SCROLL, Data.CLOUD_SCROLL:
			_shape(ci, _p([0.2, 0.2, 0.8, 0.2, 0.8, 0.8, 0.2, 0.8]), Color("#fff3d6") if id == Data.IRON_SCROLL else Color("#e6f1ff"), o, k)
			for y in [0.12, 0.74]: _shape(ci, _p([0.1, y, 0.9, y, 0.9, y + 0.14, 0.1, y + 0.14]), c.darkened(0.25), o, k)
			ci.draw_circle(o + Vector2(0.5, 0.5) * k, 0.13 * k, Color("#5d6a75") if id == Data.IRON_SCROLL else Color("#2f7fe0"))
		Data.ARROWS, Data.BREAKER:
			for x in ([0.28, 0.5, 0.72] if id == Data.ARROWS else [0.5]):
				var wide := 0.13 if id == Data.ARROWS else 0.09
				_shape(ci, _p([x - wide / 2, 0.3, x + wide / 2, 0.3, x + wide / 2, 0.9, x - wide / 2, 0.9]), Color("#ffe2b0") if id == Data.ARROWS else Color("#8a5a3c"), o, k)
				var head := 0.15 if id == Data.ARROWS else 0.27
				_shape(ci, _p([x, 0.06, x + head, 0.36 if id == Data.ARROWS else 0.46, x, 0.3 if id == Data.ARROWS else 0.38, x - head, 0.36 if id == Data.ARROWS else 0.46]), ACCENT if id == Data.ARROWS else c, o, k)
			if id == Data.ARROWS: _shape(ci, _p([0.16, 0.6, 0.84, 0.6, 0.84, 0.72, 0.16, 0.72]), Color("#b3202e"), o, k)
			else: _shape(ci, _p([0.36, 0.74, 0.64, 0.74, 0.6, 0.94, 0.4, 0.94]), Color("#b3202e"), o, k)
		Data.KIT:
			_shape(ci, _p([0.1, 0.32, 0.9, 0.32, 0.9, 0.84, 0.1, 0.84]), Color("#eef6f2"), o, k)
			_shape(ci, _p([0.36, 0.18, 0.64, 0.18, 0.64, 0.32, 0.36, 0.32]), Color("#5d7a70"), o, k)
			_shape(ci, _p([0.4, 0.44, 0.6, 0.44, 0.78, 0.58, 0.6, 0.72, 0.4, 0.72, 0.22, 0.58]), Color("#2fb573"), o, k)
		Data.ROCKET:
			_shape(ci, _p([0.34, 0.86, 0.14, 0.92, 0.3, 0.6]), Color("#b3202e"), o, k); _shape(ci, _p([0.66, 0.86, 0.86, 0.92, 0.7, 0.6]), Color("#b3202e"), o, k)
			_shape(ci, _p([0.5, 0.05, 0.68, 0.3, 0.68, 0.86, 0.32, 0.86, 0.32, 0.3]), Color("#f2f6f8"), o, k)
			ci.draw_circle(o + Vector2(0.5, 0.42) * k, 0.09 * k, c)
		Data.LANTERN:
			_shape(ci, _p([0.3, 0.2, 0.7, 0.2, 0.86, 0.5, 0.7, 0.8, 0.3, 0.8, 0.14, 0.5]), c, o, k)
			for y in [0.1, 0.8]: _shape(ci, _p([0.32, y, 0.68, y, 0.68, y + 0.1, 0.32, y + 0.1]), Color("#3a2c22"), o, k)
			ci.draw_line(o + Vector2(0.18, 0.5) * k, o + Vector2(0.82, 0.5) * k, Color("#d9892b"), 0.04 * k)

static func _roof(ci: CanvasItem, w: float, h: float, col: Color, o: Vector2, k: float) -> void:     # chamfered plate with a lighter inner field
	var c := 0.28
	_shape(ci, _p([c, 0.06, w - 0.06, 0.06, w - 0.06, h - c, w - c, h - 0.06, 0.06, h - 0.06, 0.06, c]), col.darkened(0.35), o, k, INK, 0.07)
	_shape(ci, _p([c + 0.1, 0.22, w - 0.22, 0.22, w - 0.22, h - c - 0.1, w - c - 0.1, h - 0.22, 0.22, h - 0.22, 0.22, c + 0.1]), col, o, k, col.lightened(0.25), 0.03)

static func building(ci: CanvasItem, type: int, o: Vector2, k: float) -> void:       # k = pixels per tile
	var s := Data.size_of(type, 0)
	var c := BODY[type]
	var mid := Vector2(s.x, s.y) / 2.0
	match type:
		Data.BELT, Data.SPLITTER, Data.TUNNEL_IN, Data.TUNNEL_OUT:
			_shape(ci, _p([0, 0.1, 1, 0.1, 1, 0.9, 0, 0.9]), Color("#17333d"), o, k, Color("#4a7480"), 0.06)
			for x in [0.15, 0.5]: ci.draw_polyline(PackedVector2Array([o + Vector2(x, 0.26) * k, o + Vector2(x + 0.22, 0.5) * k, o + Vector2(x, 0.74) * k]), ACCENT, 0.08 * k, true)
			if type == Data.SPLITTER: _shape(ci, _p([0.32, 0.02, 0.68, 0.02, 0.98, 0.5, 0.68, 0.98, 0.32, 0.98, 0.32, 0.6, 0.02, 0.6, 0.02, 0.4, 0.32, 0.4]), Color("#c99a3a"), o, k)
			elif type != Data.BELT: _shape(ci, _p([0.55, 0.02, 1, 0.02, 1, 0.98, 0.55, 0.98]), Color("#0a1c22"), o, k, Color("#c99a3a"), 0.08)
		Data.ARM:
			_disc(ci, Vector2(0.3, 0.7), 0.22, c, o, k)
			ci.draw_line(o + Vector2(0.3, 0.7) * k, o + Vector2(0.72, 0.28) * k, INK, 0.2 * k, true); ci.draw_line(o + Vector2(0.3, 0.7) * k, o + Vector2(0.72, 0.28) * k, GOLD, 0.11 * k, true)
			_disc(ci, Vector2(0.76, 0.24), 0.14, ACCENT, o, k)
		Data.RIG:
			_roof(ci, 3, 3, c, o, k)
			ci.draw_arc(o + mid * k, 0.8 * k, 0, TAU, 40, INK, 0.3 * k, true); ci.draw_arc(o + mid * k, 0.8 * k, 0, TAU, 40, c.lightened(0.35), 0.16 * k, true)
			for i in 6:
				var a := i * TAU / 6
				ci.draw_line(o + (mid + Vector2.from_angle(a) * 0.75) * k, o + (mid + Vector2.from_angle(a) * 1.06) * k, WARM, 0.14 * k, true)
		Data.GROVE:
			_roof(ci, 3, 3, c, o, k)
			for v in [[0.65, 0.65], [2.35, 0.65], [0.65, 2.35], [2.35, 2.35]]: _disc(ci, Vector2(v[0], v[1]), 0.24, Color("#8fe07a"), o, k)
		Data.KILN:
			_roof(ci, 2, 2, c, o, k); _disc(ci, mid, 0.62, c.darkened(0.45), o, k); ci.draw_arc(o + mid * k, 0.62 * k, 0, TAU, 40, WARM, 0.07 * k, true)
		Data.TATARA:
			_roof(ci, 3, 3, c, o, k)
			_shape(ci, _p([0.7, 0.5, 2.3, 0.5, 2.5, 1.5, 2.3, 2.5, 0.7, 2.5, 0.5, 1.5]), c.darkened(0.4), o, k, WARM, 0.06)
		Data.WORKSHOP:
			_roof(ci, 3, 3, c, o, k)
			for x in [0.55, 2.05]: _shape(ci, _p([x, 0.5, x + 0.4, 0.5, x + 0.4, 2.5, x, 2.5]), c.lightened(0.3), o, k)
		Data.CHARGE:
			_roof(ci, 3, 3, c, o, k)
			for v in [[0.55, 0.55], [2.45, 0.55], [0.55, 2.45], [2.45, 2.45]]: _disc(ci, Vector2(v[0], v[1]), 0.2, ACCENT, o, k)
			ci.draw_arc(o + mid * k, 0.95 * k, 0, TAU, 40, Color(ACCENT, 0.8), 0.07 * k, true)
		Data.HALL:
			_roof(ci, 3, 3, c, o, k)
			_shape(ci, _p([0.3, 0.75, 1.5, 0.3, 2.7, 0.75, 2.7, 0.95, 0.3, 0.95]), GOLD, o, k); _shape(ci, _p([0.3, 2.25, 2.7, 2.25, 2.7, 2.42, 0.3, 2.42]), GOLD, o, k)
		Data.WHEEL:
			_roof(ci, 2, 3, c, o, k)
			ci.draw_arc(o + mid * k, 0.68 * k, 0, TAU, 40, INK, 0.24 * k, true); ci.draw_arc(o + mid * k, 0.68 * k, 0, TAU, 40, Color("#9fe6ff"), 0.13 * k, true)
			for i in 8: ci.draw_line(o + mid * k, o + (mid + Vector2.from_angle(i * TAU / 8) * 0.82) * k, Color("#9fe6ff"), 0.08 * k, true)
		Data.REACTOR:
			_roof(ci, 9, 9, c, o, k)
			for r in [3.4, 2.5, 1.6]: ci.draw_arc(o + mid * k, r * k, 0, TAU, 72, ACCENT if r < 2 else c.lightened(0.35), 0.18 * k, true)
			_disc(ci, mid, 0.95, Color("#c8fbff"), o, k)
		Data.STORE:
			_roof(ci, 3, 3, c, o, k); _shape(ci, _p([0.7, 0.75, 2.3, 0.75, 2.3, 2.3, 0.7, 2.3]), c.darkened(0.35), o, k)
			_shape(ci, _p([0.4, 0.85, 1.5, 0.35, 2.6, 0.85]), GOLD, o, k); ci.draw_line(o + Vector2(1.5, 1.0) * k, o + Vector2(1.5, 2.2) * k, GOLD, 0.08 * k)
		Data.ACADEMY:
			_roof(ci, 5, 5, c, o, k); _shape(ci, _p([1.2, 1.2, 3.8, 1.2, 3.8, 3.8, 1.2, 3.8]), c.darkened(0.35), o, k, GOLD, 0.05)
			_shape(ci, _p([1.7, 1.6, 3.3, 1.6, 3.3, 3.4, 1.7, 3.4]), Color("#fff3d6"), o, k)
			for y in [2.0, 2.4, 2.8]: ci.draw_line(o + Vector2(1.95, y) * k, o + Vector2(3.05, y) * k, Color("#2f5fa8"), 0.1 * k)
		Data.DOCK:
			_roof(ci, 5, 3, c, o, k); _shape(ci, _p([0.5, 0.5, 4.5, 0.5, 4.5, 1.5, 0.5, 1.5]), Color("#22343c"), o, k, GOLD, 0.05)
			for x in [1.0, 2.2, 3.4]: _shape(ci, _p([x, 0.7, x + 0.7, 1.0, x, 1.3]), GOLD, o, k)
