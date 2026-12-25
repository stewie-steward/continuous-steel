# Everything around the valley: front strip, build bar, windows, hints, letters.
extends CanvasLayer
const Data := preload("res://rules/data.gd")
const Front := preload("res://rules/front.gd")
const Sim := preload("res://rules/sim.gd")
const Look := preload("res://view/look.gd")
const Strip := preload("res://view/strip.gd")

const BAR: Array = [[Data.BELT, "1"], [Data.ARM, "2"], [Data.SPLITTER, "E"], [Data.TUNNEL_IN, "F"], [Data.RIG, "3"], [Data.GROVE, "4"], [Data.KILN, "5"], [Data.TATARA, "6"], [Data.WORKSHOP, "7"], [Data.CHARGE, "8"], [Data.HALL, "9"], [Data.WHEEL, "0"], [Data.ACADEMY, "G"], [Data.REACTOR, "H"]]
const ABOUT := {
	Data.BELT: "Drag from start to end, the corner comes by itself (R flips it). Or click: every click fixes a corner, right click ends.",
	Data.ARM: "Takes from the ring, puts at the arrow. R turns it. Put one between a belt and a machine.",
	Data.SPLITTER: "Shares a belt out: straight on, left and right. Click it later to choose what goes straight on.",
	Data.TUNNEL_IN: "Drag up to 5 tiles: the belt runs under whatever lies between. Dragged belts do this by themselves.",
	Data.RIG: "Needs a deposit under it. Lays the ore on the belt at its arrow, no arm needed. R turns it.",
	Data.GROVE: "Harvests bamboo or lacquer trees. Lays them on the belt at its arrow, no arm needed. R turns it.",
	Data.KILN: "Needs loader arms to bring and to take.",
	Data.TATARA: "Needs loader arms to bring and to take.",
	Data.WORKSHOP: "Needs loader arms to bring and to take.",
	Data.CHARGE: "Has to stand at the canal. Needs loader arms.",
	Data.HALL: "The heavy bench: kits, scrolls and weapons. Needs loader arms.",
	Data.WHEEL: "Gives 240 kW. Has to stand at the canal. No wires needed.",
	Data.ACADEMY: "Studies scrolls. Choose what with T.",
	Data.REACTOR: "Gives 6 MW from 10 charge cells a minute.",
}

const GOODS_NAME := {Front.ARROWS: "arrow bundles", Front.BREAKER: "shieldbreakers", Front.ROCKET: "rockets", Front.KIT: "repair kits", Front.LANTERN: "ward lanterns"}

var game: Node
var root: Control
var strip: Strip
var fast_belts := true
var hints_on := true
var step := 0
var _windows := {}
var _tick := 0.0
var _slow := 0.0
var _clock: Label
var _steel: Label
var _power: Label
var _wagon: Label
var _goal: Label
var _skip: Button
var _no_hints: Button
var _speed: Array[Button] = []
var _hint: PanelContainer
var _hint_text: Label
var _hint_head: Label
var _warn: VBoxContainer
var _bar: HBoxContainer
var _bar_buttons := {}
var _tip: PanelContainer
var _info: PanelContainer
var _info_text: Label
var _pick: PanelContainer
var _pick_live: Callable
var _toasts: VBoxContainer
var _times: Label
var _letters: Array[Control] = []
var _left: VBoxContainer
var _study_n := -1
var _study_t := 0
var _view_button: Button
var _castle_said := {}
var _last_letter := -1000

func setup(g: Node) -> void:
	game = g
	root = Control.new(); root.theme = game.main.theme; root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	strip = Strip.new(); strip.game = game; strip.mouse_filter = Control.MOUSE_FILTER_STOP; strip.tooltip_text = " "
	root.add_child(strip)
	_left = VBoxContainer.new(); _left.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(_left)
	_left.add_child(_make_state())
	_hint = PanelContainer.new(); _hint.add_theme_stylebox_override("panel", Look.box(Color(Look.PANEL, 0.95), Look.GOLD, 10, 1, 12))
	var v := VBoxContainer.new(); _hint.add_child(v)
	_hint_head = Look.label("", 14, Look.GOLD); v.add_child(_hint_head)
	_hint_text = Look.label("", 16); _hint_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _hint_text.custom_minimum_size = Vector2(236, 0); v.add_child(_hint_text)
	var h := HBoxContainer.new(); v.add_child(h)
	_skip = Look.button("Skip", func() -> void: step += 1; _update_hint()); h.add_child(_skip)
	_no_hints = Look.button("No hints", func() -> void: hints_on = false; _update_hint()); h.add_child(_no_hints)
	_left.add_child(_hint)
	_warn = VBoxContainer.new(); _warn.mouse_filter = Control.MOUSE_FILTER_IGNORE; _left.add_child(_warn)
	_make_bar()
	_info = PanelContainer.new(); _info.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(_info)
	_info_text = Look.label("", 15); _info.add_child(_info_text)
	_toasts = VBoxContainer.new(); _toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE; _toasts.alignment = BoxContainer.ALIGNMENT_END; root.add_child(_toasts)
	_times = Look.label("", 14, Look.MUTED); _times.visible = false; _times.add_theme_stylebox_override("normal", Look.box(Color(Look.BG2, 0.85), Color(Look.LINE, 0.4), 4, 1, 6)); root.add_child(_times)
	if game.start != "new": step = _steps().size() + int(game.start == "loaded")          # only the last word: what the war is about
	time_changed(); tool_changed(); _update_hint(); _layout()

func reset() -> void:                                      # another valley was loaded
	strip.reset(); picked_changed(); _update_hint(); _castle_said.clear(); _last_letter = -1000
	for l in _letters: l.queue_free()
	_letters.clear()

