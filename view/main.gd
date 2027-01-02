# The menus, saves, leaderboard and replays. A running valley lives in view/game.gd.
extends Node
const Data := preload("res://rules/data.gd")
const Front := preload("res://rules/front.gd")
const Sim := preload("res://rules/sim.gd")
const Plan := preload("res://rules/plan.gd")
const Look := preload("res://view/look.gd")
const Atlas := preload("res://view/atlas.gd")
const Sound := preload("res://view/sound.gd")
const Game := preload("res://view/game.gd")
const Match := preload("res://view/match.gd")
const Hud := preload("res://view/hud.gd")
const Strip := preload("res://view/strip.gd")
const Assets := preload("res://view/assets.gd")
const Menu := preload("res://menu/menu.gd")
const Row := preload("res://menu/row.gd")
const Style := preload("res://menu/style.gd")
const Sheet := preload("res://assetsheet/sheet.gd")
const PICTURE: Texture2D = preload("res://view/menu.webp")
const FOES: Array = [["CALM", 70], ["NORMAL", 100], ["HARD", 130], ["FIERCE", 160]]
const KINDS: Array = [["new", "NEW VALLEY"], ["30", "MINUTE 30"], ["60", "MINUTE 60"]]
const PAGE := Vector2(1920, 1080)

var theme: Theme
var atlas: Atlas
var sound: Sound
var game: Game
var match_: Match                                          # a match with others from the play hub, else null
var menu := Menu.new()                                     # the shared menu of the family (menu/)
var held := false                                          # a valley waits behind the main menu
var land := 1                                              # which ground a new valley has: 1 as always, 2 mirrored
var calm := false
var foe := 1
var kind_ := 0                                             # the start chosen on the play page
var hints := true
var test := false                                          # true while the game plays itself
var touch_on := false
var demo := ""                                             # "sheet" or "scene"
var args := {}
var _shade := Control.new()                                # fills the screen around the menu page and swallows clicks
var _front := CanvasLayer.new()
var _sheet: Sheet
var _sheet_list: Assets
var _forced := false                                       # ?touch

func _ready() -> void:
	get_window().title = Look.TITLE
	for a in OS.get_cmdline_user_args(): args[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1) if a.contains("=") else ""
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("location.search.slice(1)", true)
		if q is String:
			for a in q.split("&", false): args[a.get_slice("=", 0)] = a.get_slice("=", 1).uri_decode() if a.contains("=") else ""
	test = args.has("drive")
	if args.has("demo"): demo = "scene" if args.demo == "scene" else "sheet"
	_forced = args.has("touch")
	touch_on = _forced
	Look.least = 15 if touch_on else 0
	theme = Look.theme()
	_read_settings()
	sound = Sound.new(); add_child(sound)
	atlas = Atlas.new(); add_child(atlas)
	_front.layer = 10; add_child(_front)
	_shade.draw.connect(_draw_shade); _shade.visible = false; _front.add_child(_shade)
	menu.game = _entries()
	menu.sound = func(n: String) -> void:
		if n == "pick": sound.play("click")
	menu.touch_mode = func() -> bool: return touch_on or (OS.has_feature("web") and DisplayServer.is_touchscreen_available())
	menu.prefs.keep = not test and demo == ""
	menu.board.keep = menu.prefs.keep
	if menu.prefs.keep: menu.prefs.load_all()
	else: menu.board.file = "user://test-board.json"
	menu.prefs_changed.connect(_prefs)
	_front.add_child(menu)
	if not menu.board.keep: menu.board.list.clear()
	menu.apply_prefs()
	get_viewport().size_changed.connect(_place)
	_place()
	await atlas.make()
	if test:
		var d: Node = load("res://test/drive.gd").new(); d.main = self; add_child(d)
	elif demo == "scene": demo_scene()
	elif demo != "": show_sheet(Callable())
	elif Match.Net.match_id() != "": join_match(Match.Net.match_id())
	else: show_main()

