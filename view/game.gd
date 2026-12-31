# One running valley: time, camera, tools. Everything the player does goes through act(): alone into sim.act(), in a match to the others first.
extends Node
const Data := preload("res://rules/data.gd")
const Front := preload("res://rules/front.gd")
const Sim := preload("res://rules/sim.gd")
const Route := preload("res://rules/route.gd")
const Look := preload("res://view/look.gd")
const Map := preload("res://view/map.gd")
const Hud := preload("res://view/hud.gd")
const T := Map.T

const KEYS := {KEY_1: Data.BELT, KEY_2: Data.ARM, KEY_3: Data.RIG, KEY_4: Data.GROVE, KEY_5: Data.KILN, KEY_6: Data.TATARA, KEY_7: Data.WORKSHOP, KEY_8: Data.CHARGE, KEY_9: Data.HALL, KEY_0: Data.WHEEL,
	KEY_E: Data.SPLITTER, KEY_F: Data.TUNNEL_IN, KEY_G: Data.ACADEMY, KEY_H: Data.REACTOR}

var main: Node
var sim: Sim
var match_: Node                                           # a match with others (view/match.gd), null = alone
var start := "new"
var map: Map
var over: Node2D
var hud: Hud
var cam := Vector2(50, 40) * T
var zoom := 1.0
var speed := 1
var paused := false
var ended := false
var acc := 0.0
var step_ms := 0.0
var step_max := 0.0

var tool := 0                                              # building in hand
var mode := ""                                             # "", "remove", "copy", "cut", "paste"
var dirs := {}                                             # every building keeps its own direction
var dir: int:
	get: return dirs.get(tool, 1)
	set(v): dirs[tool] = v
var wheel_dir := 0                                         # water wheels stand upright unless turned
var opt := {Data.KILN: Data.CHARCOAL, Data.TATARA: Data.COPPER_BAR, Data.WORKSHOP: Data.LENS, Data.CHARGE: Data.CELL, Data.HALL: Data.KIT}
var clip: Array = []                                       # type, x, y, direction, option, counted from the middle
var tile := Vector2i(-1, -1)
var from := Vector2i(-1, -1)                               # where a drag began
var button := 0
var pen := false                                           # belt by clicks: every click fixes a corner
var flip := false
var axis_open := false
var picked := 0                                            # building with its window open
var wait_view := false
var moved := false                                         # for the hints
var grab := Vector2.ZERO
var ghost: Array = []
var ghost_bad: Array = []
var ghost_warn: Array = []                                 # can be built, but would not work: yellow
var ghost_why := ""
var fresh := Vector2i(-1, -1)                              # just built here: no ghost until the pointer moves on
var _ghost_key := ""
var _pan := false
var _autosave := 0
var replay: Array = []                                     # [seed, kind, steps, orders, name] of a code that is watched, else empty
var replay_at := 0                                         # orders already carried out
var ran_out := false                                       # the recording is over, the war was not
var frozen := false                                        # the demo scene: one picture, no hands
var fingers := {}                                          # touches on the ground
var _multi := false                                        # two fingers: move and zoom, nothing is built
var _tap := false                                          # this touch acts when the finger lifts

func setup(main_: Node, sim_: Sim) -> void:
	main = main_; sim = sim_
	RenderingServer.set_default_clear_color(Color("#050f14"))
	map = Map.new(); add_child(map); map.setup(sim, main.atlas.small, main.atlas.big)
	over = Node2D.new(); add_child(over); over.draw.connect(_draw_over)
	hud = Hud.new(); add_child(hud); hud.setup(self)
	if match_: match_.applied.connect(_applied)
	_autosave = sim.tick / (30 * 300)
	_place_camera()

func set_held(v: bool) -> void:                            # out of sight and standing still, behind the main menu
	process_mode = Node.PROCESS_MODE_DISABLED if v else Node.PROCESS_MODE_INHERIT
	map.visible = not v; over.visible = not v; hud.visible = not v
	fingers.clear(); _multi = false; _pan = false; button = 0
	if not v: set_paused(true)

func freeze() -> void:
	frozen = true; paused = true
	map.clock = 1.0; map.back = 0.0
	hud.freeze()

func load_sim(s: Sim) -> void:
	sim = s; map.use(s); picked = 0; ended = false; _drop_tool(); hud.reset()

func _screen() -> Vector2:
	return Vector2(get_viewport().get_visible_rect().size)

func _place_camera() -> void:
	cam = cam.clamp(Vector2.ZERO, Vector2(Sim.W, Sim.H) * T)
	var t := Transform2D(0, Vector2(zoom, zoom), 0, (_screen() / 2 - cam * zoom).round())
	map.transform = t; over.transform = t