func over_ui() -> bool:
	var c := root.get_viewport().gui_get_hovered_control()
	return c != null and c.mouse_filter == Control.MOUSE_FILTER_STOP

# ---------- layout ----------

func _make_state() -> Control:
	var p := PanelContainer.new()
	var v := VBoxContainer.new(); p.add_child(v)
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 4); v.add_child(h)
	for i in 4:
		var b := Look.button(["II", "1x", "2x", "4x"][i], _time_button.bind(i), "Pause (Space)" if i == 0 else "Speed (+ and -)")
		b.toggle_mode = true; b.custom_minimum_size = Vector2(42, 32); h.add_child(b); _speed.append(b)
	_clock = Look.label("0:00", 17); _clock.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; h.add_child(_clock)
	_wagon = Look.label("", 15, Look.GOLD); v.add_child(_wagon)
	_steel = Look.label("", 15); v.add_child(_steel)
	_power = Look.label("", 15); v.add_child(_power)
	_goal = Look.label("", 15, Look.OK); _goal.mouse_filter = Control.MOUSE_FILTER_PASS; _goal.tooltip_text = "You win when two of his three fortresses fall, at the right ends of the lines above.\nYou lose when he comes down one pass into the valley, at the left end."; v.add_child(_goal)
	return p

func _time_button(i: int) -> void:
	if i == 0: game.set_paused(not game.paused)
	else: game.set_speed(1 << (i - 1))

func _tool_button(t: int) -> void:
	if game.tool == t: game._drop_tool()
	else: game.take(t)

func _make_bar() -> void:
	_tip = PanelContainer.new(); _tip.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(_tip)         # only its buttons take clicks, the ground under it stays free
	_bar = HBoxContainer.new(); _bar.add_theme_constant_override("separation", 5); _bar.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(_bar)
	for a: Array in BAR:
		var b := Look.button("", _tool_button.bind(a[0]))
		b.icon = game.main.atlas.icon(32 + a[0]); b.expand_icon = true; b.toggle_mode = true
		b.custom_minimum_size = Vector2(62, 62); b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var k := Look.label(a[1], 13, Look.GOLD); k.position = Vector2(6, 1); k.add_theme_color_override("font_outline_color", Look.INK); k.add_theme_constant_override("outline_size", 5); b.add_child(k)
		b.tooltip_text = "%s (%s)%s\n%s" % [Data.BUILD[a[0]][0], a[1], "" if Data.BUILD[a[0]][4] == 0 else ", %d jewel steel" % Data.BUILD[a[0]][4], ABOUT[a[0]]]
		_bar.add_child(b); _bar_buttons[a[0]] = b
	var gap := Control.new(); gap.custom_minimum_size = Vector2(8, 0); gap.mouse_filter = Control.MOUSE_FILTER_IGNORE; _bar.add_child(gap)
	for a: Array in [["Remove", "X", func() -> void: game.set_mode("remove"), "Remove: right mouse button, drag for an area"],
			["Copy", "Ctrl C", func() -> void: game.set_mode("copy"), "Copy an area, then click to put it down. C brings the last copy back"],
			["Undo", "Ctrl Z", func() -> void: game.act({"op": "undo"}, "remove"), "Undo, 200 steps. Ctrl Y goes forward again"],
			["Waits", "V", func() -> void: game.wait_view = not game.wait_view; tool_changed(), "What does it wait for? One colour per state, and the missing thing"],
			["Research", "T", func() -> void: toggle("research"), "What the academy studies"],
			["Numbers", "P", func() -> void: toggle("stats"), "Made and used per item"],
			["Letters", "L", func() -> void: toggle("letters"), "Letters from the passes"],
			["Menu", "Esc", func() -> void: game.main.pause_menu(), "Pause, save, settings"]]:
		var b := Look.button(a[0], a[2], "%s (%s)" % [a[3], a[1]])
		b.add_theme_font_size_override("font_size", 13); b.custom_minimum_size = Vector2(0, 62)
		_bar.add_child(b)
		if a[0] == "Waits": b.toggle_mode = true; _view_button = b

func _layout() -> void:
	var s: float = game.main.ui_scale()
	root.scale = Vector2(s, s); root.size = game._screen() / s
	var w := root.size.x
	var h := root.size.y
	_left.position = Vector2(12, 12); _left.size = Vector2(264, 0)
	strip.position = Vector2(288, 12); strip.size = Vector2(w - 300, Strip.TALL)
	_bar.reset_size()
	var k := minf(1.0, (w - 16) / _bar.size.x)             # large texts: the bar shrinks until all of it fits
	_bar.scale = Vector2(k, k); _bar.position = Vector2((w - _bar.size.x * k) / 2, h - 12 - 62 * k)
	_tip.reset_size(); _tip.position = Vector2((w - _tip.size.x) / 2, _bar.position.y - 10 - _tip.size.y)
	_info.reset_size(); _info.position = Vector2(w - _info.size.x - 12, h - 88 - _info.size.y)
	_toasts.size = Vector2(900, 200); _toasts.position = Vector2((w - 900) / 2, h - 300 - (_tip.size.y if _tip.visible else 0.0))
	_times.position = Vector2(290, Strip.TALL + 16)
	if _pick: _pick.reset_size(); _pick.position = Vector2(w - _pick.size.x - 12, Strip.TALL + 24)
	for n: String in _windows:
		var c: Control = _windows[n]
		c.reset_size(); c.position = ((root.size - c.size) / 2).round() if n != "tune" else Vector2(w - c.size.x - 12, Strip.TALL + 24)
		c.position.y = maxf(c.position.y, Strip.TALL + 20)
	for l in _letters:
		l.reset_size()
		var r := strip.column(l.get_meta("p"))
		l.position = strip.position + Vector2(r.get_center().x - l.size.x / 2, Strip.TALL + 8)
		l.position.x = clampf(l.position.x, 12, w - l.size.x - 12)

