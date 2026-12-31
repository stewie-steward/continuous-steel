# A match from the play hub, seen from one player: the network, what he has sent and not yet seen back, where the others work.
# The valley itself is in rules/coop.gd and changes only in _on_input and _on_tick, in the same order for everybody.
extends Node
const Data := preload("res://rules/data.gd")
const Sim := preload("res://rules/sim.gd")
const Coop := preload("res://rules/coop.gd")
const Net := preload("res://net/net.gd")

signal applied(slot: int, d: Variant, r: Dictionary)       # an order came back and was carried out (or refused)
signal began                                               # a new valley: at the start, or after a mistake
signal changed                                             # who is there, the state of the connection

const COLORS: Array[Color] = [Color("#ffb14a"), Color("#7dff9a"), Color("#ff86d8"), Color("#8db4ff")]
const AWAY := 12.0                                         # seconds without a connection until the others play on without a player
const FAR := 3.0                                           # seconds behind: only catching up, nothing to be seen or heard

var net := Net.new()
var args := {}
var coop: Coop
var played := 0                                            # ticks of the match that are in this valley
var sent: Array = []                                       # orders on their way: [text, order, milliseconds]
var leaving := false
var robot: RefCounted
var repaired := false                                      # the devices did not agree and have read the match again: the player has to hear it once
var _broken := false                                       # the devices no longer agree: play the log again from the start
var _repairs := 0
var _off := PackedFloat32Array()                           # per player: seconds without a connection
var _said := 0.0
var _places := PackedVector2Array()
var _spot := -1
var _spot_wait := 0.0

func begin(id: String) -> void:
	add_child(net)
	net.on_init = _on_init; net.on_input = _on_input; net.on_tick = _on_tick; net.on_hash = _on_hash
	net.changed.connect(func() -> void:
		if net.desync and not _broken: _broken = true; _repair.call_deferred(id)
		changed.emit())
	net.join(id)

func _repair(id: String) -> void:                          # the valleys differ: every device reads the match again from its first order
	if _repairs >= 3 or leaving: return
	_repairs += 1; repaired = true
	print("MP slot %d reads the match again" % net.you)
	net.join(id)

# ---------- what the network calls ----------

func _on_init(st: Dictionary) -> int:                      # also after a lost connection: then the valley is still here and only the missing turns are played
	if coop == null or _broken or coop.seats != st.players.size():
		coop = Coop.new(st); played = 0; _broken = false
		_off.resize(coop.seats); _off.fill(0.0); _places.resize(coop.seats); _places.fill(Vector2(-1, -1))
		if args.has("mp-robot"): robot = load("res://test/robot.gd").new(net.you, coop.start)
		began.emit()
	sent.clear()
	return maxi(1, roundi(float(st.turnMs) * Data.STEPS / 1000.0))

func _on_input(slot: int, d: Variant) -> void:
	if net.ticks < played: return
	var r := coop.input(slot, d)
	if robot: robot.seen(slot, d)
	var mine := slot == net.you and not d is int and _came_back(d)
	if mine or not far(): applied.emit(slot, d, r)

func _on_tick() -> void:
	if net.ticks < played: return
	coop.tick(); played += 1
	if not robot: return
	if played % (10 * Data.STEPS) == 0: print("MP slot %d tick %d hash %s" % [net.you, played, coop.check_sum()])
	var o: Variant = robot.think(coop) if live() and not leaving else null
	if o is int: net.input(o)
	elif o != null: send(o)

func _on_hash() -> String:                                 # "" is not compared: while catching up it would only be a flood
	return coop.check_sum() if net.ticks == played and net.behind() < 10.0 else ""

func far() -> bool: return net.behind() > FAR

# ---------- what this player does ----------

func live() -> bool: return coop != null and net.state == "running" and not far()

func me() -> int: return net.you

func wish() -> int: return coop.wish[net.you] if net.you >= 0 else 1

