# Menu, settings, saves, pause and end. A running valley lives in view/game.gd.
extends Node
const Data := preload("res://rules/data.gd")
const Front := preload("res://rules/front.gd")
const Sim := preload("res://rules/sim.gd")
const Plan := preload("res://rules/plan.gd")
const Look := preload("res://view/look.gd")
const Atlas := preload("res://view/atlas.gd")
const Sound := preload("res://view/sound.gd")
const Game := preload("res://view/game.gd")
const Hud := preload("res://view/hud.gd")
const Strip := preload("res://view/strip.gd")
const FOES: Array = [["Calm", 70], ["Normal", 100], ["Hard", 130], ["Fierce", 160]]

var theme: Theme
var atlas: Atlas
var sound: Sound
var game: Game
var layer: CanvasLayer
var root: Control
var back: TextureRect
var menu: Control                                          # the open menu page, null while playing
var calm := false
var volume := 0.7
var full := false
var size_ := 1.0
var foe := 1
var test := false                                          # true while the game plays itself
var args := {}

func _ready() -> void:
	get_window().title = Look.TITLE
	for a in OS.get_cmdline_user_args(): args[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1) if a.contains("=") else ""
	if OS.has_feature("web"):
		var q: Variant = JavaScriptBridge.eval("location.search.slice(1)", true)
		if q is String:
			for a in q.split("&", false): args[a.get_slice("=", 0)] = a.get_slice("=", 1).uri_decode() if a.contains("=") else ""
	theme = Look.theme()
	_read_settings()
	sound = Sound.new(); add_child(sound); Sound.volume(volume)
	atlas = Atlas.new(); add_child(atlas)
	layer = CanvasLayer.new(); layer.layer = 5; add_child(layer)
	root = Control.new(); root.theme = theme; root.mouse_filter = Control.MOUSE_FILTER_IGNORE; layer.add_child(root)
	back = TextureRect.new(); back.texture = preload("res://view/menu.webp"); back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(back)
	await atlas.make()
	if args.has("drive"):
		test = true
		var d: Node = load("res://test/drive.gd").new(); d.main = self; add_child(d)
	else: main_menu()

func ui_scale() -> float:
	var s := Vector2(get_viewport().get_visible_rect().size)
	return clampf(minf(s.x / 1600.0, s.y / 900.0), 0.62, 2.5) * size_

func busy() -> bool: return menu != null

func _process(_d: float) -> void:
	var s := ui_scale()
	root.scale = Vector2(s, s); root.size = Vector2(get_viewport().get_visible_rect().size) / s
	back.size = root.size; back.visible = game == null
	if menu:
		menu.reset_size()
		menu.position = Vector2(root.size.x * 0.08, (root.size.y - menu.size.y) / 2) if game == null else (root.size - menu.size) / 2

func _unhandled_input(e: InputEvent) -> void:
	if menu and game and e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE and not game.ended:
		get_viewport().set_input_as_handled(); resume()

# ---------- pages ----------

func _page(title: String, width := 420.0) -> VBoxContainer:
	if menu: menu.queue_free()
	menu = PanelContainer.new(); menu.add_theme_stylebox_override("panel", Look.box(Color(Look.BG1, 0.95), Look.LINE, 16, 1, 22))
	root.add_child(menu)
	var v := VBoxContainer.new(); v.custom_minimum_size = Vector2(width, 0); v.add_theme_constant_override("separation", 9); menu.add_child(v)
	if title != "": v.add_child(Look.label(title, 26, Look.ACCENT))
	return v

func _add(v: Container, text: String, call_: Callable, tip := "") -> Button:
	var b := Look.button(text, func() -> void: sound.play("click"); call_.call(), tip)
	b.add_theme_font_size_override("font_size", 18); b.custom_minimum_size = Vector2(0, 42); v.add_child(b)
	return b

func _text(v: Container, text: String, size := 15, color := Look.MUTED) -> Label:
	var l := Look.label(text, size, color); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(l)
	return l

func main_menu() -> void:
	if game: game.queue_free(); game = null
	var v := _page("", 440)
	v.add_child(Look.label(Look.TITLE, 44, Look.ACCENT))
	_text(v, "Your forges decide the war. Build the belts that keep three passes alive.", 17, Look.TEXT)
	_add(v, "New valley", start.bind("new"), "An empty valley and 400 jewel steel. Hints lead to the first wagon")
	_add(v, "Minute 30", start.bind("30"), "A small factory already sends arrows and repair kits, but too few to hold the line")
	_add(v, "Minute 60", start.bind("60"), "Two factories, shieldbreakers and rockets. All passes are supplied, but the enemy grows faster than you")
	var h := HBoxContainer.new(); v.add_child(h)
	h.add_child(Look.label("Enemy", 15, Look.MUTED))
	for i in FOES.size():
		var b := Look.button(FOES[i][0], func() -> void: foe = i; _write_settings(); sound.play("click"); main_menu(), "He grows at %d %% of the normal speed" % FOES[i][1])
		b.toggle_mode = true; b.set_pressed_no_signal(i == foe); h.add_child(b)
	var l := _add(v, "Load", load_page.bind(false)); l.disabled = saves().is_empty()
	_add(v, "Settings", settings_page.bind(false))
	if not OS.has_feature("web"): _add(v, "Quit", func() -> void: get_tree().quit())

