# One valley for several players. Wraps the rules of the valley (sim.gd), which know nothing about players.
# Orders come in through input(), in the same order for everybody; one call of tick() is one tick of the match.
# The factory belongs to all. Added here: who changed what last, undo of one's own steps only, the speed all have asked for,
# and an enemy who grows faster against more hands. Every order is checked: a bad one is refused and never breaks anything.
extends RefCounted
const Data := preload("res://rules/data.gd")
const Front := preload("res://rules/front.gd")
const Rng := preload("res://rules/rng.gd")
const Sim := preload("res://rules/sim.gd")
const Plan := preload("res://rules/plan.gd")

const W := Sim.W
const H := Sim.H
const N := Sim.N
const MORE := 25                                           # percent that the enemy grows faster for every player after the first
const MOST := 240                                          # buildings in one order, a larger one comes in parts
const UNDO := 200                                          # steps back, for each player
const PACES: Array[int] = [1, 2, 4]
const STARTS: Array[String] = ["new", "30", "60"]
const FOES: Array[int] = [70, 100, 130, 160]
# what is hashed and kept besides the valley itself
const STATE: Array[String] = ["foe", "by", "at", "wish", "here", "part", "tech_by", "tech_at", "trail"]

var sim: Sim
var seats := 0
var start := "new"
var foe := 100                                             # strength of the enemy as chosen, before MORE
var by := PackedInt32Array()                               # per building: the player who changed it last, -1 = it was there
var at := PackedInt32Array()                               # and the step at which that was
var undo: Array = []                                       # per player: list of steps, as in sim.gd
var redo: Array = []
var wish := PackedInt32Array()                             # per player: the speed asked for
var here := PackedInt32Array()                             # per player: 1 = plays, 0 = has left or lost the connection
var part := PackedInt32Array()                             # per player: 1 = the last order can go on with another part
var tech_by := -1                                          # who chose the study, and when
var tech_at := -1
var trail := 0                                             # one number for everything the orders have changed so far, undo lists included
# only for the picture: neither hashed nor used by a rule
var spot := PackedInt32Array()                             # per player: building in hand * N + tile where he works, -1 = not known
var did: Array[PackedInt32Array] = []                      # per player: built, removed, studies

func _init(st: Dictionary = {}) -> void:                   # the start of a match: seed, options, players
	var o := options(st.get("options"))
	start = o.start; foe = o.foe
	var players: Variant = st.get("players")
	var all: Array = players if players is Array else []
	seats = maxi(1, all.size())
	sim = Plan.make(start, 100, o.land)
	sim.log_ = []; sim.undo_list = []; sim.redo_list = []  # a match has no replay code, and its steps back are kept per player
	var seed_: Variant = st.get("seed")
	_war(seed_ if seed_ is int else 1)
	for i in seats:
		undo.append([]); redo.append([]); wish.append(1); part.append(0); spot.append(-1); did.append(PackedInt32Array([0, 0, 0]))
		here.append(0 if i < all.size() and all[i] is Dictionary and all[i].get("bot") != null else 1)
	by.resize(sim.e_type.size()); by.fill(-1); at.resize(by.size()); at.fill(-1)
	_strength()

static func options(given: Variant) -> Dictionary:         # what the leader chose, or the usual where that makes no sense
	var d: Dictionary = given if given is Dictionary else {}
	var o := {"start": "new", "foe": 100, "land": 1}
	if STARTS.has(str(d.get("start"))): o.start = str(d.start)
	for f in FOES:
		if str(d.get("foe")) == str(f): o.foe = f
	if str(d.get("land")) == "2" and o.start == "new": o.land = 2
	return o

func _war(seed_: int) -> void:                             # every match has another enemy: what he sends from the next change on
	var r := seed_ & 0xFFFFFFFF
	for i in sim.front.plan.size():
		r = Rng.next(r)
		if i % 60 > sim.front.t / (12 * Front.MIN): sim.front.plan[i] = Rng.value(r) % 5

func _strength() -> void:
	sim.front.strength = foe * (100 + MORE * (maxi(1, present()) - 1)) / 100

func present() -> int: return here.count(1)

func pace() -> int:                                        # as fast as the slowest wish of all who are there
	var p := 4 if present() > 0 else 1
	for i in seats:
		if here[i] == 1: p = mini(p, wish[i])
	return p

func over() -> bool: return sim.front.lost >= 0 or sim.won > 0

func tick() -> void:
	for i in pace(): sim.step()

# ---------- orders ----------

static func _int(v: Variant, lo: int, hi: int) -> bool: return v is int and v >= lo and v <= hi

