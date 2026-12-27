# Plays the real game with real input events and takes pictures. Start: factory.exe -- --drive=<name> --out=<folder>
# In the browser: index.html?drive=<name>. The result is printed as one line "DRIVE <name> ok" or "DRIVE <name> FAIL ...".
extends Node
const Data := preload("res://rules/data.gd")
const Front := preload("res://rules/front.gd")
const Sim := preload("res://rules/sim.gd")
const Plan := preload("res://rules/plan.gd")
const Map := preload("res://view/map.gd")

var main: Node
var out := ""
var bad: Array[String] = []
var at := Vector2(400, 400)

func _ready() -> void:
	out = main.args.get("out", "")
	var name_: String = main.args.drive
	await _frames(3)
	await call("_" + name_)
	print("DRIVE %s %s" % [name_, "ok" if bad.is_empty() else "FAIL " + "; ".join(bad)])
	if not OS.has_feature("web"): get_tree().quit(0 if bad.is_empty() else 1)
	else: JavaScriptBridge.eval("document.title = 'DRIVE %s %s'" % [name_, "ok" if bad.is_empty() else "FAIL"], true)

func must(ok: bool, what: String) -> void:
	if not ok: bad.append(what)
	print(("  ok    " if ok else "  FAIL  ") + what)

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func wait(seconds: float) -> void: await get_tree().create_timer(seconds).timeout

func shot(name_: String) -> void:
	await _frames(3)
	await RenderingServer.frame_post_draw
	if out != "": get_viewport().get_texture().get_image().save_png(out.path_join(name_ + ".png"))

# ---------- hands ----------

func screen(x: float, y: float) -> Vector2:                # middle of a tile on the screen
	return (Vector2(x + 0.5, y + 0.5) * Map.T - main.game.cam) * main.game.zoom + main.game._screen() / 2

func win(p: Vector2) -> Vector2: return get_viewport().get_final_transform() * p      # events arrive in points of the window

func move(p: Vector2, mask := 0) -> void:
	var e := InputEventMouseMotion.new(); e.position = win(p); e.global_position = e.position; e.relative = win(p) - win(at); e.button_mask = mask; at = p
	Input.parse_input_event(e); get_viewport().warp_mouse(p)
	await _frames(2)