func start(kind: String, sim: Sim = null) -> void:
	if sim == null:
		sim = Plan.make(kind, FOES[foe][1])
	_open(sim, kind)

func _open(sim: Sim, kind: String) -> void:
	if game: game.queue_free()
	if menu: menu.queue_free(); menu = null
	game = Game.new(); game.start = kind; add_child(game); game.setup(self, sim)
	game.look_at_tile(46, 32); game.zoom = 0.62 * ui_scale()

func pause_menu() -> void:
	if game == null: return
	game.set_paused(true)
	var v := _page("Pause")
	_add(v, "Go on (Esc)", resume)
	_add(v, "Save", save_page)
	_add(v, "Load", load_page.bind(true)).disabled = saves().is_empty()
	_add(v, "Settings", settings_page.bind(true))
	_add(v, "Keys", keys_page)
	_add(v, "Try other numbers (F1)", func() -> void: resume(); game.hud.toggle("tune"))
	_add(v, "Copy the replay code", func() -> void: resume(); _copy_code(), "Every order of this game as text")
	_add(v, "Start again", func() -> void: start(game.start))
	_add(v, "Back to the menu", main_menu)

func _copy_code() -> void:
	var c := Plan.code(game.sim, game.start)
	if c != "": DisplayServer.clipboard_set(c)
	game.hud.toast("The code of this game is in the clipboard" if c != "" else "This valley began in an older version of the game: it has no replay code", Look.TEXT if c != "" else Look.WARM)

func resume() -> void:
	if menu: menu.queue_free(); menu = null
	game.set_paused(false)

func keys_page() -> void:
	var v := _page("Keys", 640)
	var g := GridContainer.new(); g.columns = 2; g.add_theme_constant_override("h_separation", 24); v.add_child(g)
	for a: Array in [["WASD, arrows, middle mouse, drag the ground", "Move the map"], ["Wheel", "Zoom to the pointer"], ["1 to 0, E, F, G, H", "Choose a building"], ["Left mouse", "Build, drag for a belt or a row. Without a building: open what is there"],
			["Right mouse", "Put the building away. Without one: remove, drag for an area"], ["R", "Turn. While dragging a belt: flip the corner"], ["Q", "Take what is under the pointer into the hand"], ["Ctrl C, Ctrl X, Ctrl V", "Copy, cut, paste an area"],
			["Ctrl Z, Ctrl Y", "Undo, redo"], ["V", "What does it wait for?"], ["T, P, L", "Research, numbers, letters"], ["Space, + and -", "Pause, speed"], ["F1, F3", "Try other numbers, times"]]:
		g.add_child(Look.label(a[0], 15, Look.GOLD)); g.add_child(Look.label(a[1], 15))
	_add(v, "Back", pause_menu)

func settings_page(from_game: bool) -> void:
	var v := _page("Settings")
	for a: Array in [["Volume", 0.0, 1.0, volume, func(x: float) -> void: volume = x; Sound.volume(x)], ["Size of the texts", 0.8, 1.4, size_, func(x: float) -> void: size_ = x]]:
		var h := HBoxContainer.new(); v.add_child(h)
		var l := Look.label(a[0], 17); l.custom_minimum_size = Vector2(170, 0); h.add_child(l)
		var s := HSlider.new(); s.min_value = a[1]; s.max_value = a[2]; s.step = 0.05; s.value = a[3]; s.size_flags_horizontal = Control.SIZE_EXPAND_FILL; s.custom_minimum_size = Vector2(0, 28); s.focus_mode = Control.FOCUS_NONE; h.add_child(s)
		s.drag_ended.connect(func(_c: bool) -> void: a[4].call(s.value); _write_settings(); sound.play("place"))
	for a: Array in [["Full screen", full, func(on: bool) -> void: full = on; _apply_full()], ["Calm mode: nothing pulses or blinks", calm, func(on: bool) -> void: calm = on]]:
		var h := HBoxContainer.new(); v.add_child(h)
		var l := Look.label(a[0], 17); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(l)
		var c := Look.button("On" if a[1] else "Off", func() -> void: pass); c.toggle_mode = true; c.set_pressed_no_signal(a[1]); c.custom_minimum_size.x = 64; h.add_child(c)
		c.toggled.connect(func(on: bool) -> void: c.text = "On" if on else "Off"; a[2].call(on); _write_settings(); sound.play("click"))
	_add(v, "Back", pause_menu if from_game else main_menu)

