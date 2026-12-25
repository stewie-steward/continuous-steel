# Draws the valley from the state of the rules and never changes it.
# Items, arms and lamps are drawn by the graphics card: it gets the arrays of the rules as small textures and works out every place itself.
extends Node2D
const Data := preload("res://rules/data.gd")
const Sim := preload("res://rules/sim.gd")
const Look := preload("res://view/look.gd")
const T := 32.0                                            # pixels per tile at zoom 1
const WIDE := 1024

const READ := """
int num(sampler2D t, int i) { ivec4 c = ivec4(texelFetch(t, ivec2(i % 1024, i / 1024), 0) * 255.0 + 0.5); return c.r + c.g * 256 + c.b * 65536; }
"""
const PATH := """
vec2 way(int d) { return d == 0 ? vec2(0.0, -1.0) : d == 1 ? vec2(1.0, 0.0) : d == 2 ? vec2(0.0, 1.0) : vec2(-1.0, 0.0); }
"""
const GROUND := """shader_type canvas_item;
uniform sampler2D kinds : filter_nearest;
uniform float grid = 0.0;
uniform float flow = 0.0;
float rnd(vec2 p) { return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) { vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(rnd(p), rnd(p + vec2(1, 0)), f.x), mix(rnd(p + vec2(0, 1)), rnd(p + vec2(1, 1)), f.x), f.y); }
int at(vec2 p) { return int(texelFetch(kinds, ivec2(clamp(p, vec2(0.0), vec2(127.0, 79.0))), 0).r * 255.0 + 0.5); }
void fragment() {
	vec2 p = UV * vec2(128.0, 80.0);
	vec2 q = p + (vec2(noise(p * 1.7), noise(p * 1.7 + 40.0)) - 0.5) * 0.7;
	int k = at(q);
	float n = noise(p * 0.35) * 0.6 + noise(p * 2.1) * 0.4;
	vec3 c = mix(vec3(0.055, 0.135, 0.13), vec3(0.085, 0.19, 0.165), n);
	float speck = step(0.62, rnd(p * 4.0)) * smoothstep(0.42, 0.2, length(fract(p * 4.0) - 0.5));
	if (k == 1) c = mix(vec3(0.17, 0.22, 0.27), vec3(0.62, 0.74, 0.82), speck);
	else if (k == 2) c = mix(vec3(0.12, 0.09, 0.19), vec3(0.52, 0.44, 0.78), speck);
	else if (k == 3) c = mix(vec3(0.24, 0.15, 0.11), vec3(0.92, 0.5, 0.24), speck);
	else if (k == 4) c = mix(vec3(0.16, 0.23, 0.28), vec3(0.8, 0.96, 1.0), speck);
	else if (k == 5) { float s = smoothstep(0.38, 0.2, abs(fract(p.x * 2.0 + sin(floor(p.y)) * 0.3) - 0.5)); c = mix(vec3(0.07, 0.17, 0.1), vec3(0.14, 0.33, 0.16), s * (0.6 + 0.4 * step(0.12, fract(p.y * 1.5 + rnd(vec2(floor(p.x * 2.0), 3.0)))))); }
	else if (k == 6) { float s = smoothstep(0.42, 0.3, length(fract(p) - 0.5)); c = mix(vec3(0.1, 0.17, 0.12), mix(vec3(0.25, 0.17, 0.1), vec3(0.5, 0.29, 0.12), noise(p * 5.0)), s); }
	else if (k == 7) { float w = noise(p * vec2(1.1, 3.0) + vec2(flow * 0.8, 0.0)); c = mix(vec3(0.03, 0.2, 0.31), vec3(0.12, 0.45, 0.58), smoothstep(0.45, 0.9, w)); }
	else if (k == 8) c = mix(vec3(0.05, 0.07, 0.09), vec3(0.13, 0.16, 0.19), noise(p * 1.3));
	vec2 g = abs(fract(p + 0.5) - 0.5) / fwidth(p);
	c += vec3(0.25, 0.7, 0.75) * grid * (1.0 - smoothstep(0.0, 1.2, min(g.x, g.y)));
	COLOR = vec4(c, 1.0);
}"""
const BELT := """shader_type canvas_item;
uniform float phase = 0.0;
varying flat ivec4 cell;
""" + PATH + """
void vertex() { cell = ivec4(INSTANCE_CUSTOM + 0.5); }
void fragment() {
	vec2 p = UV - 0.5;
	vec2 a = way(cell.x), b = way(cell.y);
	float s, q;
	if (cell.x == cell.y) { s = dot(p, b) + 0.5; q = dot(p, vec2(-b.y, b.x)); }
	else { vec2 k = 0.5 * (b - a); vec2 r = p - k; q = length(r) - 0.5; vec2 from = -b; s = acos(clamp(dot(normalize(r), from), -1.0, 1.0)) / 1.5708; if (a.x * b.y - a.y * b.x < 0.0) q = -q; q = -q; }
	float w = abs(q);
	float px = fwidth(p.x) + fwidth(p.y);
	float speed = float(cell.w + 1);
	vec3 edge = cell.w > 0 ? vec3(0.35, 0.85, 1.0) : vec3(0.36, 0.52, 0.57);
	vec3 c = vec3(0.07, 0.135, 0.165);
	float f = fract((s - w * 0.55 - phase * speed) * 2.0);
	float mark = smoothstep(0.0, 0.12, f) * smoothstep(0.34, 0.22, f) * smoothstep(0.38, 0.32, w);
	c = mix(c, cell.w > 0 ? vec3(0.13, 0.4, 0.5) : vec3(0.15, 0.27, 0.31), mark * clamp(1.4 - px * 4.0, 0.25, 1.0));
	c = mix(c, vec3(0.04, 0.09, 0.11), smoothstep(0.03, 0.0, w) * 0.7);
	c = mix(c, edge, smoothstep(0.385 - px, 0.385, w));
	float al = 1.0 - smoothstep(0.445 - px * 0.5, 0.445 + px * 0.5, w);
	if (cell.z == 1 || cell.z == 2) {
		float t = cell.z == 1 ? s : 1.0 - s;
		c = mix(c, vec3(0.02, 0.05, 0.06), smoothstep(0.35, 0.8, t));
		float hood = step(0.5, t) * step(w, 0.49);
		if (hood > 0.0) { al = 1.0; c = mix(c, vec3(0.79, 0.6, 0.23), max(step(0.4, w), step(0.88, t))); }
	} else if (cell.z == 3) {
		float d = max(abs(p.x), abs(p.y));
		al = step(d, 0.47); c = mix(vec3(0.1, 0.18, 0.21), vec3(0.79, 0.6, 0.23), step(0.4, d));
		float ar = max(abs(q) * 1.1 + (s - 0.86), 0.36 - s);
		if (ar < 0.0) c = vec3(0.95, 0.8, 0.42);
		if (abs(s - 0.5) < 0.07 && abs(q) < 0.34) c = vec3(0.95, 0.8, 0.42);
	}
	COLOR = vec4(c, al);
}"""
const ITEMS := """shader_type canvas_item;
render_mode unshaded;
uniform sampler2D gaps : filter_nearest;
uniform sampler2D kinds : filter_nearest;
uniform sampler2D lanes : filter_nearest;
uniform sampler2D cells : filter_nearest;
uniform sampler2D atlas : filter_linear_mipmap;
uniform int part = 1024;
uniform float back = 0.0;
varying flat int kind;
""" + READ + PATH + """
void vertex() {
	int lane = INSTANCE_ID / 64, slot = INSTANCE_ID % 64;
	int n = num(lanes, part + lane);
	kind = 0;
	vec2 corner = VERTEX;
	VERTEX = vec2(0.0);
	if (slot < n) {
		int h = num(lanes, lane), sum = 0;
		for (int j = 0; j <= slot; j++) sum += num(gaps, lane * 64 + ((h + j) & 63));
		int len = num(lanes, part * 4 + lane / 2);
		float at = float(sum);
		if (slot >= num(lanes, part * 2 + lane)) at = min(at + back * float(num(lanes, part * 3 + lane)), float(len * 240));
		int b = min(int(at / 240.0), len - 1);
		float s = 1.0 - (at - float(b) * 240.0) / 240.0;
		int c = num(cells, lane / 2 * 12 + len - 1 - b);
		int tile = c & 16383, din = (c >> 16) & 3, dout = (c >> 18) & 3, hide = (c >> 20) & 7;
		bool gone = hide == 1 || (hide == 2 && s > 0.62) || (hide == 4 && s < 0.38);
		if (!gone) {
			kind = num(kinds, lane * 64 + ((h + slot) & 63));
			float side = (lane & 1) == 0 ? -0.21 : 0.21;
			vec2 a = way(din), o = way(dout), p;
			if (din == dout) p = o * (s - 0.5) + vec2(-o.y, o.x) * side;
			else {
				float turn = a.x * o.y - a.y * o.x;
				vec2 k = 0.5 * (o - a);
				float r = 0.5 - side * turn, w = s * 1.5708;
				p = k + r * (-o * cos(w) + a * sin(w));
			}
			VERTEX = (vec2(float(tile % 128), float(tile / 128)) + 0.5 + p + corner * 0.44) * 32.0;
		}
	}
}
void fragment() {
	if (kind == 0) discard;
	COLOR = texture(atlas, (vec2(float(kind % 8), float(kind / 8)) + UV) / 8.0);
}"""
const ARMS := """shader_type canvas_item;
uniform sampler2D left : filter_nearest;
uniform sampler2D hold : filter_nearest;
uniform sampler2D mood : filter_nearest;
uniform sampler2D atlas : filter_linear_mipmap;
uniform float back = 0.0;
uniform float swing = 15.0;
varying flat int kind;
varying flat int part;
varying flat int state;
""" + READ + """
void vertex() {
	int id = int(INSTANCE_CUSTOM.x + 0.5), dir = int(INSTANCE_CUSTOM.z + 0.5);
	part = int(INSTANCE_CUSTOM.y + 0.5);
	kind = num(hold, id); state = num(mood, id);
	int l = num(left, id);
	float t = clamp((float(l) + (l > 0 ? back : 0.0)) / swing, 0.0, 1.0);
	if (kind > 0) t = 1.0 - t;
	t = t * t * (3.0 - 2.0 * t);
	float ang = float(dir) * 1.5708 - 1.5708 + 3.14159 * (1.0 - t);
	vec2 u = vec2(cos(ang), sin(ang)), v = vec2(-u.y, u.x);
	if (part == 0) VERTEX = VERTEX * 0.62 * 32.0;
	else if (part == 1) VERTEX = (u * (VERTEX.x + 0.5) * 0.98 + v * VERTEX.y * 0.22) * 32.0;
	else if (kind == 0) VERTEX = (u * 0.95 + VERTEX * 0.26) * 32.0;
	else VERTEX = (u * 0.95 + VERTEX * 0.5) * 32.0;
}
void fragment() {
	vec2 p = UV - 0.5;
	float px = fwidth(UV.x) + fwidth(UV.y);
	if (part == 0) {
		float r = length(p);
		vec3 lamp = state == 0 ? vec3(0.49, 1.0, 0.81) : state == 2 ? vec3(1.0, 0.6, 0.23) : state == 4 ? vec3(0.56, 0.66, 0.68) : vec3(1.0, 0.84, 0.34);
		vec3 c = r < 0.17 ? lamp : r < 0.42 ? vec3(0.17, 0.42, 0.48) : vec3(0.015, 0.08, 0.1);
		COLOR = vec4(c, 1.0 - smoothstep(0.5 - px, 0.5, r));
	} else if (part == 1) {
		float w = abs(p.y);
		COLOR = vec4(w > 0.32 ? vec3(0.015, 0.08, 0.1) : vec3(1.0, 0.85, 0.54), 1.0);
	} else if (kind == 0) {
		float r = length(p);
		COLOR = vec4(r > 0.34 ? vec3(0.015, 0.08, 0.1) : vec3(0.37, 0.95, 1.0), 1.0 - smoothstep(0.5 - px, 0.5, r));
	} else COLOR = texture(atlas, (vec2(float(kind % 8), float(kind / 8)) + UV) / 8.0);
}"""
const LAMPS := """shader_type canvas_item;
uniform sampler2D left : filter_nearest;
uniform sampler2D mood : filter_nearest;
uniform float pulse = 0.0;
varying flat vec2 size;
varying flat float share;
varying flat int state;
""" + READ + """
void vertex() {
	int id = int(INSTANCE_CUSTOM.x + 0.5);
	size = INSTANCE_CUSTOM.zw; state = num(mood, id);
	int l = num(left, id);
	share = l > 0 ? 1.0 - float(l) / INSTANCE_CUSTOM.y : 0.0;
	VERTEX = VERTEX * size * 32.0;
}
void fragment() {
	vec2 p = UV * size;
	float px = fwidth(p.x) + fwidth(p.y);
	vec3 lamp = state == 0 ? vec3(0.49, 1.0, 0.81) : state == 1 ? vec3(1.0, 0.84, 0.34) : state == 2 ? vec3(1.0, 0.6, 0.23) : state == 3 ? vec3(1.0, 0.41, 0.41) : vec3(0.56, 0.66, 0.68);
	float r = length(p - vec2(size.x - 0.36, 0.36));
	vec4 c = vec4(0.0);
	float glow = state == 0 ? 0.16 + 0.1 * sin(pulse * 4.0) : (state == 3 ? 0.4 * step(0.0, sin(pulse * 8.0)) : 0.1);
	c = vec4(lamp, glow * smoothstep(0.5, 0.1, r));
	if (r < 0.2) c = vec4(0.015, 0.08, 0.1, 1.0);
	if (r < 0.14) c = vec4(lamp, 1.0);
	vec2 b = p - vec2(0.3, size.y - 0.24);
	if (b.x > 0.0 && b.x < size.x - 0.75 && abs(b.y) < 0.07) c = vec4(b.x < (size.x - 0.75) * share ? lamp : vec3(0.015, 0.08, 0.1), 1.0);
	COLOR = c;
}"""

