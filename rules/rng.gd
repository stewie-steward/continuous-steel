# mulberry32, whole numbers only
extends RefCounted

static func next(state: int) -> int:                      # the new state; draw from it with value()
	return (state + 0x6D2B79F5) & 0xFFFFFFFF

static func value(state: int) -> int:
	var t := ((state ^ (state >> 15)) * (1 | state)) & 0xFFFFFFFF
	t = ((t + ((t ^ (t >> 7)) * (61 | t))) & 0xFFFFFFFF) ^ t
	return (t ^ (t >> 14)) & 0xFFFFFFFF