func press(down: bool, b := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new(); e.position = win(at); e.global_position = e.position; e.button_index = b; e.pressed = down; e.button_mask = (1 << (b - 1)) if down else 0
	Input.parse_input_event(e); await _frames(2)

func click(p: Vector2, b := MOUSE_BUTTON_LEFT) -> void:
	await move(p); await press(true, b); await press(false, b)

func drag(a: Vector2, b: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	await move(a); await press(true, button)
	for i in 4: await move(a.lerp(b, (i + 1) / 4.0), 1 << (button - 1))
	await press(false, button)

func key(k: int, ctrl := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = down; e.ctrl_pressed = ctrl
		Input.parse_input_event(e); await _frames(1)

func button(text: String) -> void:                         # click a button by its text, like a person
	for b: Button in main.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text.begins_with(text):
			await click(b.get_global_transform_with_canvas() * (b.size / 2)); return
	for r: Control in main.menu.items:
		if r.is_visible_in_tree() and r.text.begins_with(text) and not r.dead:
			await click(r.get_global_transform_with_canvas() * (r.size / 2)); await _frames(2); return
	must(false, "no button " + text)

func begin(kind: int) -> void:                             # PLAY, choose the valley, START
	await button("PLAY"); await _frames(2)
	for i in 3:
		if main.kind_ != kind: await button("VALLEY")
	await button("START"); await _frames(2)

func run(seconds: float) -> void:                          # the rules run on, much faster than time
	for i in int(seconds * 30): main.game.sim.step()
	main.game._events(); await _frames(2)

func at_tile(x: int, y: int) -> int: return main.game.sim.occ[y * Sim.W + x]

func view(x: float, y: float, z: float) -> void:
	main.game.look_at_tile(x, y); main.game.zoom = z / main.px(); await _frames(2)

# ---------- games ----------

func _look() -> void:                                      # pictures only
	main.show_main(); await shot("menu")
	main.start("new"); await view(40, 40, 0.8)
	var s: Sim = main.game.sim
	main.game.take(Data.RIG); await move(screen(12, 34)); await shot("new")
	main.game._drop_tool()
	s.act({"op": "gift", "stock": {Data.JEWEL_STEEL: 90}, "tech": Data.TECH_ORDER.slice(0, 8)})
	var l: Array = []
	var x := 34
	for t in range(Data.KILN, Data.HALL + 1): l.append_array([t, x, 53 if t == Data.CHARGE else 44, 0, Data.products_of(t)[0]]); x += 4
	s.act({"op": "build", "l": l + [Data.WHEEL, 55, 53, 0, 0, Data.WHEEL, 58, 53, 0, 0, Data.WHEEL, 61, 53, 0, 0, Data.ACADEMY, 56, 44, 0, 0]})
	for i in range(0, 12): s.act({"op": "build", "l": [Data.BELT, 34 + i, 40, 1, 0, Data.BELT, 46, 40 + mini(i, 9), 2, 0]})
	s.act({"op": "build", "l": [Data.RIG, 10, 32, 1, 0, Data.RIG, 26, 28, 1, 0, Data.GROVE, 28, 44, 1, 0, Data.GROVE, 45, 19, 1, 0]})
	s.act({"op": "build", "l": [Data.SPLITTER, 40, 40, 1, 0, Data.ARM, 38, 43, 2, 0, Data.ARM, 35, 43, 2, 0, Data.BELT, 40, 39, 0, 0, Data.BELT, 40, 38, 0, 1, Data.BELT, 40, 37, 0, 1]})
	for i in 23:
		s._put(0, 100 + i * 100, 1 + i); s._put(1, 100 + i * 100, 23 - i)
	await run(1.0); await view(44, 44, 1.4); await shot("pictures")
	s.act({"op": "build", "l": [Data.REACTOR, 56, 30, 0, 0]}); await view(60, 30, 1.0); await shot("reactor")
	await view(64, 40, 0.33); await shot("far")
	await key(KEY_T); await shot("research"); await key(KEY_P); await shot("numbers"); await key(KEY_P); await key(KEY_F1); await key(KEY_F3); await shot("sliders")

func _record() -> void:                                    # the game that was just played, as text
	if out == "": return
	var f := FileAccess.open(out.path_join("game.txt"), FileAccess.WRITE)
	f.store_string(Plan.code(main.game.sim, main.game.start))
	print("RECORDED %d after %d steps" % [main.game.sim.state_hash(), main.game.sim.tick])

func _hash() -> void:                                      # one recorded game, the same number everywhere
	var s := Plan.replay(FileAccess.get_file_as_string("res://test/game.txt"))
	must(s != null, "the recorded game can be read")
	if s: print("HASH %d after %d steps, line %d %d %d" % [s.state_hash(), s.tick, s.front.st[0], s.front.st[Front.SIZE], s.front.st[Front.SIZE * 2]])
	if s and OS.has_feature("web"): JavaScriptBridge.eval("window.factoryHash = %d" % s.state_hash(), true)

func _state() -> void:                                     # pictures of a prepared valley: --minute=30 --at=x,y,zoom
	var s := Plan.make(main.args.get("plan", "30"))
	Plan.run_to(s, float(main.args.get("minute", "30")))
	main.start("30", s); main.game.paused = true
	var i := 0
	for a: String in main.args.get("at", "48,30,0.6").split(";"):
		var v := a.split_floats(",")
		await view(v[0], v[1], v[2]); await _frames(20); await shot("state%d" % i); i += 1

const KEY_OF := {Data.BELT: KEY_1, Data.ARM: KEY_2, Data.RIG: KEY_3, Data.GROVE: KEY_4, Data.KILN: KEY_5, Data.TATARA: KEY_6, Data.WORKSHOP: KEY_7, Data.CHARGE: KEY_8, Data.HALL: KEY_9, Data.WHEEL: KEY_0, Data.SPLITTER: KEY_E}

func choose(item: int) -> void:                            # click the picture of a product, like a person
	for b: Button in main.game.hud.root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.tooltip_text.get_slice("\n", 0) == Data.ITEM_NAME[item]:
			await click(b.get_global_transform_with_canvas() * (b.size / 2)); return
	must(false, "no picture of " + Data.ITEM_NAME[item])

func stroke(a: Array) -> void:                             # one stroke of the plan with keys and mouse
	var g: Node = main.game
	if a[0] == 0:
		var far := maxf(absf(a[3] - a[1]) / 36.0, absf(a[4] - a[2]) / 14.0)
		await view((a[1] + a[3]) / 2.0, (a[2] + a[4]) / 2.0 - 1, clampf(1.0 / maxf(far, 0.01), 0.3, 1.3))
		if g.tool != Data.BELT: await key(KEY_1)
		await move(screen(a[1], a[2])); await press(true)
		await move(screen(a[1], a[2] + signi(a[4] - a[2])) if a[5] == 1 and a[4] != a[2] else screen(a[1] + signi(a[3] - a[1]), a[2]), 1)
		await move(screen(a[3], a[4]), 1)
		await press(false)
		return
	var type: int = a[0]
	var s := Data.size_of(type, a[3])
	var x: int = a[1] + (s.x - 1) / 2
	var y: int = a[2] + (s.y - 1) / 2
	await view(x, y - 1, 1.3)
	if g.tool != type: await key(KEY_OF[type])
	if type >= Data.KILN and type <= Data.HALL and g.opt[type] != a[4]: await choose(a[4])
	if type in [Data.ARM, Data.RIG, Data.GROVE, Data.BELT, Data.SPLITTER]:
		for i in 4:
			if g.dir != a[3]: await key(KEY_R)
	if type == Data.BELT: await click(screen(x, y)); await click(screen(x, y))
	else: await click(screen(x, y))

func _first() -> void:                                     # a new valley, played by hand up to the first wagon
	main.show_main(); await _frames(3); await shot("1-menu")
	await begin(0)
	must(main.game != null, "the menu starts a new valley")
	if main.game == null: return
	var g: Node = main.game
	var s: Sim = g.sim
	await _frames(20); await shot("2-start")
	must(g.hud.step == 0, "the hints begin at the first step")
	await drag(Vector2(800, 500), Vector2(700, 450)); await wait(0.8)
	must(g.hud.step == 1, "dragging the ground moves the map and the hints go on")
	# a belt of 56 tiles with three corners
	await view(40, 36, 0.6)
	await key(KEY_1)
	var t := Time.get_ticks_msec()
	await move(screen(24, 28)); await press(true); await move(screen(26, 28), 1); await move(screen(40, 40), 1); await press(false)
	await move(screen(40, 40)); await press(true); await move(screen(42, 40), 1); await move(screen(54, 26), 1); await press(false)
	var n := 0
	for id in range(1, s.e_type.size()): n += 1 if s.e_type[id] == Data.BELT else 0
	must(n == 57 and s.pc > 0 and _one_line(s), "two drags lay %d tiles with three corners in one line (%d ms of events)" % [n, Time.get_ticks_msec() - t])
	await shot("3-belt")
	await key(KEY_Z, true); await key(KEY_Z, true)
	must(at_tile(30, 28) == 0 and at_tile(50, 40) == 0, "undo twice takes both drags back")
	await key(KEY_Y, true)
	must(at_tile(30, 28) > 0, "redo brings the first one back")
	await key(KEY_ESCAPE)
	await drag(screen(22, 26), screen(42, 42), MOUSE_BUTTON_RIGHT)
	must(at_tile(30, 28) == 0 and at_tile(40, 40) == 0, "dragging with the right button removes an area")
	await key(KEY_1); await click(screen(30, 30)); await click(screen(36, 30)); await click(screen(36, 34)); await click(screen(40, 34)); await click(screen(40, 34), MOUSE_BUTTON_RIGHT)
	must(at_tile(33, 30) > 0 and at_tile(36, 32) > 0 and at_tile(39, 34) > 0 and not g.pen, "belts by clicks, the right button ends them")
	await click(screen(44, 30), MOUSE_BUTTON_RIGHT)
	must(g.tool == 0, "the right button puts the belt away")
	await key(KEY_C, true); await drag(screen(29, 29), screen(41, 35)); await click(screen(54, 40))
	must(at_tile(52, 38) > 0 or at_tile(52, 37) > 0, "copy and paste")
	await shot("4-copy")
	await key(KEY_ESCAPE)
	await key(KEY_X); await drag(screen(28, 28), screen(62, 46)); await key(KEY_ESCAPE)
	n = 0
	for id in range(1, s.e_type.size()): n += 1 if s.e_type[id] == Data.BELT else 0
	must(n == 0 and s.stock[Data.JEWEL_STEEL] == 400, "all is gone and the storehouse is as full as before")
	# the factory, stroke by stroke
	var work: Array = [[Data.WHEEL, 44, 53, 0, 0], [Data.WHEEL, 46, 53, 0, 0], [Data.WHEEL, 48, 53, 0, 0]] + Plan.COPPER + Plan.LENSES + Plan.ARROWS_1 + [[0, 35, 51, 64, 51, 0], [0, 64, 51, 66, 7, 1], [0, 66, 7, 62, 7, 0], [Data.ARM, 63, 6, 0, 0], [Data.ARM, 62, 6, 0, 0]]
	for a: Array in work:
		var before := s.undo_list.size()
		await stroke(a)
		if s.undo_list.size() == before: must(false, "stroke did nothing: " + str(a))
	await key(KEY_ESCAPE)
	print("  hint %d, steel %d, power %d" % [g.hud.step + 1, s.stock[Data.JEWEL_STEEL], s.supply])
	await view(36, 46, 0.9); await run(100); await wait(0.8); await shot("5-factory")
	await run(150); await wait(0.8)
	print("  minute %.1f, hint %d, arrows made %d" % [s.tick / 1800.0, g.hud.step + 1, s.made[Data.ARROWS]])
	await view(56, 20, 0.7); await _frames(10); await shot("6-dock")
	await run(400); await wait(0.8)
	must(s.used[Data.ARROWS] >= 40, "the wagons took %d arrows by minute %.1f" % [s.used[Data.ARROWS], s.tick / 1800.0])
	must(g.hud.step >= 10, "the hints reached step %d" % (g.hud.step + 1))
	await run(1100); await wait(0.8)
	must(s.letters.size() > 0, "%d letters by minute %.1f" % [s.letters.size(), s.tick / 1800.0])
	await shot("7-letter")
	_record()

func _one_line(s: Sim) -> bool:                            # every piece but the last runs into the next
	var ends := 0
	for p in s.pc: ends += 1 if s.l_link[p * 2] == 0 else 0
	return ends == 1

func _starts() -> void:                                    # both prepared valleys, from the menu
	for kind in ["30", "60"]:
		main.show_main(); await _frames(3)
		var t := Time.get_ticks_msec()
		await begin(1 if kind == "30" else 2)
		must(main.game != null, "the menu starts Minute %s after %d ms" % [kind, Time.get_ticks_msec() - t])
		if main.game == null: return
		var s: Sim = main.game.sim
		await _frames(20)
		await view(64, 36, 0.38); await shot(kind + "-far")
		await view(46, 48, 1.1); await _frames(5); await shot(kind + "-close")
		if kind == "60": await view(80, 50, 1.0); await _frames(5); await shot("60-rockets"); await view(64, 8, 0.9); await _frames(5); await shot("60-docks")
		await run(600); await wait(0.8); await shot(kind + "-later")
		must(s.front.lost < 0 and s.check() == "", "ten minutes later: lines %d %d %d" % [s.front.st[0] / 1000, s.front.st[Front.SIZE] / 1000, s.front.st[Front.SIZE * 2] / 1000])

func _around() -> void:                                    # menu, pause, saving, research, sliders, defeat and victory
	for slot in ["1", "2", "3", "auto"]: DirAccess.remove_absolute(main._path(slot))
	main.show_main(); await _frames(3); await button("SETTINGS"); await _frames(3); await shot("a-settings"); await button("BACK"); await _frames(3)
	await begin(2); await _frames(20)
	var s: Sim = main.game.sim
	await wait(0.6); var t := s.tick
	must(t > 108000, "the game runs by itself: %d steps in the first moments" % (t - 108000))
	await key(KEY_ESCAPE); await _frames(3); t = s.tick; await wait(0.5)
	must(main.menu.page == "pause" and s.tick == t, "Esc opens the pause and the war stands still"); await shot("a-pause")
	await button("SETTINGS"); await button("CONTROLS"); await _frames(3); await shot("a-keys"); await button("BACK"); await _frames(3)
	var h := s.state_hash()
	await button("SAVE"); await _frames(3); await button("SLOT 1"); await _frames(3)
	must(main.menu.page == "" and main.saves() == ["1"], "saved in slot 1")
	await run(300)
	await key(KEY_ESCAPE); await _frames(3); await button("LOAD"); await _frames(3); await shot("a-load"); await button("SLOT 1"); await _frames(1)
	must(main.game.sim != s, "loading opens another valley"); s = main.game.sim
	main.game.paused = true; var steps := s.tick - t
	var twin := Sim.new(1); twin.load_from(FileAccess.get_file_as_bytes(main._path("1")))
	must(twin.state_hash() == h, "the save holds exactly the paused war")
	for i in steps: twin.step()
	must(twin.state_hash() == s.state_hash(), "and it goes on in the same way (%d steps)" % steps)
	main.game.paused = false
	await _frames(3); await key(KEY_T); await _frames(5); await shot("a-research"); await key(KEY_ESCAPE); await _frames(3)
	must(main.menu.page == "", "Esc closes the window first")
	await key(KEY_P); await _frames(5); await shot("a-numbers"); await key(KEY_P)
	await key(KEY_V); await _frames(8); await view(76, 44, 0.9); await shot("a-waits"); await key(KEY_V)
	await key(KEY_F1); await _frames(5); await shot("a-sliders"); await key(KEY_F1)
	await key(KEY_F3); await run(700); await wait(1.0); await shot("a-war"); await key(KEY_L); await _frames(5); await shot("a-letters"); await key(KEY_L); await key(KEY_F3)
	await key(KEY_SPACE); t = s.tick; await wait(0.3); must(s.tick == t, "Space stops the war"); await key(KEY_SPACE)
	s.act({"op": "tune", "k": "strength", "v": 300})
	for i in 240 * 1800:
		if s.front.lost >= 0: break
		s.step()
	main.game._events(); await wait(1.5); await shot("a-lost")
	must(s.front.lost >= 0 and main.menu.page == "end", "defeat after %d minutes shows the end screen" % (s.tick / 1800))
	await button("MAIN MENU"); await _frames(3); await begin(2); await _frames(5); s = main.game.sim
	for p in 3: s.front.st[p * Front.SIZE + Front.LINE] = 5995000; s.front.st[p * Front.SIZE + Front.S] = 400000; s.front.st[p * Front.SIZE + Front.S + 1] = 120000; s.front.st[p * Front.SIZE + Front.S + 2] = 60000
	for i in 300:
		s.step()
	main.game._events(); await wait(1.5); await shot("a-won")
	must(s.won > 0 and main.menu.page == "end", "victory shows the end screen")
	for slot in ["1", "2", "3", "auto"]: DirAccess.remove_absolute(main._path(slot))

func _speed() -> void:                                     # how long a step of the rules takes at minute 60
	var s := Plan.make("60")
	var most := 0
	var all := 0
	for i in 5400:
		var t := Time.get_ticks_usec(); s.step(); t = Time.get_ticks_usec() - t
		all += t; most = maxi(most, t)
	print("SPEED mean %.2f ms, most %.2f ms, HASH60 %d" % [all / 5400000.0, most / 1000.0, s.state_hash()])

func _points() -> void:                                    # small things that once went wrong for a player
	main.start("new"); await _frames(20)
	var g: Node = main.game
	var s: Sim = g.sim
	var hud: Node = g.hud
	# every building keeps its own direction
	await view(40, 36, 1.0)
	await key(KEY_2); await key(KEY_R); await key(KEY_R); var d: int = g.dir
	await key(KEY_1); await drag(screen(30, 30), screen(38, 30)); await key(KEY_3); var rig: int = g.dir
	await key(KEY_2)
	must(d == 3 and rig == 1 and g.dir == 3, "arm, belt and rig keep their own directions (%d %d %d)" % [d, rig, g.dir])
	# arms that would carry nothing
	await key(KEY_R); await key(KEY_R)                      # to the right
	await move(screen(39, 34)); await shot("p-arm-nothing")
	must(g.ghost_warn == [true] and g.ghost_bad == [false] and g.ghost_why.begins_with("Nothing at the ring"), "an arm at nothing is yellow: " + g.ghost_why)
	s.act({"op": "build", "l": [Data.TUNNEL_IN, 38, 36, 1, 0, Data.TUNNEL_OUT, 42, 36, 1, 0, Data.TATARA, 40, 33, 0, Data.COPPER_BAR]})
	await move(screen(37, 36)); must(g.ghost_warn == [true] and g.ghost_why.contains("ring"), "and says which end: " + g.ghost_why)
	s.act({"op": "build", "l": [Data.BELT, 36, 36, 1, 0]}); await move(screen(37, 35)); await move(screen(37, 36)); await shot("p-arm-tunnel")
	must(g.ghost_warn == [true] and g.ghost_why.contains("tunnel"), "an arm at a tunnel mouth is yellow: " + g.ghost_why)
	s.act({"op": "build", "l": [Data.BELT, 38, 34, 1, 0]}); await move(screen(39, 35)); await move(screen(39, 34))
	must(g.ghost_warn == [false] and g.ghost_why == "", "an arm from a belt into a furnace is green " + g.ghost_why)
	# half a tunnel
	await key(KEY_F); var n: int = s.undo_list.size()
	await click(screen(30, 40)); must(s.undo_list.size() == n and at_tile(30, 40) == 0, "a click with the tunnel builds no half tunnel")
	await drag(screen(30, 40), screen(34, 40)); must(at_tile(30, 40) > 0 and at_tile(34, 40) > 0 and at_tile(32, 40) == 0, "a drag builds both ends")
	# the text over the bar: its buttons stay, the ground under it is free
	await key(KEY_8); await _frames(3)
	var b0: Array = _recipe_places()
	for b: Button in hud._tip.find_children("*", "Button", true, false):
		if not b.disabled: await click(b.get_global_transform_with_canvas() * (b.size / 2)); await _frames(3); break
	must(b0.size() > 1 and _recipe_places() == b0, "%d recipe buttons stay where they are" % b0.size())
	await choose(Data.ARROWS); await _frames(3); must(_recipe_places() == b0 and g.opt[Data.CHARGE] == Data.ARROWS, "also after the next choice"); await shot("p-tip")
	await key(KEY_1); await _frames(3)
	var r: Rect2 = hud._tip.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, hud._tip.size)
	var a := Vector2(r.position.x + 12, r.get_center().y)
	var t0 := Vector2i((g.to_world(a) / Map.T).floor()); n = s.undo_list.size()
	await drag(a, a - Vector2(0, 120)); must(s.undo_list.size() == n + 1 and at_tile(t0.x, t0.y) > 0, "a belt can begin under the text over the bar")
	await key(KEY_ESCAPE)
	# step four of the guide
	hud.step = 3; hud._update_hint(); must(hud.step == 3, "step 4 waits for ore on a belt")
	s.act({"op": "build", "l": [Data.WHEEL, 20, 59, 0, 0, Data.WHEEL, 22, 59, 0, 0, Data.RIG, 12, 32, 1, 0, Data.BELT, 15, 33, 1, 0, Data.BELT, 16, 33, 1, 0]}); await run(8); hud._update_hint()
	must(hud.step > 3, "and goes on as soon as ore lies on it")
	hud.step = 12; hud._update_hint(); await shot("p-last-word")
	must(hud._hint.visible and hud._hint_text.text.contains("The guide ends here") and hud._hint_text.text.contains("200 arrows"), "the guide ends with the rule of the attack")
	await button("Got it"); must(not hud._hint.visible, "and goes away")
	# a dock that is blocked
	s.act({"op": "build", "l": [Data.BELT, 60, 7, 1, 0, Data.BELT, 61, 7, 1, 0, Data.BELT, 62, 7, 1, 0, Data.ARM, 62, 6, 0, 0]})
	var l := s.occ[7 * Sim.W + 62]
	for i in 200:
		for p in s.pc:
			if s.pc_cell[p * 12] & 0xFFFF == 7 * Sim.W + 60: s._put(p * 2, 60, Data.LENS); s._put(p * 2 + 1, 60, Data.LENS)
		s.step()
	hud._update_warnings(); await _frames(3)
	must(l > 0 and g.blocked(1) == Data.LENS and hud.describe(at_tile(63, 5), true).contains("blocks"), "a blocked dock says so: " + hud.describe(at_tile(63, 5), true).replace("\n", " "))
	await shot("p-dock")
	# the bar at every size of the texts
	for z in [0, 1, 2]:
		main.menu.prefs.video.text = z; await _frames(4)
		var e: Rect2 = hud._bar.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, hud._bar.size)
		must(Rect2(Vector2.ZERO, g._screen()).encloses(e), "text size %d: the whole bar is on the screen" % z)
	await shot("p-big"); main.menu.prefs.video.text = 0
	# a study without an academy
	main.start("60"); await _frames(20); g = main.game; s = g.sim
	for t: String in Data.TECH_ORDER:
		if s.can_research(t) == "" and Data.TECH[t][3] == 0: s.act({"op": "research", "id": t}); break
	await wait(1.0); must(s.tech >= 0 and g.study_waits() != "", "a study that stands still says why: " + g.study_waits())
	await key(KEY_T); await _frames(6); await shot("p-study")
	await key(KEY_T)
	await run(10.0); hud = g.hud; hud._update_warnings(); await _frames(6)
	must(str(hud._warn.get_meta("text")).contains("academy"), "the warnings say within ten seconds that the study waits: " + str(hud._warn.get_meta("text")))
	# "machines are full" leads to the machine and opens it
	var jam: Button = null
	for b: Button in hud._warn.find_children("*", "Button", true, false):
		if b.text.contains("full"): jam = b
	if jam: await click(jam.get_global_transform_with_canvas() * (jam.size / 2)); await _frames(6)
	must(jam != null and g.picked > 0 and s.e_state[g.picked] == Sim.JAMMED and hud._pick != null, "the full-machine warning opens that machine")
	await shot("p-full"); g.picked = 0; hud.picked_changed()
	main.menu.prefs.video.text = 2; await _frames(10); await shot("p-warn-big")
	var low: float = (hud._warn.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, hud._warn.size)).end.y
	var bar: float = (hud._bar.get_global_transform_with_canvas() * Vector2.ZERO).y
	must(low <= bar + 1, "with the largest text every warning ends above the bar (%d, bar %d)" % [low, bar])
	main.menu.prefs.video.text = 0
	# the second land: the deposits lie mirrored, and its replay code leads back to it
	var one := Plan.make("new", 100, 1)
	var two := Plan.make("new", 100, 2)
	for i in 90: two.step()
	must(one.ground != two.ground and two.ground[32 * Sim.W + Sim.W - 1 - 12] == one.ground[32 * Sim.W + 12], "a mirrored valley has its ore on the other side")
	must(Plan.replay(Plan.code(two, "new")).state_hash() == two.state_hash(), "and its replay code leads to the same valley")