func _process(d: float) -> void:
	_layout()
	_tick += d; _slow += d
	if _tick > 0.12:
		_tick = 0.0
		strip.sample(); _update_state(); _update_info()
		if _pick and _pick_live.is_valid(): _pick_live.call()
	if _slow > 0.6:
		_slow = 0.0
		_update_hint(); _update_warnings()
		for n: String in _windows:
			if _windows[n].has_meta("live"): _windows[n].get_meta("live").call()

func _update_state() -> void:
	var s: Sim = game.sim
	_clock.text = Strip.clock(s.tick / 30)
	_wagon.text = "Next wagons leave in %s" % Strip.clock(s.wagon_t / 30)
	_steel.text = "Jewel steel %d of %d" % [s.stock[Data.JEWEL_STEEL], s.stock_cap()]
	_steel.add_theme_color_override("font_color", Look.DANGER if s.stock[Data.JEWEL_STEEL] < 15 else Look.TEXT)
	_power.text = "Power %d of %d kW%s" % [s.demand, s.supply, "" if s.power >= 1000 else ": all at %d%%" % (s.power / 10)]
	_power.add_theme_color_override("font_color", Look.DANGER if s.power < 1000 else Look.TEXT)
	_goal.text = "To win: 2 fortresses, taken %d" % s.front.fallen()
	for t: int in _bar_buttons: _bar_buttons[t].modulate.a = 1.0 if s.has_tech(Data.BUILD[t][5]) else 0.35
	if _times.visible:
		var items := 0
		for n in s.cnt: items += n
		_times.text = "%d pictures a second, one step %.2f ms (most %.2f), %d items on belts, %d machines, %d arms, %d pieces of belt" % [Engine.get_frames_per_second(), game.step_ms, game.step_max, items, s.mach.size(), s.arm.size(), s.pc]

func time_changed() -> void:
	for i in 4: _speed[i].set_pressed_no_signal(game.paused if i == 0 else (not game.paused and game.speed == 1 << (i - 1)))

# ---------- tools and selection ----------

static func recipe_text(k: int) -> String:
	if not Data.RECIPES.has(k): return Data.ITEM_NAME[k]
	var r: Array = Data.RECIPES[k]
	var t := ""
	for i in range(0, r[3].size(), 2): t += "%s%d %s" % ["" if i == 0 else " + ", r[3][i + 1], Data.ITEM_NAME[r[3][i]].to_lower()]
	return "%s\n%s gives %d in %d s" % [Data.ITEM_NAME[k], t if t != "" else "The ground", r[2], r[1]]

func _grid(items: Array, now: int, call_: Callable, columns := 8) -> GridContainer:
	var g := GridContainer.new(); g.columns = columns; g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k: int in items:
		var b := Look.button("" if k > 0 else "Any", call_.bind(k), recipe_text(k) if k > 0 else "Anything")
		b.custom_minimum_size = Vector2(44, 44); b.toggle_mode = true; b.set_pressed_no_signal(k == now)
		if k > 0:
			b.icon = game.main.atlas.icon(k); b.expand_icon = true; b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			if Data.RECIPES.has(k) and not game.sim.has_tech(Data.RECIPES[k][4]):
				b.disabled = true; b.modulate.a = 0.4; b.tooltip_text += "\nResearch %s first (T)" % Data.TECH[Data.RECIPES[k][4]][0]
		g.add_child(b)
	return g

func _clear(c: Node) -> void:
	for n in c.get_children(): c.remove_child(n); n.queue_free()

func tool_changed() -> void:
	if _tip == null: return
	for t: int in _bar_buttons: _bar_buttons[t].set_pressed_no_signal(t == game.tool)
	_view_button.set_pressed_no_signal(game.wait_view)
	_clear(_tip)
	_tip.visible = game.tool > 0 or game.mode != ""
	picked_changed()
	if not _tip.visible: return
	var v := VBoxContainer.new(); v.mouse_filter = Control.MOUSE_FILTER_IGNORE; _tip.add_child(v)
	if game.mode != "":
		v.add_child(Look.label({"remove": "Remove: click or drag an area. The price comes back in full.", "copy": "Copy: drag an area.", "cut": "Cut: drag an area.", "paste": "Click to build the copy. R turns it, right click ends."}[game.mode], 15))
		return
	var t: int = game.tool
	v.add_child(Look.label(Data.BUILD[t][0] + ("" if Data.BUILD[t][4] == 0 else "   %d jewel steel" % Data.BUILD[t][4]) + ("" if Data.BUILD[t][3] <= 0 else "   %d kW" % Data.BUILD[t][3]), 16, Look.ACCENT))
	v.add_child(Look.label(ABOUT[t], 14, Look.MUTED))
	if t >= Data.KILN and t <= Data.HALL:
		v.custom_minimum_size.x = 640                      # the same for every recipe, so that the buttons stay where they are
		v.add_child(_grid(Data.products_of(t), game.opt[t], func(k: int) -> void: game.opt[t] = k; game.main.sound.play("click"); tool_changed()))
		v.add_child(Look.label(recipe_text(game.opt[t]).replace("\n", ": "), 14))
	elif t == Data.BELT and game.sim.has_tech("belt2"):
		var c := CheckBox.new(); c.text = "Swift belt, 1 jewel steel a tile"; c.button_pressed = fast_belts; c.focus_mode = Control.FOCUS_NONE
		c.toggled.connect(func(on: bool) -> void: fast_belts = on; game._ghost_key = ""); v.add_child(c)

