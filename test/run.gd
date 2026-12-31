# Rule tests. godot --headless --path . --script res://test/run.gd [-- name]
extends SceneTree
const Data := preload("res://rules/data.gd")
const Front := preload("res://rules/front.gd")
const Rng := preload("res://rules/rng.gd")
const Sim := preload("res://rules/sim.gd")
const Plan := preload("res://rules/plan.gd")
const Coop := preload("res://test/coop.gd")

var bad := 0
func say(ok: bool, text: String) -> void:
	if not ok: bad += 1
	print(("ok    " if ok else "FAIL  ") + text)

func _init() -> void:
	var ref: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://test/front_reference.json"))
	tree(ref)
	front(ref)
	belts()
	corners()
	bends()
	study()
	starts()
	crossing()
	arms()
	chain()
	wild()
	saving()
	letters()
	var c := Coop.new(); c.t = self; c.all()
	print("%d failed" % bad if bad else "all rule tests passed")
	quit(1 if bad else 0)

func tree(ref: Dictionary) -> void:
	var wrong := ""
	for k: int in Data.RECIPES:
		var r: Array = Data.RECIPES[k]
		var id := Data.ITEM_ID[k]
		if not ref.recipes.has(id): continue
		var j: Dictionary = ref.recipes[id]
		var kind: String = ["rig", "grove", "kiln", "tatara", "workshop", "charge", "hall"][r[0] - Data.RIG]
		if j.machine != kind or int(j.time) != r[1] or int(j.out) != r[2] or j["in"].size() * 2 != r[3].size(): wrong += " " + id
		for i in range(0, r[3].size(), 2):
			if int(j["in"].get(Data.ITEM_ID[r[3][i]], -1)) != r[3][i + 1]: wrong += " " + id + "/" + Data.ITEM_ID[r[3][i]]
	say(wrong == "", "recipes are those of check/tree.json" + wrong)

func front(ref: Dictionary) -> void:
	for war: Dictionary in ref.wars:
		var f := Front.new(int(war.seed))
		var n := 0
		var wrong := ""
		for m in int(war.minutes):
			while n < war.loads.size() and int(war.loads[n][0]) == m:
				f.deliver(int(war.loads[n][1]), int(war.loads[n][2]), int(war.loads[n][3])); n += 1
			for k in 60: f.second()
			var want: Array = war.state[m]
			var have := PackedInt64Array([f.lost, f.salvage]); have.append_array(f.st)
			for i in want.size():
				if int(want[i]) != have[i]:
					wrong = " minute %d value %d: %d instead of %d" % [m, i, have[i], int(want[i])]; break
			if wrong != "": break
		say(wrong == "", "war %d, %d minutes, %d deliveries: every minute equal to check/front.js%s" % [int(war.seed), int(war.minutes), war.loads.size(), wrong])

# ---------- the valley ----------

func run(s: Sim, steps: int) -> void:
	for i in steps: s.step()

func line_(x0: int, y0: int, n: int, d: int, tier := 0) -> Array:
	var l: Array = []
	for i in n: l.append_array([Data.BELT, x0 + Data.DX[d] * i, y0 + Data.DY[d] * i, d, tier])
	return l

func at(s: Sim, x: int, y: int) -> int:                   # left lane of the piece that holds this tile
	for p in s.pc:
		for i in s.pc_n[p]:
			if s.pc_cell[p * 12 + i] & 0x3FFF == y * 128 + x and s.pc_cell[p * 12 + i] & Sim.HIDDEN == 0: return p * 2
	return -1

func lane_items(s: Sim) -> int:
	var n := 0
	for l in s.pc * 2: n += s.cnt[l]
	return n

func totals(s: Sim) -> PackedInt64Array:                   # pieces now, less what was made, plus what was used: never changes
	var c := s.count_all()
	for k in Data.ITEMS: c[k] += s.used[k] - s.made[k]
	return c

