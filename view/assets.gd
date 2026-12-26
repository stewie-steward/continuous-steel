# Every picture of the game in one list for the asset sheet. Items and buildings come from the same atlas and the
# same tables the game reads, the ground, the belts and the front are drawn by the game's own code.
extends Node
const Data := preload("res://rules/data.gd")
const Front := preload("res://rules/front.gd")
const Sim := preload("res://rules/sim.gd")
const Look := preload("res://view/look.gd")
const Map := preload("res://view/map.gd")
const Strip := preload("res://view/strip.gd")
const Style := preload("res://menu/style.gd")
const T := 48.0                                            # a tile as large as at the start of a game
const PIECE := 4                                           # tiles of one kind of ground

class Stub extends Node:                                   # what the front strip asks of a game
	var sim: RefCounted
	var main: Node
	var frozen := true

var host: Node                                             # view/main.gd
var _ground: SubViewport
var _works: SubViewport
var _front: SubViewport
var _sim: Sim
var _map: Map
var _acc := 0.0

func _view(size: Vector2i) -> SubViewport:
	var v := SubViewport.new()
	v.size = size; v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(v)
	return v

func make() -> void:
	# ground: a map that holds one square of every kind, in the game's own shader
	var kinds := PackedByteArray(); kinds.resize(Sim.W * Sim.H)
	for k in Data.GROUND_NAME.size():
		for x in PIECE + 2:
			for y in PIECE + 2: kinds[y * Sim.W + k * (PIECE + 2) + x] = k
	_ground = _view(Vector2i(Data.GROUND_NAME.size() * (PIECE + 2) * 32, PIECE * 32))
	var rect := ColorRect.new(); rect.size = Vector2(Sim.W, Sim.H) * 32.0
	var sh := Shader.new(); sh.code = Map.GROUND
	var m := ShaderMaterial.new(); m.shader = sh
	m.set_shader_parameter("kinds", ImageTexture.create_from_image(Image.create_from_data(Sim.W, Sim.H, false, Image.FORMAT_R8, kinds)))
	rect.material = m; _ground.add_child(rect)
	# a small works: rig, belt, splitter, tunnel, arm and furnace, running in the game's rules and drawn by its map
	_sim = Sim.new(1)
	_sim.act({"op": "gift", "stock": {Data.JEWEL_STEEL: 300}, "tech": Data.TECH_ORDER.duplicate()})
	_sim.act({"op": "build", "l": [Data.WHEEL, 44, 53, 0, 0, Data.WHEEL, 46, 53, 0, 0, Data.RIG, 14, 33, 1, 0]})
	var l: Array = []
	for x in range(17, 30): l.append_array([Data.BELT, x, 34, 1, 0])
	l.append_array([Data.SPLITTER, 22, 34, 1, 0, Data.BELT, 22, 33, 0, 0, Data.BELT, 22, 32, 1, 0, Data.TUNNEL_IN, 23, 32, 1, 0, Data.TUNNEL_OUT, 26, 32, 1, 0, Data.BELT, 27, 32, 1, 0, Data.BELT, 28, 32, 1, 1,
		Data.ARM, 25, 35, 2, 0, Data.TATARA, 24, 36, 0, Data.COPPER_BAR])
	_sim.act({"op": "build", "l": l})
	for i in 900: _sim.step()
	_works = _view(Vector2i(16 * 32, 8 * 32)); _works.transparent_bg = false
	_map = Map.new(); _map.position = Vector2(-13, -31) * 32.0; _works.add_child(_map)
	_map.setup(_sim, host.atlas.small, host.atlas.big)
	# the front at the top of the screen, from a valley in the middle of the war
	var stub := Stub.new(); stub.main = host; stub.sim = load("res://rules/plan.gd").make("60")
	add_child(stub)
	_front = _view(Vector2i(1200, int(Strip.TALL)))
	var strip := Strip.new(); strip.game = stub; strip.size = Vector2(1200, Strip.TALL); _front.add_child(strip)
	strip.sample()
	await RenderingServer.frame_post_draw