func _prefs() -> void:
	calm = menu.prefs.video.calm
	Sound.volume(menu.prefs.volume("sfx"))
	if game and game.hud: game.hud.relayout()

# ---------- size ----------

func px() -> float:                                        # screen points per point of the game
	var w := Vector2(get_window().size)
	var v := get_viewport().get_visible_rect().size
	var dpr := DisplayServer.screen_get_scale() if OS.has_feature("web") else 1.0
	return maxf(0.05, minf(w.x / v.x, w.y / v.y) / dpr)

func ui_scale() -> float:
	var f := px()
	var s := clampf(f * 1.2, 0.62, 2.5)
	if touch_on: s = maxf(s, 0.78)                         # controls of 44 points and more
	return s / f * menu.prefs.text_scale()

func _place() -> void:
	var v := get_viewport().get_visible_rect().size
	_front.offset = ((v - PAGE) * 0.5).floor()
	_shade.position = -_front.offset; _shade.size = v
	_shade.queue_redraw()

func _draw_shade() -> void:                                # only the margins: the page paints itself
	var o := _front.offset
	var v := _shade.size
	var col := Color(Look.BG2, 0.78) if menu.in_match() else Look.BG2
	if _sheet: col = Look.BG2
	for r: Rect2 in [Rect2(0, 0, v.x, o.y), Rect2(0, o.y + PAGE.y, v.x, v.y - o.y - PAGE.y), Rect2(0, o.y, o.x, PAGE.y), Rect2(o.x + PAGE.x, o.y, v.x - o.x - PAGE.x, PAGE.y)]:
		if r.size.x > 0 and r.size.y > 0: _shade.draw_rect(r, col)

func busy() -> bool: return menu.page != "" or _sheet != null or demo == "scene"

func _process(_d: float) -> void:
	var on := menu.page != "" or _sheet != null
	if _shade.visible != on or on: _shade.visible = on; _shade.queue_redraw()
	if match_: _match_page()

# ---------- what this game puts into the menu ----------

func _entries() -> Dictionary:
	return {
		"title": Array(Look.TITLE.to_upper().split(" ")),
		"version": Data.VERSION,
		"art": _art,
		"in_match": func() -> bool: return game != null and not held,
		"multiplayer": true,
		"can_continue": func() -> bool: return held or not saves().is_empty(),
		"continue": _continue,
		"play_hint": "Your forges decide the war: keep three passes alive",
		"play": _play_rows,
		"pause": _pause_rows,
		"resume": resume,
		"restart": _restart,
		"main_menu": _to_main,
		"game_rows": _game_rows,
		"general_rows": _general_rows,
		"controls": _controls,
		"check_code": _check_code,
		"watch": _watch_code,
		"entry_text": func(e: Dictionary) -> String: return "%s, %s, %s %s" % [str(e.get("kind", "")), str(e.get("diff", "")).to_upper(), "WON IN" if e.get("won", false) else "HELD FOR", Strip.clock(int(e.get("t", 0)))],
		"empty_board": "NO ENTRY YET. FINISH A VALLEY, WON OR LOST.",
		"themes": ["FUTURE SAMURAI"],
		"audio": true,
		"music": false,
		"wipe": _wipe,
		"cloud": {"id": "continuous-steel", "slots": _cloud_slots, "busy": func() -> bool: return game != null,
			"score": func(e: Dictionary) -> Dictionary: return {"filters": {"difficulty": str(e.get("diff", "")), "start": str(e.get("kind", ""))}},
			"filters": [["difficulty", "DIFFICULTY"], ["start", "START"]]},
	}

# the savegames the play server keeps for the player
func _cloud_slots() -> Dictionary:
	var out := {}
	for s: String in ["1", "2", "3", "auto"]:
		var p := _path(s)
		out[s] = {"read": func() -> PackedByteArray: return FileAccess.get_file_as_bytes(p) if FileAccess.file_exists(p) else PackedByteArray(),
			"time": func() -> int: return FileAccess.get_modified_time(p),
			"write": func(b: PackedByteArray) -> void:
				if b.is_empty(): DirAccess.remove_absolute(p)
				else:
					var f := FileAccess.open(p, FileAccess.WRITE)
					if f != null: f.store_buffer(b)}
	return out

