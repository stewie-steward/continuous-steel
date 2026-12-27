# Prepared valleys, built with the same orders a player gives, and the replay code of a game.
extends RefCounted
const Data := preload("res://rules/data.gd")
const Front := preload("res://rules/front.gd")
const Sim := preload("res://rules/sim.gd")
const Route := preload("res://rules/route.gd")
const CODE := Data.CODE

# A stroke is what a hand does: [type, x, y, direction, option] puts a building down,
# [0, x0, y0, x1, y1, down first] drags a belt.
const COPPER := [[Data.RIG, 15, 32, 1, 0], [0, 18, 33, 18, 37, 1], [Data.TATARA, 20, 36, 0, Data.COPPER_BAR], [Data.ARM, 19, 37, 1, 0], [Data.ARM, 23, 37, 1, 0], [0, 24, 37, 33, 39, 1]]
const LENSES := [[Data.RIG, 25, 27, 1, 0], [0, 28, 27, 28, 36, 1], [Data.WORKSHOP, 30, 35, 0, Data.LENS], [Data.ARM, 29, 36, 1, 0], [Data.ARM, 33, 36, 1, 0], [0, 34, 31, 34, 40, 1], [0, 34, 40, 39, 51, 0]]
const LENSES_2 := [[Data.RIG, 29, 27, 3, 0], [Data.WORKSHOP, 30, 31, 0, Data.LENS], [Data.ARM, 29, 32, 1, 0], [Data.ARM, 33, 32, 1, 0]]
const ARROWS_1 := [[Data.CHARGE, 38, 53, 0, Data.CELL], [Data.ARM, 39, 52, 2, 0], [Data.ARM, 37, 54, 3, 0], [Data.CHARGE, 34, 53, 0, Data.ARROWS], [Data.GROVE, 29, 46, 1, 0], [0, 32, 42, 32, 54, 1], [Data.ARM, 33, 54, 1, 0], [Data.ARM, 35, 52, 0, 0]]
const TRUNK := [[Data.BELT, 53, 51, 2, 0], [0, 35, 51, 67, 51, 0], [0, 67, 51, 67, 8, 1], [Data.BELT, 67, 6, 0, 0], [Data.BELT, 67, 5, 0, 0], [Data.BELT, 67, 4, 0, 0], [0, 66, 7, 32, 7, 0], [0, 68, 7, 94, 7, 0], [Data.SPLITTER, 67, 7, 0, 0],
	[Data.ARM, 66, 5, 3, 0], [Data.ARM, 66, 4, 3, 0], [Data.ARM, 36, 6, 0, 0], [Data.ARM, 33, 6, 0, 0], [Data.ARM, 91, 6, 0, 0], [Data.ARM, 94, 6, 0, 0]]
const ARROWS_1B := [[Data.GROVE, 33, 46, 3, 0], [Data.GROVE, 29, 42, 1, 0], [Data.SPLITTER, 32, 49, 2, 0], [0, 33, 49, 46, 54, 0], [Data.ARM, 41, 54, 1, 0], [Data.CHARGE, 42, 53, 0, Data.ARROWS], [Data.ARM, 45, 54, 3, 0], [Data.ARM, 43, 52, 0, 0]]
const ARROWS_2 := [[Data.SPLITTER, 46, 49, 1, 0], [0, 47, 49, 60, 54, 0], [Data.GROVE, 33, 42, 3, 0], [Data.GROVE, 36, 45, 2, 0], [Data.BELT, 37, 48, 2, 0], [Data.SPLITTER, 39, 47, 2, 0], [0, 40, 47, 53, 51, 0],
	[Data.CHARGE, 52, 53, 0, Data.CELL], [Data.ARM, 53, 52, 2, 0], [Data.ARM, 51, 54, 3, 0], [Data.ARM, 55, 54, 1, 0], [Data.CHARGE, 48, 53, 0, Data.ARROWS], [Data.CHARGE, 56, 53, 0, Data.ARROWS], [Data.ARM, 47, 54, 1, 0], [Data.ARM, 59, 54, 3, 0], [Data.ARM, 49, 52, 0, 0], [Data.ARM, 57, 52, 0, 0]]