func _recipe_places() -> Array:
	var l: Array = []
	for b: Button in main.game.hud._tip.find_children("*", "Button", true, false): l.append((b.get_global_transform_with_canvas() * Vector2.ZERO).round())
	return l

# ---------- menu pages, leaderboard, replays ----------

func _page_shot(name_: String) -> void:
	await _frames(4); await shot(("phone" if main.menu.big() else "desk") + "-" + name_)

func _tour() -> void:                                      # every page of the menu as a picture, and what leads to them
	for slot in ["1", "2", "3", "auto"]: DirAccess.remove_absolute(main._path(slot))
	main.show_main(); await _page_shot("01-main")
	await button("PLAY"); await _page_shot("02-play"); await button("BACK")
	await button("LEADERBOARD"); await _page_shot("03-board-empty"); await button("BACK")
	await button("SETTINGS")
	for t in ["GAME", "CONTROLS", "REPLAY", "GENERAL", "AUDIO", "VIDEO"]:
		await button(t); await _page_shot("04-settings-" + t.to_lower())
	await button("GENERAL"); await button("DEVICE INFO"); await _page_shot("05-info"); await button("BACK")
	await button("DELETE SAVE DATA"); await _page_shot("06-confirm"); await button("BACK"); await button("BACK")
	# a short game, its code, and watching it
	await begin(0); await _frames(10)
	var s: Sim = main.game.sim
	s.act({"op": "build", "l": [Data.WHEEL, 44, 53, 0, 0, Data.RIG, 12, 32, 1, 0]})
	for x in range(15, 25): s.act({"op": "build", "l": [Data.BELT, x, 33, 1, 0]})
	await run(40); await key(KEY_ESCAPE); await _page_shot("07-pause")
	await button("SAVE"); await _page_shot("08-save"); await button("SLOT 1"); await _frames(3); await key(KEY_ESCAPE)
	await button("LOAD"); await _page_shot("09-load"); await button("BACK")
	await button("SETTINGS"); await button("GENERAL"); await _page_shot("10-general-in-game"); await button("BACK")
	var code := Plan.code(s, "new", "TESTER")
	var steps := s.tick
	var hash_ := s.state_hash()
	await button("MAIN MENU"); await _page_shot("11-main-held")
	must(main.held and main.game != null, "the main menu keeps the valley")
	await button("CONTINUE"); must(main.menu.page == "pause" and not main.held, "CONTINUE leads back to it")
	await button("CONTINUE"); must(main.menu.page == "", "and into the game")
	must(main._check_code("").has("err") and main._check_code("CSM1.abc").err.contains("COOL SMASH") and main._check_code("CST1.abc").err.contains("OLDER"), "foreign and old codes are named")
	must(main._check_code(Data.CODE + "AAAA").has("err") and main._check_code(Data.CODE + "!!").has("err") and main._check_code(code.left(code.length() / 2)).has("err"), "broken codes are refused")
	must(main._check_code(code).get("label", "").begins_with("TESTER: A VALLEY OF 0:"), "a good code: " + str(main._check_code(code)))
	main._close_game(); main._watch_code(code); await _frames(3)
	var g: Node = main.game
	must(g != null and not g.replay.is_empty(), "the code is watched")
	g.set_speed(32); await wait(0.4); await _page_shot("12-replay")
	await click(screen(12, 34)); await key(KEY_1); must(g.tool == 0, "a replay takes no orders")
	for i in 600:
		if g.ended: break
		await _frames(2)
	must(g.ran_out and g.sim.tick == steps and g.sim.state_hash() == hash_, "the replay ends in the same state (%d, %d)" % [g.sim.tick, g.sim.state_hash()])
	await _page_shot("13-replay-end")
	await button("MAIN MENU"); must(main.game == null, "and is left")
	var o := Plan.origin(1, Plan.read(Plan.code(Plan.make("30"), "30"))[3], 54000)
	must(o[1] == "30" and o[2] > 0, "a code of Minute 30 begins at minute 30, not at the first order")
	# the end of a war, and its line in the leaderboard
	await begin(2); await _frames(5); s = main.game.sim
	var n: int = main.menu.board.list.size()
	s.act({"op": "tune", "k": "strength", "v": 300})       # not a game to be listed
	for i in 240 * 1800:
		if s.front.lost >= 0: break
		s.step()
	main.game._events(); await wait(1.0)
	must(main.menu.board.list.size() == n, "a game with other numbers is not listed")
	await _page_shot("14-end")
	await button("MAIN MENU"); await begin(2); await _frames(5); s = main.game.sim
	for i in 240 * 1800:
		if s.front.lost >= 0: break
		s.step()
	main.game._events(); await wait(1.0)
	must(main.menu.board.list.size() == n + 1, "a war played to its end is listed: %s" % str(main.menu.board.list.map(func(e: Dictionary) -> int: return int(e.score))))
	await button("MAIN MENU"); await button("LEADERBOARD"); await _page_shot("15-board")
	await button("WATCH"); await _frames(5)
	must(main.game != null and not main.game.replay.is_empty() and main.game.sim.tick >= 108000, "watched from the leaderboard, from minute 60")
	await key(KEY_ESCAPE); await _frames(3)
	main.show_sheet(main.show_main); await wait(1.0); await _page_shot("16-sheet")
	for i in 4:
		main._sheet._move(700.0); await _page_shot("16-sheet%d" % i)
	main._sheet.closed.call(); await _frames(3)
	must(main._sheet == null and main.menu.page == "main", "the asset sheet closes")
	var seen: Array[PackedByteArray] = []
	for i in 2:
		main.demo_scene(); await _frames(30); await RenderingServer.frame_post_draw
		seen.append(get_viewport().get_texture().get_image().get_data())
		await shot("demo-scene%d" % i)
	must(seen[0] == seen[1], "the demo scene is the same picture every time")
	main._close_game(); main.demo = ""
	for slot in ["1", "2", "3", "auto"]: DirAccess.remove_absolute(main._path(slot))