# leaving a valley or the program saves it, so that it can go on anywhere
func _autosave() -> void:
	if game and not game.ended and game.replay.is_empty() and not match_ and not test and demo == "": save_slot("auto", game.sim)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST]: _autosave()

func _art(ci: CanvasItem, on: String) -> void:
	if on == "main":
		var h := 1080.0
		var w := 910.0
		var s := Vector2(PICTURE.get_size())
		var k := maxf(w / s.x, h / s.y)
		ci.draw_texture_rect_region(PICTURE, Rect2(1010, 0, w, h), Rect2((s - Vector2(w, h) / k) * 0.5, Vector2(w, h) / k))
		var c := Color("08272f")
		ci.draw_polygon(PackedVector2Array([Vector2(1009, 0), Vector2(1330, 0), Vector2(1330, 1080), Vector2(1009, 1080)]), PackedColorArray([c, Color(c, 0.0), Color(Look.BG2, 0.0), Color("031015")]))
	elif on == "end" and game:
		_draw_end(ci)

func show_main(focus := 0) -> void:
	if not held: _close_game()
	menu.show_main(focus)

func _close_game() -> void:
	if game: game.queue_free(); game = null
	held = false

# leaving a running valley keeps it: CONTINUE leads back
func _to_main() -> void:
	if game and not game.ended and game.replay.is_empty():
		held = true; game.set_held(true)
		_autosave()
		menu.show_main(1)
	else:
		_close_game()
		show_main()

func _continue() -> void:
	if held:
		held = false; game.set_held(false)
		menu.show_pause()
		return
	var best := ""
	for s in saves():
		if best == "" or _saved_at(s) > _saved_at(best): best = s
	var why := load_slot(best)
	if why != "": load_page(false); menu.say(why.to_upper(), false)

# asks before a valley on hold is thrown away
func _drop(then: Callable) -> void:
	if held:
		menu.confirm("LEAVE THE OLD VALLEY?", "The valley on hold is lost, unless it is saved.", then, show_main)
	else: then.call()

func _play_rows(_m: Menu) -> Callable:
	var names: Array = KINDS.map(func(a: Array) -> String: return a[1])
	menu.choice("VALLEY", names, kind_, func() -> void: kind_ = menu.items[0].index, [
		"An empty valley and 400 jewel steel. Hints lead to the first wagon.",
		"A small factory already sends arrows and repair kits, but too few to hold the line.",
		"Two factories, shieldbreakers and rockets. All passes are supplied, but the enemy grows faster than you."])
	menu.choice("ENEMY", FOES.map(func(a: Array) -> String: return a[0]), foe, func() -> void:
		foe = menu.items[1].index
		_write_settings(), FOES.map(func(a: Array) -> String: return "He grows at %d%% of the normal speed." % a[1]))
	menu.choice("LAND", ["AS ALWAYS", "MIRRORED"], land - 1, func() -> void: land = menu.items[2].index + 1, [
		"The ore fields of a new valley where you know them.", "A new valley with the ore fields on the other side. The prepared valleys stay as they are."])
	menu.add(Row.BUTTON, "LOAD A SAVE", load_page.bind(false)).dead = saves().is_empty()
	return func() -> void: _drop(func() -> void: start(KINDS[kind_][0]))

func start(kind: String, sim: Sim = null) -> void:
	if sim == null:
		sim = Plan.make(kind, FOES[foe][1], land)
	_open(sim, kind)

func _open(sim: Sim, kind: String, replay: Array = [], done := 0) -> void:
	_close_game()
	menu.close()
	game = Game.new(); game.match_ = match_; game.start = kind; game.replay = replay; game.replay_at = done; add_child(game); game.setup(self, sim)
	game.look_at_tile(46, 32); game.zoom = 0.62 * ui_scale() / menu.prefs.text_scale() * (0.85 if touch_on else 1.0)