func differ(a: PackedInt64Array, b: PackedInt64Array) -> String:
	var t := ""
	for k in range(1, Data.ITEMS):
		if a[k] != b[k]: t += " %s %d -> %d" % [Data.ITEM_ID[k], a[k], b[k]]
	return t

func belts() -> void:
	var s := Sim.new(1)
	s.act({"op": "build", "l": line_(40, 40, 30, 1)})
	run(s, 1)
	say(s.pc == 3 and s.check() == "", "30 tiles become 3 pieces of belt")
	s._put(0, 11 * 240 + 120, Data.IRON_SAND)
	var t := 0
	while s.cnt[4] == 0 or s.gap[4 * 64 + s.head[4]] > 0:
		s.step(); t += 1
		if t > 2000: break
	say(absi(t - (30 * 240 - 120) / 12) <= 3, "an item needs %d steps for 29.5 tiles (590 expected)" % t)
	s = Sim.new(1)
	s.act({"op": "build", "l": line_(40, 40, 24, 1)})
	var put := 0
	for i in 3600:
		if s._put(0, 11 * 240 + 120, Data.IRON_SAND): put += 1
		s.step()
	say(s.check() == "" and s.cnt[0] + s.cnt[2] == put and s.cnt[2] == 49, "a blocked lane fills to four items a tile (%d on 12 tiles, one on the edge)" % s.cnt[2])
	# a full belt that ends in the storehouse through arms keeps flowing at 12 items a second at most
	var ring: Array = line_(40, 40, 6, 1) + line_(46, 40, 6, 2) + line_(46, 46, 6, 3) + line_(40, 46, 6, 0)
	s = Sim.new(1)
	s.act({"op": "build", "l": ring})
	for i in 200: s._put(0, 200, Data.COPPER_ORE); s.step()
	var n := lane_items(s)
	run(s, 3000)
	say(s.pc == 2 and lane_items(s) == n and n > 20 and s.check() == "", "a closed ring keeps its %d items turning" % n)

func bends() -> void:                                      # a belt that turns right beside a splitter is fed like any other
	var s := Sim.new(1)
	s.act({"op": "build", "l": line_(40, 40, 4, 1) + [Data.SPLITTER, 44, 40, 1, 0] + line_(45, 40, 4, 1) + line_(44, 39, 4, 1) + line_(44, 41, 4, 2)})
	for i in 600:
		s._put(s._where[40 * Sim.W + 40] / 16 * 2, 130, Data.QUARTZ); s.step()
	var ends := PackedInt32Array()
	for c in [[45, 40], [45, 39], [44, 43]]: ends.append(s.cnt[s._where[c[1] * Sim.W + c[0]] / 16 * 2] + s.cnt[s._where[c[1] * Sim.W + c[0]] / 16 * 2 + 1])
	say(ends[0] > 3 and ends[1] > 3 and ends[2] > 3 and s.check() == "", "a splitter also feeds a belt that turns right beside it %s" % str(ends))

func starts() -> void:                                     # the kept valleys are what their plan builds, and their code replays them
	for kind in ["30", "60"]:
		var a := Plan.fresh(kind)
		var b := Plan.make(kind)
		say(a.state_hash() == b.state_hash() and a.front.lost < 0, "start %s is what the plan builds (%d)" % [kind, a.state_hash()])
		if kind == "30": say(Plan.replay(Plan.code(b, kind)).state_hash() == b.state_hash(), "its replay code leads to the same valley")