func picked_changed() -> void:
	if _pick: _pick.queue_free(); _pick = null
	_pick_live = Callable()
	var id: int = game.picked
	var s: Sim = game.sim
	if id == 0 or id >= s.e_type.size() or s.e_type[id] == 0: return
	var type := s.e_type[id]
	var x := s.e_x[id]
	var y := s.e_y[id]
	_pick = PanelContainer.new(); root.add_child(_pick)
	var v := VBoxContainer.new(); _pick.add_child(v)
	var h := HBoxContainer.new(); v.add_child(h)
	var name_ := Look.label(Data.BUILD[type][0] if type != Data.DOCK else "Dock of " + Data.PASS_NAME[s.e_opt[id]], 18, Look.ACCENT); name_.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(name_)
	h.add_child(Look.button("x", func() -> void: game.picked = 0; picked_changed()))
	var state := Look.label("", 15); state.custom_minimum_size = Vector2(330, 0); v.add_child(state)
	var set_ := func(k: int) -> void: game.act({"op": "set", "x": x, "y": y, "v": k}, "click"); picked_changed()
	if type >= Data.KILN and type <= Data.HALL:
		v.add_child(Look.label("Makes", 14, Look.MUTED)); v.add_child(_grid(Data.products_of(type), s.e_opt[id], set_))
	elif type == Data.ARM:
		v.add_child(Look.label("Takes only", 14, Look.MUTED)); v.add_child(_grid(range(0, Data.ITEMS), s.e_opt[id], set_))
	elif type == Data.SPLITTER:
		var m := HBoxContainer.new(); v.add_child(m)
		for a: Array in [["Shares evenly", 0], ["Straight on first", 1]]:
			var b := Look.button(a[0], set_.bind(a[1])); b.toggle_mode = true; b.set_pressed_no_signal(s.e_opt[id] == a[1]); m.add_child(b)
		v.add_child(Look.label("Or: only this goes straight on, the rest to the sides", 14, Look.MUTED))
		v.add_child(_grid(range(1, Data.ITEMS), s.e_opt[id] - 10, func(k: int) -> void: set_.call(k + 10)))
	elif type == Data.ACADEMY: v.add_child(Look.button("Choose research (T)", toggle.bind("research")))
	if type != Data.STORE and type != Data.DOCK:
		v.add_child(Look.button("Remove", func() -> void: game.act({"op": "remove", "r": [x, y, x, y]}, "remove"); game.picked = 0; picked_changed()))
	_pick_live = func() -> void:
		if game.sim.occ[y * Sim.W + x] != id or game.sim.e_type[id] != type:
			game.picked = 0; picked_changed(); return
		state.text = describe(id, true)
	_pick_live.call()

func describe(id: int, long: bool) -> String:
	var s: Sim = game.sim
	var type := s.e_type[id]
	var st := s.e_state[id]
	var t := ""
	match type:
		Data.STORE:
			if not long: return "Storehouse: %d jewel steel" % s.stock[Data.JEWEL_STEEL]
			for k in range(1, Data.ITEMS):
				if s.stock[k] > 0: t += "\n%s: %d" % [Data.ITEM_NAME[k], s.stock[k]]
			return "Pays for buildings. Holds %d of each kind.\nArms put things in and take them out.%s" % [s.stock_cap(), t]
		Data.DOCK:
			for g in Front.GOODS:
				if s.dock[s.e_opt[id] * Front.GOODS + g] > 0: t += "\n%s: %d" % [Data.ITEM_NAME[Front.ITEM_OF[g]], s.dock[s.e_opt[id] * Front.GOODS + g]]
			var stop: int = game.blocked(s.e_opt[id])
			return "Waiting for the wagon:%s\n%s" % [t if t != "" else " nothing", "Put goods here with loader arms." if stop == 0 else "%s at the end of the belt %s: take it away with an arm or a splitter." % [Data.ITEM_NAME[stop], "is not for a dock and blocks the rest" if Front.ITEM_OF.find(stop) < 0 else "finds the dock full and blocks the rest"]]
		Data.WHEEL: return "Water wheel: gives 240 kW"
		Data.BELT: return "Swift belt, 24 items a second" if s.e_opt[id] > 0 else "Belt, 12 items a second"
		Data.TUNNEL_IN, Data.TUNNEL_OUT: return "Tunnel"
		Data.SPLITTER: return "Splitter: %s" % ("shares each kind of goods evenly" if s.e_opt[id] == 0 else "straight on first" if s.e_opt[id] == 1 else "only %s goes straight on" % Data.ITEM_NAME[s.e_opt[id] - 10].to_lower())
		Data.ARM: return "Loader arm %s%s" % [["is moving", "waits for something to carry", "waits: the target is full", "", "has no target"][st], "" if s.e_opt[id] == 0 else ", takes only %s" % Data.ITEM_NAME[s.e_opt[id]].to_lower()]
	var k: int = game.missing(id) if st == Sim.WAITS else 0
	t = "%s waits for %s" % [Data.BUILD[type][0], Data.ITEM_NAME[k].to_lower()] if k > 0 else Data.BUILD[type][0] + " " + Look.STATE_NAME[st]
	if st == Sim.JAMMED: t += ": nothing takes the goods away"
	if type == Data.REACTOR: return t + "\nCharge cells: %d" % s.e_in[id * 4]
	if type == Data.ACADEMY: return t + ("\nNothing chosen, press T" if s.tech < 0 else "\nStudies %s" % Data.TECH[Data.TECH_ORDER[s.tech]][0])
	if s.e_opt[id] == 0: return t + "\nClick it and choose what it makes"
	var r: Array = Data.RECIPES[s.e_opt[id]]
	t += "\n%s" % recipe_text(s.e_opt[id]).replace("\n", ": ")
	if long:
		t += "\n%.0f a minute at full speed" % (r[2] * 60.0 / r[1] * (1.25 if s.has_tech("benches") else 1.0))
		for i in range(0, r[3].size(), 2): t += "\n%s inside: %d" % [Data.ITEM_NAME[r[3][i]], s.e_in[id * 4 + i / 2]]
		t += "\nFinished: %d" % s.e_out[id]
	return t

