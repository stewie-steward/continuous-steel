# Tests of the shared valley (rules/coop.gd), part of test/run.gd.
extends RefCounted
const Data := preload("res://rules/data.gd")
const Front := preload("res://rules/front.gd")
const Rng := preload("res://rules/rng.gd")
const Sim := preload("res://rules/sim.gd")
const Coop := preload("res://rules/coop.gd")

var t: Object                                              # test/run.gd: say(), line_(), totals(), differ()

func room(players: int, options := {}, seed_ := 7) -> Coop:       # a match as the play hub describes it
	var l: Array = []
	for i in players: l.append({"slot": i, "name": "P%d" % i, "team": 0, "pick": {}, "bot": null})
	return Coop.new({"seed": seed_, "options": options, "players": l})

func run(c: Coop, ticks: int) -> void:
	for i in ticks: c.tick()

func all() -> void:
	start()
	taking_turns()
	steps_back()
	first_counts()
	speed()
	nonsense()
	wild()

func start() -> void:
	var a := room(3, {"start": "30", "foe": "130", "land": "2"})
	var b := room(3, {"start": 5, "foe": "7000", "land": ["2"]})
	var c := room(2, {"land": "2"})
	t.say(a.sim.tick == 54000 and a.sim.seed_ == 1 and a.foe == 130 and b.sim.tick == 0 and b.sim.seed_ == 1 and b.foe == 100 and c.sim.seed_ == 2 and Coop.new({}).seats == 1, "options of the leader, nonsense becomes the usual valley")
	var strength: Array = []
	for n in [1, 2, 3, 4]: strength.append(room(n).sim.front.strength)
	t.say(strength == [100, 100 + Coop.MORE, 100 + 2 * Coop.MORE, 100 + 3 * Coop.MORE] and a.sim.front.strength == 130 * (100 + 2 * Coop.MORE) / 100, "the enemy grows faster against more players %s" % str(strength))
	var same := room(2, {}, 7).sim.front.plan == room(2, {}, 7).sim.front.plan
	t.say(same and room(2, {}, 7).sim.front.plan != room(2, {}, 8).sim.front.plan and a.sim.front.plan.slice(0, 3) == Sim.new(1).front.plan.slice(0, 3), "another match, another enemy; what is past stays")
	t.say(a.sim.log_.is_empty() and a.sim.undo_list.is_empty() and a.check_sum() == room(3, {"start": "30", "foe": "130"}).check_sum(), "the same start gives the same sum (%s)" % a.check_sum())

func taking_turns() -> void:                               # one factory: everybody builds, sets and removes everything
	var c := room(2)
	var steel := c.sim.stock[Data.JEWEL_STEEL]
	var r := c.input(0, {"op": "build", "l": [Data.TATARA, 40, 40, 0, Data.COPPER_BAR] + t.line_(40, 45, 6, 1), "t": 0})
	run(c, 3)
	var s := c.input(1, {"op": "set", "x": 41, "y": 41, "v": Data.JEWEL_STEEL, "t": c.sim.tick})
	run(c, 3)
	var u := c.input(1, {"op": "turn", "x": 42, "y": 45, "t": c.sim.tick})
	run(c, 3)
	t.say(r.n == 7 and s.n == 1 and u.n == 1 and c.sim.e_dir[c.sim.occ[45 * 128 + 42]] == 2 and c.sim.e_opt[c.sim.occ[41 * 128 + 41]] == Data.JEWEL_STEEL, "one builds, the other sets and turns it")
	var x := c.input(0, {"op": "remove", "r": [38, 38, 50, 48], "t": c.sim.tick})
	run(c, 3)
	t.say(x.n == 7 and c.sim.stock[Data.JEWEL_STEEL] == steel and c.sim.check() == "", "and the first one takes it all away again, everything is paid back")

