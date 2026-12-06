class_name MapView
extends Node2D
## Draws the game: tile layers and y-sorted sprites when zoomed in, a one-pixel-per-tile
## overview when zoomed out, optional coverage overlays and the tool preview.
## refresh() redraws only the tiles the sim marked in game.changed.

const STRATEGIC_ZOOM := 0.3
const OVERLAYS := ["", "territory", "water", "store", "faith", "guard", "health", "flood", "mill"]
const OVERLAY_COLORS := {"health": Color(0.3, 0.9, 0.5, 0.45), "water": Color(0.2, 0.5, 1.0, 0.45), "store": Color(0.95, 0.7, 0.2, 0.45),
	"faith": Color(0.8, 0.4, 0.9, 0.45), "guard": Color(0.9, 0.25, 0.2, 0.45), "mill": Color(0.95, 0.9, 0.4, 0.45)}

var game: Game
var world: World
var ground: TileMapLayer
var deposits: TileMapLayer
var lots: TileMapLayer
var roads: TileMapLayer
var things: Node2D
var overview: Sprite2D
var overview_img: Image
var overlay: Sprite2D
var overlay_img: Image
var overlay_mode := ""
var preview: MapPreview
var markers: SiteMarkers
var carts: Carts
var lot_sprites := {}       # tile index -> Sprite2D
var building_sprites := {}  # building id -> Sprite2D
var strategic := false


func build(g: Game) -> void:
	for c in get_children():
		c.queue_free()
	lot_sprites.clear()
	building_sprites.clear()
	game = g
	world = g.world
	var ts := TileArt.build_tileset()
	ground = _layer(ts)
	deposits = _layer(ts)
	lots = _layer(ts)
	roads = _layer(ts)
	things = Node2D.new()
	things.y_sort_enabled = true
	add_child(things)
	for i in world.terrain.size():
		_paint(i)
	_sync_buildings()
	g.changed.clear()

	overview_img = TileArt.overview_image(world)
	overview = _iso_sprite(overview_img)
	overview.visible = false
	overlay_img = Image.create(world.width, world.height, false, Image.FORMAT_RGBA8)
	overlay = _iso_sprite(overlay_img)
	overlay.visible = false
	preview = MapPreview.new()
	preview.layer = ground
	add_child(preview)
	carts = Carts.new()
	carts.layer = ground
	add_child(carts)
	markers = SiteMarkers.new()
	markers.game = g
	markers.layer = ground
	add_child(markers)


func _layer(ts: TileSet) -> TileMapLayer:
	var l := TileMapLayer.new()
	l.tile_set = ts
	add_child(l)
	return l


## A sprite whose texel (x, y) lands on the diamond of cell (x, y).
func _iso_sprite(img: Image) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = ImageTexture.create_from_image(img)
	s.centered = false
	var bx := Vector2(TileArt.TILE.x / 2.0, TileArt.TILE.y / 2.0)
	var by := Vector2(-TileArt.TILE.x / 2.0, TileArt.TILE.y / 2.0)
	s.transform = Transform2D(bx, by, ground.map_to_local(Vector2i.ZERO) - (bx + by) * 0.5)
	add_child(s)
	return s


func refresh() -> void:
	var touched := {}
	for i in game.changed:
		touched[i] = true
		var c := _cell(i)
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var p: Vector2i = c + d
			if world.inb(p):
				touched[world.idx(p.x, p.y)] = true  # neighbours' road shapes may change
	for i in touched:
		_paint(i)
		if game.changed.has(i):
			overview_img.set_pixelv(_cell(i), TileArt.overview_color(world, i))
	if not game.changed.is_empty():
		overview.texture.update(overview_img)
	game.changed.clear()
	_sync_buildings()
	if overlay_mode != "":
		_draw_overlay()
	carts.set_flows(game)
	markers.queue_redraw()


@warning_ignore("integer_division")
func _cell(i: int) -> Vector2i:
	return Vector2i(i % world.width, i / world.width)