const STEEL := [[Data.RIG, 13, 12, 1, 0], [Data.RIG, 13, 16, 1, 0], [0, 16, 12, 16, 26, 1], [0, 16, 26, 48, 34, 0], [0, 48, 34, 59, 34, 0], [Data.KILN, 54, 37, 0, Data.CHARCOAL], [Data.TATARA, 57, 36, 0, Data.JEWEL_STEEL], [Data.ARM, 56, 37, 1, 0],
	[Data.ARM, 57, 35, 2, 0], [Data.ARM, 59, 35, 2, 0], [Data.SPLITTER, 54, 49, 1, 0], [0, 54, 48, 54, 40, 1], [Data.ARM, 54, 39, 0, 0], [Data.ARM, 58, 39, 2, 0], [0, 58, 40, 60, 25, 0], [Data.ARM, 61, 25, 1, 0]]
const KITS := [[Data.RIG, 17, 12, 3, 0], [Data.RIG, 17, 16, 3, 0], [Data.TATARA, 50, 36, 0, Data.JEWEL_STEEL], [Data.ARM, 53, 37, 3, 0], [Data.ARM, 50, 35, 2, 0], [Data.ARM, 52, 35, 2, 0], [Data.ARM, 51, 39, 2, 0], [Data.HALL, 50, 40, 0, Data.KIT],
	[Data.GROVE, 45, 18, 3, 0], [0, 44, 19, 45, 41, 1], [Data.ARM, 46, 41, 1, 0], [Data.KILN, 47, 41, 0, Data.LACQUER], [Data.ARM, 49, 41, 1, 0], [Data.ARM, 51, 43, 2, 0], [0, 51, 44, 69, 43, 0], [0, 69, 43, 67, 43, 0]]

# the eastern half: arrows, plates and shieldbreakers, circuits and rockets, and a second line to the docks
const COPPER_E := [[Data.RIG, 112, 38, 3, 0], [Data.RIG, 112, 41, 3, 0], [0, 111, 38, 111, 44, 1], [Data.TATARA, 107, 38, 0, Data.COPPER_BAR], [Data.TATARA, 107, 42, 0, Data.COPPER_BAR], [Data.ARM, 110, 39, 3, 0], [Data.ARM, 110, 43, 3, 0], [Data.ARM, 106, 39, 3, 0], [Data.ARM, 106, 43, 3, 0], [0, 105, 43, 95, 39, 1]]
const LENSES_E := [[Data.RIG, 101, 27, 3, 0], [Data.RIG, 97, 27, 1, 0], [0, 100, 27, 100, 36, 1], [Data.WORKSHOP, 96, 35, 0, Data.LENS], [Data.WORKSHOP, 96, 31, 0, Data.LENS], [Data.ARM, 99, 36, 3, 0], [Data.ARM, 95, 36, 3, 0], [Data.ARM, 99, 32, 3, 0], [Data.ARM, 95, 32, 3, 0], [0, 94, 31, 94, 40, 1], [0, 94, 40, 92, 59, 0]]
const ARROWS_E := [[Data.GROVE, 100, 50, 3, 0], [Data.GROVE, 96, 50, 1, 0], [Data.GROVE, 100, 46, 3, 0], [Data.GROVE, 96, 46, 1, 0], [0, 99, 46, 99, 62, 1], [Data.SPLITTER, 99, 57, 2, 0], [0, 98, 57, 85, 62, 0],
	[Data.CHARGE, 91, 61, 0, Data.CELL], [Data.ARM, 92, 60, 2, 0], [Data.ARM, 94, 62, 1, 0], [Data.ARM, 90, 62, 3, 0], [Data.CHARGE, 95, 61, 0, Data.ARROWS], [Data.ARM, 98, 62, 3, 0], [Data.ARM, 96, 60, 0, 0], [Data.CHARGE, 87, 61, 0, Data.ARROWS], [Data.ARM, 86, 62, 1, 0], [Data.ARM, 88, 60, 0, 0],
	[Data.SPLITTER, 92, 55, 2, 0], [0, 91, 55, 78, 59, 0], [Data.CHARGE, 77, 61, 0, Data.CELL], [Data.ARM, 78, 60, 2, 0], [Data.ARM, 80, 62, 1, 0], [Data.CHARGE, 81, 61, 0, Data.ARROWS], [Data.ARM, 84, 62, 3, 0], [Data.ARM, 82, 60, 0, 0]]
