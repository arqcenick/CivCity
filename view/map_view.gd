class_name MapView
extends Node2D
## Draws the World: tile layers when zoomed in, a one-pixel-per-tile overview when zoomed out.

const STRATEGIC_ZOOM := 0.3

var world: World
var ground: TileMapLayer
var deposits: TileMapLayer
var overview: Sprite2D
var markers: SiteMarkers


func build(w: World) -> void:
	for c in get_children():
		c.queue_free()
	world = w
	var ts := TileArt.build_tileset()
	ground = TileMapLayer.new()
	ground.tile_set = ts
	add_child(ground)
	deposits = TileMapLayer.new()
	deposits.tile_set = ts
	add_child(deposits)
	for y in w.height:
		for x in w.width:
			var i := w.idx(x, y)
			ground.set_cell(Vector2i(x, y), 0, Vector2i(w.terrain[i], 0))
			if w.deposit[i] != World.Deposit.NONE:
				deposits.set_cell(Vector2i(x, y), 0, Vector2i(w.deposit[i] - 1, 1))

	# Texel (x, y) of the overview lands exactly on the diamond of cell (x, y).
	overview = Sprite2D.new()
	overview.texture = ImageTexture.create_from_image(TileArt.overview_image(w))
	overview.centered = false
	var bx := Vector2(TileArt.TILE.x / 2.0, TileArt.TILE.y / 2.0)
	var by := Vector2(-TileArt.TILE.x / 2.0, TileArt.TILE.y / 2.0)
	overview.transform = Transform2D(bx, by, ground.map_to_local(Vector2i.ZERO) - (bx + by) * 0.5)
	overview.visible = false
	add_child(overview)

	markers = SiteMarkers.new()
	markers.world = w
	markers.layer = ground
	add_child(markers)


func set_zoom(z: float) -> void:
	var strategic := z < STRATEGIC_ZOOM
	ground.visible = not strategic
	deposits.visible = not strategic
	overview.visible = strategic
	markers.zoom = z
	markers.queue_redraw()


func cell_at_mouse() -> Vector2i:
	return ground.local_to_map(ground.get_local_mouse_position())


func bounds() -> Rect2:
	var r := Rect2(ground.map_to_local(Vector2i.ZERO), Vector2.ZERO)
	for c in [Vector2i(world.width - 1, 0), Vector2i(0, world.height - 1), Vector2i(world.width - 1, world.height - 1)]:
		r = r.expand(ground.map_to_local(c))
	return r
