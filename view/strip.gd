# The front at the top of the screen: three passes, their depots, and why a line moves.
extends Control
const Data := preload("res://rules/data.gd")
const Front := preload("res://rules/front.gd")
const Sim := preload("res://rules/sim.gd")
const Look := preload("res://view/look.gd")
const Map := preload("res://view/map.gd")
const SHORT: Array[String] = ["Foot", "Armour", "Shinobi"]
const GOODS: Array[int] = [Front.ARROWS, Front.KIT, Front.BREAKER, Front.ROCKET, Front.LANTERN]
const MIX_COLOR: Array[Color] = [Color("#ffb0a0"), Color("#ff6a5a"), Color("#c58bff")]

var game: Node
const TALL := 134.0
const EAGER := {Front.ARROWS: 200, Front.KIT: 30}          # with more than this in its depot a pass attacks, see pass_second in front.gd

var past: Array = []                                       # spent goods and depots, every 10 seconds, ten minutes long
var at_wagon := PackedInt32Array([0, 0, 0])                # the lines when the last wagons left
var _convoys := -1
var _t := 0.0
var _box := Look.box(Color(Look.PANEL, 0.92), Color(Look.LINE, 0.5), 10)

func sim() -> Sim: return game.sim

func reset() -> void: past.clear(); _convoys = -1

func sample() -> void:
	var f := sim().front
	if past.is_empty() or f.t - past[-1][0] >= 10:
		past.append([f.t, f.spent.duplicate(), f.st.duplicate()])
		if past.size() > 61: past.pop_front()
	if sim().convoys != _convoys:
		_convoys = sim().convoys
		for p in 3: at_wagon[p] = f.st[p * Front.SIZE] / 1000

func _recent() -> Array: return past[maxi(0, past.size() - 13)]      # two minutes ago

func arriving(p: int, g: int) -> float:                    # pieces a minute that reached the depot in the last minutes, -1 = too early to say
	if past.is_empty(): return -1.0
	var a: Array = past[0]
	var f := sim().front
	if f.t - a[0] < 360: return -1.0                       # at least two convoys
	var i := p * Front.SIZE + Front.S + g
	var j := p * Front.GOODS + g
	return maxf(0.0, (f.st[i] + f.spent[j] - a[2][i] - a[1][j]) * 0.06 / (f.t - a[0]))

func needed(p: int, g: int) -> float:                      # what the pass would use up in a minute if its depot were never empty
	var f := sim().front
	var o := p * Front.SIZE
	var s := f.st.slice(o, o + Front.SIZE)
	s[Front.S + Front.ARROWS] = (EAGER[Front.ARROWS] - 10) * 1000; s[Front.S + Front.KIT] = 100000
	var n := s[Front.S + g]
	f.pass_second(s, 0, p, false)
	return (n - s[Front.S + g]) * 0.06

func attacks(p: int) -> bool:
	var i := p * Front.SIZE + Front.S
	return sim().front.st[i + Front.ARROWS] > EAGER[Front.ARROWS] * 1000 and sim().front.st[i + Front.KIT] > EAGER[Front.KIT] * 1000

func advice(p: int) -> Array:                              # what this pass needs next, one line and its colour
	var f := sim().front
	var i := p * Front.SIZE + Front.S
	if f.st[p * Front.SIZE + Front.HIGH] >= Front.FAR - 10000: return ["His fortress here has fallen", Look.OK]
	if attacks(p): return ["Its depot is full enough: it attacks", Look.OK]
	var need := needed(p, Front.ARROWS)
	var come := arriving(p, Front.ARROWS)
	if f.st[i + Front.ARROWS] < 5000 or (come >= 0 and come < need and minutes_left(p, Front.ARROWS) < 5):
		return ["Needs %d arrows a minute%s" % [ceili(need), "" if come < 0 else ", none come" if come < 1 else ", only %d come" % come if come < need else ", %d come" % come], Look.WARM]
	var a := f.st[i + Front.ARROWS] <= EAGER[Front.ARROWS] * 1000
	var k := f.st[i + Front.KIT] <= EAGER[Front.KIT] * 1000
	return ["To attack: over %s" % ("200 arrows and 30 kits" if a and k else "200 arrows" if a else "30 repair kits"), Look.MUTED]