const TRUNK_E := [[0, 96, 59, 76, 59, 0], [0, 76, 59, 74, 40, 1], [Data.TUNNEL_IN, 73, 40, 3, 0], [Data.TUNNEL_OUT, 71, 40, 3, 0], [Data.TUNNEL_IN, 70, 40, 3, 0], [Data.TUNNEL_OUT, 66, 40, 3, 0], [0, 65, 40, 65, 50, 1]]
const PLATES := [[Data.RIG, 114, 52, 3, 0], [0, 113, 52, 113, 54, 1], [Data.ARM, 112, 53, 3, 0], [Data.TATARA, 109, 52, 0, Data.TITAN_PLATE], [Data.ARM, 108, 53, 1, 0], [Data.KILN, 106, 52, 0, Data.CHARCOAL], [Data.ARM, 105, 52, 1, 0], [Data.GROVE, 103, 48, 2, 0], [0, 104, 51, 104, 53, 1], [Data.ARM, 110, 51, 0, 0], [0, 110, 50, 82, 45, 1], [0, 82, 45, 82, 51, 1]]
const DOCKS_2 := [[0, 69, 54, 69, 46, 1], [Data.TUNNEL_IN, 69, 45, 0, 0], [Data.TUNNEL_OUT, 69, 42, 0, 0], [0, 69, 41, 69, 10, 1], [Data.SPLITTER, 69, 10, 0, 0], [0, 68, 10, 59, 10, 0], [Data.SPLITTER, 59, 10, 3, 0], [0, 58, 10, 38, 3, 0], [0, 59, 9, 59, 3, 1], [0, 70, 10, 88, 3, 0],
	[Data.ARM, 37, 4, 3, 0], [Data.ARM, 37, 5, 3, 0], [Data.ARM, 60, 4, 1, 0], [Data.ARM, 60, 5, 1, 0], [Data.ARM, 89, 4, 1, 0], [Data.ARM, 89, 5, 1, 0]]
const BREAKERS := [[Data.HALL, 78, 49, 0, Data.BREAKER], [Data.HALL, 78, 43, 0, Data.BREAKER], [Data.ARM, 77, 50, 1, 0], [Data.ARM, 77, 44, 1, 0], [Data.ARM, 81, 50, 3, 0], [Data.ARM, 81, 45, 3, 0], [Data.ARM, 79, 46, 2, 0], [Data.ARM, 79, 48, 0, 0], [0, 79, 47, 70, 47, 0]]
const ROCKETS := [[Data.SPLITTER, 92, 42, 2, 0], [0, 91, 42, 79, 38, 1], [Data.ARM, 79, 37, 0, 0], [Data.WORKSHOP, 78, 34, 0, Data.COPPER_WIRE], [Data.ARM, 77, 35, 3, 0], [Data.WORKSHOP, 74, 34, 0, Data.SEAL], [Data.ARM, 73, 35, 3, 0], [Data.GROVE, 79, 17, 3, 0], [0, 78, 18, 78, 32, 1], [Data.ARM, 77, 31, 3, 0], [Data.KILN, 75, 31, 0, Data.LACQUER], [Data.ARM, 75, 33, 2, 0],
	[Data.ARM, 63, 23, 0, Data.JEWEL_STEEL], [0, 63, 22, 65, 22, 0], [Data.TUNNEL_IN, 66, 22, 1, 0], [Data.TUNNEL_OUT, 70, 22, 1, 0], [0, 71, 22, 72, 50, 0], [0, 72, 50, 71, 62, 0], [Data.HALL, 73, 61, 0, Data.ROCKET], [Data.ARM, 72, 62, 1, 0], [Data.ARM, 76, 62, 3, 0], [Data.ARM, 74, 60, 0, 0], [0, 73, 59, 75, 55, 0], [0, 75, 55, 69, 54, 0]]

static func wheels(x: int, n: int, y := 59) -> Array:
	var l: Array = []
	for i in n: l.append([Data.WHEEL, x + i * 2, y, 0, 0])
	return l

static func draw(s: Sim, strokes: Array) -> String:        # "" = everything could be built
	for a: Array in strokes:
		var l: Array = a if a[0] > 0 else Route.belt(s, a[1], a[2], a[3], a[4], a[5] == 1, 1, 0)
		var r := s.act({"op": "build", "l": l})
		if r.why != "": return "%s: %s" % [str(a), r.why]
	return ""

static func run_to(s: Sim, minute: float) -> void:
	while s.tick < int(minute * 1800) and s.front.lost < 0: s.step()

static func build(s: Sim, list: Array, end: float) -> String:       # list: [minute, jewel steel, strokes, research]
	var why := ""
	for a: Array in list:
		run_to(s, a[0])
		s.act({"op": "gift", "stock": {Data.JEWEL_STEEL: a[1]}, "tech": a[3] if a.size() > 3 else []})
		why += draw(s, a[2])
	run_to(s, end)
	return why