func study() -> void:                                      # an academy with scrolls learns, salvage buys
	var s := Sim.new(1)
	s.act({"op": "gift", "stock": {Data.JEWEL_STEEL: 100, Data.IRON_SCROLL: 60, Data.SALVAGE: 100}, "tech": []})
	s.act({"op": "build", "l": line_(40, 38, 8, 2) + [Data.WHEEL, 30, 59, 0, 0, Data.ACADEMY, 42, 40, 0, 0, Data.ARM, 41, 42, 1, 0]})
	say(not s.act({"op": "research", "id": "rocket"}).ok, "rockets cannot be studied before circuits")
	s.act({"op": "research", "id": "titanium"})
	for i in 60 * 1800:
		if i % 40 == 0 and s.stock[Data.IRON_SCROLL] > 0 and s._put(s._where[39 * Sim.W + 40] / 16 * 2, 7 * 240, Data.IRON_SCROLL): s.stock[Data.IRON_SCROLL] -= 1
		s.step()
		if s.has_tech("titanium"): break
	say(s.has_tech("titanium"), "the academy learns black titanium in %d s" % (s.tick / 30))
	s.act({"op": "research", "id": "arms"})
	say(s.has_tech("arms") and s.stock[Data.SALVAGE] == 40, "salvage buys quick arms at once")

func corners() -> void:
	var s := Sim.new(1)
	var before := totals(s)
	s.act({"op": "build", "l": line_(40, 40, 8, 1) + line_(48, 40, 8, 2)})
	run(s, 1)
	say(s.pc == 2 and s.l_link[0] == 1, "a corner is one belt, not a side feed")
	s.act({"op": "build", "l": line_(48, 36, 4, 2)})        # now something comes from behind: the corner becomes a side feed
	run(s, 1)
	var side := false
	for l in s.pc * 2: side = side or s.l_link[l] == 2
	say(side, "with a belt from behind the corner becomes a side feed")
	for i in 600:
		for l in s.pc * 2: s._put(l, 130, Data.QUARTZ); before[Data.QUARTZ] += 0
		s.step()
	say(s.check() == "", "side feeds keep the distances")
	var n := lane_items(s) + s.stock[Data.QUARTZ]
	for i in 40:                                           # turning belts under the items must not lose any
		s.act({"op": "build", "l": [Data.BELT, 48, 40 + i % 5, i % 4, 0]}); run(s, 7)
	say(lane_items(s) + s.stock[Data.QUARTZ] == n and s.check() == "", "40 turned belts lose none of %d items" % n)
	s.act({"op": "remove", "r": [30, 30, 60, 55]})
	say(lane_items(s) == 0 and s.stock[Data.QUARTZ] == n, "removing puts all items into the storehouse")

