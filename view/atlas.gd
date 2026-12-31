# Draws all pictures once at the start and keeps them as textures with smaller copies for zooming out.
extends Node
const Data := preload("res://rules/data.gd")
const Look := preload("res://view/look.gd")
const Map := preload("res://view/map.gd")

var small: ImageTexture
var big: ImageTexture

func make() -> void:
	small = await _shot(Vector2i(512, 512), func(ci: CanvasItem) -> void:
		for i in range(1, Data.ITEMS): Look.item(ci, i, Map.small_cell(i).position + Vector2(3, 3), 58)
		for t in range(1, Data.TYPES):
			var s := Data.size_of(t, 0)
			Look.building(ci, t, Map.small_cell(32 + t).position + Vector2(2, 2) + Vector2(maxi(s.x, s.y) - s.x, maxi(s.x, s.y) - s.y) * 30.0 / maxi(s.x, s.y), 60.0 / maxi(s.x, s.y)))
	big = await _shot(Vector2i(768, 576), func(ci: CanvasItem) -> void:
		for t in range(Data.RIG, Data.TYPES):
			var s := Data.size_of(t, 0)
			Look.building(ci, t, Map.big_cell(t).position, 192.0 / maxi(s.x, s.y)))

func _shot(size: Vector2i, paint: Callable) -> ImageTexture:
	if DisplayServer.get_name() == "headless": return ImageTexture.create_from_image(Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8))      # tests without a screen: nothing is drawn there
	var v := SubViewport.new()
	v.size = size; v.transparent_bg = true; v.render_target_update_mode = SubViewport.UPDATE_ONCE
	var n := Node2D.new()
	n.draw.connect(func() -> void: paint.call(n))
	v.add_child(n); add_child(v)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := v.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8); img.fix_alpha_edges(); img.generate_mipmaps()
	v.queue_free()
	return ImageTexture.create_from_image(img)

func icon(i: int) -> AtlasTexture:                         # an item, or 32 + a building
	var a := AtlasTexture.new()
	a.atlas = small; a.region = Map.small_cell(i)
	return a
