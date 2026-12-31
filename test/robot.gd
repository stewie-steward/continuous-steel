# A player that plays by itself, for tests of a match. The robots build the factory of rules/plan.gd together, one stroke each in turn, and
# in between do what people do: look around, lay belts and take them back, set and turn machines, get in each other's way, ask for another speed.
# It only sees the valley and gives orders like anybody else: think() returns the next order or null.
extends RefCounted
const Data := preload("res://rules/data.gd")
const Rng := preload("res://rules/rng.gd")
const Sim := preload("res://rules/sim.gd")
const Coop := preload("res://rules/coop.gd")
const Route := preload("res://rules/route.gd")
const Plan := preload("res://rules/plan.gd")

var slot := 0
var pause := 45                                            # steps of thinking between two orders
var busy := true                                           # false: only the plan, nothing in between
var plan: Array = []
var done := 0                                              # strokes that are in the valley: every robot counts the same, from what comes back
var _r := 1
var _wait := 60
var _asked := -1000                                        # the step at which this robot gave its last stroke
var _where := 60 * Sim.W + 20
var _again := 0

static var spoil := -1                                     # --mp-spoil=<step>: the second robot changes its own valley once, to test that everybody comes together again

func _init(slot_: int, start: String) -> void:
	slot = slot_; _r = slot * 7919 + 17
	if spoil < 0:
		spoil = 0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--mp-spoil="): spoil = int(a.get_slice("=", 1))
	if start == "new":                                     # the first half of the plan, steel before the second charge works: nobody gives presents here
		plan = Plan.wheels(20, 4) + Plan.COPPER + Plan.LENSES + Plan.ARROWS_1 + Plan.TRUNK + Plan.ARROWS_1B.slice(0, 4)
		plan += [Plan.ARROWS_2[0], Plan.ARROWS_2[1]] + Plan.ARROWS_2.slice(2, 7) + Plan.STEEL + Plan.wheels(28, 2) + Plan.ARROWS_1B.slice(4) + Plan.wheels(32, 3) + Plan.LENSES_2 + Plan.wheels(38, 4) + Plan.ARROWS_2.slice(7) + Plan.wheels(46, 2) + Plan.KITS
	if start != "60": plan += Plan.wheels(72, 4, 67) + Plan.COPPER_E + Plan.LENSES_E + Plan.wheels(80, 4, 67) + Plan.ARROWS_E + Plan.TRUNK_E + Plan.wheels(88, 2, 67) + Plan.PLATES + Plan.DOCKS_2 + Plan.BREAKERS + Plan.wheels(92, 3, 67)

func _any(n: int) -> int:
	_r = Rng.next(_r)
	return (Rng.value(_r) >> 3) % n

func seen(_from: int, d: Variant) -> void:                 # every order of the match, in its place
	if d is Dictionary and d.get("k") is int: done = maxi(done, d.k + 1)

func think(c: Coop) -> Variant:                            # once a step
	if spoil > 0 and slot == 1 and c.sim.tick >= spoil: spoil = 0; c.sim.stock[0] += 7
	_wait -= 1
	if _wait > 0 or c.over(): return null
	var s := c.sim
	if done < plan.size() and done % c.seats == slot and s.tick - _asked > 60:
		var o: Variant = _stroke(s)
		if o != null: _wait = pause; _asked = s.tick; return o
	_wait = pause / 2 + _any(pause)
	return _idle(c) if busy else null

func _stroke(s: Sim) -> Variant:
	var a: Array = plan[done]
	var l: Array = a if a[0] > 0 else Route.belt(s, a[1], a[2], a[3], a[4], a[5] == 1, 1, 0)
	var cost := 0
	for i in range(0, l.size(), 5): cost += s.price(l[i], l[i + 4])
	if cost > s.stock[Data.JEWEL_STEEL]: return null
	if l.size() > 0: _where = l[2] * Sim.W + l[1]
	return {"op": "build", "l": Array(l), "t": s.tick, "k": done}

func _idle(c: Coop) -> Variant:                            # south of the canal, where the plan needs no room
	var s := c.sim
	var zone := slot if _any(4) > 0 else _any(c.seats)     # now and then at the neighbour's
	var x := 2 + zone * 16 + _any(14)
	var y := 60 + _any(17)
	_where = y * Sim.W + x
	match _any(12):
		0, 1, 2, 3, 4: return _where
		5, 6:
			_again += 1
			var l: Array = []
			var d := _any(4)
			for i in 3 + _any(9): l.append_array([Data.BELT, x + Data.DX[d] * i, y + Data.DY[d] * i, d, 0])
			return {"op": "build", "l": l, "t": s.tick}
		7: return {"op": "undo"} if _again > 0 else null
		8: return {"op": "redo"} if _any(2) == 0 else {"op": "remove", "r": [x, y, x + 4, y + 3], "t": s.tick}
		9: return {"op": "build", "l": [Data.KILN, x, y, 0, Data.CHARCOAL], "t": s.tick} if s.stock[Data.JEWEL_STEEL] > 250 else null
		10:
			var id := s.occ[_where]
			if id == 0: return null
			return {"op": "set", "x": x, "y": y, "v": [Data.CHARCOAL, Data.LACQUER][_any(2)], "t": s.tick} if s.e_type[id] == Data.KILN else {"op": "turn", "x": x, "y": y, "t": s.tick}
	if _any(6) == 0: return {"op": "pace", "v": [1, 2, 2, 4][_any(4)]}
	return {"op": "research", "id": Data.TECH_ORDER[_any(Data.TECH_ORDER.size())], "t": s.tick} if _any(8) == 0 else _where