func pause_menu() -> void:
	if game == null or not game.replay.is_empty() or game.ended or menu.page != "": return
	if match_:                                             # nothing stops: only settings, or leaving
		menu.show_leave("The others go on with the valley. You can come back while they play." if match_.others() > 0 else "You are the last one here: the valley ends with you.", match_.leave)
		return
	game.set_paused(true)
	menu.show_pause()

func _pause_rows(_m: Menu) -> void:
	menu.add(Row.BUTTON, "SAVE", save_page)
	menu.add(Row.BUTTON, "LOAD", load_page.bind(true)).dead = saves().is_empty()
	menu.add(Row.BUTTON, "COPY THE REPLAY CODE", _copy_code, "Every order of this game as text")

func resume() -> void:
	menu.close()
	if game: game.set_paused(false)

func _restart() -> void:
	if match_: return
	var kind: String = game.start if game and game.start != "loaded" else "new"
	menu.confirm("RESTART?", "The valley begins again, what was built is lost.", func() -> void: start(kind), func() -> void: menu.show_pause())

func _copy_code() -> void:
	var c := Plan.code(game.sim, game.start, Menu.Board.player_name()) if game else ""
	if c != "": DisplayServer.clipboard_set(c)
	menu.say("COPIED" if c != "" else "NO CODE: THIS VALLEY IS FROM AN OLDER VERSION", c != "")

func _game_rows(_m: Menu) -> void:
	menu.choice("HINTS", ["OFF", "ON"], int(hints), func() -> void:
		hints = menu.items[Menu.TABS.size()].index == 1
		if game: game.hud.hints_on = hints; game.hud._update_hint()
		_write_settings(), "The guide through the first steps of a new valley.")

func _general_rows(_m: Menu) -> void:
	var live := game != null and not held and game.replay.is_empty() and match_ == null
	if match_: menu.items[-1].dead = true                  # RESTART
	var tool_ := func(n: String) -> void:
		resume(); game.hud.toggle(n)
	menu.add(Row.BUTTON, "TUNING SLIDERS", tool_.bind("tune"), "Speed, enemy, wagons and belts, for testing. A game with other numbers is not listed.").dead = not live
	menu.add(Row.BUTTON, "TIMES", tool_.bind("times"), "Pictures a second and the time of a step").dead = not live
	menu.add(Row.BUTTON, "ASSET SHEET", func() -> void: show_sheet(func() -> void: menu.show_settings(menu._back, 3)), "Every picture of the game on one page")

func _controls() -> Array:
	var touch: Array = ["TOUCH:  drag the ground to move, pinch with two fingers to zoom.",
		"Tap a building in the bar, then drag or tap on the ground. Belt: drag, or tap corner by corner and press DONE.",
		"TURN turns, DONE puts the tool away or closes a window. Tap a machine to look into it, tap a pass at the top for its depot."]
	var keys: Array = []
	for a: Array in [["WASD, arrows, drag the ground", "move the map"], ["Wheel", "zoom to the pointer"], ["1 to 0, E, F, G, H", "choose a building"], ["Left mouse", "build, drag for a belt or a row, or open a machine"],
			["Right mouse", "put the building away; without one, remove an area"], ["R, Q", "turn, take what is under the pointer"], ["Ctrl C, X, V", "copy, cut, paste an area"], ["Ctrl Z, Ctrl Y", "undo, redo"],
			["V", "what does it wait for?"], ["T, P, L", "research, numbers, letters"], ["Space, + and -", "pause, speed"], ["Esc", "pause menu"], ["F1, F3", "tuning sliders, times"]]:
		keys.append("%s:  %s" % a)
	return touch + keys if menu.big() else keys + touch

func _wipe() -> void:
	for s: String in ["1", "2", "3", "auto"]: DirAccess.remove_absolute(_path(s))
	if not test: DirAccess.remove_absolute("user://settings.cfg")
	foe = 1; hints = true; kind_ = 0