func steps_back() -> void:
	var c := room(2)
	c.input(0, {"op": "build", "l": t.line_(40, 40, 5, 1)})
	c.input(1, {"op": "build", "l": t.line_(40, 44, 5, 1)})
	run(c, 3)
	t.say(c.input(0, {"op": "undo"}).n == 5 and c.sim.occ[40 * 128 + 40] == 0 and c.sim.occ[44 * 128 + 40] > 0, "undo takes back my own step, not the last one of all")
	t.say(c.input(0, {"op": "undo"}).n == 0 and c.input(0, {"op": "redo"}).n == 5 and c.sim.occ[40 * 128 + 40] > 0, "and forward again")
	run(c, 3)
	c.input(1, {"op": "build", "l": [Data.BELT, 42, 40, 2, 0], "t": c.sim.tick})                # Ben turns one tile of Anna's belt
	c.input(1, {"op": "remove", "r": [44, 40, 44, 40], "t": c.sim.tick})
	c.input(1, {"op": "build", "l": [Data.BELT, 44, 40, 1, 0], "t": c.sim.tick})                # and lays another anew, the same as before
	run(c, 3)
	var r := c.input(0, {"op": "undo"})
	t.say(r.n == 3 and r.why.begins_with("2 of 5") and c.sim.e_dir[c.sim.occ[40 * 128 + 42]] == 2 and c.sim.occ[40 * 128 + 44] > 0, "what somebody else has changed since stays (%s)" % r.why)
	c = room(2)
	c.input(0, {"op": "build", "l": [Data.TATARA, 40, 40, 0, Data.COPPER_BAR]}); run(c, 3)
	c.input(0, {"op": "set", "x": 40, "y": 40, "v": Data.JEWEL_STEEL, "t": c.sim.tick}); run(c, 3)
	c.input(1, {"op": "set", "x": 40, "y": 40, "v": Data.COPPER_BAR, "t": c.sim.tick}); run(c, 3)
	r = c.input(0, {"op": "undo"})
	var q := c.input(0, {"op": "undo"})
	t.say(r.n == 0 and r.why != "" and q.n == 0 and c.sim.e_type[c.sim.occ[40 * 128 + 40]] == Data.TATARA, "nor is a furnace taken away that another player has set since")
	c = room(2)
	c.input(0, {"op": "build", "l": [Data.TATARA, 40, 40, 0, Data.COPPER_BAR]}); run(c, 3)
	c.input(0, {"op": "remove", "r": [40, 40, 40, 40], "t": c.sim.tick}); run(c, 3)
	c.input(1, {"op": "build", "l": [Data.KILN, 41, 41, 0, 0], "t": c.sim.tick}); run(c, 3)
	r = c.input(0, {"op": "undo"})
	t.say(r.n == 0 and c.sim.e_type[c.sim.occ[41 * 128 + 41]] == Data.KILN, "nothing comes back where another player has built since")
	c = room(2)                                            # a large copy comes in parts and is one step
	c.input(0, {"op": "build", "l": t.line_(20, 40, 30, 1)}); c.input(0, {"op": "build", "l": t.line_(20, 41, 30, 1), "m": 1}); c.input(0, {"op": "build", "l": t.line_(20, 42, 30, 1), "m": 1})
	c.input(0, {"op": "build", "l": t.line_(20, 43, 30, 1)})
	var steps: int = c.undo[0].size()
	c.input(0, {"op": "undo"})
	t.say(steps == 2 and c.input(0, {"op": "undo"}).n == 90 and c.sim.occ.count(0) == Sim.N - 54, "an order in three parts is one step back")

func first_counts() -> void:                               # two at the same moment: the first input counts, the second player hears who was faster
	var c := room(3)
	var now := c.sim.tick
	var a := c.input(2, {"op": "build", "l": [Data.BELT, 40, 40, 1, 0], "t": now})
	var b := c.input(1, {"op": "build", "l": [Data.BELT, 40, 40, 2, 0], "t": now})
	run(c, 3)
	var late := c.input(1, {"op": "build", "l": [Data.BELT, 40, 40, 2, 0], "t": now})           # sent before the other belt was to be seen
	var gone := c.input(0, {"op": "remove", "r": [30, 30, 50, 50], "t": now})
	var knows := c.input(1, {"op": "build", "l": [Data.BELT, 40, 40, 2, 0], "t": c.sim.tick})
	t.say(a.n == 1 and b.n == 0 and b.who == 2 and late.n == 0 and gone.n == 0 and gone.who == 2 and knows.n == 1, "an order does not touch what its sender could not see yet (%s)" % (b.why % "Cleo"))
	run(c, 3)
	now = c.sim.tick
	a = c.input(0, {"op": "research", "id": "titanium", "t": now}); b = c.input(1, {"op": "research", "id": "circuits", "t": now})
	run(c, 3)
	var other := c.input(1, {"op": "research", "id": "circuits", "t": c.sim.tick})
	t.say(a.ok and not b.ok and b.who == 0 and other.ok and c.sim.tech == Data.TECH_ORDER.find("circuits"), "the first study counts, a later choice may change it")
	c.sim._stock(Data.SALVAGE, 100); now = c.sim.tick
	a = c.input(0, {"op": "research", "id": "arms", "t": now}); b = c.input(2, {"op": "research", "id": "arms", "t": now})
	t.say(a.ok and not b.ok and c.sim.stock[Data.SALVAGE] == 40, "salvage pays for quick arms once, not twice")