func to_world(p: Vector2) -> Vector2:
	return (p - _screen() / 2) / zoom + cam

func zoom_at(p: Vector2, f: float) -> void:
	var w := to_world(p)
	zoom = clampf(zoom * f, 0.22 / main.px(), 3.0 / main.px())
	cam = w - (p - _screen() / 2) / zoom
	moved = true

func look_at_tile(x: float, y: float) -> void:
	cam = Vector2(x, y) * T

func _process(delta: float) -> void:
	if frozen:
		_place_camera(); map.refresh(false); over.queue_redraw()
		return
	if match_: _step_match(delta)
	elif not paused and not ended and not main.busy():
		acc += minf(delta, 0.1) * Data.STEPS * speed
		var n := mini(int(acc), 16 if replay.is_empty() else 64)
		acc -= int(acc)
		if n > 0:
			var t := Time.get_ticks_usec()
			for i in n:
				if not replay.is_empty() and not _orders(): break
				sim.step()
			var ms := (Time.get_ticks_usec() - t) / 1000.0 / n
			step_ms = lerpf(step_ms, ms, 0.05); step_max = maxf(step_max * 0.995, ms)
			_events()
		map.back = 1.0 - acc
		map.clock += delta * (0.0 if main.calm else 1.0)
		var five := sim.tick / (30 * 300)
		if five > _autosave and not main.test and replay.is_empty(): main.save_slot("auto", sim)
		_autosave = five
	if not main.busy():
		var v := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
		v += Vector2(float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT)), float(Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_UP)))
		if v != Vector2.ZERO and not Input.is_key_pressed(KEY_CTRL):
			cam += v.limit_length() * delta * 1100.0 / zoom; moved = true
	_place_camera()
	tile = Vector2i((to_world(get_viewport().get_mouse_position()) / T).floor())
	if match_ and not hud.over_ui(): match_.work_at(tile, tool, delta)
	map.mats.ground.set_shader_parameter("grid", 0.16 if tool > 0 or mode != "" else (0.05 if zoom > 0.6 else 0.0))
	map.refresh(true)
	_make_ghost()
	over.queue_redraw()

func _step_match(delta: float) -> void:                    # a match goes on whatever this player looks at: no pause, no menu stops it
	var t := Time.get_ticks_usec()
	var n: int = match_.pump(delta)
	var far: bool = match_.far()
	map.visible = not far; over.visible = not far          # catching up is work enough
	if far: sim.events.clear(); return
	if n > 0:
		var ms := (Time.get_ticks_usec() - t) / 1000.0 / n
		step_ms = lerpf(step_ms, ms, 0.05); step_max = maxf(step_max * 0.995, ms)
		_events()
	if match_.repaired: match_.repaired = false; hud.toast("The devices did not agree, the match was read again", Look.WARM)
	if match_.coop.over() and not ended: ended = true; hud.show_end()        # it happened while this player was away
	map.back = (1.0 - match_.net.alpha()) * match_.coop.pace() if not ended else 0.0
	map.clock += delta * (0.0 if main.calm else 1.0)

func _applied(slot: int, d: Variant, r: Dictionary) -> void:      # an order of anybody has been carried out, or refused
	if d is int or not d is Dictionary: return
	var op: String = d.op
	var name_: String = match_.name_of(slot)
	var mine: bool = slot == match_.me()
	if mine:
		_ghost_key = ""
		var why: String = r.why % match_.name_of(r.who) if r.who >= 0 else r.why
		if why != "": hud.toast(why, Look.DANGER if r.n == 0 else Look.WARM)
		if r.n > 0 and op in ["build", "remove", "set", "turn", "undo", "redo", "research"]: main.sound.play({"build": "place", "turn": "place", "redo": "place", "set": "click", "research": "click"}.get(op, "remove"))
		elif why != "": main.sound.play("no")
	if r.n == 0: return
	match op:
		"research":
			var t: Array = Data.TECH[d.id]
			hud.toast(("You have bought: %s" if t[3] > 0 else "The academy studies: %s") % t[0] if mine else ("%s has bought: %s" if t[3] > 0 else "%s has the academy study: %s") % [name_, t[0]], match_.color_of(slot))
		"pace":
			var p: int = match_.coop.pace()
			if d.v > 1: hud.toast("%s for %dx%s" % ["You ask" if mine else name_ + " asks", d.v, ": all agree, %dx" % p if p > 1 else ", it starts when all ask for it"], match_.color_of(slot))
			else: hud.toast("Normal speed" if mine else "%s wants the normal speed" % name_, match_.color_of(slot))
		"leave": hud.toast("%s has left. You go on with the valley" % name_, match_.color_of(slot))
		"gone": hud.toast("%s has lost the connection. You go on with the valley" % match_.name_of(d.s), match_.color_of(d.s))
		"here": hud.toast("%s is back" % name_, match_.color_of(slot))
	hud.time_changed()