func _read_settings() -> void:
	var c := ConfigFile.new()
	if test or demo != "" or c.load("user://settings.cfg") != OK: return
	foe = clampi(c.get_value("s", "foe", foe), 0, 3); hints = c.get_value("s", "hints", hints)

func _write_settings() -> void:
	if test or demo != "": return
	var c := ConfigFile.new()
	c.set_value("s", "foe", foe); c.set_value("s", "hints", hints)
	c.save("user://settings.cfg")

# ---------- keys and fingers ----------

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and not touch_on: _set_touch(true)
	elif (e is InputEventKey or e is InputEventJoypadButton) and e.pressed and touch_on and not _forced: _set_touch(false)
	if demo == "scene" or _sheet != null or not e.is_pressed() or e.is_echo(): return
	var key: int = e.keycode if e is InputEventKey else 0
	var pad: int = e.button_index if e is InputEventJoypadButton else -1
	if game and not game.replay.is_empty() and menu.page == "" and (key == KEY_ESCAPE or pad == JOY_BUTTON_START):
		show_main()
	elif menu.page != "" and (e.is_action_pressed("ui_cancel") or pad == JOY_BUTTON_START):
		menu.back()
	elif pad == JOY_BUTTON_START:
		pause_menu()
	else: return
	get_viewport().set_input_as_handled()

func _set_touch(on: bool) -> void:
	touch_on = on
	Look.least = 15 if on else 0
	if game: game.hud.rebuild()

# ---------- saves ----------

func _path(slot: String) -> String: return "user://%s%s.save" % ["test-" if test else "", slot]

func saves() -> Array[String]:
	var l: Array[String] = []
	for s: String in ["1", "2", "3", "auto"]:
		if FileAccess.file_exists(_path(s)): l.append(s)
	return l

func save_slot(slot: String, sim: Sim) -> bool:
	var f := FileAccess.open(_path(slot), FileAccess.WRITE)
	if f == null: return false
	f.store_buffer(sim.save()); f.close()
	return true

func load_slot(slot: String) -> String:                    # "" = fine
	var s := Sim.new(1)
	var why := s.load_from(FileAccess.get_file_as_bytes(_path(slot)))
	if why == "": _open(s, "loaded")
	return why

# a save from another device keeps the time it was made there
func _saved_at(s: String) -> int:
	var t: int = menu.cloud.saved_at(s, FileAccess.get_file_as_bytes(_path(s)))
	return t if t > 0 else FileAccess.get_modified_time(_path(s))

func _slot_name(s: String) -> String:
	var t := "AUTOSAVE" if s == "auto" else "SLOT " + s
	if not FileAccess.file_exists(_path(s)): return t + "   EMPTY"
	return "%s   %s" % [t, Time.get_datetime_string_from_unix_time(_saved_at(s) + Time.get_time_zone_from_system().bias * 60, true).left(16)]

func _slot_page(name_: String, title: String, back: Callable) -> void:
	menu.open(name_, title, back, {"dim": menu.in_match(), "area": Rect2(560, 236, 800, 700), "width": 800.0, "title_at": Vector2(960, 150), "tip_at": Vector2(960, 205), "tip_align": 1})

func _end_slot_page(back: Callable) -> void:
	menu.fixed(Row.BUTTON, "BACK", back, Rect2(140, menu.footer_y(), 420, menu.row_height()))
	menu.ready_page(0)

func save_page() -> void:
	_slot_page("save", "SAVE", menu.show_pause)
	for s: String in ["1", "2", "3"]:
		menu.add(Row.BUTTON, _slot_name(s), func() -> void:
			var ok := save_slot(s, game.sim)
			resume(); game.hud.toast("Saved in slot %s" % s if ok else "Could not write the save", Look.OK if ok else Look.DANGER))
	menu.label("The game also saves by itself every five minutes.", Style.MUTED)
	_end_slot_page(menu.show_pause)