func speed() -> void:
	var c := room(3)
	var p := [c.pace()]
	c.input(0, {"op": "pace", "v": 4}); c.input(1, {"op": "pace", "v": 2}); p.append(c.pace())
	c.input(2, {"op": "pace", "v": 4}); p.append(c.pace())
	var before := c.sim.tick
	run(c, 30); p.append(c.sim.tick - before)
	c.input(1, {"op": "pace", "v": 4}); p.append(c.pace())
	c.input(0, {"op": "pace", "v": 1}); p.append(c.pace())
	c.input(0, {"op": "pace", "v": 3}); c.input(0, {"op": "pace", "v": "4"}); p.append(c.pace())
	t.say(p == [1, 1, 2, 60, 4, 1, 1], "faster only if all have asked for it, back when one takes it back %s" % str(p))
	c.input(1, {"op": "gone", "s": 0})
	var alone := [c.pace(), c.present(), c.sim.front.strength]
	c.input(0, {"op": "gone", "s": 0})                     # nobody is away by his own word, that would be "leave"
	c.input(0, {"op": "here"})
	t.say(alone == [4, 2, 100 + Coop.MORE] and c.pace() == 1 and c.sim.front.strength == 100 + 2 * Coop.MORE, "who has lost the connection does not count, until he is back")
	c.input(0, {"op": "leave"}); c.input(1, {"op": "leave"})
	t.say(c.present() == 1 and c.sim.front.strength == 100 and c.pace() == 4 and c.input(2, {"op": "build", "l": [Data.BELT, 40, 40, 1, 0]}).n == 1, "the last one plays on alone against the usual enemy")

func nonsense() -> void:                                   # whatever comes in: refused, and nothing has changed
	var c := room(2)
	run(c, 30)
	var before := c.sim.state_hash()
	var l: Array = [null, true, "undo", 1.5, -1, 1 << 40, [], [1, 2], {}, {"op": 7}, {"op": "gift", "stock": {10: 999}, "tech": ["reactor"]}, {"op": "tune", "k": "strength", "v": 0}, {"op": "old"}, {"op": "Build"},
		{"op": "pace"}, {"op": "pace", "v": [4]}, {"op": "gone"}, {"op": "gone", "s": 9}, {"op": "gone", "s": -1}, {"op": "gone", "s": "1"},
		{"op": "research"}, {"op": "research", "id": 3}, {"op": "research", "id": "magic"}, {"op": "research", "id": "rocket"}, {"op": "research", "id": "arms"},
		{"op": "set"}, {"op": "set", "x": 1, "y": 1}, {"op": "set", "x": -5, "y": 900, "v": 1}, {"op": "set", "x": 63, "y": 25, "v": 3}, {"op": "set", "x": 63.5, "y": 25, "v": "3"},
		{"op": "turn"}, {"op": "turn", "x": 63, "y": 25}, {"op": "turn", "x": 500, "y": 25}, {"op": "remove"}, {"op": "remove", "r": 5}, {"op": "remove", "r": [1, 2, 3]}, {"op": "remove", "r": [1, 2, 3, "4"]}, {"op": "remove", "r": [0, 0, 1 << 50, 0]}, {"op": "remove", "r": [62, 24, 64, 26]}, {"op": "undo"}, {"op": "redo"}, {"op": "redo", "t": "x"},
		{"op": "build"}, {"op": "build", "l": {}}, {"op": "build", "l": []}, {"op": "build", "l": [1, 40, 40, 1]}, {"op": "build", "l": [1, 40, 40, 1, null]}, {"op": "build", "l": [1, 40, 40, 1, -100]}, {"op": "build", "l": [1, 40, 40, 1, 50]}, {"op": "build", "l": [1, 40, 40, 4, 0]}, {"op": "build", "l": [1, 40, 40, -1, 0]},
		{"op": "build", "l": [0, 40, 40, 1, 0]}, {"op": "build", "l": [99, 40, 40, 1, 0]}, {"op": "build", "l": [Data.STORE, 40, 40, 0, 0]}, {"op": "build", "l": [Data.DOCK, 40, 40, 0, 0]}, {"op": "build", "l": [Data.REACTOR, 40, 40, 0, 0]}, {"op": "build", "l": [Data.TUNNEL_IN, 40, 40, 1, 1]}, {"op": "build", "l": [Data.SPLITTER, 40, 40, 1, 7]}, {"op": "build", "l": [Data.BELT, -1, 40, 1, 0, Data.BELT, 127, 79, 1, 0]}, {"op": "build", "l": [Data.BELT, 1 << 40, 40, 1, 0]},
		{"op": "build", "l": t.line_(20, 40, Coop.MOST + 1, 1)}, {"op": "build", "l": [Data.RIG, 40, 40, 1, 0]}, {"op": "build", "l": [Data.CHARGE, 40, 40, 0, 0]}]
	var wrong := ""
	for i in l.size():
		for slot in [0, 1]:
			var r: Variant = c.input(slot, l[i])
			if not r is Dictionary or r.n != 0 or c.sim.state_hash() != before: wrong += " %s" % str(l[i]); break
	for slot in [-1, 2, 99]:
		if c.input(slot, {"op": "build", "l": [Data.BELT, 40, 40, 1, 0]}).n != 0: wrong += " slot %d" % slot
	t.say(wrong == "" and c.present() == 2, "%d bad orders change nothing%s" % [l.size() * 2 + 3, wrong])