func _update_info() -> void:
	var s: Sim = game.sim
	var t := ""
	if not over_ui() and s.inside(game.tile.x, game.tile.y):
		var c: int = game.tile.y * Sim.W + game.tile.x
		if game.ghost_why != "" and game.ghost.size() > 0: t = game.ghost_why
		elif s.occ[c] > 0: t = describe(s.occ[c], false)
		else: t = Data.GROUND_NAME[s.ground[c]]
	_info_text.text = t; _info.visible = t != ""
	_info_text.add_theme_color_override("font_color", (Look.GOLD if game.ghost_warn.has(true) and not game.ghost_bad.has(true) else Look.DANGER) if t != "" and t == game.ghost_why else Look.TEXT)

func toast(text: String, color := Look.TEXT) -> void:
	for c in _toasts.get_children():
		if c.get_meta("text") == text: _toasts.remove_child(c); c.queue_free()
	var p := PanelContainer.new(); p.set_meta("text", text); p.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.add_child(Look.label(text, 16, color)); _toasts.add_child(p)
	if _toasts.get_child_count() > 4:
		var old := _toasts.get_child(0); _toasts.remove_child(old); old.queue_free()
	var tw := p.create_tween(); tw.tween_interval(3.5 if text.length() < 60 else 7.0); tw.tween_property(p, "modulate:a", 0.0, 0.5); tw.tween_callback(p.queue_free)

# ---------- news ----------

func news(e: Dictionary) -> void:
	var snd: Node = game.main.sound
	match e.e:
		"convoy":
			if e.any: snd.play("wagon")
			else: toast("The wagons stayed at home: nothing on the docks", Look.WARM)
		"arrived": snd.play("arrive")
		"salvage": if game.sim.made[Data.SALVAGE] < 60: toast("%d war salvage came back from %s" % [e.n, Data.PASS_NAME[e.p]], Look.MUTED)
		"learned": snd.play("learned"); toast("%s: known. %s" % [Data.TECH[e.id][0], Data.TECH[e.id][5]], Look.OK); tool_changed()
		"scout":
			var m: Array[String] = []
			for k in 3: m.append("%s %d%%" % [Front.FORCE_NAME[k].to_lower(), e.mix[k]])
			snd.play("scout"); toast("Scouts at %s: in 5 minutes the enemy sends %s" % [Data.PASS_NAME[e.p], ", ".join(m)], Look.WARM)
		"castle":
			var key := "%d %d" % [e.p, e.n if e.up else e.n + 1]
			var ago: int = game.sim.front.t - _castle_said.get(key, -1000)
			_castle_said[key] = game.sim.front.t
			if ago < 90: return                            # a line that trembles around a castle is no news
			snd.play("castle" if e.up else "fall")
			toast("%s: we took a castle!" % Data.PASS_NAME[e.p] if e.up else "%s: a castle has fallen" % Data.PASS_NAME[e.p], Look.OK if e.up else Look.DANGER)
		"letter": _letter(e.l)

static func goods_text(l: Dictionary) -> String:
	var names := GOODS_NAME
	var a: Array[String] = ["%d %s" % [l.load[l.good], names[l.good]]]
	for g: int in names:
		if g != l.good and l.load[g] > 0 and a.size() < 2: a.append("%d %s" % [l.load[g], names[g]])
	return " and ".join(a)

static func letter_text(l: Dictionary) -> String:
	var g := goods_text(l)
	if l.all and l.n > 1: g = "last %d wagons with %s" % [l.n, g]
	if l.lost: return "Your %s saved the valley. Without them the enemy would stand at your gate now." % g
	if l.saved: return "Your %s held the castle. Without them it would have fallen today." % g
	if l.held > 0: return "Your %s won us the castle. Without them we would stand %d paces further back." % [g, l.diff]
	return "Your %s keep us going. Without them we would stand %d paces further back." % [g, l.diff]

func _drop_letter(p: Control) -> void:
	_letters.erase(p); p.queue_free()

func _letter(l: Dictionary) -> void:
	var great: bool = l.held > 0 or l.lost
	if not great and l.t - _last_letter < 150: return     # the list (L) keeps it, one at a time is enough here
	_last_letter = l.t
	game.main.sound.play("letter")
	var p := PanelContainer.new(); p.set_meta("p", l.p); p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.add_theme_stylebox_override("panel", Look.box(Color("#f3e8cd"), Look.GOLD if great else Color("#c9b98f"), 12, 3 if great else 1, 14))
	var v := VBoxContainer.new(); v.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.add_child(v)
	v.add_child(Look.label("Letter from %s" % Data.PASS_NAME[l.p], 14, Color("#8a5a1c")))
	var t := Look.label(letter_text(l), 18 if great else 16, Color("#2a1c10")); t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; t.custom_minimum_size = Vector2(390, 0); v.add_child(t)
	p.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed: _drop_letter(p))
	for o in _letters.duplicate():                         # one letter at a time in each place
		if o.get_meta("p") == l.p: _drop_letter(o)
	root.add_child(p); _letters.append(p)
	var tw := p.create_tween(); p.modulate.a = 0.0
	tw.tween_property(p, "modulate:a", 1.0, 0.3); tw.tween_interval(16.0 if great else 9.0); tw.tween_property(p, "modulate:a", 0.0, 0.8)
	tw.tween_callback(_drop_letter.bind(p))