# {ok, n, why, who}: n = how many things changed. why = the reason if something was refused; it holds %s for the name of `who` if another player was faster
func input(slot: int, d: Variant) -> Dictionary:
	var r := {"ok": false, "n": 0, "why": "", "who": -1}
	if slot < 0 or slot >= seats: return r
	if d is int:                                           # where this player works
		if d >= 0 and d < N * Data.TYPES: spot[slot] = d; r.ok = true
		return r
	if not d is Dictionary or not d.get("op") is String: return r
	var seen: int = mini(d.t, sim.tick) if _int(d.get("t"), 0, 1 << 40) else sim.tick     # the step this player saw when he gave the order
	var goes_on := part[slot] == 1
	part[slot] = 0
	match d.op:
		"pace":
			if d.get("v") is int and PACES.has(d.v): r.ok = true; r.n = int(wish[slot] != d.v); wish[slot] = d.v
			return r
		"leave": return _away(slot, r)
		"gone":                                            # the others say so when a connection stays lost
			if _int(d.get("s"), 0, seats - 1) and d.s != slot: _away(d.s, r)
			return r
		"here":
			if here[slot] == 0: here[slot] = 1; wish[slot] = 1; _strength(); r.n = 1
			r.ok = true
			return r
	if over(): return r
	match d.op:
		"build": _build(slot, d, seen, goes_on, r)
		"remove": _remove(slot, d, seen, r)
		"set": _choose(slot, d, seen, r)
		"turn": _turn(slot, d, seen, r)
		"undo": _step_back(slot, undo[slot], redo[slot], true, r)
		"redo": _step_back(slot, redo[slot], undo[slot], false, r)
		"research": _research(slot, d, seen, r)
	return r                                               # belts are joined again once, before the next step

func _away(slot: int, r: Dictionary) -> Dictionary:
	r.ok = true; r.n = here[slot]
	here[slot] = 0; wish[slot] = 1; _strength()
	return r

func _own(slot: int, x: int, y: int) -> void:              # what stands here is now the work of this player
	var id := sim.occ[y * W + x]
	if id >= by.size(): by.resize(id + 1); at.resize(id + 1)
	by[id] = slot; at[id] = sim.tick

func _faster(id: int, slot: int, seen: int) -> bool:       # somebody else changed this building, and this player could not see it yet
	return id > 0 and by[id] >= 0 and by[id] != slot and at[id] >= seen

func _keep(slot: int, ch: Array, goes_on := false) -> void:       # a step for the way back
	if ch.is_empty(): return
	trail = hash([trail, slot, ch])
	redo[slot].clear()
	if goes_on and not undo[slot].is_empty(): undo[slot][-1].append_array(ch)
	else: undo[slot].append(ch)
	if undo[slot].size() > UNDO: undo[slot].pop_front()

static func _fits(type: int, opt: int) -> bool:            # what a building may be set to when it is put down
	if type == Data.BELT: return opt <= 1
	if type == Data.SPLITTER: return opt <= 1 or (opt > 10 and opt < 10 + Data.ITEMS)
	return opt < Data.ITEMS if type >= Data.ARM and type <= Data.HALL else opt == 0

func _build(slot: int, d: Dictionary, seen: int, goes_on: bool, r: Dictionary) -> void:
	var l: Variant = d.get("l")
	if not l is Array or l.is_empty() or l.size() % 5 != 0 or l.size() > MOST * 5: return
	for i in range(0, l.size(), 5):
		if not _int(l[i], 1, Data.TYPES - 1) or not _int(l[i + 1], -W, 2 * W) or not _int(l[i + 2], -H, 2 * H) or not _int(l[i + 3], 0, 3) or not _int(l[i + 4], 0, 99) or not _fits(l[i], l[i + 4]): return
	var ch: Array = []
	for i in range(0, l.size(), 5):
		var who := _was_faster(l[i], l[i + 1], l[i + 2], l[i + 3], slot, seen)
		if who >= 0: r.why = "%s has just built here"; r.who = who; continue
		var why := sim.can_build(l[i], l[i + 1], l[i + 2], l[i + 3], l[i + 4])
		if why == "": sim._build(l[i], l[i + 1], l[i + 2], l[i + 3], l[i + 4], ch); _own(slot, l[i + 1], l[i + 2]); r.n += 1
		elif why != "same" and r.who < 0: r.why = why
	_keep(slot, ch, goes_on and d.get("m") is int and d.m == 1)
	part[slot] = int(r.n > 0 or (goes_on and d.get("m") is int))
	r.ok = r.n > 0 or r.why == ""
	did[slot][0] += r.n

func _was_faster(type: int, x: int, y: int, dir: int, slot: int, seen: int) -> int:       # who has just built where this should stand, -1 = nobody
	var s := Data.size_of(type, dir)
	for j in s.y:
		for i in s.x:
			if not sim.inside(x + i, y + j): continue
			var id := sim.occ[(y + j) * W + x + i]
			if _faster(id, slot, seen): return by[id]
	return -1

func _remove(slot: int, d: Dictionary, seen: int, r: Dictionary) -> void:
	var a: Variant = d.get("r")
	if not a is Array or a.size() != 4: return
	for v: Variant in a:
		if not _int(v, -W, 2 * W): return
	var ch: Array = []
	for id in sim.entities_in(a[0], a[1], a[2], a[3]):
		if sim.e_type[id] == Data.STORE or sim.e_type[id] == Data.DOCK: continue
		if _faster(id, slot, seen): r.why = "%s has just built here"; r.who = by[id]; continue
		sim._remove(id, ch); r.n += 1
	_keep(slot, ch)
	r.ok = r.n > 0 or r.why == ""
	did[slot][1] += r.n