static func build_30(s: Sim) -> String:                    # the first half hour of somebody who knows the way
	return build(s, [[3, 60, wheels(20, 4) + COPPER], [5, 60, LENSES + ARROWS_1], [7, 40, TRUNK + wheels(28, 2)], [10, 80, wheels(32, 3) + LENSES_2 + ARROWS_1B], [13, 170, wheels(38, 4) + ARROWS_2], [18, 80, wheels(46, 1) + STEEL], [22, 80, wheels(48, 1) + KITS]], 30)

static func build_60(s: Sim) -> String:                    # and the second one
	return build_30(s) + build(s, [[30, 200, wheels(72, 4, 67) + COPPER_E + LENSES_E, ["shelves", "titanium"]], [32, 200, wheels(80, 4, 67) + ARROWS_E + TRUNK_E, ["breaker"]], [36, 200, wheels(88, 2, 67) + PLATES + DOCKS_2 + BREAKERS, ["circuits"]], [42, 200, wheels(92, 3, 67) + ROCKETS, ["rocket"]]], 60)

static func fresh(kind: String) -> Sim:                    # plays the plan from the first second, takes a while
	var s := Sim.new(1)
	if kind == "30": build_30(s)
	elif kind == "60": build_60(s)
	return s

static func make(kind: String, strength := 100, land := 1) -> Sim:    # the prepared valleys are kept as saves, dev/make_starts.gd writes them
	var s := Sim.new(land if kind == "new" else 1)
	if kind != "new" and s.load_from(FileAccess.get_file_as_bytes("res://view/start_%s.save" % kind)) != "": s = fresh(kind)
	if strength != 100: s.act({"op": "tune", "k": "strength", "v": strength})      # an order, so that the replay code knows it
	s.events.clear()                                       # old news
	return s

# ---------- replay code: the start and every order, as text ----------

static func code(s: Sim, kind: String, name_ := "") -> String:     # "" = this valley began under older rules
	if s.log_.size() > 0 and s.log_[0][1].op == "old": return ""
	var a: Array = [s.seed_, kind, s.tick, s.log_]
	if name_ != "": a.append(name_)
	var raw := var_to_bytes(a)
	var head := PackedByteArray(); head.resize(4); head.encode_u32(0, raw.size())
	return CODE + Marshalls.raw_to_base64(head + raw.compress(FileAccess.COMPRESSION_DEFLATE))

static func read(text: String) -> Array:                   # [seed, kind, steps, orders, name], empty if the text is no code of this game
	if not text.begins_with(CODE): return []
	var rest := text.substr(CODE.length())
	if rest.length() < 12 or rest.length() % 4 != 0 or RegEx.create_from_string("^[A-Za-z0-9+/]+={0,2}$").search(rest) == null: return []
	var b := Marshalls.base64_to_raw(rest)
	if b.size() < 10 or b.decode_u32(0) < 8 or b.decode_u32(0) > 1 << 26 or b[4] != 0x78: return []
	var raw := b.slice(4).decompress(b.decode_u32(0), FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != b.decode_u32(0): return []
	var a: Variant = bytes_to_var(raw)
	if not a is Array or a.size() < 4 or a.size() > 5 or not a[0] is int or not a[1] is String or not a[2] is int or not a[3] is Array or a[2] < 0 or a[2] > 1 << 24: return []
	for o: Variant in a[3]:
		if not o is Array or o.size() != 2 or not o[0] is int or not o[1] is Dictionary or not o[1].has("op"): return []
	return a if a.size() == 5 else a + [""]

# The valley a list of orders started from: a prepared one if its orders stand at the front of the list, else an empty one.
# Gives back [sim, kind, how many orders are done].
static func origin(seed_: int, l: Array, steps: int) -> Array:
	for kind: String in ["60", "30"]:
		var s := make(kind)
		var n := s.log_.size()
		if s.seed_ == seed_ and n > 0 and l.size() >= n and steps >= s.tick and var_to_bytes(l.slice(0, n)) == var_to_bytes(s.log_): return [s, kind, n]
	return [Sim.new(seed_), "new", 0]

static func replay(text: String) -> Sim:                   # the finished game, null if the text is no code of this game
	var a := read(text)
	if a.is_empty(): return null
	var s := Sim.new(a[0])
	var n := 0
	var l: Array = a[3]
	while s.tick < a[2] or n < l.size():
		while n < l.size() and l[n][0] == s.tick: s.act(l[n][1]); n += 1
		if s.tick >= a[2]: break
		var before := s.tick
		s.step()
		if s.tick == before: break                         # the war was over
	return s