# ---------- warnings and hints ----------

func _update_warnings() -> void:
	var s: Sim = game.sim
	var list: Array = []                                   # text, tile, colour
	var none := 0
	var full := 0
	var none_at := Vector2.ZERO
	var full_at := Vector2.ZERO
	var none_id := 0
	var full_id := 0
	for id in s.mach:
		if s.e_state[id] == Sim.NO_POWER: none += 1; none_id = id; none_at = Vector2(s.e_x[id] + 1, s.e_y[id] + 1)
		elif s.e_state[id] == Sim.JAMMED: full += 1; full_id = id; full_at = Vector2(s.e_x[id] + 1, s.e_y[id] + 1)
	if none > 0: list.append(["One machine has no power" if none == 1 else "%d machines have no power" % none, none_at, Look.DANGER, none_id])
	elif s.power < 1000: list.append(["Power is short: all are slow", Vector2(45, 54), Look.DANGER])
	for p in 3:
		for g in [Front.ARROWS, Front.KIT]:
			var n := s.front.st[p * Front.SIZE + Front.S + g] / 1000
			if n < 1 or strip.minutes_left(p, g) < 2.0:
				list.append(["%s: %s" % [Data.PASS_NAME[p], ("no %s" if n < 1 else "%s nearly gone") % ["arrows" if g == Front.ARROWS else "repair kits"]], Vector2(34 + p * 29, 8), Look.WARM])
				break
	for p in 3:
		var stop: int = game.blocked(p)
		if stop > 0 and Front.ITEM_OF.find(stop) < 0: list.append(["%s: %s blocks the belt" % [Data.PASS_NAME[p], Data.ITEM_NAME[stop].to_lower()], Vector2(34 + p * 29, 8), Look.WARM])
	var study: String = game.study_waits()
	if study == "" or s.tech_n[s.tech] != _study_n: _study_n = s.tech_n[s.tech] if s.tech >= 0 else -1; _study_t = s.tick
	if study.contains("academy") or study != "" and s.tick - _study_t > 1800: list.append(["%s: %s" % [Data.TECH[Data.TECH_ORDER[s.tech]][0], study], Vector2.ZERO, Look.WARM])
	if full > 0: list.append(["One machine is full" if full == 1 else "%d machines are full" % full, full_at, Look.MUTED, full_id])
	var text := str(list)
	if _warn.has_meta("text") and _warn.get_meta("text") == text: return
	_warn.set_meta("text", text)
	_clear(_warn)
	for a: Array in list:
		var b := Look.button(a[0] + "  >", _go_there.bind(a), "Click to choose a study" if a[1] == Vector2.ZERO else "Click to go there")
		b.add_theme_font_size_override("font_size", 14); b.add_theme_color_override("font_color", a[2]); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_warn.add_child(b)

func _go_there(a: Array) -> void:                          # shows the place, and marks the machine with its window open
	if a[1] == Vector2.ZERO: toggle("research"); return
	game.look_at_tile(a[1].x, a[1].y)
	if a.size() > 3: game._drop_tool(); game.picked = a[3]; picked_changed()

func _on_belt(k: int) -> bool:
	var s: Sim = game.sim
	for l in s.pc * 2:
		for i in s.cnt[l]:
			if s.kind[l * Sim.CAP + ((s.head[l] + i) & Sim.MASK)] == k: return true
	return false

func _count(type: int, opt := 0) -> int:
	var n := 0
	for id in range(1, game.sim.e_type.size()):
		if game.sim.e_type[id] == type and (opt == 0 or game.sim.e_opt[id] == opt): n += 1
	return n

func _sent(g: int) -> int:                                 # loaded on wagons so far, all passes together
	var n: int = game.sim.used[Front.ITEM_OF[g]]
	return n if g != Front.ARROWS else n - game.sim.made[Data.BREAKER]

func _steps() -> Array:                                    # text, done?, where to look
	var s: Sim = game.sim
	var docked := 0
	for p in 3: docked += s.dock[p * Front.GOODS]
	return [
		["Three passes hold the enemy back, and their depots run dry. You feed them. You win when two of his three fortresses fall (right ends of the lines above), and lose when he comes down one pass into the valley (left end). First look around: WASD or drag the ground, the wheel zooms.", game.moved, Rect2()],
		["Power first. Press 0 and put three water wheels at the canal. They need no wires.", s.wheels >= 3, Rect2(40, 53, 14, 3)],
		["Copper: press 3 and put an ore rig on the orange ore. Its arrow shows where the ore comes out, R turns it.", _count(Data.RIG, Data.COPPER_ORE) > 0, Rect2(6, 29, 13, 11)],
		["Press 1 and drag a belt from the arrow of the rig to about here.", s.made[Data.COPPER_BAR] > 0 or _on_belt(Data.COPPER_ORE), Rect2(20, 36, 10, 5)],
		["Smelt it: a tatara furnace (6) set to copper bars, one tile away from the belt. A loader arm (2) between them brings the ore in: it takes at the ring and puts at the arrow.", s.made[Data.COPPER_BAR] > 1, Rect2(20, 36, 10, 5)],
		["Lenses: an ore rig on quartz, a belt, and a fine workshop (7) set to lens, with an arm.", s.made[Data.LENS] > 0, Rect2(23, 26, 11, 9)],
		["Charge cells: a charge works (8) at the canal. It needs copper bars and lenses. Both may come on one belt, the arm picks what is needed.", s.made[Data.CELL] > 1, Rect2(38, 53, 16, 3)],
		["Arrows: a harvester (4) in the bamboo, and a second charge works set to arrow bundles, fed with cells and bamboo.", s.made[Data.ARROWS] > 3, Rect2(22, 41, 17, 11)],
		["Now the dock: a belt with arrows to Frost Gorge, the middle dock at the top, and an arm that puts them onto it.", docked > 0 or _sent(Front.ARROWS) > 0, Rect2(61, 3, 5, 3)],
		["The wagons leave every three minutes. Send 40 arrow bundles.", _sent(Front.ARROWS) >= 40, Rect2(61, 3, 5, 3)],
		["Your first arrows are on their way. When they make a difference, a letter from the pass tells you. Next: repair kits, from jewel steel (iron sand and charcoal) and lacquer, made in an assembly hall (9).", _sent(Front.KIT) > 0, Rect2()],
		["A splitter (E) shares a belt between the docks, each kind of goods for itself. Feed all three passes. Then build an academy (G) and make iron scrolls for it: T shows what it can study.", s.done.count(1) > 0, Rect2()],
	]