var sim: Sim
var back := 0.0                                            # how far the picture is behind the last step, 0 to 1
var clock := 0.0
var atlas: ImageTexture                                    # 8 x 8 pictures: items, then buildings
var big: ImageTexture                                      # buildings, 5 x 4 cells of 9 tiles or less
var mats: Dictionary = {}
var nodes: Dictionary = {}
var tex: Dictionary = {}
var buildings: Node2D
var labels: Node2D
var _version := -1
var _tick := -1
var _phase := 0.0

static func _mm(custom := true) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_2D
	m.use_custom_data = custom
	var q := ArrayMesh.new()
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	q.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	m.mesh = q
	return m

func _layer(name_: String, code: String, custom := true) -> void:
	var n := MultiMeshInstance2D.new()
	n.multimesh = _mm(custom)
	var s := Shader.new(); s.code = code
	var m := ShaderMaterial.new(); m.shader = s
	n.material = m; mats[name_] = m; nodes[name_] = n
	add_child(n)
	RenderingServer.canvas_item_set_custom_rect(n.get_canvas_item(), true, Rect2(0, 0, Sim.W * T, Sim.H * T))

func setup(s: Sim, atlas_: ImageTexture, big_: ImageTexture) -> void:
	sim = s; atlas = atlas_; big = big_
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var ground := ColorRect.new()
	ground.size = Vector2(Sim.W, Sim.H) * T; ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new(); sh.code = GROUND
	var gm := ShaderMaterial.new(); gm.shader = sh
	gm.set_shader_parameter("kinds", ImageTexture.create_from_image(Image.create_from_data(Sim.W, Sim.H, false, Image.FORMAT_R8, sim.ground)))
	ground.material = gm; mats["ground"] = gm
	add_child(ground)
	_layer("belts", BELT)
	_layer("items", ITEMS, false)
	buildings = Node2D.new(); buildings.draw.connect(_draw_buildings); add_child(buildings)
	_layer("lamps", LAMPS)
	_layer("arms", ARMS)
	mats.items.set_shader_parameter("atlas", atlas); mats.arms.set_shader_parameter("atlas", atlas)

