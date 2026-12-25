# The war at the three passes. One step is one second. Whole numbers only.
# Each pass has a line from 0 (the enemy stands in the valley) to 6000 (his fortress), one castle every 1000, and a depot.
# The depot empties because of what the enemy does: a full depot attacks, a half full one holds, an empty one falls back.
# Same rules and numbers as check/front.js (tested against it, second by second).
extends RefCounted
const Rng := preload("res://rules/rng.gd")
const Data := preload("res://rules/data.gd")

const K := 1000                                            # stocks and lines are counted in thousandths
const FAR := 6000 * K
# goods of the front, in the order of the depot
const ARROWS := 0
const BREAKER := 1
const ROCKET := 2
const KIT := 3
const GOODS := 10                                          # 4 katana, 5 armour, 6 yumi, 7 lantern, 8 drone, 9 tank
const LANTERN := 7
const CAP: Array[int] = [400, 120, 60, 120, 40, 60, 20, 6, 6, 8]
const POINTS: Array[int] = [150, 40, 80, 90, 300, 50, 250, 850, 60]        # arrows, breaker, rocket against foot, armour, shadow
const GEAR: Array[int] = [6, 1, 4, 4, 2, 3, 5, 3, 5, 0, 0, 40, 8, 8, 12, 40, 80, 0]
const ITEM_OF: Array[int] = [Data.ARROWS, Data.BREAKER, Data.ROCKET, Data.KIT, 0, 0, 0, Data.LANTERN, 0, 0]
const FORCE_NAME: Array[String] = ["Foot soldiers", "Armour", "Shinobi"]
# one pass in the state array
const LINE := 0
const LOW := 1
const HIGH := 2
const FORCE := 3
const MET := 4
const S := 5
const SIZE := S + GOODS

const MIN := 60
const PEAK := 240 * MIN
const MILITIA := 34
const LEVY := 50
const OPENING: Array[int] = [90, 5, 5]
const MIXES: Array[int] = [70, 20, 10, 45, 45, 10, 50, 15, 35, 35, 55, 10, 60, 10, 30]

var t := 0
var lost := -1
var where := -1
var salvage := 0
var strength := 100                                        # percent, only the growth of the enemy
var plan := PackedInt32Array()                             # 3 x 60 blocks of 12 minutes
var st := PackedInt64Array()                               # 3 x SIZE
var spent := PackedInt64Array()                            # 3 x GOODS, everything used so far

func _init(seed_: int = 1) -> void:
	plan.resize(180); st.resize(3 * SIZE); spent.resize(3 * GOODS)
	var r := seed_ & 0xFFFFFFFF
	for i in 3:
		for k in 60:
			if k > 0:
				r = Rng.next(r); plan[i * 60 + k] = Rng.value(r) % 5
		var o := i * SIZE
		st[o + LINE] = 3000 * K; st[o + LOW] = 3000 * K; st[o + HIGH] = 3000 * K
		st[o + S + ARROWS] = 120 * K; st[o + S + KIT] = 20 * K

func mix_at(p: int, time: int, k: int) -> int:             # share of foot, armour or shadow in percent
	if time < 48 * MIN: return OPENING[k]
	return MIXES[plan[p * 60 + (time / (12 * MIN)) % 60] * 3 + k]

func force_of(s: PackedInt64Array, o: int) -> int:
	var base := 50 + mini(PEAK - 6 * MIN, maxi(0, t - 6 * MIN)) * 750 / (234 * MIN) * strength / 100
	var taken := maxi(0, s[o + HIGH] / FAR * 6 + s[o + HIGH] % FAR / (1000 * K) - 3)
	return base * (110000 + s[o + LINE] / 100 * 3) / 200000 * (100 - 12 * taken) / 100

func pass_second(s: PackedInt64Array, o: int, p: int, book: bool) -> int:     # returns the salvage of this second
	var force := force_of(s, o)
	var line := s[o + LINE]
	var met := 0
	var home := MILITIA + LEVY * maxi(0, 2000 * K - line) / (2000 * K)
	var eager := 160 if s[o + S + ARROWS] > CAP[ARROWS] * K / 2 and s[o + S + KIT] > CAP[KIT] * K / 4 else 100
	for k in 3:
		var mix := mix_at(p, t, k)
		var e := force * mix / 100
		if e == 0: continue
		var g := home * mix / 100
		for n in 6: g += s[o + S + 4 + n] * GEAR[n * 3 + k] / K
		g = mini(g, e * 60 / 100)
		var want := e * eager / 100 - g
		var got := g
		for q in 3:
			if want <= 0: break
			var a := (q + 1) % 3 if k == 1 else q          # against armour: breaker, rocket, arrows
			var pts := POINTS[a * 3 + k]
			var use := mini(s[o + S + a], want * K / pts)
			var pt := use * pts / K
			s[o + S + a] -= use
			if book: spent[p * GOODS + a] += use
			want -= pt; got += pt
		met += got
	var gap := maxi(0, force - met)
	var kit_use := force * K / 2700
	var kit := mini(s[o + S + KIT], kit_use)
	s[o + S + KIT] -= kit
	if book: spent[p * GOODS + KIT] += kit
	var wear := (40 if kit * 10 >= kit_use * 9 else 100) * (force + 2 * gap)
	for n in range(4, GOODS):
		var have := s[o + S + n]
		if have > 0:
			var w := have * wear / 36000000
			s[o + S + n] = have - w
			if book: spent[p * GOODS + n] += w
	var d := (met - force) * K
	d = d / force if d >= 0 else -((-d + force - 1) / force)
	line = mini(FAR, line + maxi(-K, mini(K / 2, d)))
	s[o + LOW] = mini(s[o + LOW], line)
	s[o + HIGH] = maxi(s[o + HIGH], line)
	s[o + FORCE] = force; s[o + MET] = met; s[o + LINE] = maxi(0, line)
	return met * K / 4500

func second() -> void:
	if lost >= 0: return
	for p in 3:
		salvage += pass_second(st, p * SIZE, p, true)
		if st[p * SIZE + LINE] <= 0:
			lost = t; where = p
	t += 1

func deliver(p: int, good: int, count: int) -> void:
	var i := p * SIZE + S + good
	st[i] = mini(CAP[good] * K, st[i] + count * K)

func room(p: int, good: int) -> int:                       # whole pieces that still fit into the depot
	return (CAP[good] * K - st[p * SIZE + S + good]) / K

func fallen() -> int:                                      # fortresses reached
	var n := 0
	for p in 3:
		if st[p * SIZE + HIGH] >= FAR - 10 * K: n += 1
	return n

static func castles(line: int) -> int:                     # castles held: they stand at 1000 and 2000 (ours at the start), 4000 and 5000 (his)
	var n := line / (1000 * K)
	return mini(n - 1 if n >= 3 else n, 4)