func _paint(i: int) -> void:
	var c := _cell(i)
	ground.set_cell(c, 0, Vector2i(world.terrain[i], 0))
	if world.deposit[i] != World.Deposit.NONE and world.zone[i] == 0 and world.building[i] < 0:
		deposits.set_cell(c, 0, Vector2i(world.deposit[i] - 1, 1))
	else:
		deposits.erase_cell(c)
	var r := world.road[i]
	if r > 0:
		roads.set_cell(c, 0, Vector2i(_road_mask(c), TileArt.ROW_ROAD + r - 1))
	else:
		roads.erase_cell(c)
	var lot := -1
	var z := world.zone[i]
	if world.burning[i] > 0:
		lot = TileArt.LOT_FIRE
	elif r > 0 and world.terrain[i] == World.Terrain.RIVER:
		lot = TileArt.LOT_BRIDGE
	elif z == World.Zone.FARM and world.level[i] > 0:
		lot = TileArt.LOT_FIELD if Defs.FIELD_MULT.has(world.terrain[i]) else TileArt.LOT_PASTURE
	elif z > 0 and world.level[i] == 0:
		lot = TileArt.LOT_HOUSING + z - 1
	if lot >= 0:
		lots.set_cell(c, 0, Vector2i(lot, TileArt.ROW_LOT))
	else:
		lots.erase_cell(c)
	var id := Sprites.lot_sprite(world, i) if world.burning[i] == 0 else ""
	if world.wall[i] > 0:
		id = ["", "wall", "wall2"][world.wall[i]]
	var spr: Sprite2D = lot_sprites.get(i)
	if id == "":
		if spr != null:
			spr.queue_free()
			lot_sprites.erase(i)
		return
	if spr == null:
		spr = Sprite2D.new()
		spr.centered = false
		things.add_child(spr)
		lot_sprites[i] = spr
	_place_sprite(spr, Sprites.get_texture(id), c, 1)


func _road_mask(c: Vector2i) -> int:
	var m := 0
	var dirs := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
	for k in 4:
		var p: Vector2i = c + dirs[k]
		if world.inb(p) and world.road[world.idx(p.x, p.y)] > 0:
			m |= 1 << k
	return m


## Bottom vertex of the footprint at the bottom centre of the texture (the sprite contract).
func _place_sprite(spr: Sprite2D, tex: Texture2D, top_left: Vector2i, size: int) -> void:
	spr.texture = tex
	spr.position = ground.map_to_local(top_left + Vector2i(size - 1, size - 1)) + Vector2(0, TileArt.TILE.y / 2.0)
	spr.offset = Vector2(-tex.get_width() / 2.0, -tex.get_height())


func _sync_buildings() -> void:
	for b in game.buildings:
		if b != null and not building_sprites.has(b.id):
			var spr := Sprite2D.new()
			spr.centered = false
			things.add_child(spr)
			_place_sprite(spr, Sprites.get_texture(b.type, b.size), b.pos, b.size)
			building_sprites[b.id] = spr
	for bid in building_sprites.keys():
		if game.buildings[bid] == null:
			building_sprites[bid].queue_free()
			building_sprites.erase(bid)


func set_overlay(mode: String) -> void:
	overlay_mode = mode
	overlay.visible = mode != ""
	if mode != "":
		_draw_overlay()


func _draw_overlay() -> void:
	overlay_img.fill(Color(0, 0, 0, 0))
	if overlay_mode == "territory":
		for i in world.owner.size():
			var sid := world.owner[i]
			if sid >= 0:
				overlay_img.set_pixelv(_cell(i), Color(game.polities[game.settlements[sid].polity].color, 0.3))
	elif overlay_mode == "flood":
		# Floodplain shaded by its settlement's flood risk (green where a levee covers it);
		# brown where forest was cut: the upstream clearings that feed the floods.
		var levee: PackedByteArray = game.cover.get("levee", PackedByteArray())
		for i in world.terrain.size():
			if world.cleared[i] == 1:
				overlay_img.set_pixelv(_cell(i), Color(0.55, 0.35, 0.15, 0.55))
			elif world.terrain[i] == World.Terrain.FLOODPLAIN and world.owner[i] >= 0:
				if not levee.is_empty() and levee[i] == 1:
					overlay_img.set_pixelv(_cell(i), Color(0.3, 0.9, 0.4, 0.45))
				else:
					var risk := game.settlements[world.owner[i]].flood_risk
					overlay_img.set_pixelv(_cell(i), Color(0.2, 0.4, 1.0, clampf(0.2 + risk * 1.5, 0.2, 0.8)))
	elif game.cover.has(overlay_mode):
		var a: PackedByteArray = game.cover[overlay_mode]
		var col: Color = OVERLAY_COLORS[overlay_mode]
		for i in a.size():
			if a[i] == 1:
				overlay_img.set_pixelv(_cell(i), col)
	overlay.texture.update(overlay_img)


func set_zoom(z: float) -> void:
	strategic = z < STRATEGIC_ZOOM
	for n in [ground, deposits, lots, roads, things, carts]:
		n.visible = not strategic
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