func place_of(slot: int) -> Vector2: return _places[slot]  # where a player works, in tiles; glides from one report to the next. x < 0 = not known

func name_of(slot: int) -> String:
	var l: Array = net.st.get("players", [])
	return str(l[slot].get("name", "")).left(12) if slot >= 0 and slot < l.size() else ""

func color_of(slot: int) -> Color: return COLORS[posmod(slot, COLORS.size())]

func send(a: Dictionary) -> bool:                          # an order: it happens when it comes back. false = no connection
	if not live() or net.you < 0: return false
	if a.op in ["build", "remove", "set", "turn", "research"]: a.t = coop.sim.tick          # what this player saw when he gave it
	var parts: Array = [a]
	if a.op == "build" and a.l.size() > Coop.MOST * 5:     # one message holds 4 kB
		parts = []
		for i in range(0, a.l.size(), Coop.MOST * 5):
			var p := {"op": "build", "l": a.l.slice(i, i + Coop.MOST * 5), "t": a.t}
			if i > 0: p.m = 1
			parts.append(p)
	for p: Dictionary in parts:
		if not net.input(p): return false
		sent.append([JSON.stringify(p), p, Time.get_ticks_msec()])
	return true

func _came_back(d: Variant) -> bool:                       # was it waiting?
	var text := JSON.stringify(d)
	for i in sent.size():
		if sent[i][0] == text: sent = sent.slice(i + 1); return true  # what was sent before it and has not come back is lost
	return false

func pump(delta: float) -> int:                            # every picture: the ticks that are due
	var n := net.pump(delta)
	if coop == null or net.state != "running" or far(): return n
	var now := Time.get_ticks_msec()
	while sent.size() > 0 and now - sent[0][2] > 5000: sent.pop_front()
	for s in coop.seats:
		if coop.spot[s] < 0: continue
		var p := Vector2(coop.spot[s] % Sim.W + 0.5, coop.spot[s] % Sim.N / Sim.W + 0.5)
		_places[s] = p if _places[s].x < 0 or _places[s].distance_to(p) > 40.0 else _places[s].lerp(p, minf(1.0, delta * 5.0))
	if net.you < 0 or leaving: return n
	_said += delta
	for s in coop.seats: _off[s] = 0.0 if s == net.you or net.online[s] else _off[s] + delta
	if _said > 3.0:
		if coop.here[net.you] == 0: _said = 0.0; net.input({"op": "here"})
		elif net.online.find(true) == net.you:             # one of those who are here says it for all
			for s in coop.seats:
				if _off[s] > AWAY and coop.here[s] == 1: _said = 0.0; net.input({"op": "gone", "s": s}); break
	return n

func others() -> int:                                      # how many of the others are connected
	var n := 0
	for s in net.online.size(): n += int(net.online[s] and s != net.you)
	return n

func work_at(tile: Vector2i, tool: int, delta: float) -> void:     # tells the others where this player works: seldom, and only when he has moved on
	_spot_wait -= delta
	if _spot_wait > 0.0 or not live() or net.you < 0 or leaving or others() == 0: return
	if tile.x < 0 or tile.y < 0 or tile.x >= Sim.W or tile.y >= Sim.H: return
	var last := _spot % Sim.N
	if _spot >= 0 and _spot / Sim.N == tool and maxi(absi(last % Sim.W - tile.x), absi(last / Sim.W - tile.y)) < 3: return
	_spot = tool * Sim.N + tile.y * Sim.W + tile.x; _spot_wait = 0.7
	net.input(_spot)

func leave() -> void:                                      # the others play on; the last one closes the match, or the hub would wait for him
	if leaving: return
	leaving = true
	var alone := others() == 0
	if net.state == "running" and net.you >= 0:
		net.input({"op": "leave"})
		if alone and not coop.over(): net.end({"left": true, "t": coop.sim.tick / Data.STEPS})
		await get_tree().create_timer(0.4).timeout         # let it go out
	net.back_to_hub()