func _update_hint() -> void:
	var l := _steps()
	while step < l.size() and l[step][1]: step += 1
	var on := hints_on and step <= l.size()
	_hint.visible = on
	if on and step == l.size():
		_hint_head.text = "From here on it is your war"
		_hint_text.text = "A pass attacks by itself while its depot holds more than 200 arrows and 30 repair kits: the marks on the bars above. Without arrows it falls back. Two of his fortresses taken: you win. One pass lost: he stands in the valley.\nP shows what you make, V what your machines wait for, T new weapons. The guide ends here."
	elif on:
		var head := "Step %d of %d" % [step + 1, l.size()]
		if _hint_head.text != "" and _hint_head.text != head: game.main.sound.play("arrive")
		_hint_head.text = head; _hint_text.text = l[step][0]
	_skip.text = "Got it" if step == l.size() else "Skip"; _no_hints.visible = step < l.size()

func hint_place() -> Rect2:
	if not hints_on: return Rect2()
	var l := _steps()
	return l[step][2] if step < l.size() else Rect2()

# ---------- windows ----------

func close_top() -> bool:
	if game.picked > 0: game.picked = 0; picked_changed(); return true
	for n: String in ["research", "stats", "letters", "tune"]:
		if _windows.has(n): toggle(n); return true
	return false

func toggle(n: String) -> void:
	game.main.sound.play("click")
	if n == "times": _times.visible = not _times.visible; return
	if _windows.has(n): _windows[n].queue_free(); _windows.erase(n); return
	for o: String in ["research", "stats", "letters"]:
		if _windows.has(o) and n != "tune": _windows[o].queue_free(); _windows.erase(o)
	var p := PanelContainer.new(); root.add_child(p); _windows[n] = p
	p.add_theme_stylebox_override("panel", Look.box(Color(Look.BG1, 0.97), Look.LINE, 12, 1, 14))
	var v := VBoxContainer.new(); p.add_child(v)
	var h := HBoxContainer.new(); v.add_child(h)
	var t := Look.label({"research": "Research", "stats": "Made and used", "letters": "Letters from the passes", "tune": "Try other numbers"}[n], 20, Look.ACCENT); t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(t)
	h.add_child(Look.button("x", toggle.bind(n)))
	match n:
		"research": _research(p, v)
		"stats": _stats(p, v)
		"letters": _letter_list(v)
		"tune": _tune(v)

func _picture(k: int, size: float) -> TextureRect:
	var i := TextureRect.new(); i.texture = game.main.atlas.icon(k); i.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; i.custom_minimum_size = Vector2(size, size); i.tooltip_text = Data.ITEM_NAME[k]
	return i

func _research(p: Control, v: VBoxContainer) -> void:
	v.add_child(Look.label("The academy (G) studies scrolls. Assembly halls (9) make them.", 14, Look.MUTED))
	var g := GridContainer.new(); g.columns = 4; g.add_theme_constant_override("h_separation", 16); v.add_child(g)
	var rows: Array = []
	var live := func() -> void:
		var s: Sim = game.sim
		for r: Array in rows:
			var i := Data.TECH_ORDER.find(r[0])
			var t: Array = Data.TECH[r[0]]
			var why := s.can_research(r[0])
			var all := maxi(t[1], t[2])
			r[1].disabled = why != "" or s.tech == i; r[1].remove_theme_color_override("font_disabled_color")
			if why != "": r[1].text = why
			elif s.tech == i:
				var wait: String = game.study_waits()
				r[1].text = "%d of %d%s" % [s.tech_n[i], all, ", studying" if wait == "" else ", " + wait]
				r[1].add_theme_color_override("font_disabled_color", Look.OK if wait == "" else Look.WARM)
			elif t[3] > 0: r[1].text = "Buy"
			else: r[1].text = "Study" if s.tech_n[i] == 0 else "Go on: %d of %d" % [s.tech_n[i], all]
	for id: String in Data.TECH_ORDER:
		var t: Array = Data.TECH[id]
		g.add_child(Look.label(t[0], 16)); g.add_child(Look.label(t[5], 14, Look.MUTED))
		var c := HBoxContainer.new(); g.add_child(c)
		for a: Array in [[t[1], Data.IRON_SCROLL], [t[2], Data.CLOUD_SCROLL], [t[3], Data.SALVAGE]]:
			if a[0] > 0: c.add_child(Look.label(str(a[0]), 15)); c.add_child(_picture(a[1], 24))
		var b := Look.button("", func() -> void: game.act({"op": "research", "id": id}, "click"); game.main.sound.play("click"); live.call())
		b.custom_minimum_size = Vector2(270, 34); g.add_child(b); rows.append([id, b])
	p.set_meta("live", live); live.call()

