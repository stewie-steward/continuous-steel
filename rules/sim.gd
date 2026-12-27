# The rules of the valley. Orders go in through act(), one call of step() is a thirtieth of a second.
# No nodes, no engine randomness, no fractions in the state: the same orders always give the same state.
#
# Belts: tiles are joined to pieces of up to 12 tiles with two lanes (0 left, 1 right). A lane stores the gap from each
# item to the one in front of it. While a lane flows, one step changes one gap; the others follow without being touched.
extends RefCounted
const Data := preload("res://rules/data.gd")
const Front := preload("res://rules/front.gd")

const FORMAT := 2
const W := 128
const H := 80
const N := W * H
const TILE := Data.TILE
const SPACING := Data.SPACING
const PIECE := 12
const CAP := 64
const MASK := 63
const HIDDEN := 1 << 20
const TRAVEL := 45 * 30
const BACK := 45 * 30
const LETTER := 600                                        # seconds before a convoy is judged
const QUIET := 720                                         # after this time without a letter: what did all wagons since then change?
const PATIENCE := 1500                                     # and how long it is followed if it has changed nothing yet
const UNDO := 200
const HIST := 361                                          # statistics: totals every 10 seconds, one hour

const WORKS := 0
const WAITS := 1
const JAMMED := 2
const NO_POWER := 3
const NO_ORDER := 4

const TO_NONE := 0
const TO_BELT := 1
const TO_MACHINE := 2
const TO_STORE := 3
const TO_DOCK := 4

# everything that is saved and hashed
const STATE: Array[String] = ["tick", "seed_", "ground", "occ", "e_type", "e_x", "e_y", "e_dir", "e_opt", "e_left", "e_hold", "e_out", "e_state", "e_in", "e_want", "unused",
	"stock", "made", "used", "hist_made", "hist_used", "hist_n", "dock", "wagon_t", "way_left", "way", "back_left", "back", "salvage_taken", "convoys",
	"done", "tech", "tech_n", "tune_wagon", "tune_belt", "store_mask", "dock_mask", "supply", "demand", "power", "dirty",
	"pc", "pc_n", "pc_cell", "pc_tier", "order", "gap", "kind", "head", "cnt", "tail", "mov", "l_link", "l_to", "l_pos", "l_v",
	"arm", "a_sk", "a_src", "a_spos", "a_dk", "a_dst", "a_dpos", "mach", "m_prod", "m_time", "m_out", "m_ing", "m_need", "m_kw", "rig", "r_lane", "r_pos", "wheels", "react", "won"]

var tick := 0
var seed_ := 1
var ground := PackedByteArray()
var occ := PackedInt32Array()                              # entity id per tile, 0 = free
var e_type := PackedInt32Array([0])
var e_x := PackedInt32Array([0])
var e_y := PackedInt32Array([0])
var e_dir := PackedInt32Array([0])
var e_opt := PackedInt32Array([0])                         # product of a machine, tier of a belt, filter of an arm, mode of a splitter
var e_left := PackedInt32Array([0])
var e_hold := PackedInt32Array([0])                        # item in an arm; machines remember their place in the list here
var e_out := PackedInt32Array([0])
var e_state := PackedInt32Array([0])
var e_in := PackedInt32Array([0, 0, 0, 0])
var e_want := PackedInt64Array([0])                        # bit per item that a machine would take now
var unused := PackedInt32Array()                           # free entity ids
var stock := PackedInt32Array()
var made := PackedInt64Array()
var used := PackedInt64Array()
var hist_made := PackedInt32Array()
var hist_used := PackedInt32Array()
var hist_n := 0
var dock := PackedInt32Array()                             # 3 passes x goods
var wagon_t := 0
var way_left := PackedInt32Array([0, 0, 0])
var way := PackedInt32Array()
var back_left := PackedInt32Array([0, 0, 0])
var back := PackedInt32Array([0, 0, 0])
var salvage_taken := 0
var convoys := 0
var done := PackedInt32Array()                             # research finished, by place in TECH_ORDER
var tech := -1
var tech_n := PackedInt32Array()                           # sets of scrolls studied
var tune_wagon := 180
var tune_belt := 100
var store_mask := 0
var dock_mask := PackedInt64Array([0, 0, 0])
var supply := 0
var demand := 0
var power := 1000                                          # speed of the machines in thousandths
var dirty := true
var won := 0

# compiled belts
var pc := 0
var pc_n := PackedInt32Array()
var pc_cell := PackedInt32Array()                          # 12 per piece: tile | way in << 16 | way out << 18 | hidden
var pc_tier := PackedInt32Array()
var order := PackedInt32Array()                            # lanes, downstream first
var gap := PackedInt32Array()
var kind := PackedInt32Array()
var head := PackedInt32Array()
var cnt := PackedInt32Array()
var tail := PackedInt32Array()
var mov := PackedInt32Array()
var l_link := PackedInt32Array()                           # 0 end, 1 start of a lane, 2 into the side of a lane, 3 splitter
var l_to := PackedInt32Array()
var l_pos := PackedInt32Array()
var l_v := PackedInt32Array()
# compiled lists
var arm := PackedInt32Array()
var a_sk := PackedInt32Array()
var a_src := PackedInt32Array()
var a_spos := PackedInt32Array()
var a_dk := PackedInt32Array()
var a_dst := PackedInt32Array()
var a_dpos := PackedInt32Array()
var mach := PackedInt32Array()
var m_prod := PackedInt32Array()
var m_time := PackedInt32Array()
var m_out := PackedInt32Array()
var m_ing := PackedInt32Array()
var m_need := PackedInt32Array()
var m_kw := PackedInt32Array()
var rig := PackedInt32Array()
var r_lane := PackedInt32Array()
var r_pos := PackedInt32Array()
var wheels := 0
var react := PackedInt32Array()

var front: Front
var ghosts: Array[Dictionary] = []                         # the same war without one convoy, or (n > 1) without all since then
var letters: Array[Dictionary] = []
var undo_list: Array = []
var redo_list: Array = []
var log_: Array = []                                       # every order with its step
var events: Array[Dictionary] = []                         # news for the picture, not part of the state
var belt_version := 0                                      # changes when anything was built, for the picture
var _where := PackedInt32Array()                           # tile -> piece * 16 + place, only while compiling
var _bent := PackedInt32Array()

func _init(seed_arg: int = 1, strength: int = 100) -> void:
	seed_ = seed_arg
	front = Front.new(seed_arg)
	front.strength = strength
	ground.resize(N); occ.resize(N)
	stock.resize(Data.ITEMS); made.resize(Data.ITEMS); used.resize(Data.ITEMS)
	hist_made.resize(HIST * Data.ITEMS); hist_used.resize(HIST * Data.ITEMS)
	dock.resize(3 * Front.GOODS); way.resize(3 * Front.GOODS)
	done.resize(Data.TECH_ORDER.size()); tech_n.resize(Data.TECH_ORDER.size())
	_valley()
	wagon_t = tune_wagon * 30
	stock[Data.JEWEL_STEEL] = 400
	for p in 3: _place(Data.DOCK, 32 + p * 29, 3, 0, p)
	_place(Data.STORE, 62, 24, 0, 0)
	for k in range(1, Data.ITEMS): _stock(k, 0)
	for p in 3: _dock_masks(p)
	compile()