func crossing() -> void:
	var s := Sim.new(1)
	s.act({"op": "build", "l": line_(40, 40, 5, 1) + [Data.TUNNEL_IN, 45, 40, 1, 0, Data.TUNNEL_OUT, 48, 40, 1, 0] + line_(49, 40, 5, 1) + line_(46, 36, 9, 2)})
	var from := at(s, 40, 40)
	for i in 900: s._put(from, 700, Data.COPPER_ORE); s.step()
	var there := s.cnt[at(s, 53, 40)]
	say(there == 9 and s.check() == "", "a tunnel carries items under a crossing belt (%d arrived, the last two tiles are full)" % there)
	s = Sim.new(1)
	s.act({"op": "build", "l": line_(40, 40, 5, 1) + [Data.SPLITTER, 45, 40, 1, 0] + line_(46, 40, 5, 1) + line_(45, 39, 5, 0) + line_(45, 41, 5, 2)})
	from = at(s, 40, 40)
	for i in 900: s._put(from, 700, Data.COPPER_ORE); s.step()
	var out: Array = [s.cnt[at(s, 46, 40)], s.cnt[at(s, 45, 39)], s.cnt[at(s, 45, 41)]]
	say( out.min() > 10 and s.check() == "", "a splitter feeds all three belts %s" % str(out))
	s = Sim.new(1)                                         # goods that come in turn: every branch gets its share of each kind
	s.act({"op": "build", "l": line_(40, 40, 5, 1) + [Data.SPLITTER, 45, 40, 1, 0] + line_(46, 40, 2, 1) + line_(45, 39, 2, 0) + line_(45, 41, 2, 2)})
	from = at(s, 40, 40)
	var got := {}
	var turn := 0
	for i in 6000:
		if s._put(from, 700, [Data.ARROWS, Data.KIT, Data.LENS][turn % 3]): turn += 1
		s.step()
		for q in 3:
			var l := at(s, [46, 45, 45][q], [40, 39, 41][q])
			var k := s._take(l, 60, -1)
			if k > 0: got[q * 100 + k] = got.get(q * 100 + k, 0) + 1
	var shares: Array = []
	for q in 3:
		for k in [Data.ARROWS, Data.KIT, Data.LENS]: shares.append(got.get(q * 100 + k, 0))
	say(shares.min() > 20 and shares.max() - shares.min() <= 3 and s.check() == "", "goods in turn: each branch gets the same of each kind %s" % str(shares))
	s = Sim.new(1)
	s.act({"op": "build", "l": line_(40, 40, 5, 1) + [Data.SPLITTER, 45, 40, 1, 0] + line_(46, 40, 5, 1) + line_(45, 39, 5, 0) + line_(45, 41, 5, 2)})
	s.act({"op": "set", "x": 45, "y": 40, "v": 10 + Data.IRON_SAND})
	s.act({"op": "remove", "r": [46, 40, 50, 40]}); s.act({"op": "build", "l": line_(46, 40, 5, 1)})
	s.act({"op": "remove", "r": [44, 41, 46, 49]}); s.act({"op": "build", "l": line_(45, 41, 5, 2)})
	from = at(s, 40, 40)
	for i in 900: s._put(from, 700, Data.IRON_SAND if i % 60 < 30 else Data.COPPER_ORE); s.step()
	var wrong := 0
	var to := at(s, 46, 40)
	for i in s.cnt[to]:
		if s.kind[to * 64 + ((s.head[to] + i) & 63)] != Data.IRON_SAND: wrong += 1
	say(wrong == 0 and s.cnt[to] > 10, "a splitter with a filter lets only that item straight on")

func arms() -> void:
	var s := Sim.new(1)
	s.stock[Data.COPPER_ORE] = 400
	var before := totals(s)
	# storehouse -> arm -> belt -> arm -> tatara -> arm -> belt -> arm -> storehouse
	s.act({"op": "build", "l": [Data.ARM, 65, 25, 1, Data.COPPER_ORE] + line_(66, 25, 8, 1) + [Data.ARM, 73, 26, 2, 0, Data.TATARA, 72, 27, 0, Data.COPPER_BAR, Data.ARM, 71, 28, 3, 0] + line_(70, 28, 7, 3) + [Data.ARM, 63, 27, 0, 0]})
	s.act({"op": "build", "l": line_(63, 28, 1, 3)})
	s.act({"op": "build", "l": [Data.WHEEL, 20, 53, 0, 0]})
	say(s.supply == 0 and s.wheels == 1, "a water wheel stands at the canal")
	run(s, 30 * 120)
	say(s.stock[Data.COPPER_BAR] > 25, "ore from the storehouse comes back as %d bars in two minutes" % s.stock[Data.COPPER_BAR])
	say(differ(before, totals(s)) == "" and s.check() == "", "arms and furnace neither lose nor invent pieces" + differ(before, totals(s)))
	s.act({"op": "remove", "r": [20, 53, 20, 53]}); run(s, 60)
	say(s.power == 0 and s.supply == 0, "without the wheel the furnace stands still")