func _apply_full() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)

func _read_settings() -> void:
	var c := ConfigFile.new()
	if c.load("user://settings.cfg") != OK: return
	volume = c.get_value("s", "volume", volume); calm = c.get_value("s", "calm", calm); size_ = c.get_value("s", "size", size_); foe = clampi(c.get_value("s", "foe", foe), 0, 3)
	full = c.get_value("s", "full", full)
	if full and not OS.has_feature("web") and not OS.get_cmdline_user_args().size() > 0: _apply_full()

func _write_settings() -> void:
	if test: return
	var c := ConfigFile.new()
	for a: Array in [["volume", volume], ["calm", calm], ["size", size_], ["foe", foe], ["full", full]]: c.set_value("s", a[0], a[1])
	c.save("user://settings.cfg")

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

func _slot_name(s: String) -> String:
	var t := "Autosave" if s == "auto" else "Slot " + s
	if not FileAccess.file_exists(_path(s)): return t + "   empty"
	return "%s   %s" % [t, Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(_path(s)) + Time.get_time_zone_from_system().bias * 60, true).left(16)]

func save_page() -> void:
	var v := _page("Save")
	for s: String in ["1", "2", "3"]:
		_add(v, _slot_name(s), func() -> void: var ok := save_slot(s, game.sim); resume(); game.hud.toast("Saved in slot %s" % s if ok else "Could not write the save", Look.OK if ok else Look.DANGER))
	_text(v, "The game also saves by itself every five minutes.")
	_add(v, "Back", pause_menu)

func load_page(from_game: bool) -> void:
	var v := _page("Load")
	var note := Look.label("", 15, Look.DANGER)
	for s in saves(): _add(v, _slot_name(s), func() -> void: note.text = load_slot(s))
	v.add_child(note)
	_add(v, "Back", pause_menu if from_game else main_menu)

# ---------- the end ----------

func end_screen() -> void:
	var s := game.sim
	var won := s.won > 0
	var v := _page("The passes are ours" if won else "The enemy stands in the valley", 620)
	if won: _text(v, "Two of his fortresses have fallen. You won the war in %s." % Strip.clock(s.tick / 30), 18, Look.TEXT)
	else: _text(v, "He came over %s after %s." % [Data.PASS_NAME[s.front.where], Strip.clock(s.tick / 30)], 18, Look.TEXT)
	var sent: Array[String] = []
	for g in Front.GOODS:
		var n := 0
		for p in 3: n += s.front.spent[p * Front.GOODS + g] / 1000
		if n > 0: sent.append("%d %s" % [n, Hud.GOODS_NAME[g]])
	_text(v, "Used at the passes: " + (", ".join(sent) if sent.size() > 0 else "nothing"))
	if not won: _text(v, "What was missing at %s: %s" % [Data.PASS_NAME[s.front.where], _lack(s, s.front.where)], 16, Look.WARM)
	var best := {}
	for l in s.letters:
		if best.is_empty() or l.held * 10000 + l.diff > best.held * 10000 + best.diff: best = l
	if not best.is_empty(): _text(v, "The convoy that changed most, %s, %s: %s" % [Data.PASS_NAME[best.p], Strip.clock(best.t), Hud.letter_text(best)], 16, Look.GOLD)
	_add(v, "Start again", start.bind(game.start if game.start != "loaded" else "new"))
	if saves().size() > 0: _add(v, "Load", load_page.bind(false))
	_add(v, "Copy the replay code", _copy_code)
	_add(v, "Back to the menu", main_menu)

func _lack(s: Sim, p: int) -> String:
	var l: Array[String] = []
	for g in [Front.ARROWS, Front.KIT]:
		if s.front.st[p * Front.SIZE + Front.S + g] < 1000: l.append("arrow bundles" if g == Front.ARROWS else "repair kits")
	if s.front.mix_at(p, s.front.t, 1) >= 40 and s.front.st[p * Front.SIZE + Front.S + Front.BREAKER] < 1000: l.append("shieldbreakers against armour")
	if s.front.mix_at(p, s.front.t, 2) >= 25 and s.front.st[p * Front.SIZE + Front.S + Front.LANTERN] < 1000: l.append("lanterns against shinobi")
	return ", ".join(l) if l.size() > 0 else "more of everything, he had grown too strong"