func rate(k: int, minutes: int, a: PackedInt64Array, hist: PackedInt32Array) -> float:       # a minute, over the last minutes
	var s: Sim = game.sim
	var i := maxi(0, s.hist_n - minutes * 6)               # entry i was written at second (i + 1) * 10
	if s.hist_n == 0 or i == 0: return a[k] * 1800.0 / maxi(300, s.tick)
	return (a[k] - hist[i % Sim.HIST * Data.ITEMS + k]) * 1800.0 / maxi(300, s.tick - (i + 1) * 300)

func _stats(p: Control, v: VBoxContainer) -> void:
	var span := [10]
	var rows := {}
	var tabs: Array[Button] = []
	var live := func() -> void:
		var s: Sim = game.sim
		for i in 3: tabs[i].set_pressed_no_signal([1, 10, 60][i] == span[0])
		for k: int in rows:
			var a := rate(k, span[0], s.made, s.hist_made)
			var b := rate(k, span[0], s.used, s.hist_used)
			rows[k][0].text = "%.1f" % a; rows[k][1].text = "%.1f" % b; rows[k][2].text = str(s.stock[k])
			rows[k][1].add_theme_color_override("font_color", Look.WARM if b > a + 0.5 else Look.TEXT)
			for j in 3: rows[k][j].modulate.a = 1.0 if a + b > 0.01 or s.stock[k] > 0 else 0.35
	var h := HBoxContainer.new(); v.add_child(h)
	for m: int in [1, 10, 60]:
		var b := Look.button("%d min" % m, func() -> void: span[0] = m; live.call())
		b.toggle_mode = true; h.add_child(b); tabs.append(b)
	h.add_child(Look.label("pieces a minute, averaged over this time", 14, Look.MUTED))
	var g := GridContainer.new(); g.columns = 10; g.add_theme_constant_override("h_separation", 14); g.add_theme_constant_override("v_separation", 2); v.add_child(g)
	for i in 2:
		for t: String in ["", "", "made", "used", "stored"]:
			var l := Look.label(t, 13, Look.MUTED); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; g.add_child(l)
	var half := Data.ITEMS / 2
	for i in half:
		for k: int in [1 + i, 1 + i + half]:
			if k >= Data.ITEMS: continue
			g.add_child(_picture(k, 26)); g.add_child(Look.label(Data.ITEM_NAME[k], 15))
			var r: Array[Label] = []
			for j in 3:
				var l := Look.label("0", 15); l.custom_minimum_size = Vector2(58, 0); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; g.add_child(l); r.append(l)
			rows[k] = r
	p.set_meta("live", live); live.call()

func _letter_list(v: VBoxContainer) -> void:
	var l: Array = game.sim.letters
	if l.is_empty(): v.add_child(Look.label("No letters yet. One comes when the war shows what a convoy has changed, ten minutes after it or later.", 15, Look.MUTED))
	for i in range(l.size() - 1, maxi(-1, l.size() - 13), -1):
		var t := Look.label("%s   %s: %s" % [Strip.clock(l[i].t), Data.PASS_NAME[l[i].p], letter_text(l[i])], 15, Look.GOLD if l[i].held > 0 or l[i].lost else Look.TEXT)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; t.custom_minimum_size = Vector2(760, 0); v.add_child(t)

func _tune(v: VBoxContainer) -> void:
	var s: Sim = game.sim
	var out := LineEdit.new(); out.custom_minimum_size.x = 400
	var show_ := func() -> void: out.text = "speed %d, enemy %d, wagon %d, belt %d" % [game.speed, game.sim.front.strength, game.sim.tune_wagon, game.sim.tune_belt]
	for a: Array in [["Speed of the game", 0, 2, 1, [1, 2, 4].find(game.speed), "%dx", ""], ["Strength of the enemy", 0, 300, 10, s.front.strength, "%d%%", "strength"],
			["Seconds between wagons", 60, 600, 15, s.tune_wagon, "%d s", "wagon"], ["Speed of the belts", 50, 200, 10, s.tune_belt, "%d%%", "belt"]]:
		var h := HBoxContainer.new(); v.add_child(h)
		var l := Look.label(a[0], 15); l.custom_minimum_size = Vector2(180, 0); h.add_child(l)
		var n := HSlider.new(); n.min_value = a[1]; n.max_value = a[2]; n.step = a[3]; n.value = a[4]; n.custom_minimum_size = Vector2(170, 24); n.focus_mode = Control.FOCUS_NONE; h.add_child(n)
		var w := Look.label(a[5] % (a[4] if a[6] != "" else game.speed), 15); w.custom_minimum_size = Vector2(56, 0); h.add_child(w)
		n.value_changed.connect(func(x: float) -> void:
			if a[6] == "": game.set_speed(1 << int(x))
			else: game.sim.act({"op": "tune", "k": a[6], "v": int(x)})
			w.text = a[5] % (int(x) if a[6] != "" else game.speed); show_.call())
	show_.call()
	var h := HBoxContainer.new(); v.add_child(h)
	out.editable = false; out.custom_minimum_size = Vector2(330, 0); h.add_child(out)
	h.add_child(Look.button("Copy text", func() -> void: DisplayServer.clipboard_set(out.text); toast("Copied")))

func show_end() -> void:
	for n: String in _windows.keys(): _windows[n].queue_free()
	_windows.clear()
	for l in _letters: l.visible = false
	_toasts.visible = false; _hint.visible = false; _warn.visible = false
	game.main.end_screen()