func use(s: Sim) -> void:                                  # another valley, for loading
	sim = s; _version = -1; _tick = -1

func _pad(a: PackedInt32Array) -> PackedByteArray:
	var b := a.to_byte_array()
	b.resize(maxi(1, (a.size() + WIDE - 1) / WIDE) * WIDE * 4)
	return b

func _send(name_: String, b: PackedByteArray, targets: Array) -> void:
	var h := b.size() / 4 / WIDE
	var img := Image.create_from_data(WIDE, h, false, Image.FORMAT_RGBA8, b)
	if tex.has(name_) and tex[name_].get_height() == h: tex[name_].update(img)
	else:
		tex[name_] = ImageTexture.create_from_image(img)
		for t: Array in targets: mats[t[0]].set_shader_parameter(t[1], tex[name_])

func refresh(running: bool) -> void:                       # once per picture
	if _version != sim.belt_version: _rebuild()
	if _tick != sim.tick or _version != sim.belt_version:
		_version = sim.belt_version; _tick = sim.tick
		if sim.pc > 0:
			_send("gap", _pad(sim.gap), [["items", "gaps"]])
			_send("kind", _pad(sim.kind), [["items", "kinds"]])
			var one := _pad(sim.head)
			var len_ := sim.pc_n
			var all := one.duplicate()
			all.append_array(_pad(sim.cnt)); all.append_array(_pad(sim.mov)); all.append_array(_pad(sim.l_v))
			var last := _pad(len_); last.resize(one.size()); all.append_array(last)
			_send("lane", all, [["items", "lanes"]])
			mats.items.set_shader_parameter("part", one.size() / 4)
		_send("left", _pad(sim.e_left), [["arms", "left"], ["lamps", "left"]])
		_send("hold", _pad(sim.e_hold), [["arms", "hold"]])
		_send("mood", _pad(sim.e_state), [["arms", "mood"], ["lamps", "mood"]])
		mats.arms.set_shader_parameter("swing", 8.0 if sim.has_tech("arms") else 15.0)
	var b := back if running else 0.0
	_phase = fposmod((sim.tick - b) * 12.0 * sim.tune_belt / 100.0 / 240.0, 64.0)
	mats.belts.set_shader_parameter("phase", _phase)
	mats.items.set_shader_parameter("back", b); mats.arms.set_shader_parameter("back", b)
	mats.lamps.set_shader_parameter("pulse", fposmod(clock, TAU * 8)); mats.ground.set_shader_parameter("flow", fposmod(clock, 1000.0))