func per_minute(p: int, g: int) -> float:                  # used by the pass, last two minutes
	if past.is_empty(): return 0.0
	var a: Array = _recent()
	var t: int = sim().front.t - a[0]
	return (sim().front.spent[p * Front.GOODS + g] - a[1][p * Front.GOODS + g]) / 1000.0 * 60.0 / t if t > 20 else 0.0

func minutes_left(p: int, g: int) -> float:
	var r := per_minute(p, g)
	return sim().front.st[p * Front.SIZE + Front.S + g] / 1000.0 / r if r > 0.05 else 999.0

func trend(p: int) -> int:                                 # how far the line moved in the last two minutes, in paces
	return (sim().front.st[p * Front.SIZE] - _recent()[2][p * Front.SIZE]) / 1000 if past.size() > 1 else 0

func reason(p: int) -> Array:                              # one short sentence and its colour
	var f := sim().front
	var o := p * Front.SIZE
	if f.t < 2: return ["", Look.MUTED]
	var force := f.st[o + Front.FORCE]
	var met := f.st[o + Front.MET]
	var s := o + Front.S
	if met >= force: return ["attacks", Look.OK] if attacks(p) else (["pushes forward", Look.OK] if trend(p) > 3 else ["holds", Look.OK])
	var arrows := f.st[s + Front.ARROWS] / 1000
	var heavy := (f.st[s + Front.BREAKER] + f.st[s + Front.ROCKET]) / 1000
	if arrows >= 5: return ["gives way slowly", Look.WARM]
	if f.mix_at(p, f.t, 1) >= 40 and heavy < 5: return ["falls back: armour, needs shieldbreakers", Look.DANGER]
	if f.mix_at(p, f.t, 2) >= 25 and f.st[s + Front.LANTERN] < 1000: return ["falls back: shinobi, needs lanterns", Look.DANGER]
	return ["falls back: no arrows", Look.DANGER]

func _gui_input(e: InputEvent) -> void:                  # fingers cannot rest on a pass: a tap shows its depot
	if game.main.touch_on and not game.frozen and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		game.hud.explain(_get_tooltip(e.position))

func _process(d: float) -> void:
	_t += d
	if _t > 0.1: _t = 0.0; queue_redraw()

func column(p: int) -> Rect2:
	var w := (size.x - 24.0) / 3.0
	return Rect2(p * (w + 12.0), 0, w, size.y)