func _orders() -> bool:                                    # the recorded orders of this step; false at the end of the recording
	var l: Array = replay[3]
	while replay_at < l.size() and l[replay_at][0] == sim.tick:
		sim.act(l[replay_at][1]); replay_at += 1
	if sim.tick < replay[2] or sim.front.lost >= 0 or sim.won > 0: return true
	_events()
	if not ended:
		ended = true; ran_out = true; hud.show_end()
	return false

func _events() -> void:
	for e in sim.events:
		hud.news(e)
		match e.e:
			"lost", "won":
				ended = true; main.sound.play("lost" if e.e == "lost" else "won"); hud.show_end()
	sim.events.clear()

# ---------- hands ----------

func act(a: Dictionary, sound := "place") -> Dictionary:
	if not replay.is_empty(): return {"ok": false, "n": 0, "why": ""}
	_ghost_key = ""; fresh = Vector2i(-1, -1)
	if match_:                                             # it happens when it comes back, see _applied
		var on: bool = match_.send(a)
		if not on: hud.toast("No connection, wait a moment", Look.WARM); main.sound.play("no")
		return {"ok": on, "n": 0, "why": "", "sent": on}
	var r := sim.act(a)
	if r.n > 0: main.sound.play(sound)
	elif r.why != "": hud.toast(r.why, Look.DANGER); main.sound.play("no")
	return r

func take(type: int) -> void:
	_drop_tool()
	if not replay.is_empty(): return
	if not sim.has_tech(Data.BUILD[type][5]):
		hud.toast("%s: research it first (T)" % Data.BUILD[type][0], Look.DANGER); main.sound.play("no")
		return
	tool = type; picked = 0; main.sound.play("click"); hud.tool_changed()

func set_mode(m: String) -> void:
	_drop_tool()
	if not replay.is_empty(): return
	mode = m; picked = 0; hud.tool_changed()

func _drop_tool() -> void:
	tool = 0; mode = ""; pen = false; from = Vector2i(-1, -1); button = 0; flip = false; _ghost_key = ""
	if hud: hud.tool_changed()

func corner(type: int, d: int) -> Vector2i:                # top left tile of a building held at the pointer
	var s := Data.size_of(type, d)
	return tile - Vector2i((s.x - 1) / 2, (s.y - 1) / 2)

func _make_ghost() -> void:
	var key := str([tool, mode, dir, wheel_dir, tile, from, flip, pen, button, sim.belt_version, clip.size(), opt.get(tool, 0), sim.stock[Data.JEWEL_STEEL]])
	if key == _ghost_key: return
	_ghost_key = key
	ghost = []; ghost_bad = []; ghost_warn = []; ghost_why = ""
	if tile == fresh and button == 0: return
	fresh = Vector2i(-1, -1)
	if mode == "paste":
		for c: Array in clip: ghost.append_array([c[0], tile.x + c[1], tile.y + c[2], c[3], c[4]])
	elif tool == Data.BELT:
		var tier := 1 if sim.has_tech("belt2") and hud.fast_belts else 0
		if from.x < 0: ghost = [Data.BELT, tile.x, tile.y, dir, tier]
		else:
			if axis_open and tile != from: flip = absi(tile.y - from.y) > absi(tile.x - from.x); axis_open = false
			ghost = Route.belt(sim, from.x, from.y, tile.x, tile.y, flip, dir, tier)
	elif tool == Data.TUNNEL_IN:
		if from.x < 0: ghost = [Data.TUNNEL_IN, tile.x, tile.y, dir, 0]
		else:
			var v := tile - from
			if v != Vector2i.ZERO: dir = (1 if v.x > 0 else 3) if absi(v.x) >= absi(v.y) else (2 if v.y > 0 else 0)
			var n := clampi(maxi(absi(v.x), absi(v.y)), 1, 5)
			ghost = [Data.TUNNEL_IN, from.x, from.y, dir, 0, Data.TUNNEL_OUT, from.x + Data.DX[dir] * n, from.y + Data.DY[dir] * n, dir, 0]
	elif tool > 0:
		var d := dir if tool in [Data.ARM, Data.SPLITTER, Data.RIG, Data.GROVE] else (wheel_dir if tool == Data.WHEEL else 0)
		if tool == Data.SPLITTER and sim.inside(tile.x, tile.y) and sim.is_belt(sim.occ[tile.y * Sim.W + tile.x]): d = sim.e_dir[sim.occ[tile.y * Sim.W + tile.x]]
		var c := corner(tool, d)
		if from.x >= 0:
			var a := from - (tile - c)
			ghost = Route.row(tool, d, a.x, a.y, c.x, c.y, opt.get(tool, 0))
		else: ghost = [tool, c.x, c.y, d, opt.get(tool, 0)]
	var steel := 0
	for i in range(0, ghost.size(), 5):
		var why := sim.can_build(ghost[i], ghost[i + 1], ghost[i + 2], ghost[i + 3], ghost[i + 4])
		if why == "":
			steel += sim.price(ghost[i], ghost[i + 4])
			if steel > sim.stock[Data.JEWEL_STEEL]: why = "Not enough jewel steel in the storehouse"
		ghost_bad.append(why != "" and why != "same")
		if why != "" and why != "same": ghost_why = why
		var idle := arm_idle(ghost[i + 1], ghost[i + 2], ghost[i + 3]) if ghost[i] == Data.ARM and tool == Data.ARM and why == "" else ""
		ghost_warn.append(idle != "")
		if idle != "" and ghost_why == "": ghost_why = idle