func load_page(from_game: bool) -> void:
	var back := func() -> void:
		if from_game: menu.show_pause()
		else: show_main()
	_slot_page("load", "LOAD", back)
	for s in saves():
		menu.add(Row.BUTTON, _slot_name(s), func() -> void:
			var go := func() -> void:
				var why := load_slot(s)
				if why != "": load_page(from_game); menu.say(why.to_upper(), false)
			if from_game: go.call()
			else: _drop(go))
	_end_slot_page(back)

# ---------- replays ----------

func _check_code(text: String) -> Dictionary:
	if match_: return {"err": "NOT IN A MATCH WITH OTHERS"}
	var a := Plan.read(text)
	if a.is_empty():
		if text == "": return {"err": "NOTHING TO PASTE"}
		for other: Array in [["CST1.", "THIS CODE COMES FROM AN OLDER VERSION"], ["CST", "THIS CODE COMES FROM ANOTHER VERSION"], ["CSM", "THIS IS A CODE OF COOL SMASH"], ["CSH", "THIS IS A CODE OF CLASHING SHADOWS"], [Data.CODE, "THIS CODE CANNOT BE READ"]]:
			if text.begins_with(Data.CODE): break
			if text.begins_with(other[0]): return {"err": other[1]}
		return {"err": "THIS CODE CANNOT BE READ" if text.begins_with(Data.CODE) else "NOT A %s CODE" % Look.TITLE.to_upper()}
	var who: String = str(a[4]).left(12)
	return {"label": "%sA VALLEY OF %s" % [who + ": " if who != "" else "", Strip.clock(a[2] / 30)]}

func _watch_code(text: String) -> void:
	var a := Plan.read(text)
	if not a.is_empty(): _drop(watch.bind(a))

# plays the orders of a code in the real game, from where the player began
func watch(a: Array) -> void:
	var o := Plan.origin(a[0], a[3], a[2])
	_open(o[0], o[1], a, o[2])

# ---------- the end ----------

func _listed(s: Sim, kind: String) -> bool:                # a game with other numbers than the menu offers is not compared
	var strength := 0
	var begin: int = {"30": 54000, "60": 108000}.get(kind, 0)
	for o: Array in s.log_:
		var a: Dictionary = o[1]
		if a.op == "gift" and o[0] >= begin or a.op == "old": return false
		if a.op == "tune":
			strength += 1
			if a.k != "strength" or o[0] > begin or strength > 1: return false
	return true

func _write_score() -> void:
	var s := game.sim
	var o := Plan.origin(s.seed_, s.log_, s.tick)
	var kind: String = o[1]
	if not _listed(s, kind): return
	var seconds := s.tick / 30
	var won := s.won > 0
	var strength := s.front.strength
	var held_for: int = seconds - {"30": 1800, "60": 3600}.get(kind, 0)
	var base := 10000 + maxi(0, 14400 - held_for) if won else mini(9999, held_for)
	var level := "normal"
	for f: Array in FOES:
		if f[1] == strength: level = f[0].to_lower()
	var name_ := Menu.Board.player_name()
	menu.board.add({"name": name_, "score": base * strength / 100, "t": seconds, "diff": level, "won": won, "kind": KINDS.filter(func(a: Array) -> bool: return a[0] == kind)[0][1],
		"code": Plan.code(s, kind, name_), "v": Data.VERSION})

func end_screen() -> void:
	if match_: _match_end(); return
	var again := not game.replay.is_empty()
	if not again: _write_score()
	var cols := 2 if menu.big() else 1
	menu.open("end", "", show_main, {"dim": true, "area": Rect2(145 if cols == 2 else 640, 700, 1630 if cols == 2 else 640, 370), "cols": cols, "width": 800.0 if cols == 2 else 640.0, "tip_at": Vector2(960, 1064), "tip_align": 1})
	if again:
		var a := game.replay
		menu.add(Row.BUTTON, "WATCH AGAIN", watch.bind(a), "", Style.OK)
	else:
		var kind: String = game.start if game.start != "loaded" else "new"
		menu.add(Row.BUTTON, "RESTART", start.bind(kind), "", Style.OK)
		if not saves().is_empty(): menu.add(Row.BUTTON, "LOAD", load_page.bind(false))
		menu.add(Row.BUTTON, "COPY THE REPLAY CODE", _copy_code)
	menu.add(Row.BUTTON, "MAIN MENU", show_main)
	menu.ready_page(0)