func _valley() -> void:
	for x in W:
		for y in H:
			var c := y * W + x
			if y < 2 or x == 0 or x == W - 1 or y == H - 1: ground[c] = Data.ROCK
			elif (y >= 56 and y <= 58 and x <= 70) or (x >= 68 and x <= 70 and y >= 56 and y <= 66) or (y >= 64 and y <= 66 and x >= 68): ground[c] = Data.WATER
	for f: Array in [[1, 14, 16, 8, 6], [1, 112, 18, 8, 6], [3, 12, 34, 6, 5], [3, 114, 40, 6, 5], [4, 28, 30, 5, 4], [4, 100, 30, 5, 4], [5, 30, 46, 8, 5], [5, 96, 50, 9, 6],
			[6, 46, 20, 5, 4], [6, 82, 18, 5, 4], [2, 16, 70, 8, 5], [2, 117, 54, 6, 5], [5, 44, 70, 8, 5]]:
		for x in range(f[1] - f[3], f[1] + f[3] + 1):
			for y in range(f[2] - f[4], f[2] + f[4] + 1):
				var a: int = (x - f[1]) * f[4]
				var b: int = (y - f[2]) * f[3]
				var c := y * W + (x if seed_ != 2 else W - 1 - x)         # valley 2: the deposits lie mirrored
				if a * a + b * b <= f[3] * f[3] * f[4] * f[4] + (x * 7 + y * 13) % 5 * 60 and ground[c] == 0: ground[c] = f[0]

# ---------- orders ----------

func act(a: Dictionary) -> Dictionary:                     # {ok, n, why}
	log_.append([tick, a])
	var r := {"ok": true, "n": 0, "why": ""}
	match a.op:
		"build":                                           # five numbers per building: type, x, y, direction, option
			var ch: Array = []
			var l: Array = a.l
			for i in range(0, l.size(), 5):
				var why := can_build(l[i], l[i + 1], l[i + 2], l[i + 3], l[i + 4])
				if why == "":
					_build(l[i], l[i + 1], l[i + 2], l[i + 3], l[i + 4], ch); r.n += 1
				elif why != "same": r.why = why
			_remember(ch); r.ok = r.n > 0 or r.why == ""
		"remove":
			var ch: Array = []
			for id in entities_in(a.r[0], a.r[1], a.r[2], a.r[3]):
				if e_type[id] == Data.STORE or e_type[id] == Data.DOCK: continue
				_remove(id, ch); r.n += 1
			_remember(ch)
		"set":
			var id := occ[a.y * W + a.x]
			if id > 0 and _can_set(id, a.v):
				if e_opt[id] != a.v:
					_remember([[0, a.x, a.y, e_opt[id], a.v]]); _set_opt(id, a.v); r.n = 1
			else: r.ok = false
		"undo": r.n = _step_back(undo_list, redo_list, true)
		"redo": r.n = _step_back(redo_list, undo_list, false)
		"research": r.ok = _research(a.id)
		"tune":
			if a.k == "wagon": tune_wagon = clampi(a.v, 60, 600); wagon_t = mini(wagon_t, tune_wagon * 30)
			elif a.k == "belt": tune_belt = clampi(a.v, 50, 200); dirty = true
			elif a.k == "strength": front.strength = clampi(a.v, 0, 300)
		"gift":                                            # only for prepared valleys
			for k: int in a.stock: _stock(k, a.stock[k])
			for t: String in a.tech: done[Data.TECH_ORDER.find(t)] = 1
			for k in range(1, Data.ITEMS): _stock(k, 0)
	if dirty: compile()                                    # at once, so that two orders in one step mean the same with and without a picture
	return r

func _remember(ch: Array) -> void:
	if ch.is_empty(): return
	undo_list.append(ch); redo_list.clear()
	if undo_list.size() > UNDO: undo_list.pop_front()

func _step_back(from: Array, to: Array, back_: bool) -> int:
	if from.is_empty(): return 0
	var ch: Array = from.pop_back()
	var trash: Array = []
	for i in ch.size():
		var c: Array = ch[ch.size() - 1 - i] if back_ else ch[i]
		if c[0] == 0:
			var id := occ[c[2] * W + c[1]]
			var v: int = c[3] if back_ else c[4]
			if id > 0 and _can_set(id, v): _set_opt(id, v)
		elif (c[0] == 1) == back_:
			var id := occ[c[3] * W + c[2]]
			if id > 0 and e_type[id] == c[1] and e_x[id] == c[2] and e_y[id] == c[3]: _remove(id, trash)
		elif can_build(c[1], c[2], c[3], c[4], c[5]) == "": _build(c[1], c[2], c[3], c[4], c[5], trash)
	to.append(ch)
	return ch.size()

func has_tech(id: String) -> bool:
	return id == "" or (id != "never" and done[Data.TECH_ORDER.find(id)] == 1)

func price(type: int, opt: int) -> int:
	return opt if type == Data.BELT else Data.BUILD[type][4]