func arm_idle(x: int, y: int, d: int) -> String:           # why an arm would carry nothing here, "" = it works
	var end := [0, 0]                                      # what stands at the ring and at the arrow
	for i in 2:
		var q := i * 2 - 1
		var ex := x + Data.DX[d] * q
		var ey := y + Data.DY[d] * q
		var id := sim.occ[ey * Sim.W + ex] if sim.inside(ex, ey) else 0
		var type := sim.e_type[id] if id > 0 else 0
		var name_: String = "the ring (takes)" if i == 0 else "the arrow (puts)"
		if type == 0: return "Nothing at %s of the arm yet. R turns it" % name_
		if type == Data.SPLITTER or type == Data.TUNNEL_IN or type == Data.TUNNEL_OUT: return "An arm cannot reach into a %s, move it to an open belt" % ("splitter" if type == Data.SPLITTER else "tunnel")
		if type == Data.ARM: return "Arms do not hand over to each other"
		if i == 0 and type in [Data.DOCK, Data.WHEEL, Data.REACTOR, Data.ACADEMY] or i == 1 and type in [Data.RIG, Data.GROVE, Data.WHEEL]: return "%s: nothing to %s. R turns the arm" % [Data.BUILD[type][0], "take here" if i == 0 else "put in here"]
		end[i] = id
	var from_ := sim.e_type[end[0]]
	var to := sim.e_type[end[1]]
	if from_ >= Data.RIG and from_ <= Data.HALL and to >= Data.KILN and to <= Data.HALL and sim.e_opt[end[0]] > 0 and sim.e_opt[end[1]] > 0:
		var ing: Array = Data.RECIPES[sim.e_opt[end[1]]][3]
		for i in range(0, ing.size(), 2):
			if ing[i] == sim.e_opt[end[0]]: return ""
		return "%s is not needed there" % Data.ITEM_NAME[sim.e_opt[end[0]]]
	return ""

func done() -> void:                                       # Esc, and the DONE button for fingers
	if pen: pen = false; from = Vector2i(-1, -1)
	elif tool > 0 or mode != "": _drop_tool()
	elif not hud.close_top(): main.pause_menu()

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and not e.pressed:
		fingers.erase(e.index)
		if fingers.is_empty(): _multi = false