func _draw_end(ci: CanvasItem) -> void:
	var s := game.sim
	var won := s.won > 0
	var lines: Array = []                                  # text, size, colour
	if game.ran_out: lines.append(["THE RECORDING ENDS HERE", 48, Look.ACCENT])
	else: lines.append(["THE PASSES ARE OURS" if won else "THE ENEMY STANDS IN THE VALLEY", 56, Look.OK if won else Look.DANGER])
	if won: lines.append(["Two of his fortresses have fallen. You won the war in %s." % Strip.clock(s.tick / 30), 30, Look.TEXT])
	elif s.front.lost >= 0: lines.append(["He came over %s after %s." % [Data.PASS_NAME[s.front.where], Strip.clock(s.tick / 30)], 30, Look.TEXT])
	var sent: Array[String] = []
	for g in Front.GOODS:
		var n := 0
		for p in 3: n += s.front.spent[p * Front.GOODS + g] / 1000
		if n > 0: sent.append("%d %s" % [n, Hud.GOODS_NAME[g]])
	lines.append(["Used at the passes: " + (", ".join(sent) if sent.size() > 0 else "nothing"), 26, Look.MUTED])
	if not won and s.front.lost >= 0: lines.append(["What was missing at %s: %s" % [Data.PASS_NAME[s.front.where], _lack(s, s.front.where)], 28, Look.WARM])
	var best := {}
	for l in s.letters:
		if best.is_empty() or l.held * 10000 + l.diff > best.held * 10000 + best.diff: best = l
	if not best.is_empty(): lines.append(["The convoy that changed most, %s, %s: %s" % [Data.PASS_NAME[best.p], Strip.clock(best.t), Hud.letter_text(best)], 28, Look.GOLD])
	var font := ThemeDB.fallback_font
	ci.draw_style_box(Look.box(Color(Look.BG2, 0.9), Color(Look.LINE, 0.7), 24, 2), Rect2(310, 70, 1300, 600))
	var y := 100.0
	for a: Array in lines:
		var h := font.get_multiline_string_size(a[0], HORIZONTAL_ALIGNMENT_CENTER, 1220, a[1]).y
		ci.draw_multiline_string(font, Vector2(350, y + font.get_ascent(a[1])), a[0], HORIZONTAL_ALIGNMENT_CENTER, 1220, a[1], -1, a[2])
		y += h + 22.0

func _lack(s: Sim, p: int) -> String:
	var l: Array[String] = []
	for g in [Front.ARROWS, Front.KIT]:
		if s.front.st[p * Front.SIZE + Front.S + g] < 1000: l.append("arrow bundles" if g == Front.ARROWS else "repair kits")
	if s.front.mix_at(p, s.front.t, 1) >= 40 and s.front.st[p * Front.SIZE + Front.S + Front.BREAKER] < 1000: l.append("shieldbreakers against armour")
	if s.front.mix_at(p, s.front.t, 2) >= 25 and s.front.st[p * Front.SIZE + Front.S + Front.LANTERN] < 1000: l.append("lanterns against shinobi")
	return ", ".join(l) if l.size() > 0 else "more of everything, he had grown too strong"

# ---------- a match with others ----------