func _fill(name_: String, data: PackedFloat32Array, n: int) -> void:
	var m: MultiMesh = nodes[name_].multimesh
	m.instance_count = 0
	m.instance_count = n
	if n > 0: m.buffer = data

func _rebuild() -> void:
	var b := PackedFloat32Array()
	var n := 0
	var cells := sim.pc_cell.duplicate()
	for p in sim.pc:
		for i in sim.pc_n[p]:
			var c := sim.pc_cell[p * 12 + i]
			if c & Sim.HIDDEN: continue
			var tile := c & 0x3FFF
			var type := sim.e_type[sim.occ[tile]]
			var look := 1 if type == Data.TUNNEL_IN else (2 if type == Data.TUNNEL_OUT else 0)
			if look > 0: cells[p * 12 + i] = c | look << 21
			b.append_array([T, 0, 0, (tile % Sim.W + 0.5) * T, 0, T, 0, (tile / Sim.W + 0.5) * T, (c >> 16) & 3, (c >> 18) & 3, look, sim.pc_tier[p]]); n += 1
	var lamps := PackedFloat32Array()
	var nl := 0
	for id in range(1, sim.e_type.size()):
		var type := sim.e_type[id]
		if type == Data.SPLITTER:
			b.append_array([T, 0, 0, (sim.e_x[id] + 0.5) * T, 0, T, 0, (sim.e_y[id] + 0.5) * T, sim.e_dir[id], sim.e_dir[id], 3, 0]); n += 1
		elif type >= Data.RIG and type <= Data.ACADEMY and type != Data.WHEEL and type != Data.STORE:
			var s := Data.size_of(type, sim.e_dir[id])
			var time := 90000.0
			if type <= Data.HALL and sim.e_opt[id] > 0: time = Data.RECIPES[sim.e_opt[id]][1] * 30000.0
			elif type == Data.REACTOR: time = 180.0
			lamps.append_array([1, 0, 0, (sim.e_x[id] + s.x / 2.0) * T, 0, 1, 0, (sim.e_y[id] + s.y / 2.0) * T, id, time, s.x, s.y]); nl += 1
	_fill("belts", b, n); _fill("lamps", lamps, nl)
	var arms := PackedFloat32Array()
	for part in 3:
		for id in sim.arm: arms.append_array([1, 0, 0, (sim.e_x[id] + 0.5) * T, 0, 1, 0, (sim.e_y[id] + 0.5) * T, id, part, sim.e_dir[id], 0])
	_fill("arms", arms, sim.arm.size() * 3)
	var want := sim.pc * 128                               # one instance per place on a lane, the card skips the empty ones
	var m: MultiMesh = nodes.items.multimesh
	if m.instance_count < want:
		var room := (want / 16384 + 1) * 16384
		var f := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0])
		while f.size() < room * 8: f.append_array(f)
		m.instance_count = 0; m.instance_count = room; m.buffer = f.slice(0, room * 8)
	m.visible_instance_count = want
	nodes.items.visible = want > 0
	if sim.pc > 0: _send("cell", _pad(cells), [["items", "cells"]])
	buildings.queue_redraw()