func _process(delta: float) -> void:
	if _map == null: return
	_acc += minf(delta, 0.1) * Data.STEPS
	while _acc >= 1.0: _sim.step(); _acc -= 1.0
	_map.back = 1.0 - _acc; _map.clock += delta
	_map.refresh(true)

func ground(ci: CanvasItem, r: Rect2) -> void:             # the valley floor behind every picture
	ci.draw_texture_rect_region(_ground.get_texture(), r, Rect2(4, 4, minf(r.size.x * 0.4, PIECE * 32 - 8), minf(r.size.y * 0.4, PIECE * 32 - 8)))

func _tex(tex: Texture2D, from: Rect2, size: Vector2) -> Callable:
	return func(ci: CanvasItem, at: Vector2, _t: float) -> void:
		ci.draw_texture_rect_region(tex, Rect2(at - Vector2(size.x * 0.5, size.y), size), from)

func entries() -> Array:
	var out: Array = []
	for k in range(1, Data.ITEMS):
		out.append({"group": "GOODS", "name": Data.ITEM_NAME[k], "size": Vector2(64, 64), "draw": _tex(host.atlas.small, Map.small_cell(k), Vector2(64, 64))})
	for t in range(1, Data.TYPES):
		var s := Data.size_of(t, 0)
		var size := Vector2(s) * T
		var name_: String = Data.BUILD[t][0] if t != Data.DOCK else "Dock"
		if t >= Data.RIG: out.append({"group": "BUILDINGS", "name": name_, "size": size, "draw": _tex(host.atlas.big, Map.big_cell(t), size)})
		else: out.append({"group": "BELTS AND ARMS", "name": name_, "size": size, "draw": _tex(host.atlas.small, Map.small_cell(32 + t), size)})
	for k in Data.GROUND_NAME.size():
		out.append({"group": "GROUND", "name": Data.GROUND_NAME[k], "size": Vector2(PIECE, PIECE) * 32.0, "draw": _tex(_ground.get_texture(), Rect2(k * (PIECE + 2) * 32, 0, PIECE * 32, PIECE * 32), Vector2(PIECE, PIECE) * 32.0)})
	out.append({"group": "IN MOTION", "name": "belts, splitter, tunnel, arm and lamps", "size": Vector2(1024, 512),
		"draw": _tex(_works.get_texture(), Rect2(Vector2.ZERO, Vector2(_works.size)), Vector2(1024, 512))})
	out.append({"group": "THE FRONT", "name": "passes, castles, depots", "size": Vector2(1200, Strip.TALL), "draw": _tex(_front.get_texture(), Rect2(Vector2.ZERO, Vector2(_front.size)), Vector2(1200, Strip.TALL))})
	for i in Look.STATE_NAME.size():
		var col := Look.STATE_COLOR[i]
		out.append({"group": "LAMPS AND MARKS", "name": Look.STATE_NAME[i], "size": Vector2(96, 96), "draw": func(ci: CanvasItem, at: Vector2, t: float) -> void:
			var r := Rect2(at - Vector2(48, 96), Vector2(96, 96))
			ci.draw_rect(r, Color(col, 0.38)); ci.draw_rect(r, col, false, 4.0)
			ci.draw_circle(r.get_center(), 12.0 + 2.0 * sin(t * 4.0), col, true, -1.0, true)})
	for a: Array in [["can be built", Look.OK], ["would not work", Look.GOLD], ["no room", Look.DANGER], ["guide points here", Look.GOLD]]:
		var col: Color = a[1]
		out.append({"group": "LAMPS AND MARKS", "name": a[0], "size": Vector2(96, 96), "draw": func(ci: CanvasItem, at: Vector2, _t: float) -> void:
			ci.draw_rect(Rect2(at - Vector2(48, 96), Vector2(96, 96)), col, false, 4.0)})
	out.append({"group": "PICTURES", "name": "menu picture (a third)", "size": Vector2(host.PICTURE.get_size()) / 3.0, "draw": _tex(host.PICTURE, Rect2(Vector2.ZERO, host.PICTURE.get_size()), Vector2(host.PICTURE.get_size()) / 3.0)})
	return out