func chain() -> void:                                      # a rig, a belt, an arm, a dock: ore is not wanted there, arrows are
	var s := Sim.new(1)
	s.act({"op": "build", "l": [Data.RIG, 13, 14, 1, 0, Data.WHEEL, 20, 53, 0, 0] + line_(16, 10, 40, 2)})
	run(s, 30 * 60)
	say(absi(s.made[Data.IRON_SAND] - 30) <= 1, "a rig digs 30 pieces a minute (%d)" % s.made[Data.IRON_SAND])
	s = Sim.new(1)
	s.stock[Data.ARROWS] = 300; s.stock[Data.KIT] = 60
	s.act({"op": "build", "l": [Data.ARM, 65, 24, 1, Data.ARROWS] + line_(66, 24, 1, 0) + line_(66, 7, 17, 0).slice(0, 0)})
	s.act({"op": "build", "l": [Data.ARM, 63, 23, 0, 0] + line_(63, 22, 15, 0) + line_(63, 7, 1, 0) + [Data.ARM, 63, 6, 0, 0]})
	s.act({"op": "set", "x": 63, "y": 23, "v": Data.ARROWS})
	run(s, 30 * 170)
	say(s.dock[Front.GOODS + Front.ARROWS] > 100, "the dock of Frost Gorge holds %d arrows before the first wagon" % s.dock[Front.GOODS + Front.ARROWS])
	var line := s.front.st[Front.SIZE + Front.S]
	run(s, 30 * 60)
	say(s.front.st[Front.SIZE + Front.S] > line, "the wagon brings them to the pass")

func random_orders(s: Sim, seed_: int, orders: int, step_max: int) -> void:
	var r := seed_
	for i in orders:
		var v := PackedInt32Array()
		for k in 8: r = Rng.next(r); v.append(Rng.value(r) >> 1)
		var x := 20 + v[1] % 40
		var y := 34 + v[2] % 22
		match v[0] % 10:
			0, 1, 2, 3: s.act({"op": "build", "l": line_(x, y, 2 + v[3] % 12, v[4] % 4)})
			4: s.act({"op": "build", "l": [[Data.KILN, Data.TATARA, Data.WORKSHOP, Data.HALL, Data.GROVE, Data.RIG, Data.CHARGE, Data.WHEEL][v[3] % 8], x, y, v[4] % 4, 0]})
			5: s.act({"op": "build", "l": [Data.ARM, x, y, v[3] % 4, 0, Data.SPLITTER, x + 1, y, v[4] % 4, 0]})
			6: s.act({"op": "build", "l": [Data.TUNNEL_IN, x, y, v[3] % 4, 0, Data.TUNNEL_OUT, x + Data.DX[v[3] % 4] * (1 + v[4] % 5), y + Data.DY[v[3] % 4] * (1 + v[4] % 5), v[3] % 4, 0]})
			7: s.act({"op": "remove", "r": [x, y, x + v[3] % 6, y + v[4] % 6]})
			8: s.act({"op": ["undo", "redo"][v[3] % 2]})
			9:
				var id := s.occ[y * 128 + x]
				if id > 0:
					var all := Data.products_of(s.e_type[id])
					s.act({"op": "set", "x": x, "y": y, "v": all[v[3] % all.size()] if all.size() > 0 else v[3] % 24})
		for l in s.pc * 2:                                 # litter on the belts, booked as made
			if (l + i) % 7 == 0:
				var k := 1 + v[5] % 23
				if s._put(l, 130, k): s.made[k] += 1
		run(s, v[6] % step_max)