static func big_cell(type: int) -> Rect2:                  # place of a building in the big picture; every cell is 192 pixels
	var i := type - Data.RIG
	var s := Data.size_of(type, 0)
	return Rect2(i % 4 * 192, i / 4 * 192, 192.0 * s.x / maxi(s.x, s.y), 192.0 * s.y / maxi(s.x, s.y))

static func small_cell(i: int) -> Rect2:
	return Rect2(i % 8 * 64, i / 8 * 64, 64, 64)

func picture(ci: CanvasItem, type: int, x: float, y: float, dir: int, opt: int, tint := Color.WHITE) -> void:     # one building at a tile
	var s := Data.size_of(type, dir)
	var r := Rect2(x * T, y * T, s.x * T, s.y * T)
	if type < Data.RIG:
		ci.draw_set_transform(r.get_center(), (dir - 1) * PI / 2 if type != Data.ARM else dir * PI / 2 - PI / 4)
		ci.draw_texture_rect_region(atlas, Rect2(-T / 2, -T / 2, T, T), small_cell(32 + type), tint)
		ci.draw_set_transform(Vector2.ZERO)
		return
	if type == Data.WHEEL and dir & 1:
		ci.draw_set_transform(r.get_center(), PI / 2)
		ci.draw_texture_rect_region(big, Rect2(-T, -1.5 * T, 2 * T, 3 * T), big_cell(type), tint)
		ci.draw_set_transform(Vector2.ZERO)
	else: ci.draw_texture_rect_region(big, r, big_cell(type), tint)
	if opt > 0 and type <= Data.HALL:
		var k := T * (1.05 if s.x > 2 else 0.8)
		ci.draw_circle(r.get_center(), k * 0.62, Color(0.01, 0.08, 0.1, 0.78 * tint.a), true, -1, true)
		ci.draw_texture_rect_region(atlas, Rect2(r.get_center() - Vector2(k, k) / 2, Vector2(k, k)), small_cell(opt), tint)
	if type == Data.RIG or type == Data.GROVE:             # where the pieces come out
		var d := Vector2(Data.DX[dir], Data.DY[dir])
		var c := r.get_center() + d * T * 1.3
		var side := Vector2(-d.y, d.x) * T * 0.3
		ci.draw_colored_polygon(PackedVector2Array([c - side, c + side, c + d * T * 0.36]), Color(Look.ACCENT, tint.a))

func _draw_buildings() -> void:
	for id in range(1, sim.e_type.size()):
		var type := sim.e_type[id]
		if type >= Data.RIG: picture(buildings, type, sim.e_x[id], sim.e_y[id], sim.e_dir[id], sim.e_opt[id] if type != Data.DOCK else 0)
	var font := ThemeDB.fallback_font
	for id in range(1, sim.e_type.size()):
		if sim.e_type[id] == Data.DOCK:
			buildings.draw_string(font, Vector2(sim.e_x[id] + 0.2, sim.e_y[id] + 2.55) * T, Data.PASS_NAME[sim.e_opt[id]], HORIZONTAL_ALIGNMENT_CENTER, 4.6 * T, 20, Look.TEXT)
		elif sim.e_type[id] == Data.STORE:
			buildings.draw_string(font, Vector2(sim.e_x[id] - 1, sim.e_y[id] + 3.6) * T, "Storehouse", HORIZONTAL_ALIGNMENT_CENTER, 5 * T, 16, Look.GOLD)