# ---------- fingers ----------

func touch(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new(); e.index = i; e.position = win(p); e.pressed = down
	Input.parse_input_event(e); await _frames(2)

func slide(i: int, a: Vector2, b: Vector2) -> void:
	var e := InputEventScreenDrag.new(); e.index = i; e.position = win(b); e.relative = win(b) - win(a)
	Input.parse_input_event(e); await _frames(1)

func tap(p: Vector2) -> void:
	await touch(0, p, true); await touch(0, p, false); await _frames(2)

func swipe(a: Vector2, b: Vector2) -> void:
	await touch(0, a, true)
	var last := a
	for i in 5:
		var p := a.lerp(b, (i + 1) / 5.0); await slide(0, last, p); last = p
	await touch(0, b, false); await _frames(2)

func clear() -> void:                                      # the guide out of the way, like a person would
	await wait(0.8)
	main.game.hud._update_hint()                           # a new step opens now, not at its next look in the middle of a gesture
	await _frames(2)
	if main.game.hud._hint.visible: await press_on("Hide")
	await _frames(2)

func press_on(text: String) -> void:                       # a finger on a button or a line of the menu
	for c: Control in main.menu.items:
		if c.is_visible_in_tree() and c.text.begins_with(text) and not c.dead:
			await tap(c.get_global_transform_with_canvas() * (c.size / 2)); return
	for b: Button in main.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and (b.text.begins_with(text) or b.text == "" and b.tooltip_text.begins_with(text)):
			await tap(b.get_global_transform_with_canvas() * (b.size / 2)); return
	must(false, "nothing to tap: " + text)

func _sizes(what: String) -> void:                         # every control at least 44 points high and wide
	var small: Array[String] = []
	for b: BaseButton in main.find_children("*", "BaseButton", true, false):
		if not b.is_visible_in_tree(): continue
		var r: Vector2 = b.get_global_transform_with_canvas().get_scale() * b.size * main.px()
		if r.x < 43.5 or r.y < 43.5: small.append("%s %.0fx%.0f" % [b.text if b is Button and b.text != "" else b.tooltip_text.get_slice("\n", 0), r.x, r.y])
	must(small.is_empty(), "%s: controls of 44 points %s" % [what, ", ".join(small)])

func _touch() -> void:                                     # only real touch events, in a window of a phone
	main.show_main(); await _frames(3)
	await tap(Vector2(20, 20))
	must(main.touch_on, "the first touch brings the controls for fingers")
	main.show_main(); await _frames(3); await shot("touch-01-main")
	await press_on("PLAY"); await shot("touch-02-play"); await press_on("START"); await _frames(20)
	must(main.game != null and main.menu.page == "", "a valley is started by touch")
	if main.game == null: return
	var g: Node = main.game
	var s: Sim = g.sim
	await shot("touch-03-start"); _sizes("start")
	await press_on("Hide"); await wait(0.3); await shot("touch-03b-folded")
	must(not g.hud._hint.visible and g.hud._chip.visible, "the guide folds away")
	var flashes := [0]
	var watch := func() -> void: if g.hud._hint.visible: flashes[0] += 1
	g.hud._hint.visibility_changed.connect(watch)
	await wait(1.5); g.hud._hint.visibility_changed.disconnect(watch)
	must(flashes[0] == 0, "and does not flash up again")
	var c: Vector2 = g._screen() / 2
	var cam: Vector2 = g.cam
	await swipe(c, c + Vector2(-200, -60))
	must(g.cam.x > cam.x + 50, "a finger drags the map")
	await clear()
	var z: float = g.zoom
	await touch(0, c - Vector2(80, 0), true); await touch(1, c + Vector2(80, 0), true)
	await slide(0, c - Vector2(80, 0), c - Vector2(220, 0)); await slide(1, c + Vector2(80, 0), c + Vector2(220, 0))
	await touch(1, c + Vector2(220, 0), false); await touch(0, c - Vector2(220, 0), false); await _frames(3)
	must(g.zoom > z * 1.5 and s.undo_list.is_empty(), "two fingers zoom (%.2f to %.2f) and build nothing" % [z, g.zoom])
	await view(40, 36, 0.62)
	await press_on("Ore rig"); must(g.tool == Data.RIG, "a building is taken from the bar")
	await view(13, 33, 0.62); await clear(); await tap(screen(13, 33))
	must(at_tile(13, 33) > 0, "a tap builds the rig"); await shot("touch-04-rig")
	await press_on("Belt"); await clear(); await swipe(screen(16, 33), screen(22, 38))
	must(at_tile(19, 33) > 0 or at_tile(16, 36) > 0, "a drag lays a belt")
	await view(30, 40, 0.62); await clear()
	await tap(screen(28, 38)); await tap(screen(34, 38)); await tap(screen(34, 41))
	must(g.pen and at_tile(31, 38) > 0 and at_tile(34, 40) > 0, "a belt corner by corner")
	await press_on("Done"); must(not g.pen, "DONE ends it")
	var n: int = s.undo_list.size()
	await press_on("Loader arm"); var d: int = g.dir; await press_on("Turn"); must(g.dir == (d + 1) & 3, "TURN turns"); await shot("touch-05-arm"); _sizes("arm in hand")
	await press_on("Done"); must(g.tool == 0 and s.undo_list.size() == n, "DONE puts the tool away")
	await press_on("Tatara"); await shot("touch-06-recipes"); _sizes("recipes"); await press_on("Done")
	await press_on("Undo"); must(s.undo_list.size() < n, "undo")
	await view(13, 33, 0.9); await clear(); await tap(screen(13, 33)); await _frames(3)
	must(g.picked > 0, "a tap opens a machine"); await shot("touch-07-machine"); _sizes("machine window")
	await press_on("x"); must(g.picked == 0, "and it closes")
	for w in ["Research", "Numbers", "Letters"]:
		await press_on(w); await _frames(5); await shot("touch-08-" + w.to_lower()); _sizes(w); await press_on("Done")
		must(g.hud._windows.is_empty(), "%s closes" % w)
	var col: Rect2 = g.hud.strip.column(1)
	await clear()
	await tap(g.hud.strip.get_global_transform_with_canvas() * col.get_center()); await shot("touch-09-pass")
	must(g.hud._explain != null, "a tap on a pass shows its depot")
	await tap(g.hud._explain.get_global_transform_with_canvas() * (g.hud._explain.size / 2)); must(g.hud._explain == null, "and it closes")
	await press_on("Remove"); await clear(); await swipe(screen(10, 31), screen(16, 36)); await press_on("Done")
	must(at_tile(13, 33) == 0, "an area is removed")
	await press_on("Menu"); must(main.menu.page == "pause", "the pause menu"); await shot("touch-10-pause")
	await press_on("SETTINGS"); await press_on("GENERAL"); await shot("touch-11-general")
	await press_on("TUNING SLIDERS"); await _frames(5); await shot("touch-12-tuning"); _sizes("tuning"); await press_on("Done")
	await press_on("Menu"); await press_on("SETTINGS"); await press_on("GENERAL"); await press_on("TIMES"); await _frames(3)
	must(g.hud._times.visible, "the times panel opens by touch"); await shot("touch-13-times")
	await press_on("Menu"); await press_on("MAIN MENU"); must(main.held, "and the valley is left"); await press_on("CONTINUE"); await press_on("CONTINUE")
	must(main.menu.page == "" and main.game == g, "and entered again")
	await key(KEY_SHIFT); must(not main.touch_on, "a key brings the controls for mouse and keys back"); await shot("touch-14-keys")