func _draw() -> void:
	if game == null: return
	var s := sim()
	var f := s.front
	var font := ThemeDB.fallback_font
	var atlas: Texture2D = game.main.atlas.small
	for p in 3:
		var r := column(p)
		var o := p * Front.SIZE
		draw_style_box(_box, r)
		var x := r.position.x + 12
		var w := r.size.x - 24
		draw_string(font, Vector2(x, 21), Data.PASS_NAME[p], HORIZONTAL_ALIGNMENT_LEFT, -1, Look.fs(17), Look.TEXT)
		var why := reason(p)
		var small := w < 220.0                                 # a phone held upright: name, line, numbers, and below them how it stands
		var taken := font.get_string_size(Data.PASS_NAME[p], HORIZONTAL_ALIGNMENT_LEFT, -1, Look.fs(17)).x + 10
		if font.get_string_size(why[0], HORIZONTAL_ALIGNMENT_LEFT, -1, Look.fs(14)).x > w - taken: why = [why[0].replace("falls back: ", "").replace(", needs", ": needs"), why[1]]     # no room: the reason alone
		if font.get_string_size(why[0], HORIZONTAL_ALIGNMENT_LEFT, -1, Look.fs(14)).x > w - taken: why = [why[0].get_slice(":", 0), why[1]]
		if not small: draw_string(font, Vector2(x, 21), why[0], HORIZONTAL_ALIGNMENT_RIGHT, w, Look.fs(14), why[1])
		if _convoys > 0 and not small:
			var moved := f.st[o] / 1000 - at_wagon[p]
			var nx := x + font.get_string_size(Data.PASS_NAME[p], HORIZONTAL_ALIGNMENT_LEFT, -1, Look.fs(17)).x + 10
			var free_ := x + w - 12 - nx - font.get_string_size(why[0], HORIZONTAL_ALIGNMENT_LEFT, -1, Look.fs(14)).x
			var mt := "%+d since the wagons" % moved
			if font.get_string_size(mt, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.fs(13)).x > free_: mt = "%+d" % moved
			if font.get_string_size(mt, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.fs(13)).x <= free_ + 6: draw_string(font, Vector2(nx, 21), mt, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.fs(13), Look.MUTED if moved == 0 else Look.OK if moved > 0 else Look.WARM)
		# the line, with castles at 1000, 2000, 4000 and 5000
		var y := 38.0
		var a := x + 10
		var len_ := w - 20
		var at := a + len_ * f.st[o] / 6000000.0
		draw_rect(Rect2(a, y - 3, len_, 6), Color(Look.FOE, 0.45)); draw_rect(Rect2(a, y - 3, at - a, 6), Color(Look.ACCENT, 0.8))
		for k in 7:
			var cx := a + len_ * k / 6.0
			var c := Look.ACCENT if f.st[o] >= k * 1000000 else Look.FOE
			if k == 3: draw_line(Vector2(cx, y - 6), Vector2(cx, y + 6), Color(Look.TEXT, 0.5), 1.5)
			elif k == 0 or k == 6: draw_rect(Rect2(cx - 6, y - 9, 12, 18), Look.INK); draw_rect(Rect2(cx - 4.5, y - 7.5, 9, 15), c)
			else:
				draw_rect(Rect2(cx - 6, y - 4, 12, 12), Look.INK); draw_rect(Rect2(cx - 4.5, y - 3, 9, 9.5), c)
				draw_colored_polygon(PackedVector2Array([Vector2(cx - 8, y - 3), Vector2(cx, y - 10), Vector2(cx + 8, y - 3)]), c)
		var way := 0.0
		if s.way_left[p] > 0: way = 1.0 - s.way_left[p] / float(Sim.TRAVEL)
		elif s.back_left[p] > 0: way = s.back_left[p] / float(Sim.BACK)
		if way > 0:
			draw_rect(Rect2(a + (at - a) * way - 7, y - 5, 14, 10), Look.INK)
			draw_rect(Rect2(a + (at - a) * way - 5.5, y - 3.5, 11, 7), Look.GOLD if s.way_left[p] > 0 else Color("#c58b80"))
		draw_colored_polygon(PackedVector2Array([Vector2(at, y - 11), Vector2(at + 6, y), Vector2(at, y + 11), Vector2(at - 6, y)]), Look.TEXT)
		var tr := trend(p)
		if absi(tr) > 3:
			var q := signf(tr)
			for i in (2 if absi(tr) > 40 else 1):
				draw_colored_polygon(PackedVector2Array([Vector2(at + q * (10 + i * 7), y - 5), Vector2(at + q * (16 + i * 7), y), Vector2(at + q * (10 + i * 7), y + 5)]), Look.OK if tr > 0 else Look.DANGER)
		# what the enemy sends
		var tx := x
		for k in 3:
			var t := "%d%%" % f.mix_at(p, f.t, k) if small else "%s %d%%" % [SHORT[k], f.mix_at(p, f.t, k)]
			draw_string(font, Vector2(tx, 66), t, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.fs(13), MIX_COLOR[k])
			tx += font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.fs(13)).x + 10
		var left := 720 - f.t % 720
		if left <= 300 and f.t + left >= 2880 and not small:
			var k := _main_change(p, left)
			if k >= 0: draw_string(font, Vector2(x, 66), "in %s: %s %d%%" % [clock(left), SHORT[k], f.mix_at(p, f.t + left, k)], HORIZONTAL_ALIGNMENT_RIGHT, w, Look.fs(13), Look.WARM)
		# depot
		var shown: Array[int] = []
		for g in GOODS:
			if s.has_tech(Data.RECIPES[Front.ITEM_OF[g]][4]) or f.st[o + Front.S + g] > 0: shown.append(g)
		var cx := x
		var pic := 18.0 if small else 23.0
		for i in mini(shown.size(), 3) if small else shown.size():
			var g := shown[i]
			var cw: float = w / 5.0 * [1.4, 1.15, 0.9, 0.85, 0.7][GOODS.find(g)] if not small else w / mini(shown.size(), 3)
			var n := f.st[o + Front.S + g] / 1000
			var ml := minutes_left(p, g) if g != Front.LANTERN else 999.0
			var c := Look.DANGER if n < 1 or ml < 2 else (Look.WARM if ml < 5 else Look.OK)
			draw_texture_rect_region(atlas, Rect2(cx, 97 - pic, pic, pic), Map.small_cell(Front.ITEM_OF[g]))
			draw_string(font, Vector2(cx + pic + 2, 91), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, Look.fs(15), Look.TEXT if c == Look.OK else c)
			var d := s.dock[p * Front.GOODS + g] + s.way[p * Front.GOODS + g]
			var nx := pic + 4 + font.get_string_size(str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, Look.fs(15)).x
			if d > 0 and nx + font.get_string_size("+%d" % d, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.fs(12)).x < cw - 3: draw_string(font, Vector2(cx + nx, 91), "+%d" % d, HORIZONTAL_ALIGNMENT_LEFT, -1, Look.fs(12), Look.GOLD)
			draw_rect(Rect2(cx, 101, cw - 10, 5), Color(Look.BG2, 0.9)); draw_rect(Rect2(cx, 101, (cw - 10) * n / float(Front.CAP[g]), 5), c)
			if EAGER.has(g):                               # the mark from which on the pass attacks
				var mx: float = cx + (cw - 10) * EAGER[g] / float(Front.CAP[g])
				draw_rect(Rect2(mx - 2, 98, 4, 11), Look.INK); draw_rect(Rect2(mx - 1, 99, 2, 9), Look.OK if n > EAGER[g] else Look.TEXT)
			cx += cw
		var tip := why if small else advice(p)
		draw_string(font, Vector2(x, 125), tip[0], HORIZONTAL_ALIGNMENT_LEFT, w + 8 if small else -1.0, Look.fs(13), tip[1])