func wild() -> void:
	var bad_ := ""
	var most := 0
	for seed_ in 12:
		var s := Sim.new(seed_ + 1)
		var before := totals(s)
		for part in 6:
			random_orders(s, seed_ * 100 + part, 60, 30)
			var c := s.check()
			var d := differ(before, totals(s))
			if c != "" or d != "": bad_ = " seed %d part %d: %s%s" % [seed_, part, c, d]; break
		most = maxi(most, s.pc)
		if bad_ != "": break
	say(bad_ == "", "12 x 360 wild orders: no piece lost or invented, all lanes sound (up to %d pieces of belt)%s" % [most, bad_])
	var a := Sim.new(5)
	random_orders(a, 77, 300, 20)
	var b := Sim.new(5)                                    # the log of the first game, played again
	var n := 0
	while b.tick < a.tick or n < a.log_.size():
		while n < a.log_.size() and a.log_[n][0] == b.tick: b.act(a.log_[n][1]); n += 1
		if b.tick < a.tick: b.step()
	var litter := Sim.new(5)
	random_orders(litter, 77, 300, 20)
	say(a.state_hash() == litter.state_hash(), "the same orders twice give the same state (%d)" % a.state_hash())
	var u := Sim.new(3)
	var empty := u.occ.duplicate()
	var steel := u.stock[Data.JEWEL_STEEL]
	for i in 30: u.act({"op": "build", "l": line_(30 + i, 34, 10, 2) + [Data.WORKSHOP, 30 + i * 4, 48, 0, Data.LENS]})
	for i in 30: u.act({"op": "undo"})
	var same := true
	for c in empty.size(): same = same and (empty[c] > 0) == (u.occ[c] > 0)
	say(same and u.stock[Data.JEWEL_STEEL] == steel, "30 steps back leave the empty valley and all the steel")

func saving() -> void:
	var a := Sim.new(9)
	random_orders(a, 5, 200, 20)
	var bytes := a.save()
	var b := Sim.new(1)
	var why := b.load_from(bytes)
	var same := a.state_hash() == b.state_hash()
	random_orders(a, 6, 80, 20); random_orders(b, 6, 80, 20)
	say(why == "" and same and a.state_hash() == b.state_hash(), "a loaded game runs on exactly like the first (%d kB)%s" % [bytes.size() / 1024, why])
	bytes[60] ^= 1
	say(b.load_from("nonsense".to_utf8_buffer()) != "" and b.load_from(bytes) != "" and b.load_from(bytes.slice(0, 500)) != "", "a damaged save is refused")

func letters() -> void:                                    # every letter against a second war that never saw this convoy
	var a := Sim.new(1)
	var loads: Array = []                                  # second, pass, good, count
	for i in 30 * 60 * 90:
		if i % (30 * 180) == 30 * 100:
			for p in 3:
				if (i / (30 * 180) + p) % 7 != 3:
					a.dock[p * Front.GOODS + Front.ARROWS] = 90 + 40 * p + i / 900; a.dock[p * Front.GOODS + Front.KIT] = 30; a.dock[p * Front.GOODS + Front.BREAKER] = 20 * p; a._dock_masks(p)
		if i % 30 == 29:
			for p in 3:
				if a.way_left[p] == 30:
					for g in Front.GOODS:
						if a.way[p * Front.GOODS + g] > 0: loads.append([a.front.t, p, g, a.way[p * Front.GOODS + g]])
		a.step()
		if a.front.lost >= 0: break
	var wrong := 0
	var last := ""
	for l in a.letters:
		var f := Front.new(1)
		var t0: int = l.t - l.after                        # the second in which the convoy arrived
		var n := 0
		while f.t < l.t:
			while n < loads.size() and loads[n][0] == f.t:
				if loads[n][1] != l.p or (loads[n][0] != t0 if not l.all else loads[n][0] < t0): f.deliver(loads[n][1], loads[n][2], loads[n][3])
				n += 1
			f.second()
		var g := Front.new(1)
		n = 0
		while g.t < l.t:
			while n < loads.size() and loads[n][0] == g.t: g.deliver(loads[n][1], loads[n][2], loads[n][3]); n += 1
			g.second()
		if (g.st[l.p * Front.SIZE] - f.st[l.p * Front.SIZE]) / 1000 != l.diff: wrong += 1; last = " " + str(l)
	var quiet := 0
	for l in a.letters: quiet += int(l.all)
	say(wrong == 0 and a.letters.size() > 10 and quiet > 0, "%d letters (%d about several wagons) in %d minutes, each equal to a second war without them, %d wrong%s" % [a.letters.size(), quiet, a.front.t / 60, wrong, last])