func inside(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < W and y < H

func is_belt(id: int) -> bool:                             # belt, splitter or tunnel
	return id > 0 and e_type[id] >= Data.BELT and e_type[id] <= Data.TUNNEL_OUT

func can_build(type: int, x: int, y: int, dir: int, opt: int) -> String:      # "" = yes
	if type < 1 or type >= Data.TYPES or not has_tech(Data.BUILD[type][5]): return "Not researched yet"
	var s := Data.size_of(type, dir)
	if not inside(x, y) or not inside(x + s.x - 1, y + s.y - 1): return "Outside the valley"
	if type <= Data.TUNNEL_OUT:
		var c := y * W + x
		if ground[c] >= Data.WATER: return "Not on water or rock"
		var id := occ[c]
		if id > 0 and not is_belt(id): return "Something stands here"
		if id > 0 and e_type[id] == type and e_dir[id] == dir and e_opt[id] == opt: return "same"
		if type == Data.BELT and opt > 0 and not has_tech("belt2"): return "Not researched yet"
		if price(type, opt) > stock[Data.JEWEL_STEEL] + (price(e_type[id], e_opt[id]) if id > 0 else 0): return "Not enough jewel steel in the storehouse"
		return ""
	var ore := PackedInt32Array(); ore.resize(9)
	for j in s.y:
		for i in s.x:
			var c := (y + j) * W + x + i
			if occ[c] > 0: return "Something stands here"
			if ground[c] >= Data.WATER: return "Not on water or rock"
			ore[ground[c]] += 1
	if type == Data.RIG and ore[1] + ore[2] + ore[3] + ore[4] < 4: return "An ore rig needs a deposit under it"
	if type == Data.GROVE and ore[5] + ore[6] < 4: return "A harvester needs bamboo or lacquer trees"
	if (type == Data.WHEEL or type == Data.CHARGE) and not _at_water(x, y, s): return "Has to stand at the canal"
	if price(type, opt) > stock[Data.JEWEL_STEEL]: return "Not enough jewel steel in the storehouse"
	return ""

func _at_water(x: int, y: int, s: Vector2i) -> bool:
	var n := 0
	for i in s.x:
		if inside(x + i, y - 1) and ground[(y - 1) * W + x + i] == Data.WATER: n += 1
		if inside(x + i, y + s.y) and ground[(y + s.y) * W + x + i] == Data.WATER: n += 1
	for j in s.y:
		if inside(x - 1, y + j) and ground[(y + j) * W + x - 1] == Data.WATER: n += 1
		if inside(x + s.x, y + j) and ground[(y + j) * W + x + s.x] == Data.WATER: n += 1
	return n >= 2

func ore_at(type: int, x: int, y: int) -> int:             # what a rig or harvester would bring up here
	var ore := PackedInt32Array(); ore.resize(9)
	for j in 3:
		for i in 3:
			if inside(x + i, y + j): ore[ground[(y + j) * W + x + i]] += 1
	var best := 0
	for g in (range(1, 5) if type == Data.RIG else range(5, 7)):
		if ore[g] > 0 and (best == 0 or ore[g] > ore[best]): best = g
	return Data.GROUND_ITEM[best]

func _build(type: int, x: int, y: int, dir: int, opt: int, ch: Array) -> void:
	var old := occ[y * W + x]
	_stock(Data.JEWEL_STEEL, -price(type, opt))
	if type <= Data.TUNNEL_OUT and old > 0:                # a belt laid over a belt keeps what lies on it
		_stock(Data.JEWEL_STEEL, price(e_type[old], e_opt[old]))
		ch.append([-1, e_type[old], x, y, e_dir[old], e_opt[old]])
		e_type[old] = type; e_dir[old] = dir; e_opt[old] = opt; e_left[old] = 0
		for i in 4: e_in[old * 4 + i] = 0
		dirty = true
	else:
		if type == Data.RIG or type == Data.GROVE: opt = ore_at(type, x, y)
		elif type >= Data.KILN and type <= Data.HALL and opt > 0 and (not Data.RECIPES.has(opt) or Data.RECIPES[opt][0] != type or not has_tech(Data.RECIPES[opt][4])): opt = 0
		_place(type, x, y, dir, opt)
	ch.append([1, type, x, y, dir, opt])

func _place(type: int, x: int, y: int, dir: int, opt: int) -> int:
	var id := e_type.size()
	if unused.is_empty():
		e_type.append(0); e_x.append(0); e_y.append(0); e_dir.append(0); e_opt.append(0); e_left.append(0); e_hold.append(0); e_out.append(0); e_state.append(0); e_want.append(0)
		for i in 4: e_in.append(0)
	else:
		id = unused[unused.size() - 1]; unused.remove_at(unused.size() - 1)
	e_type[id] = type; e_x[id] = x; e_y[id] = y; e_dir[id] = dir; e_opt[id] = opt
	e_left[id] = 0; e_hold[id] = 0; e_out[id] = 0; e_state[id] = WAITS; e_want[id] = 0
	for i in 4: e_in[id * 4 + i] = 0
	var s := Data.size_of(type, dir)
	for j in s.y:
		for i in s.x: occ[(y + j) * W + x + i] = id
	dirty = true
	return id

func _remove(id: int, ch: Array) -> void:                  # the price comes back in full, what was inside goes to the storehouse
	var type := e_type[id]
	ch.append([-1, type, e_x[id], e_y[id], e_dir[id], e_opt[id]])
	_stock(Data.JEWEL_STEEL, price(type, e_opt[id]))
	_empty(id)
	var s := Data.size_of(type, e_dir[id])
	for j in s.y:
		for i in s.x: occ[(e_y[id] + j) * W + e_x[id] + i] = 0
	e_type[id] = 0; unused.append(id); dirty = true

func _empty(id: int) -> void:
	var type := e_type[id]
	if type == Data.ARM and e_hold[id] > 0: _stock(e_hold[id], 1)
	if type >= Data.RIG and type <= Data.HALL and e_opt[id] > 0:
		if e_out[id] > 0: _stock(e_opt[id], e_out[id])
		var ing: Array = Data.RECIPES[e_opt[id]][3]
		for i in range(0, ing.size(), 2):
			if e_in[id * 4 + i / 2] > 0: _stock(ing[i], e_in[id * 4 + i / 2])
	elif type == Data.REACTOR and e_in[id * 4] > 0: _stock(Data.CELL, e_in[id * 4])
	elif type == Data.ACADEMY:
		if e_in[id * 4] > 0: _stock(Data.IRON_SCROLL, e_in[id * 4])
		if e_in[id * 4 + 1] > 0: _stock(Data.CLOUD_SCROLL, e_in[id * 4 + 1])
	e_hold[id] = 0; e_out[id] = 0; e_left[id] = 0
	for i in 4: e_in[id * 4 + i] = 0

func _can_set(id: int, v: int) -> bool:
	var type := e_type[id]
	if type == Data.ARM: return v >= 0 and v < Data.ITEMS
	if type == Data.SPLITTER: return v == 0 or v == 1 or (v > 10 and v < 10 + Data.ITEMS)
	if type < Data.KILN or type > Data.HALL: return false
	return v == 0 or (Data.RECIPES.has(v) and Data.RECIPES[v][0] == type and has_tech(Data.RECIPES[v][4]))

func _set_opt(id: int, v: int) -> void:
	if e_type[id] != Data.SPLITTER: _empty(id)
	e_opt[id] = v; dirty = true

func entities_in(x0: int, y0: int, x1: int, y1: int) -> PackedInt32Array:
	var seen := {}
	for y in range(maxi(0, mini(y0, y1)), mini(H - 1, maxi(y0, y1)) + 1):
		for x in range(maxi(0, mini(x0, x1)), mini(W - 1, maxi(x0, x1)) + 1):
			var id := occ[y * W + x]
			if id > 0: seen[id] = true
	return PackedInt32Array(seen.keys())

func stock_cap() -> int:
	return 2000 if has_tech("shelves") else 500

func _stock(k: int, n: int) -> void:
	stock[k] += n
	if stock[k] < stock_cap(): store_mask |= 1 << k
	else: store_mask &= ~(1 << k)

func _dock_masks(p: int) -> void:
	var m := 0
	for g in Front.GOODS:
		if Front.ITEM_OF[g] > 0 and dock[p * Front.GOODS + g] < Front.CAP[g]: m |= 1 << Front.ITEM_OF[g]
	dock_mask[p] = m

# ---------- research ----------

func can_research(id: String) -> String:                   # "" = yes
	var i := Data.TECH_ORDER.find(id)
	var t: Array = Data.TECH[id]
	if done[i] == 1: return "Known"
	if not has_tech(t[4]): return "Needs: " + Data.TECH[t[4]][0]
	if stock[Data.SALVAGE] < t[3]: return "Needs %d war salvage" % t[3]
	return ""

func _research(id: String) -> bool:
	if not Data.TECH.has(id) or can_research(id) != "": return false
	var i := Data.TECH_ORDER.find(id)
	if Data.TECH[id][3] > 0:
		_stock(Data.SALVAGE, -Data.TECH[id][3]); used[Data.SALVAGE] += Data.TECH[id][3]; _learned(i)
	else:
		tech = i
		for a in mach.size():
			if e_type[mach[a]] == Data.ACADEMY: _want(a)
	return true

func _learned(i: int) -> void:
	done[i] = 1
	if tech == i: tech = -1
	dirty = true
	for k in range(1, Data.ITEMS): _stock(k, 0)
	events.append({"e": "learned", "id": Data.TECH_ORDER[i]})

# ---------- from tiles to pieces ----------

func _ahead(c: int, d: int) -> int:
	var x := c % W + Data.DX[d]
	var y := c / W + Data.DY[d]
	return y * W + x if inside(x, y) else -1

func _tunnel_end(c: int, d: int) -> int:                   # the matching end of a tunnel, at most 4 tiles under the ground
	for i in 5:
		c = _ahead(c, d)
		if c < 0: return -1
		var id := occ[c]
		if id > 0 and e_dir[id] == d:
			if e_type[id] == Data.TUNNEL_OUT: return c
			if e_type[id] == Data.TUNNEL_IN: return -1
	return -1

func compile() -> void:
	dirty = false
	belt_version += 1
	# 1. what lies on the belts now, per tile and side: distance to the end of the tile, item
	var carry := {}
	for p in pc:
		var n := pc_n[p]
		for s in 2:
			var l := p * 2 + s
			var at := 0
			for i in cnt[l]:
				var x := l * CAP + ((head[l] + i) & MASK)
				at += gap[x]
				var b := mini(n - 1, at / TILE)
				var key := _key(pc_cell[p * PIECE + n - 1 - b]) * 2 + s
				if not carry.has(key): carry[key] = []
				carry[key].append(at - b * TILE); carry[key].append(kind[x])
	# 2. which tile runs into which
	var into := PackedInt32Array(); into.resize(N); into.fill(-1)
	var from := PackedInt32Array(); from.resize(N); from.fill(-1)
	var tiles := PackedInt32Array()
	var splitters := PackedInt32Array()
	for id in range(1, e_type.size()):
		var type := e_type[id]
		if type < Data.BELT or type > Data.TUNNEL_OUT: continue
		if type == Data.SPLITTER: splitters.append(id); continue
		var c := e_y[id] * W + e_x[id]
		tiles.append(c)
		into[c] = _tunnel_end(c, e_dir[id]) if type == Data.TUNNEL_IN else _ahead(c, e_dir[id])
	tiles.sort()
	for c in tiles:
		if e_type[occ[c]] == Data.TUNNEL_IN and into[c] >= 0: from[into[c]] = c
	for c in tiles:
		var id := occ[c]
		var d := e_dir[id]
		if e_type[id] == Data.TUNNEL_OUT: continue
		var b := _ahead(c, (d + 2) & 3)
		if b >= 0 and is_belt(occ[b]) and e_dir[occ[b]] == d:
			if e_type[occ[b]] == Data.SPLITTER: continue
			if e_type[occ[b]] != Data.TUNNEL_IN: from[c] = b; continue
		if e_type[id] != Data.BELT or (b >= 0 and is_belt(occ[b]) and e_type[occ[b]] == Data.SPLITTER and e_dir[occ[b]] != (d + 2) & 3): continue
		var feeds := 0
		var feed := -1
		for q in [1, 3]:
			var f := _ahead(c, (d + q) & 3)
			if f >= 0 and is_belt(occ[f]) and e_type[occ[f]] != Data.SPLITTER and e_type[occ[f]] != Data.TUNNEL_IN and into[f] == c: feeds += 1; feed = f
		if feeds == 1: from[c] = feed
	_bent.resize(N); _bent.fill(-1)                        # belts that turn right beside a splitter: the side they are fed from
	for id in splitters:
		for q in 3:
			var d: int = (e_dir[id] + (0 if q == 0 else (3 if q == 1 else 1))) & 3
			var o := _ahead(e_y[id] * W + e_x[id], d)
			if o < 0 or occ[o] == 0 or e_type[occ[o]] != Data.BELT or ((e_dir[occ[o]] - d) & 1) == 0 or from[o] >= 0: continue
			var b := _ahead(o, (e_dir[occ[o]] + 2) & 3)
			if b >= 0 and is_belt(occ[b]) and e_type[occ[b]] == Data.SPLITTER and e_dir[occ[b]] != (e_dir[occ[o]] + 2) & 3: continue
			if _bent[o] < 0: _bent[o] = d
	# 3. cut into pieces: first from real starts, then the closed rings
	pc = 0; pc_n.clear(); pc_cell.clear(); pc_tier.clear()
	_where.resize(N); _where.fill(-1)
	for round_ in 2:
		for c in tiles:
			if _where[c] >= 0 or (round_ == 0 and from[c] >= 0): continue
			var at := c
			while at >= 0 and _where[at] < 0: at = _trace(at, into, from)
	# 4. lanes
	var lanes := pc * 2
	head.resize(lanes); head.fill(0); cnt.resize(lanes); cnt.fill(0); tail.resize(lanes); tail.fill(0); mov.resize(lanes); mov.fill(0)
	l_link.resize(lanes); l_link.fill(0); l_to.resize(lanes); l_to.fill(0); l_pos.resize(lanes); l_pos.fill(0); l_v.resize(lanes); l_v.fill(0)
	gap.resize(lanes * CAP); gap.fill(0); kind.resize(lanes * CAP); kind.fill(0)
	for p in pc:
		var n := pc_n[p]
		for s in 2:
			var l := p * 2 + s
			var at := 0
			var full := n * TILE
			for b in n:
				var key := _key(pc_cell[p * PIECE + n - 1 - b]) * 2 + s
				if not carry.has(key): continue
				var items: Array = carry[key]
				for i in range(0, items.size(), 2):
					var want: int = items[i] + b * TILE
					if cnt[l] > 0: want = maxi(want, at + SPACING)
					if want > full or cnt[l] >= CAP - 1: _stock(items[i + 1], 1); continue
					gap[l * CAP + cnt[l]] = want - at; kind[l * CAP + cnt[l]] = items[i + 1]; cnt[l] += 1; at = want
				carry.erase(key)
			tail[l] = full - at
			l_v[l] = maxi(1, 12 * (1 + pc_tier[p]) * tune_belt / 100)
	for key: int in carry:                                 # the tile is gone: its items go to the storehouse
		for i in range(1, carry[key].size(), 2): _stock(carry[key][i], 1)
	# 5. where each piece ends
	for id in splitters:
		var c := e_y[id] * W + e_x[id]
		for q in 3:                                        # ahead, left, right
			var d: int = (e_dir[id] + (0 if q == 0 else (3 if q == 1 else 1))) & 3
			var o := _ahead(c, d)
			e_in[id * 4 + q] = 1 + _where[o] / 16 if o >= 0 and occ[o] > 0 and _where[o] >= 0 and _where[o] % 16 == 0 and (e_dir[occ[o]] == d or _bent[o] == d) and e_type[occ[o]] != Data.TUNNEL_OUT else 0
	for p in pc:
		var last := pc_cell[p * PIECE + pc_n[p] - 1]
		var c := last & 0xFFFF
		var o := into[c]
		if o < 0 or not is_belt(occ[o]): continue
		var id := occ[o]
		var d := (last >> 18) & 3
		for s in 2:
			var l := p * 2 + s
			if e_type[id] == Data.SPLITTER:
				if e_dir[id] == d: l_link[l] = 3; l_to[l] = id
			elif from[o] == c:
				if _where[o] % 16 == 0: l_link[l] = 1; l_to[l] = _where[o] / 16 * 2 + s
			elif ((e_dir[id] - d) & 1) == 1:
				var t := _where[o] / 16
				l_link[l] = 2; l_to[l] = t * 2 + (0 if d == ((e_dir[id] + 1) & 3) else 1)
				l_pos[l] = (pc_n[t] - 1 - _where[o] % 16) * TILE + TILE / 2
	# 6. downstream first, so that a full belt moves as one
	order.clear()
	var seen := PackedByteArray(); seen.resize(pc)
	for p in pc:
		var chain := PackedInt32Array()
		var at := p
		while at >= 0 and seen[at] == 0:
			seen[at] = 1; chain.append(at)
			var link := l_link[at * 2]
			if link == 1 or link == 2: at = l_to[at * 2] / 2
			elif link == 3:
				var o := l_to[at * 2] * 4
				at = maxi(e_in[o], maxi(e_in[o + 1], e_in[o + 2])) - 1
			else: at = -1
		for i in range(chain.size() - 1, -1, -1): order.append(chain[i] * 2); order.append(chain[i] * 2 + 1)
	_lists()

static func _key(cell: int) -> int:                        # tiles under the ground are kept apart from the tile above and from a crossing tunnel
	return (cell & 0x3FFF) | (((cell >> 16) & 1) << 14 | 1 << 15 if cell & HIDDEN else 0)

func _trace(c: int, into: PackedInt32Array, from: PackedInt32Array) -> int:    # makes one piece, returns the tile where the next one starts
	var p := pc
	var n := 0
	var tier := -1
	pc += 1
	pc_cell.resize(pc * PIECE)
	var next := -1
	while true:
		var id := occ[c]
		var d := e_dir[id]
		var d_in := d
		if e_type[id] == Data.BELT:
			tier = e_opt[id]
			if from[c] >= 0: d_in = e_dir[occ[from[c]]]
			elif _bent[c] >= 0: d_in = _bent[c]
		_where[c] = p * 16 + n
		pc_cell[p * PIECE + n] = c | d_in << 16 | d << 18; n += 1
		next = into[c]
		if e_type[id] == Data.TUNNEL_IN and next >= 0:
			var u := _ahead(c, d)
			while u != next:
				pc_cell[p * PIECE + n] = u | d << 16 | d << 18 | HIDDEN; n += 1
				u = _ahead(u, d)
		if next < 0 or not is_belt(occ[next]) or e_type[occ[next]] == Data.SPLITTER or from[next] != c or _where[next] >= 0:
			next = -1; break
		var nid := occ[next]
		if e_type[nid] == Data.BELT and tier >= 0 and e_opt[nid] != tier: break
		if n >= PIECE or (e_type[nid] == Data.TUNNEL_IN and n > PIECE - 6): break
		c = next
	pc_n.append(n); pc_tier.append(tier if tier >= 0 else 0)
	return next

func _end(c: int, d: int, put_: bool) -> PackedInt32Array: # what an arm finds at a tile: kind, number, place on the lane
	var none := PackedInt32Array([TO_NONE, 0, 0])
	if c < 0 or occ[c] == 0: return none
	var id := occ[c]
	var type := e_type[id]
	if type == Data.BELT:
		var p := _where[c] / 16
		var side := 0 if ((e_dir[id] - d) & 3) == 1 or not put_ else 1            # an arm lays its items on the far lane
		return PackedInt32Array([TO_BELT, p * 2 + side, (pc_n[p] - 1 - _where[c] % 16) * TILE + TILE / 2])
	if type == Data.STORE: return PackedInt32Array([TO_STORE, 0, 0])
	if type == Data.DOCK: return PackedInt32Array([TO_DOCK, e_opt[id], 0]) if put_ else none
	if put_ and (type >= Data.KILN and type <= Data.HALL or type == Data.REACTOR or type == Data.ACADEMY): return PackedInt32Array([TO_MACHINE, id, 0])
	if not put_ and type >= Data.RIG and type <= Data.HALL: return PackedInt32Array([TO_MACHINE, id, 0])
	return none

func _lists() -> void:
	arm.clear(); a_sk.clear(); a_src.clear(); a_spos.clear(); a_dk.clear(); a_dst.clear(); a_dpos.clear()
	mach.clear(); m_prod.clear(); m_time.clear(); m_out.clear(); m_ing.clear(); m_need.clear(); m_kw.clear()
	rig.clear(); r_lane.clear(); r_pos.clear(); react.clear()
	wheels = 0
	for id in range(1, e_type.size()):
		var type := e_type[id]
		if type == Data.ARM:
			var c := e_y[id] * W + e_x[id]
			var d := e_dir[id]
			var s := _end(_ahead(c, (d + 2) & 3), d, false)
			var t := _end(_ahead(c, d), d, true)
			arm.append(id); a_sk.append(s[0]); a_src.append(s[1]); a_spos.append(s[2]); a_dk.append(t[0]); a_dst.append(t[1]); a_dpos.append(t[2])
		elif type == Data.WHEEL: wheels += 1
		elif type == Data.REACTOR: react.append(id); e_want[id] = 1 << Data.CELL if e_in[id * 4] < 10 else 0
		elif (type >= Data.RIG and type <= Data.HALL) or type == Data.ACADEMY:
			var i := mach.size()
			mach.append(id); m_kw.append(Data.BUILD[type][3])
			for q in 4: m_ing.append(0); m_need.append(0)
			var prod := e_opt[id] if type != Data.ACADEMY else 0
			m_prod.append(prod)
			if type == Data.ACADEMY:
				m_time.append(3 * 30 * 1000); m_out.append(0)
				m_ing[i * 4] = Data.IRON_SCROLL; m_ing[i * 4 + 1] = Data.CLOUD_SCROLL
			elif prod > 0:
				var r: Array = Data.RECIPES[prod]
				m_time.append(r[1] * 30 * 1000); m_out.append(r[2])
				for q in range(0, r[3].size(), 2): m_ing[i * 4 + q / 2] = r[3][q]; m_need[i * 4 + q / 2] = r[3][q + 1]
			else: m_time.append(0); m_out.append(0)
			_want(i)
			if type <= Data.GROVE:                         # rigs and harvesters lay what they find on the belt in front of them
				var c := _ahead(_ahead((e_y[id] + 1) * W + e_x[id] + 1, e_dir[id]), e_dir[id])
				var lane := -1
				var pos := 0
				if c >= 0 and occ[c] > 0 and e_type[occ[c]] == Data.BELT:
					lane = _where[c] / 16 * 2 + (1 if ((e_dir[occ[c]] - e_dir[id]) & 3) == 1 else 0)     # the near lane, so rigs on both sides fill both lanes
					pos = (pc_n[_where[c] / 16] - 1 - _where[c] % 16) * TILE + TILE / 2
				rig.append(id); r_lane.append(lane); r_pos.append(pos)

func _want(i: int) -> void:
	var id := mach[i]
	var m := 0
	if e_type[id] == Data.ACADEMY:
		if tech >= 0:
			var t: Array = Data.TECH[Data.TECH_ORDER[tech]]
			if t[1] > 0 and e_in[id * 4] < 6: m |= 1 << Data.IRON_SCROLL
			if t[2] > 0 and e_in[id * 4 + 1] < 6: m |= 1 << Data.CLOUD_SCROLL
	else:
		for q in 4:
			var need := m_need[i * 4 + q]
			if need > 0 and e_in[id * 4 + q] < need * 2 + 1: m |= 1 << m_ing[i * 4 + q]
	e_want[id] = m
	e_hold[id] = i

# ---------- one step ----------

func step() -> void:
	if front.lost >= 0 or won > 0: return
	if dirty: compile()
	if tick % 15 == 0: _power()
	_belts()
	_machines()
	_arms()
	tick += 1
	if tick % 30 == 0: _second()

func _power() -> void:
	supply = wheels * 240
	for id in react:
		if e_left[id] > 0: supply += 6000
	demand = 0
	for i in mach.size():
		if e_left[mach[i]] > 0: demand += m_kw[i]
	power = 1000 if demand <= supply else maxi(250 if supply > 0 else 0, supply * 1000 / demand)

func _push(l: int, k: int) -> void:
	var i := l * CAP + ((head[l] + cnt[l]) & MASK)
	gap[i] = tail[l]; kind[i] = k; tail[l] = 0; cnt[l] += 1

func _belts() -> void:
	for l in order:
		var n := cnt[l]
		if n == 0: continue
		var base := l * CAP
		var h := head[l]
		if gap[base + h] == 0:
			var link := l_link[l]
			if link > 0:
				var to := l_to[l]
				var gone := false
				if link == 1:
					if tail[to] >= SPACING: _push(to, kind[base + h]); gone = true
				elif link == 2: gone = _put(to, l_pos[l], kind[base + h])
				else: gone = _split(to, l & 1, kind[base + h])
				if gone:
					h = (head[l] + 1) & MASK; head[l] = h
					n = cnt[l] - 1; cnt[l] = n; mov[l] = 0
					if n == 0: continue
		var v := l_v[l]
		var k := mov[l]
		var moved := 0
		while v > 0 and k < n:
			var i := base + ((h + k) & MASK)
			var g := gap[i]
			var slack := g - SPACING if k > 0 else g
			if slack <= 0:
				k += 1
				continue
			if slack <= v:
				gap[i] = g - slack; v -= slack; moved += slack; k += 1
			else:
				gap[i] = g - v; moved += v; v = 0
		mov[l] = k
		tail[l] += moved

func _split(id: int, side: int, k: int) -> bool:           # 0 even, 1 straight on first, above 10: this item straight on, the rest to the sides
	var mode := e_opt[id]
	var o := id * 4
	var at := (k % 12) * 2                                 # whose turn it is, kept for each kind of goods, so that every branch gets its share of each
	var last := ((e_left[id] if k < 12 else e_in[o + 3]) >> at) & 3
	if mode == 0:
		for i in 3:
			var q := (last + 1 + i) % 3
			if _out(o, q, side, k): _turn(id, k, at, q); return true
		return false
	if mode == 1:
		if _out(o, 0, side, k): return true
	elif k == mode - 10: return _out(o, 0, side, k)
	var first := 1 + (last & 1)
	if _out(o, first, side, k) or _out(o, 3 - first, side, k): _turn(id, k, at, first & 1); return true
	return false

func _turn(id: int, k: int, at: int, q: int) -> void:
	if k < 12: e_left[id] = (e_left[id] & ~(3 << at)) | (q << at)
	else: e_in[id * 4 + 3] = (e_in[id * 4 + 3] & ~(3 << at)) | (q << at)

func _out(o: int, q: int, side: int, k: int) -> bool:
	var p := e_in[o + q]
	if p == 0: return false
	var l := (p - 1) * 2 + side
	if tail[l] < SPACING: return false
	_push(l, k)
	return true

func _take(l: int, p: int, want: int) -> int:              # an arm picks an item that lies on its tile
	var n := cnt[l]
	if n == 0: return 0
	var base := l * CAP
	var h := head[l]
	var at := 0
	for i in n:
		var x := base + ((h + i) & MASK)
		at += gap[x]
		if at < p - 120: continue
		if at > p + 120: return 0
		var k := kind[x]
		if ((want >> k) & 1) == 0: continue
		var g := gap[x]
		if i + 1 < n: gap[base + ((h + i + 1) & MASK)] += g
		else: tail[l] += g
		for j in range(i, n - 1):
			var a := base + ((h + j) & MASK)
			var b := base + ((h + j + 1) & MASK)
			gap[a] = gap[b]; kind[a] = kind[b]
		cnt[l] = n - 1
		if mov[l] > i: mov[l] = i
		return k
	return 0

func _put(l: int, p: int, k: int) -> bool:                 # lays an item down if there is room
	var base := l * CAP
	var h := head[l]
	var n := cnt[l]
	var at := 0
	var i := 0
	while i < n:
		var g := gap[base + ((h + i) & MASK)]
		if at + g > p: break
		at += g; i += 1
	var ahead := p - at
	if i > 0 and ahead < SPACING: return false
	if i < n:
		var x := base + ((h + i) & MASK)
		var behind := at + gap[x] - p
		if behind < SPACING: return false
		gap[x] = behind
	else:
		if tail[l] < ahead: return false
		tail[l] -= ahead
	for j in range(n, i, -1):
		var a := base + ((h + j) & MASK)
		var b := base + ((h + j - 1) & MASK)
		gap[a] = gap[b]; kind[a] = kind[b]
	var y := base + ((h + i) & MASK)
	gap[y] = ahead; kind[y] = k; cnt[l] = n + 1
	if mov[l] > i: mov[l] = i
	return true

func _machines() -> void:
	var rate := power * (125 if has_tech("benches") else 100) / 100
	for i in mach.size():
		var id := mach[i]
		var left := e_left[id]
		if left > 0:
			if rate == 0:
				e_state[id] = NO_POWER
				continue
			left -= rate
			if left > 0:
				e_left[id] = left; e_state[id] = WORKS
				continue
			e_left[id] = 0
			if m_out[i] > 0: e_out[id] += m_out[i]; made[m_prod[i]] += m_out[i]
			else: _studied()
		elif ((tick + i) & 3) != 0: continue
		_begin(i, id)
	for i in rig.size():
		if r_lane[i] >= 0 and e_out[rig[i]] > 0 and _put(r_lane[i], r_pos[i], e_opt[rig[i]]): e_out[rig[i]] -= 1
	for id in react:
		if e_left[id] > 0: e_left[id] -= 1; e_state[id] = WORKS
		if e_left[id] == 0:
			if e_in[id * 4] > 0:
				e_in[id * 4] -= 1; e_left[id] = 180; used[Data.CELL] += 1; e_want[id] = 1 << Data.CELL
			else: e_state[id] = WAITS

func _begin(i: int, id: int) -> void:
	if e_type[id] == Data.ACADEMY:
		if tech < 0: e_state[id] = NO_ORDER; return
		var t: Array = Data.TECH[Data.TECH_ORDER[tech]]
		if (t[1] > 0 and e_in[id * 4] < 1) or (t[2] > 0 and e_in[id * 4 + 1] < 1): e_state[id] = WAITS; return
		if t[1] > 0: e_in[id * 4] -= 1; used[Data.IRON_SCROLL] += 1
		if t[2] > 0: e_in[id * 4 + 1] -= 1; used[Data.CLOUD_SCROLL] += 1
		e_left[id] = m_time[i]; e_state[id] = WORKS; _want(i)
		return
	if m_prod[i] == 0: e_state[id] = NO_ORDER; return
	if e_out[id] >= m_out[i] * 3: e_state[id] = JAMMED; return
	var o := i * 4
	for q in 4:
		if e_in[id * 4 + q] < m_need[o + q]: e_state[id] = WAITS; return
	for q in 4:
		var need := m_need[o + q]
		if need > 0: e_in[id * 4 + q] -= need; used[m_ing[o + q]] += need
	e_left[id] = m_time[i]; e_state[id] = WORKS
	if m_need[o] > 0: _want(i)

func _studied() -> void:
	if tech < 0: return
	tech_n[tech] += 1
	var t: Array = Data.TECH[Data.TECH_ORDER[tech]]
	if tech_n[tech] >= maxi(t[1], t[2]): _learned(tech)

func _arms() -> void:
	var swing := 8 if has_tech("arms") else 15
	for i in arm.size():
		var id := arm[i]
		var left := e_left[id]
		if left > 1:
			e_left[id] = left - 1
			continue
		var hold := e_hold[id]
		if hold != 0:
			if _drop(i, hold): e_hold[id] = 0; e_left[id] = swing; e_state[id] = WORKS
			else: e_left[id] = 1; e_state[id] = JAMMED
			continue
		if left == 1: e_left[id] = 0
		if ((tick + i) & 3) != 0: continue
		var want := 0
		match a_dk[i]:
			TO_BELT: want = -1
			TO_MACHINE: want = e_want[a_dst[i]]
			TO_STORE: want = store_mask
			TO_DOCK: want = dock_mask[a_dst[i]]
		if e_opt[id] > 0: want &= 1 << e_opt[id]
		if want == 0:
			e_state[id] = JAMMED if a_dk[i] != TO_NONE else NO_ORDER
			continue
		var k := 0
		match a_sk[i]:
			TO_BELT:
				k = _take(a_src[i], a_spos[i], want)
				if k == 0: k = _take(a_src[i] ^ 1, a_spos[i], want)
			TO_MACHINE:
				var m := a_src[i]
				if e_out[m] > 0 and ((want >> e_opt[m]) & 1) == 1: e_out[m] -= 1; k = e_opt[m]
			TO_STORE:
				if a_dk[i] != TO_STORE and (a_dk[i] != TO_BELT or e_opt[id] > 0):
					for q in range(1, Data.ITEMS):
						if ((want >> q) & 1) == 1 and stock[q] > 0:
							k = q; _stock(q, -1); break
		if k > 0: e_hold[id] = k; e_left[id] = swing; e_state[id] = WORKS
		else: e_state[id] = WAITS

func _drop(i: int, k: int) -> bool:
	match a_dk[i]:
		TO_BELT: return _put(a_dst[i], a_dpos[i], k)
		TO_STORE:
			if ((store_mask >> k) & 1) == 0: return false
			_stock(k, 1)
			return true
		TO_DOCK:
			var p := a_dst[i]
			var g := Front.ITEM_OF.find(k)
			if g < 0: _stock(k, 1); return true
			if ((dock_mask[p] >> k) & 1) == 0: return false
			dock[p * Front.GOODS + g] += 1
			if dock[p * Front.GOODS + g] >= Front.CAP[g]: dock_mask[p] &= ~(1 << k)
			return true
		TO_MACHINE:
			var id := a_dst[i]
			if e_type[id] == Data.REACTOR:
				if k != Data.CELL: _stock(k, 1); return true
				e_in[id * 4] += 1
				if e_in[id * 4] >= 10: e_want[id] = 0
				return true
			var m := e_hold[id]
			for q in 4:
				if m_ing[m * 4 + q] == k:
					if e_in[id * 4 + q] >= maxi(m_need[m * 4 + q], 3) * 3 + 2: return false
					e_in[id * 4 + q] += 1; _want(m)
					return true
			_stock(k, 1)                                   # the order of the machine has changed: the piece goes to the storehouse
			return true
	return false

# ---------- once a second: wagons, the war, letters ----------

func _second() -> void:
	if tick % 300 == 0:
		var o := (hist_n % HIST) * Data.ITEMS
		for k in Data.ITEMS: hist_made[o + k] = made[k]; hist_used[o + k] = used[k]
		hist_n += 1
	wagon_t -= 30
	if wagon_t <= 0: wagon_t += tune_wagon * 30; _depart()
	for p in 3:
		if way_left[p] > 0:
			way_left[p] -= 30
			if way_left[p] == 0: _arrive(p)
		elif back_left[p] > 0:
			back_left[p] -= 30
			if back_left[p] == 0 and back[p] > 0:
				_stock(Data.SALVAGE, back[p]); made[Data.SALVAGE] += back[p]; events.append({"e": "salvage", "p": p, "n": back[p]}); back[p] = 0
	var before := PackedInt32Array([0, 0, 0])
	for p in 3: before[p] = Front.castles(front.st[p * Front.SIZE])
	for g in ghosts: front.pass_second(g.st, 0, g.p, false)
	front.second()
	_letters()
	for p in 3:
		var after := Front.castles(front.st[p * Front.SIZE])
		if after != before[p]: events.append({"e": "castle", "p": p, "up": after > before[p], "n": after})
		if front.t % 720 == 420 and front.t >= 2520:       # scouts: five minutes before the enemy changes what he sends
			var a := PackedInt32Array([0, 0, 0])
			var same := true
			for k in 3:
				a[k] = front.mix_at(p, front.t + 300, k)
				if a[k] != front.mix_at(p, front.t, k): same = false
			if not same: events.append({"e": "scout", "p": p, "mix": a})
	if front.lost >= 0: events.append({"e": "lost", "p": front.where})
	elif won == 0 and front.fallen() >= 2: won = tick; events.append({"e": "won"})

func _depart() -> void:
	convoys += 1
	var any := false
	for p in 3:
		if way_left[p] > 0: continue
		var sum := 0
		for g in Front.GOODS:
			var n := mini(dock[p * Front.GOODS + g], front.room(p, g))
			way[p * Front.GOODS + g] = n; dock[p * Front.GOODS + g] -= n; sum += n
			if n > 0: used[Front.ITEM_OF[g]] += n
		_dock_masks(p)
		if sum > 0: way_left[p] = TRAVEL; any = true
	events.append({"e": "convoy", "any": any})

func _arrive(p: int) -> void:
	var o := p * Front.GOODS
	var slice := front.st.slice(p * Front.SIZE, (p + 1) * Front.SIZE)
	for g in ghosts:                                       # later convoys reach the other wars too
		if g.p == p and g.all:
			g.n += 1
			for i in Front.GOODS: g.load[i] += way[o + i]
		elif g.p == p:
			for i in Front.GOODS: g.st[Front.S + i] = mini(Front.CAP[i] * Front.K, g.st[Front.S + i] + way[o + i] * Front.K)
	ghosts.append({"p": p, "st": slice, "age": 0, "load": way.slice(o, o + Front.GOODS), "line": slice[0], "n": 1, "all": false})
	var quiet := true
	for g in ghosts: quiet = quiet and not (g.p == p and g.all)
	if quiet: ghosts.append({"p": p, "st": slice.duplicate(), "age": 0, "load": way.slice(o, o + Front.GOODS), "line": slice[0], "n": 1, "all": true})
	for i in Front.GOODS:
		if way[o + i] > 0: front.deliver(p, i, way[o + i])
		way[o + i] = 0
	var s := front.salvage / Front.K - salvage_taken
	salvage_taken += s; back[p] += s; back_left[p] = BACK
	events.append({"e": "arrived", "p": p})

func _letters() -> void:                                   # at most one letter a second: the convoy that changed most
	var best := {}
	for i in range(ghosts.size() - 1, -1, -1):
		var g := ghosts[i]
		g.age += 1
		var real := front.st[g.p * Front.SIZE]
		var ghost: int = g.st[0]
		var held := Front.castles(real) - Front.castles(ghost)
		var saved: bool = held > 0 and Front.castles(ghost) < Front.castles(g.line)   # a castle that would be lost now
		var diff := (real - ghost) / Front.K
		if g.all:
			if g.age < QUIET or diff < 30: continue
		elif g.age < PATIENCE and not saved and (g.age < LETTER or (diff < 30 and held <= 0)): continue
		if diff >= 30 or held > 0:
			var l := {"t": front.t, "p": g.p, "diff": diff, "held": held, "saved": saved, "load": g.load, "good": _main_good(g.p, g.load), "after": g.age, "lost": ghost <= 0, "n": g.n, "all": g.all}
			if best.is_empty() or l.held * 10000 + l.diff > best.held * 10000 + best.diff: best = l
		ghosts.remove_at(i)
	if not best.is_empty():
		for i in range(ghosts.size() - 1, -1, -1):
			if ghosts[i].all and ghosts[i].p == best.p: ghosts.remove_at(i)            # this pass has written, the quiet time begins again
		letters.append(best); events.append({"e": "letter", "l": best})

func _main_good(p: int, load_: PackedInt32Array) -> int:   # which of the goods did most against this enemy
	var best := 0
	var most := -1
	for g in Front.GOODS:
		if load_[g] == 0: continue
		var score := load_[g] * 100
		if g < 3:
			score = 0
			for k in 3: score += load_[g] * front.mix_at(p, front.t, k) * Front.POINTS[g * 3 + k] / 100
		elif g == Front.LANTERN: score = load_[g] * front.mix_at(p, front.t, 2) * 240
		if score > most: most = score; best = g
	return best

# ---------- saving, comparing ----------

func save() -> PackedByteArray:
	var d := {"format": FORMAT, "front": {"t": front.t, "lost": front.lost, "where": front.where, "salvage": front.salvage, "strength": front.strength, "plan": front.plan, "st": front.st, "spent": front.spent},
		"ghosts": ghosts, "letters": letters, "undo": undo_list, "redo": redo_list, "log": log_}
	for n in STATE: d[n] = get(n)
	var raw := var_to_bytes(d)
	var out := "VALLEY1 ".to_ascii_buffer()                # mark, length, checksum, packed content
	var packed := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	var sum := HashingContext.new(); sum.start(HashingContext.HASH_MD5); sum.update(packed)
	out.resize(12); out.encode_u32(8, raw.size())
	out.append_array(sum.finish()); out.append_array(packed)
	return out

func load_from(bytes: PackedByteArray) -> String:          # "" = fine
	if bytes.size() < 32 or bytes.slice(0, 8).get_string_from_ascii() != "VALLEY1 " or bytes.decode_u32(8) > 1 << 27: return "This is not a save of this game"
	var packed := bytes.slice(28)
	var sum := HashingContext.new(); sum.start(HashingContext.HASH_MD5); sum.update(packed)
	if sum.finish() != bytes.slice(12, 28): return "The save is damaged"
	var d: Variant = bytes_to_var(packed.decompress(bytes.decode_u32(8), FileAccess.COMPRESSION_DEFLATE))
	if not d is Dictionary or not d.has("format"): return "The save is damaged"
	if d.format != FORMAT and d.format != 1: return "This save comes from another version"
	for n in STATE:
		if not d.has(n): return "The save is damaged"
	for n in STATE: set(n, d[n])
	for n: String in d.front: front.set(n, d.front[n])
	ghosts.assign(d.ghosts); letters.assign(d.letters); undo_list = d.undo; redo_list = d.redo; log_ = d.log
	if d.format == 1: log_ = [[0, {"op": "old"}]]         # played under older rules: the valley goes on, but its orders no longer lead to it
	events.clear(); belt_version += 1
	return ""

func state_hash() -> int:
	var h := 0x811c9dc5
	var arrays: Array = [PackedInt64Array([front.t, front.lost, front.where, front.salvage, front.strength]), front.plan, front.st, front.spent]
	for n in STATE:
		var v: Variant = get(n)
		arrays.append(PackedInt64Array([int(v)]) if v is int or v is bool else v)
	for g in ghosts: arrays.append(PackedInt64Array([g.p, g.age, g.line, g.n, int(g.all)])); arrays.append(g.st); arrays.append(g.load)
	for a: Variant in arrays:
		for v: int in a:
			h = (((h ^ v ^ (v >> 32)) & 0xFFFFFFFF) * 16777619) & 0xFFFFFFFF
			h ^= h >> 13
	return h

func check() -> String:                                    # the rules of a lane and of the stock; "" = sound
	for l in pc * 2:
		var s := tail[l]
		if tail[l] < 0: return "lane %d: free space %d" % [l, tail[l]]
		for i in cnt[l]:
			var g := gap[l * CAP + ((head[l] + i) & MASK)]
			s += g
			if i > 0 and g < SPACING: return "lane %d item %d: gap %d" % [l, i, g]
		if s != pc_n[l / 2] * TILE: return "lane %d: length %d of %d" % [l, s, pc_n[l / 2] * TILE]
	for k in Data.ITEMS:
		if stock[k] < 0: return "stock of %s is negative" % Data.ITEM_ID[k]
	return ""

func count_all() -> PackedInt64Array:                      # every piece in the valley by kind, to prove that none appears or vanishes
	var c := PackedInt64Array(); c.resize(Data.ITEMS)
	for k in Data.ITEMS: c[k] = stock[k]
	for l in pc * 2:
		for i in cnt[l]: c[kind[l * CAP + ((head[l] + i) & MASK)]] += 1
	for id in range(1, e_type.size()):
		var type := e_type[id]
		if type == Data.ARM: c[e_hold[id]] += 1
		elif type >= Data.RIG and type <= Data.HALL and e_opt[id] > 0:
			c[e_opt[id]] += e_out[id]
			var ing: Array = Data.RECIPES[e_opt[id]][3]
			for i in range(0, ing.size(), 2): c[ing[i]] += e_in[id * 4 + i / 2]
		elif type == Data.REACTOR: c[Data.CELL] += e_in[id * 4]
		elif type == Data.ACADEMY: c[Data.IRON_SCROLL] += e_in[id * 4]; c[Data.CLOUD_SCROLL] += e_in[id * 4 + 1]
		if type > 0: c[Data.JEWEL_STEEL] += price(type, e_opt[id])                  # what the building cost
	for p in 3:
		for g in Front.GOODS:
			if Front.ITEM_OF[g] > 0: c[Front.ITEM_OF[g]] += dock[p * Front.GOODS + g]
	return c