func join_match(id: String) -> void:
	match_ = Match.new(); match_.args = args; add_child(match_)
	match_.began.connect(func() -> void:
		_open(match_.coop.sim, match_.coop.start)
		_wait_for = "")
	match_.net.finished.connect(func(_r: Variant) -> void: _closed = true)
	if args.has("mp-robot"):                               # a test: plays by itself and quits
		Engine.max_fps = 30
		get_tree().create_timer(maxf(1.0, float(args["mp-robot"]))).timeout.connect(get_tree().quit)
	match_.begin(id)

var _wait_for := ""                                        # what the page says that is open because of the connection
var _wait_t := 0.0
var _closed := false                                       # the server has closed the match

func _match_page() -> void:                                # waiting, catching up, connection lost: a page over the valley
	var net: Node = match_.net
	var now := Time.get_ticks_msec() / 1000.0
	if net.state != "lost": _wait_t = now
	var title := ""
	var text := ""
	match net.state:
		"connecting": title = "CONNECTING"
		"waiting":
			var l: Array[String] = []
			for s in net.online.size():
				if not net.online[s]: l.append(match_.name_of(s))
			title = "WAITING FOR THE OTHERS"; text = "%s still loading." % (", ".join(l) + (" is" if l.size() == 1 else " are")) if l.size() > 0 else "All are here."
		"lost":
			if net.updating: title = "SERVER IS UPDATING"; text = "The match continues in a moment."
			elif now - _wait_t > 1.5: title = "CONNECTION LOST"; text = "Trying again. The others play on."
		"failed": title = "NO MATCH"; text = net.message
		"running": if match_.far(): title = "CATCHING UP"; text = "%d of %d minutes" % [match_.played / 1800, (match_.played / 30 + int(net.behind())) / 60]
		"ended": if _closed and not match_.far() and game and not game.ended: title = "THE MATCH IS CLOSED"; text = "Everybody has left, or it ran for too long."
	if title + text == _wait_for: return
	if title != "" and menu.page == "wait" and _wait_for.begins_with(title) and menu.items.size() > 1 and text != "": menu.items[0].text = text; menu.items[0].queue_redraw()
	elif title != "": menu.show_wait(title, text, match_.leave)
	elif menu.page == "wait": menu.close()
	_wait_for = title + text

func _match_end() -> void:                                 # the war is over: the same page for everybody
	var s := game.sim
	var won := s.won > 0
	match_.net.end({"won": won, "t": s.tick / 30})
	var rows: Array = [["Your war took", Strip.clock(s.tick / 30)]]
	if s.front.lost >= 0: rows.append(["He came over", Data.PASS_NAME[s.front.where]])
	for g in Front.GOODS:
		var n := 0
		for p in 3: n += s.front.spent[p * Front.GOODS + g] / 1000
		if n > 0 and rows.size() < 6: rows.append(["Used at the passes", "%d %s" % [n, Hud.GOODS_NAME[g]]])
	for i in match_.coop.seats:
		var d: PackedInt32Array = match_.coop.did[i]
		rows.append([match_.name_of(i), "%d built, %d removed, %s" % [d[0], d[1], "1 study" if d[2] == 1 else "%d studies" % d[2]]])
	menu.show_result("THE PASSES ARE OURS" if won else "THE ENEMY IS IN THE VALLEY", rows, match_.net.back_to_hub)

# ---------- the asset sheet and the demo scene ----------

func show_sheet(back: Callable) -> void:
	menu.close()
	_sheet_list = Assets.new()
	_sheet_list.host = self
	add_child(_sheet_list)
	await _sheet_list.make()
	_sheet = Sheet.new()
	_sheet.entries = _sheet_list.entries()
	_sheet.ground = _sheet_list.ground
	if back.is_valid():
		_sheet.closed = func() -> void:
			_sheet.queue_free(); _sheet_list.queue_free()
			_sheet = null
			back.call()
	_front.add_child(_sheet)

# one composed moment from the real game, frozen, the same on every load
func demo_scene() -> void:
	var s := Plan.make("60")
	for i in 900: s.step()
	s.events.clear()
	start("60", s)
	game.freeze()
	game.look_at_tile(52, 34); game.zoom = 0.66 * ui_scale()
