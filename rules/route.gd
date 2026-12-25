# From a drag of the pointer to a list of belts: corners, tunnels under whatever is in the way, splitters where a belt branches off.
extends RefCounted
const Data := preload("res://rules/data.gd")
const Sim := preload("res://rules/sim.gd")

static func cells(x0: int, y0: int, x1: int, y1: int, vertical_first: bool, dir: int) -> Array[Vector3i]:      # x, y, direction
	var out: Array[Vector3i] = []
	var dx := 1 if x1 > x0 else 3
	var dy := 2 if y1 > y0 else 0
	var first := dy if vertical_first else dx
	var n1 := absi(y1 - y0) if vertical_first else absi(x1 - x0)
	var n2 := absi(x1 - x0) if vertical_first else absi(y1 - y0)
	var second := dx if vertical_first else dy
	if n1 == 0: first = second
	if n1 + n2 == 0: return [Vector3i(x0, y0, dir)]
	var x := x0
	var y := y0
	for i in n1:
		out.append(Vector3i(x, y, first)); x += Data.DX[first]; y += Data.DY[first]
	for i in n2:
		out.append(Vector3i(x, y, second)); x += Data.DX[second]; y += Data.DY[second]
	out.append(Vector3i(x, y, second if n2 > 0 else first))
	return out

static func belt(s: Sim, x0: int, y0: int, x1: int, y1: int, vertical_first: bool, dir: int, tier: int) -> Array:   # the list for act("build")
	var c := cells(x0, y0, x1, y1, vertical_first, dir)
	var n := c.size()
	var type := PackedInt32Array(); type.resize(n)          # what to put there, 0 = leave it
	for i in n:
		var id := _at(s, c[i])
		type[i] = Data.BELT
		if i == n - 1 and n > 1 and id > 0 and (not s.is_belt(id) or s.e_dir[id] != (c[i].z + 2) & 3): type[i] = 0    # runs into what is there
		elif i == 0 and n > 1 and s.is_belt(id):
			if s.e_dir[id] == c[0].z or s.e_type[id] != Data.BELT: type[0] = 0
			elif _goes_on(s, id) and s.e_dir[id] != (c[0].z + 2) & 3: type[0] = Data.SPLITTER
		elif i == 0 and n > 1 and id > 0: type[0] = 0
		elif s.is_belt(id) and s.e_type[id] != Data.BELT and s.e_dir[id] == c[i].z: type[i] = 0        # splitters and tunnels of the same line stay
	var i := 1
	while i < n - 1:
		if not _in_the_way(s, c[i]) or c[i - 1].z != c[i].z:
			i += 1
			continue
		var j := i
		while j < n and _in_the_way(s, c[j]) and c[j].z == c[i].z: j += 1
		var room: bool = j < n and j - i <= 4 and c[j].z == c[i].z and type[i - 1] != 0 and not _in_the_way(s, c[j]) and (i == 1 or (c[i - 2].z == c[i].z and type[i - 1] == Data.BELT))
		if j == n - 1 and _at(s, c[j]) > 0: room = false
		if room and i == 1 and type[0] == Data.SPLITTER: room = false
		if room:
			type[i - 1] = Data.TUNNEL_IN if type[i - 1] != Data.TUNNEL_OUT else Data.BELT
			if type[i - 1] == Data.TUNNEL_IN:
				for k in range(i, j): type[k] = 0
				type[j] = Data.TUNNEL_OUT
		else:
			for k in range(i, j):
				if s.is_belt(_at(s, c[k])): type[k] = 0          # no room for a tunnel: the old belt stays whole
		i = j + 1 if room else j
	var l: Array = []
	for k in n:
		if type[k] == Data.SPLITTER: l.append_array([Data.SPLITTER, c[k].x, c[k].y, s.e_dir[_at(s, c[k])], 0])
		elif type[k] > 0: l.append_array([type[k], c[k].x, c[k].y, c[k].z, tier if type[k] == Data.BELT else 0])
	return l

static func _at(s: Sim, c: Vector3i) -> int:
	return s.occ[c.y * Sim.W + c.x] if s.inside(c.x, c.y) else 0

static func _in_the_way(s: Sim, c: Vector3i) -> bool:
	if not s.inside(c.x, c.y) or s.ground[c.y * Sim.W + c.x] >= Data.WATER: return true
	var id := _at(s, c)
	return id > 0 and (not s.is_belt(id) or ((s.e_dir[id] - c.z) & 1) == 1)

static func _goes_on(s: Sim, id: int) -> bool:             # does this belt run into another one?
	var x := s.e_x[id] + Data.DX[s.e_dir[id]]
	var y := s.e_y[id] + Data.DY[s.e_dir[id]]
	return s.inside(x, y) and s.is_belt(s.occ[y * Sim.W + x])

static func row(type: int, dir: int, x0: int, y0: int, x1: int, y1: int, opt: int) -> Array:      # buildings side by side along the longer way
	var s := Data.size_of(type, dir)
	var l: Array = []
	var across := absi(x1 - x0) >= absi(y1 - y0)
	var n := (absi(x1 - x0) / s.x if across else absi(y1 - y0) / s.y) + 1
	for i in n:
		l.append_array([type, x0 + (i * s.x * signi(x1 - x0) if across else 0), y0 + (0 if across else i * s.y * signi(y1 - y0)), dir, opt])
	return l