func order(c: Coop, v: PackedInt32Array) -> Dictionary:    # something a player could do at x, y; v: eight random numbers
	var s := c.sim
	var x := 20 + v[1] % 40
	var y := 34 + v[2] % 22
	var seen := maxi(0, s.tick - v[7] % 90)
	match v[0] % 14:
		0, 1, 2, 3: return {"op": "build", "l": t.line_(x, y, 2 + v[3] % 12, v[4] % 4), "t": seen}
		4: return {"op": "build", "l": [[Data.KILN, Data.TATARA, Data.WORKSHOP, Data.HALL, Data.GROVE, Data.RIG, Data.CHARGE, Data.WHEEL][v[3] % 8], x, y, v[4] % 4, 0], "t": seen}
		5: return {"op": "build", "l": [Data.ARM, x, y, v[3] % 4, 0, Data.SPLITTER, x + 1, y, v[4] % 4, 0], "t": seen}
		6: return {"op": "build", "l": [Data.TUNNEL_IN, x, y, v[3] % 4, 0, Data.TUNNEL_OUT, x + Data.DX[v[3] % 4] * (1 + v[4] % 5), y + Data.DY[v[3] % 4] * (1 + v[4] % 5), v[3] % 4, 0], "t": seen}
		7: return {"op": "remove", "r": [x, y, x + v[3] % 6, y + v[4] % 6], "t": seen}
		8, 9: return {"op": "undo"}
		10: return {"op": "redo"}
		11: return {"op": "turn", "x": x, "y": y, "t": seen}
		12:
			var id := s.occ[y * 128 + x]
			var list := Data.products_of(s.e_type[id]) if id > 0 else ([] as Array[int])
			return {"op": "set", "x": x, "y": y, "v": list[v[3] % list.size()] if list.size() > 0 else v[3] % 24, "t": seen}
	return {"op": "research", "id": Data.TECH_ORDER[v[3] % Data.TECH_ORDER.size()], "t": seen}

func wild() -> void:                                       # four players at once, much back and forth: no piece lost, and the log leads to the same valley
	var lost := ""
	var log_: Array = []                                   # [tick of the match, slot, order], as the server keeps it
	var sums: Array = []
	var marks: Array = []
	var c := room(4, {"start": "30"}, 99)
	var before: PackedInt64Array = t.totals(c.sim)
	var r := 5
	var ticks := 0
	var done := 0
	var blocked := 0
	for i in 900:
		var v := PackedInt32Array()
		for k in 9: r = Rng.next(r); v.append(Rng.value(r) >> 1)
		var o: Variant = order(c, v)
		if i % 97 == 0: o = {"op": ["pace", "leave", "here", "gone"][v[3] % 4], "v": 2, "s": v[4] % 4}
		if i % 5 == 0: o = v[1] % Sim.N
		log_.append([ticks, v[8] % 4, o])
		var a := c.input(v[8] % 4, o)
		done += int(a.n > 0); blocked += int(a.who >= 0)
		if i % 3 == 0:
			for k in v[6] % 24: c.tick(); ticks += 1
		if i % 100 == 99:
			c.tick(); ticks += 1                           # belts are joined at the next step
			sums.append(c.check_sum()); marks.append(ticks)
			var d: String = c.sim.check() + t.differ(before, t.totals(c.sim))
			if d != "" and lost == "": lost = " order %d: %s" % [i, d]
	t.say(lost == "" and done > 300 and blocked > 5, "900 orders of four players (%d done, %d met a faster player): no piece lost or invented%s" % [done, blocked, lost])
	var b := room(4, {"start": "30"}, 99)
	var n := 0
	var again: Array = []
	for i in ticks:
		while n < log_.size() and log_[n][0] == i: b.input(log_[n][1], log_[n][2]); n += 1
		b.tick()
		if marks.has(i + 1): again.append(b.check_sum())
	t.say(again == sums and b.sim.state_hash() == c.sim.state_hash(), "the log of the match leads to the same valley (%d sums, %s)" % [sums.size(), c.check_sum()])