func _finger(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if not e.pressed: return
		hud.fold()
		fingers[e.index] = e.position
		if fingers.size() == 2:                            # the second finger takes back what the first one began
			_multi = true; _pan = false; button = 0; _tap = false; _ghost_key = ""
			if not pen: from = Vector2i(-1, -1)
	elif fingers.has(e.index):
		if fingers.size() < 2: fingers[e.index] = e.position; return
		var a := _two()
		fingers[e.index] = e.position
		var b := _two()
		if a[1] > 10.0 and b[1] > 10.0: zoom_at(b[0], b[1] / a[1])
		cam -= (b[0] - a[0]) / zoom; moved = true

func _two() -> Array:                                      # middle and distance of the first two fingers
	var p: Array = fingers.values()
	return [(p[0] + p[1]) * 0.5, p[0].distance_to(p[1])]

func _unhandled_input(e: InputEvent) -> void:
	if main.busy() or frozen: return
	if e is InputEventScreenTouch or e is InputEventScreenDrag: _finger(e); return
	if _multi and e is InputEventMouse: return
	if e is InputEventMouseMotion:
		if _pan or e.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			cam -= e.relative / zoom; moved = true
	elif e is InputEventMagnifyGesture: zoom_at(e.position, e.factor)
	elif e is InputEventPanGesture: cam += e.delta * 20.0 / zoom
	elif e is InputEventMouseButton:
		tile = Vector2i((to_world(e.position) / T).floor())
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP: if e.pressed: zoom_at(e.position, 1.15)
			MOUSE_BUTTON_WHEEL_DOWN: if e.pressed: zoom_at(e.position, 1.0 / 1.15)
			MOUSE_BUTTON_LEFT: _press(e) if e.pressed else _release(e)
			MOUSE_BUTTON_RIGHT:
				if not replay.is_empty(): pass
				elif e.pressed:
					if pen: pen = false; from = Vector2i(-1, -1)
					elif tool > 0 or mode != "": _drop_tool()
					else: from = tile; button = 2
				elif button == 2:
					act({"op": "remove", "r": [from.x, from.y, tile.x, tile.y]}, "remove"); from = Vector2i(-1, -1); button = 0
	elif e is InputEventKey and e.pressed: fresh = Vector2i(-1, -1); _ghost_key = ""; _key(e); get_viewport().set_input_as_handled()

func _press(e: InputEventMouseButton) -> void:
	if main.touch_on and (mode == "paste" or tool == Data.BELT and pen): _tap = true
	elif mode == "paste":
		act({"op": "build", "l": ghost})
	elif mode != "": from = tile; button = 1
	elif tool == Data.BELT and pen: _belt_leg()
	elif tool > 0: from = tile; button = 1; axis_open = tool == Data.BELT; flip = false
	else: _pan = true; grab = e.position

func _release(e: InputEventMouseButton) -> void:
	_ghost_key = ""; _make_ghost()
	if _tap:
		_tap = false
		if mode == "paste": act({"op": "build", "l": ghost})
		elif pen: _belt_leg()
		return
	if _pan:
		_pan = false
		if e.position.distance_to(grab) < (20 if main.touch_on else 6): _choose()
		return
	if button != 1: return
	button = 0
	if mode == "remove": act({"op": "remove", "r": [from.x, from.y, tile.x, tile.y]}, "remove"); from = Vector2i(-1, -1)
	elif mode == "copy" or mode == "cut": _copy()
	elif tool == Data.BELT:
		if tile == from: pen = true; axis_open = true      # a click: go on by clicks
		else:
			dir = ghost[ghost.size() - 2] if ghost.size() > 0 else dir
			act({"op": "build", "l": ghost}); from = Vector2i(-1, -1)
	elif tool == Data.TUNNEL_IN and (tile == from or ghost_bad.has(true)):         # never half a tunnel
		hud.toast("Drag from the entrance to the exit, up to 5 tiles away" if tile == from else ghost_why, Look.WARM); main.sound.play("no"); from = Vector2i(-1, -1)
	elif tool > 0:
		var r := act({"op": "build", "l": ghost}); from = Vector2i(-1, -1)
		if r.n > 0 or r.has("sent"): fresh = tile

func _belt_leg() -> void:                                  # one click in pen mode
	_ghost_key = ""; _make_ghost()
	if ghost.size() > 0:
		dir = ghost[ghost.size() - 2]
		act({"op": "build", "l": ghost})
	var stop := tile == from
	var last := ghost.slice(ghost.size() - 5)
	if last.size() == 5 and (last[1] != tile.x or last[2] != tile.y): stop = true      # ran into something: finished
	from = tile; flip = (dir & 1) == 0; axis_open = false
	if stop: pen = false; from = Vector2i(-1, -1)

func _choose() -> void:
	picked = 0
	if sim.inside(tile.x, tile.y):
		var id := sim.occ[tile.y * Sim.W + tile.x]
		if id > 0 and sim.e_type[id] != Data.BELT and sim.e_type[id] != Data.TUNNEL_IN and sim.e_type[id] != Data.TUNNEL_OUT: picked = id; main.sound.play("click")
	hud.picked_changed()

func _copy() -> void:
	var l: Array = []
	var cut := mode == "cut"
	var a := from.min(tile)
	var b := from.max(tile)
	for id in sim.entities_in(a.x, a.y, b.x, b.y):
		if sim.e_type[id] != Data.STORE and sim.e_type[id] != Data.DOCK: l.append([sim.e_type[id], sim.e_x[id] - (a.x + b.x) / 2, sim.e_y[id] - (a.y + b.y) / 2, sim.e_dir[id], sim.e_opt[id]])
	if l.is_empty(): hud.toast("Nothing to copy here"); _drop_tool(); return
	if cut: act({"op": "remove", "r": [a.x, a.y, b.x, b.y]}, "remove")
	clip = l; set_mode("paste")

func _turn() -> void:
	if mode == "paste":
		for c: Array in clip:
			var s := Data.size_of(c[0], c[3])
			var x: int = c[1]
			c[1] = -c[2] - (s.y - 1); c[2] = x; c[3] = (c[3] + 1) & 3 if c[0] <= Data.GROVE else (c[3] ^ 1 if c[0] == Data.WHEEL else 0)
		_ghost_key = ""
	elif tool == Data.BELT and from.x >= 0: flip = not flip; axis_open = false
	elif tool == Data.WHEEL: wheel_dir ^= 1
	elif tool > 0: dir = (dir + 1) & 3
	elif sim.inside(tile.x, tile.y):                       # turn what is under the pointer
		var id := sim.occ[tile.y * Sim.W + tile.x]
		if id > 0 and sim.e_type[id] <= Data.GROVE and match_: act({"op": "turn", "x": tile.x, "y": tile.y})
		elif id > 0 and sim.e_type[id] <= Data.GROVE:
			var l := [sim.e_type[id], sim.e_x[id], sim.e_y[id], (sim.e_dir[id] + 1) & 3, sim.e_opt[id]]
			if not sim.is_belt(id): sim.act({"op": "remove", "r": [l[1], l[2], l[1], l[2]]})
			act({"op": "build", "l": l})

func _pick() -> void:
	var id := sim.occ[tile.y * Sim.W + tile.x] if sim.inside(tile.x, tile.y) else 0
	if id == 0 or sim.e_type[id] == Data.DOCK or sim.e_type[id] == Data.STORE or tool == sim.e_type[id] and dir == sim.e_dir[id] and opt.get(tool, 0) == sim.e_opt[id]: _drop_tool(); return
	take(Data.TUNNEL_IN if sim.e_type[id] == Data.TUNNEL_OUT else sim.e_type[id])
	if tool == Data.WHEEL: wheel_dir = sim.e_dir[id]
	elif tool <= Data.GROVE: dir = sim.e_dir[id]
	if tool >= Data.KILN and tool <= Data.HALL and sim.e_opt[id] > 0 or tool == Data.ARM: opt[tool] = sim.e_opt[id]
	hud.tool_changed()

func _key(e: InputEventKey) -> void:
	if not replay.is_empty() and not e.keycode in [KEY_SPACE, KEY_PAUSE, KEY_PLUS, KEY_EQUAL, KEY_KP_ADD, KEY_MINUS, KEY_KP_SUBTRACT, KEY_V, KEY_T, KEY_P, KEY_L, KEY_F3]: return
	if e.is_command_or_control_pressed():
		match e.keycode:
			KEY_C: set_mode("copy")
			KEY_X: set_mode("cut")
			KEY_V: if clip.size() > 0: set_mode("paste")
			KEY_Z: act({"op": "redo" if e.shift_pressed else "undo"}, "remove")
			KEY_Y: act({"op": "redo"})
		return
	match e.keycode:
		KEY_ESCAPE: done()
		KEY_R: _turn()
		KEY_Q: _pick()
		KEY_X, KEY_DELETE: set_mode("remove")
		KEY_C: if clip.size() > 0: set_mode("paste")
		KEY_V: wait_view = not wait_view; hud.tool_changed()
		KEY_T: hud.toggle("research")
		KEY_P: hud.toggle("stats")
		KEY_L: hud.toggle("letters")
		KEY_SPACE, KEY_PAUSE: set_paused(not paused)
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD: set_speed((match_.wish() if match_ else speed) * 2)
		KEY_MINUS, KEY_KP_SUBTRACT: set_speed((match_.wish() if match_ else speed) / 2)
		KEY_F1: hud.toggle("tune")
		KEY_F3: hud.toggle("times")
		_:
			if KEYS.has(e.keycode) and not e.echo:
				if tool == KEYS[e.keycode]: _drop_tool()
				else: take(KEYS[e.keycode])

func set_speed(v: int) -> void:
	if match_:                                             # a wish: all have to ask for it
		if match_.me() >= 0: act({"op": "pace", "v": 1 if v < 2 else 2 if v < 4 else 4})
		hud.time_changed(); return
	speed = clampi(v, 1, 4 if replay.is_empty() else 32); paused = false; hud.time_changed()

func set_paused(v: bool) -> void:
	if match_: hud.toast("A match with others has no pause"); return
	paused = v; hud.time_changed()

# ---------- what lies over the valley ----------

func _draw_over() -> void:
	if wait_view: _draw_waits()
	if picked > 0 and sim.e_type[picked] > 0:
		var s := Data.size_of(sim.e_type[picked], sim.e_dir[picked])
		over.draw_rect(Rect2(sim.e_x[picked] * T, sim.e_y[picked] * T, s.x * T, s.y * T).grow(3), Look.ACCENT, false, 3.0 / zoom)
	var h := hud.hint_place()
	if h.size.x > 0:
		var g := 6.0 + 4.0 * sin(map.clock * 3.0)
		over.draw_rect(Rect2(h.position * T, h.size * T).grow(g), Color(Look.GOLD, 0.9), false, 3.0 / zoom)
	if match_: _draw_match()
	if hud.over_ui(): return
	if (mode == "remove" or mode == "copy" or mode == "cut" or button == 2):
		var a := from if from.x >= 0 else tile
		var r := Rect2(a.min(tile), (a - tile).abs() + Vector2i.ONE)
		var c := Look.ACCENT if mode == "copy" else Look.DANGER
		over.draw_rect(Rect2(r.position * T, r.size * T), Color(c, 0.18)); over.draw_rect(Rect2(r.position * T, r.size * T), c, false, 2.0 / zoom)
		return
	if ghost.is_empty():
		if zoom > 0.5 and sim.inside(tile.x, tile.y) and tool == 0:
			var id := sim.occ[tile.y * Sim.W + tile.x]
			var r := Rect2(tile.x * T, tile.y * T, T, T)
			if id > 0:
				var s := Data.size_of(sim.e_type[id], sim.e_dir[id])
				r = Rect2(sim.e_x[id] * T, sim.e_y[id] * T, s.x * T, s.y * T)
				if sim.e_type[id] == Data.ARM: _draw_reach(sim.e_x[id], sim.e_y[id], sim.e_dir[id])
			over.draw_rect(r, Color(Look.TEXT, 0.35), false, 1.5 / zoom)
		return
	for i in range(0, ghost.size(), 5):
		var bad: bool = ghost_bad[i / 5]
		var type: int = ghost[i]
		var o: int = sim.ore_at(type, ghost[i + 1], ghost[i + 2]) if type == Data.RIG or type == Data.GROVE else (ghost[i + 4] if type != Data.ARM else 0)
		var warn: bool = ghost_warn[i / 5]
		map.picture(over, type, ghost[i + 1], ghost[i + 2], ghost[i + 3], o, Color(1, 0.45, 0.45, 0.75) if bad else Color(1, 0.8, 0.3, 0.85) if warn else Color(1, 1, 1, 0.82))
		var s := Data.size_of(type, ghost[i + 3])
		over.draw_rect(Rect2(ghost[i + 1] * T, ghost[i + 2] * T, s.x * T, s.y * T), Color(Look.DANGER if bad else Look.GOLD if warn else Look.OK, 0.9), false, (3.0 if warn else 1.5) / zoom)
		if type == Data.ARM: _draw_reach(ghost[i + 1], ghost[i + 2], ghost[i + 3])

func _draw_match() -> void:                                # my orders that are not back yet, and where the others work
	var blink := 0.45 + 0.15 * sin(map.clock * 9.0)
	for a: Array in match_.sent:
		var d: Dictionary = a[1]
		if d.op == "build":
			for i in range(0, d.l.size(), 5):
				var s := Data.size_of(d.l[i], d.l[i + 3])
				map.picture(over, d.l[i], d.l[i + 1], d.l[i + 2], d.l[i + 3], d.l[i + 4] if d.l[i] >= Data.KILN else 0, Color(1, 1, 1, blink))
				over.draw_rect(Rect2(d.l[i + 1] * T, d.l[i + 2] * T, s.x * T, s.y * T), Color(Look.ACCENT, blink), false, 1.5 / zoom)
		elif d.op == "remove":
			var p := Vector2(mini(d.r[0], d.r[2]), mini(d.r[1], d.r[3]))
			over.draw_rect(Rect2(p * T, (Vector2(absi(d.r[2] - d.r[0]), absi(d.r[3] - d.r[1])) + Vector2.ONE) * T), Color(Look.DANGER, blink * 0.5))
	var font := ThemeDB.fallback_font
	for s in match_.coop.seats:
		var p: Vector2 = match_.place_of(s)
		if s == match_.me() or p.x < 0 or match_.coop.here[s] == 0: continue
		var c: Color = match_.color_of(s)
		var k: float = main.ui_scale() / zoom              # the same size on the screen at every zoom
		p *= T
		over.draw_arc(p, 9.0 * k, 0, TAU, 24, Look.INK, 5.0 * k, true); over.draw_arc(p, 9.0 * k, 0, TAU, 24, c, 3.0 * k, true); over.draw_circle(p, 2.5 * k, c)
		var hand: int = match_.coop.spot[s] / Sim.N
		var fs := Look.fs(15)
		var wide := font.get_string_size(match_.name_of(s), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + (26.0 if hand > 0 else 0.0)
		over.draw_set_transform(p + Vector2(14, -14) * k, 0.0, Vector2(k, k))
		over.draw_rect(Rect2(0, -fs - 4, wide + 12, fs + 10), Color(Look.BG2, 0.85)); over.draw_rect(Rect2(0, -fs - 4, 3, fs + 10), c)
		over.draw_string(font, Vector2(8, 0), match_.name_of(s), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
		if hand > 0: over.draw_texture_rect_region(map.atlas, Rect2(wide - 14, -fs - 2, 22, 22), Map.small_cell(32 + hand))
		over.draw_set_transform(Vector2.ZERO)

func _draw_reach(x: int, y: int, d: int) -> void:          # where an arm takes and where it puts
	var a := Vector2(x + 0.5, y + 0.5)
	var v := Vector2(Data.DX[d], Data.DY[d])
	over.draw_circle((a - v) * T, 0.2 * T, Color(Look.GOLD, 0.9), false, 2.5 / zoom, true)
	var p := (a + v) * T
	var side := Vector2(-v.y, v.x) * T * 0.24
	over.draw_colored_polygon(PackedVector2Array([p - v * T * 0.2 - side, p - v * T * 0.2 + side, p + v * T * 0.3]), Color(Look.OK, 0.95))
	over.draw_line((a - v * 0.75) * T, p - v * T * 0.2, Color(Look.OK, 0.7), 2.5 / zoom, true)

func blocked(p: int) -> int:                               # the item that lies at the end of the belt at a dock and is not taken, 0 = none
	for i in sim.arm.size():
		if sim.a_dk[i] != Sim.TO_DOCK or sim.a_dst[i] != p or sim.a_sk[i] != Sim.TO_BELT or sim.e_opt[sim.arm[i]] > 0: continue
		for q in 2:
			var l := (sim.a_src[i] & ~1) + q
			if sim.cnt[l] == 0 or sim.l_link[l] != 0: continue
			var x := l * Sim.CAP + sim.head[l]
			if sim.gap[x] < 120 and sim.kind[x] > 0 and ((sim.dock_mask[p] >> sim.kind[x]) & 1) == 0: return sim.kind[x]
	return 0

func study_waits() -> String:                              # why the chosen study stands still
	if sim.tech < 0: return ""
	var n := 0
	var need := 0
	for id in sim.mach:
		if sim.e_type[id] != Data.ACADEMY: continue
		n += 1
		if sim.e_state[id] == Sim.NO_POWER: need = -1
		elif sim.e_state[id] != Sim.WAITS: return ""
		elif need == 0: need = missing(id)
	if n == 0: return "needs an academy (G)"
	return "the academy has no power" if need < 0 else "waits for %ss" % Data.ITEM_NAME[need].to_lower() if need > 0 else ""

func missing(id: int) -> int:                              # the first ingredient a machine lacks
	var type := sim.e_type[id]
	if type == Data.REACTOR: return Data.CELL
	if type == Data.ACADEMY:
		if sim.tech < 0: return 0
		return Data.IRON_SCROLL if sim.e_in[id * 4] < 1 else Data.CLOUD_SCROLL
	if type < Data.KILN or type > Data.HALL or sim.e_opt[id] == 0: return 0
	var ing: Array = Data.RECIPES[sim.e_opt[id]][3]
	for i in range(0, ing.size(), 2):
		if sim.e_in[id * 4 + i / 2] < ing[i + 1]: return ing[i]
	return 0

func _draw_waits() -> void:                                # one colour per state, and the thing that is missing
	var a := to_world(Vector2.ZERO) / T
	var b := to_world(_screen()) / T
	for id in range(1, sim.e_type.size()):
		var type := sim.e_type[id]
		if type < Data.RIG or type == Data.WHEEL or type == Data.STORE or type == Data.DOCK: continue
		var s := Data.size_of(type, sim.e_dir[id])
		if sim.e_x[id] > b.x or sim.e_y[id] > b.y or sim.e_x[id] + s.x < a.x or sim.e_y[id] + s.y < a.y: continue
		var st := sim.e_state[id]
		var r := Rect2(sim.e_x[id] * T, sim.e_y[id] * T, s.x * T, s.y * T)
		over.draw_rect(r, Color(Look.STATE_COLOR[st], 0.38)); over.draw_rect(r, Look.STATE_COLOR[st], false, 3.0 / zoom)
		var k := missing(id) if st == Sim.WAITS else 0
		if k > 0:
			var c := r.get_center()
			over.draw_circle(c, T * 0.85, Color(0.01, 0.06, 0.08, 0.92)); over.draw_circle(c, T * 0.85, Look.STATE_COLOR[st], false, 3.0, true)
			over.draw_texture_rect_region(map.atlas, Rect2(c - Vector2(T, T) * 0.6, Vector2(T, T) * 1.2), Map.small_cell(k))