func _choose(slot: int, d: Dictionary, seen: int, r: Dictionary) -> void:
	if not _int(d.get("x"), 0, W - 1) or not _int(d.get("y"), 0, H - 1) or not _int(d.get("v"), 0, 99): return
	var id := sim.occ[d.y * W + d.x]
	if id == 0: r.why = "It is no longer there"; return
	if _faster(id, slot, seen): r.why = "%s has just changed this"; r.who = by[id]; return
	if not sim._can_set(id, d.v): r.why = "This cannot be chosen here"; return
	r.ok = true
	if sim.e_opt[id] == d.v: return
	var ch: Array = [[0, d.x, d.y, sim.e_opt[id], d.v]]
	sim._set_opt(id, d.v); _own(slot, d.x, d.y); r.n = 1
	_keep(slot, ch)

func _turn(slot: int, d: Dictionary, seen: int, r: Dictionary) -> void:      # a quarter to the right, one step for the way back
	if not _int(d.get("x"), 0, W - 1) or not _int(d.get("y"), 0, H - 1): return
	var id := sim.occ[d.y * W + d.x]
	if id == 0 or sim.e_type[id] > Data.GROVE: return
	if _faster(id, slot, seen): r.why = "%s has just changed this"; r.who = by[id]; return
	var c: Array = [sim.e_type[id], sim.e_x[id], sim.e_y[id], (sim.e_dir[id] + 1) & 3, sim.e_opt[id]]
	var ch: Array = []
	if not sim.is_belt(id): sim._remove(id, ch)            # the same ground and the same price: it always fits again
	r.why = sim.can_build(c[0], c[1], c[2], c[3], c[4])
	if r.why == "": sim._build(c[0], c[1], c[2], c[3], c[4], ch); _own(slot, c[1], c[2]); r.n = 1; r.ok = true
	_keep(slot, ch)

func _research(slot: int, d: Dictionary, seen: int, r: Dictionary) -> void:
	if not d.get("id") is String or not Data.TECH.has(d.id): return
	var study: bool = Data.TECH[d.id][3] == 0              # else it is bought with salvage, at once
	if study and tech_by >= 0 and tech_by != slot and tech_at >= seen: r.why = "%s has just chosen a study"; r.who = tech_by; return
	r.why = sim.can_research(d.id)
	if r.why != "" or Data.TECH_ORDER.find(d.id) == sim.tech: return
	sim._research(d.id)
	if study: tech_by = slot; tech_at = sim.tick
	trail = hash([trail, slot, d.id])
	r.ok = true; r.n = 1
	did[slot][2] += 1

# One step of this player back or forward. Only what is still as he left it is touched: nothing that others have changed since, nothing they have built there.
func _step_back(slot: int, from: Array, to: Array, back: bool, r: Dictionary) -> void:
	if from.is_empty(): r.why = "Nothing to undo" if back else "Nothing to redo"; return
	var ch: Array = from.pop_back()
	var now: Array = []                                    # what really changes
	var left := 0
	for i in ch.size():
		var c: Array = ch[ch.size() - 1 - i] if back else ch[i]
		if c[0] == 0:                                      # a setting
			var id := sim.occ[c[2] * W + c[1]]
			var old: int = c[4] if back else c[3]
			var v: int = c[3] if back else c[4]
			if id > 0 and by[id] == slot and sim.e_opt[id] == old and sim._can_set(id, v): sim._set_opt(id, v); _own(slot, c[1], c[2]); now.append([0, c[1], c[2], old, v])
			else: left += 1
		elif (c[0] == 1) == back:                          # away with it
			var id := sim.occ[c[3] * W + c[2]]
			if id > 0 and by[id] == slot and sim.e_type[id] == c[1] and sim.e_x[id] == c[2] and sim.e_y[id] == c[3] and sim.e_dir[id] == c[4] and sim.e_opt[id] == c[5]: sim._remove(id, now)
			else: left += 1
		elif sim.occ[c[3] * W + c[2]] == 0 and sim.can_build(c[1], c[2], c[3], c[4], c[5]) == "":      # there again, on free ground only
			sim._build(c[1], c[2], c[3], c[4], c[5], now); _own(slot, c[2], c[3])
		else: left += 1
	r.n = now.size(); r.ok = r.n > 0
	if left > 0: r.why = "%d of %d parts no longer fit and stay as they are" % [left, ch.size()] if r.n > 0 else "This step no longer fits, it was left out"
	if r.n > 0: to.append(ch)
	trail = hash([trail, slot, back, now])

# ---------- comparing ----------

func check_sum() -> String:                                # equal on all devices as long as they play the same match
	var f := sim.front
	var l: Array = [f.t, f.lost, f.where, f.salvage, f.strength, f.plan, f.st, f.spent]
	for n in Sim.STATE: l.append(sim.get(n))
	for g in sim.ghosts: l.append_array([g.p, g.age, g.line, g.n, int(g.all), g.st, g.load])
	for n in STATE: l.append(get(n))
	return "%x" % hash(l)
