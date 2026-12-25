# A few sounds, calculated once when the game starts.
extends Node
const RATE := 22050
var _players: Array[AudioStreamPlayer] = []
var _sounds := {}
var _next := 0
var _last := {}

func _ready() -> void:
	for i in 10:
		var p := AudioStreamPlayer.new(); add_child(p); _players.append(p)
	_sounds = {
		"click": _make([[0.0, 1500, 0.03, 0.12, 0]]),
		"place": _make([[0.0, 240, 0.09, 0.42, 1], [0.0, 1900, 0.02, 0.1, 0]]),
		"remove": _make([[0.0, 380, 0.05, 0.2, 1], [0.05, 210, 0.09, 0.28, 1]]),
		"no": _make([[0.0, 170, 0.1, 0.24, 2], [0.11, 140, 0.13, 0.22, 2]]),
		"wagon": _make([[0.0, 146.8, 0.9, 0.2, 3], [0.12, 220, 0.9, 0.15, 3]]),
		"arrive": _make([[0.0, 440, 0.25, 0.14, 3], [0.14, 587.3, 0.4, 0.14, 3]]),
		"letter": _make([[0.0, 659.3, 0.5, 0.15, 3], [0.13, 880, 0.6, 0.14, 3], [0.26, 987.8, 0.9, 0.12, 3]]),
		"castle": _make([[0.0, 293.7, 0.5, 0.2, 3], [0.18, 440, 0.6, 0.18, 3], [0.36, 587.3, 1.2, 0.2, 3]]),
		"fall": _make([[0.0, 98, 1.6, 0.4, 4], [0.5, 92.5, 1.8, 0.35, 4]]),
		"scout": _make([[0.0, 784, 0.12, 0.13, 3], [0.16, 784, 0.12, 0.13, 3], [0.32, 1046.5, 0.35, 0.13, 3]]),
		"learned": _make([[0.0, 523.3, 0.3, 0.14, 3], [0.1, 659.3, 0.3, 0.14, 3], [0.2, 784, 0.3, 0.14, 3], [0.3, 1046.5, 0.9, 0.15, 3]]),
		"won": _make([[0.0, 293.7, 0.6, 0.2, 3], [0.3, 370, 0.6, 0.2, 3], [0.6, 440, 0.6, 0.2, 3], [0.9, 587.3, 2.2, 0.24, 3]]),
		"lost": _make([[0.0, 130.8, 1.2, 0.35, 4], [0.7, 110, 1.4, 0.35, 4], [1.5, 82.4, 2.6, 0.4, 4]]),
	}

func _make(notes: Array) -> AudioStreamWAV:                # start, pitch, length, loudness, colour: 0 tick, 1 wood, 2 buzz, 3 bell, 4 gong
	var long := 0.0
	for n: Array in notes: long = maxf(long, n[0] + n[2])
	var mix := PackedFloat32Array(); mix.resize(int(long * RATE) + 1)
	for n: Array in notes:
		var at := int(n[0] * RATE)
		var len_ := int(n[2] * RATE)
		var w: float = TAU * n[1] / RATE
		for i in len_:
			var t := float(i) / len_
			var v := 0.0
			match n[4]:
				0: v = sin(w * i) * (1.0 - t) * (1.0 - t)
				1: v = (sin(w * i * (1.0 - 0.25 * t)) + 0.35 * sin(w * 2.76 * i)) * pow(1.0 - t, 3)
				2: v = (signf(sin(w * i)) * 0.4 + sin(w * i) * 0.6) * (1.0 - t)
				3: v = (sin(w * i) + 0.4 * sin(w * 2.0 * i) * (1.0 - t) + 0.15 * sin(w * 3.01 * i) * pow(1.0 - t, 3)) * pow(1.0 - t, 2.2)
				4: v = (sin(w * i) + 0.6 * sin(w * 1.48 * i) + 0.4 * sin(w * 2.13 * i) * (1.0 - t)) * pow(1.0 - t, 2) * 0.7
			mix[at + i] += v * n[3] * minf(1.0, i / 60.0)
	var bytes := PackedByteArray(); bytes.resize(mix.size() * 2)
	for i in mix.size(): bytes.encode_s16(i * 2, int(clampf(mix[i], -1.0, 1.0) * 32000))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS; s.mix_rate = RATE; s.data = bytes
	return s

func play(name_: String) -> void:
	var now := Time.get_ticks_msec()
	if not _sounds.has(name_) or now - _last.get(name_, -1000) < 60: return
	_last[name_] = now
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _sounds[name_]; p.play()

static func volume(v: float) -> void:                      # 0 to 1
	AudioServer.set_bus_mute(0, v <= 0.001); AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.001)))