static func clock(s: int) -> String: return "%d:%02d" % [s / 60, s % 60]

func _main_change(p: int, left: int) -> int:               # the part that grows most at the next change
	var f := sim().front
	var best := -1
	var most := 0
	for k in 3:
		var d := f.mix_at(p, f.t + left, k) - f.mix_at(p, f.t, k)
		if d > most: best = k; most = d
	return best

func _get_tooltip(at: Vector2) -> String:
	for p in 3:
		if not column(p).has_point(at): continue
		var f := sim().front
		var o := p * Front.SIZE
		var t := "%s\nStrength of the enemy %d, answered %d.\n" % [Data.PASS_NAME[p], f.st[o + Front.FORCE], f.st[o + Front.MET]]
		for g in GOODS:
			var n := f.st[o + Front.S + g] / 1000
			if n == 0 and not sim().has_tech(Data.RECIPES[Front.ITEM_OF[g]][4]): continue
			t += "\n%s: %d of %d" % [Data.ITEM_NAME[Front.ITEM_OF[g]], n, Front.CAP[g]]
			if g != Front.LANTERN and per_minute(p, g) > 0.05: t += ", uses %.1f a minute, lasts %s" % [per_minute(p, g), "%.0f min" % minutes_left(p, g) if minutes_left(p, g) < 100 else "long"]
			t += ", %d on the dock" % sim().dock[p * Front.GOODS + g]
		return t + "\n\nThe pass attacks by itself while its depot holds more than 200 arrows and 30 repair kits (the marks on the bars).\nThe line falls back when arrows run out. At the left end he stands in the valley and the war is lost, at the right end stands his fortress.\nNumbers of the line are paces."
	return ""
