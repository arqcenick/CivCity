class_name TileArt
extends RefCounted
## Placeholder pixel art generated in code: 64x32 iso diamonds per terrain (atlas row 0)
## and small deposit markers (atlas row 1). Replaced later by the real art pipeline.

const TILE := Vector2i(64, 32)
const TERRAIN_COLORS := [
	Color(0.23, 0.44, 0.71),  # RIVER
	Color(0.56, 0.68, 0.29),  # FLOODPLAIN
	Color(0.37, 0.60, 0.27),  # GRASS
	Color(0.18, 0.42, 0.23),  # FOREST
	Color(0.54, 0.51, 0.32),  # HILLS
	Color(0.49, 0.48, 0.47),  # MOUNTAIN
]
const DEPOSIT_COLORS := [
	Color(0, 0, 0, 0),        # NONE
	Color(0.85, 0.83, 0.78),  # STONE
	Color(0.72, 0.33, 0.23),  # ORE
	Color(0.80, 0.54, 0.29),  # CLAY
	Color(0.62, 0.84, 0.90),  # TIN
]


static func build_tileset() -> TileSet:
	var terrains := World.Terrain.size()
	var img := Image.create(TILE.x * terrains, TILE.y * 2, false, Image.FORMAT_RGBA8)
	for t in terrains:
		_draw_terrain(img, Vector2i(t * TILE.x, 0), t)
	for d in range(1, World.Deposit.size()):
		_draw_deposit(img, Vector2i((d - 1) * TILE.x, TILE.y), DEPOSIT_COLORS[d])
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(img)
	src.texture_region_size = TILE
	for t in terrains:
		src.create_tile(Vector2i(t, 0))
	for d in range(1, World.Deposit.size()):
		src.create_tile(Vector2i(d - 1, 1))
	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = TILE
	ts.add_source(src, 0)
	return ts


## One pixel per tile, for the strategic zoom.
static func overview_image(w: World) -> Image:
	var img := Image.create(w.width, w.height, false, Image.FORMAT_RGBA8)
	for y in w.height:
		for x in w.width:
			var i := w.idx(x, y)
			var c: Color = TERRAIN_COLORS[w.terrain[i]]
			if w.deposit[i] != World.Deposit.NONE:
				c = DEPOSIT_COLORS[w.deposit[i]]
			img.set_pixel(x, y, c)
	return img


## Classic 2:1 diamond: row widths 4, 8, ... 64, ... 8, 4.
static func _in_diamond(px: int, py: int) -> bool:
	var dy := py if py < 16 else 31 - py
	var half := 2 * (dy + 1)
	return px >= 32 - half and px < 32 + half


static func _draw_terrain(img: Image, at: Vector2i, t: int) -> void:
	var base: Color = TERRAIN_COLORS[t]
	for py in TILE.y:
		for px in TILE.x:
			if not _in_diamond(px, py):
				continue
			var h := ((px * 73856093) ^ (py * 19349663) ^ (t * 83492791)) & 0xff
			var c := base.lightened(0.06) if h < 20 else (base.darkened(0.06) if h > 235 else base)
			match t:
				World.Terrain.RIVER:
					if (px + 3 * py) % 13 == 0:
						c = base.lightened(0.3)
				World.Terrain.FLOODPLAIN:
					if (px - 2 * py) % 6 == 0:
						c = base.darkened(0.12)  # furrows
				World.Terrain.HILLS:
					for bump in [Vector2(22, 17), Vector2(40, 13)]:
						var d := Vector2((px - bump.x) / 11.0, (py - bump.y) / 5.0)
						if d.length() < 1.0:
							c = base.lightened(0.15) if d.x + d.y < 0 else base.darkened(0.15)
				World.Terrain.MOUNTAIN:
					if py >= 3 and py <= 22 and absi(px - 32) <= (py - 3) * 1.4:
						c = base.lightened(0.18) if px < 32 else base.darkened(0.2)
						if py < 9:
							c = Color(0.92, 0.92, 0.95)
			img.set_pixelv(at + Vector2i(px, py), c)
	if t == World.Terrain.FOREST:
		for tree in [Vector2i(21, 15), Vector2i(41, 13), Vector2i(31, 20), Vector2i(33, 9)]:
			_blob(img, at + tree, 4, base.darkened(0.25), base.lightened(0.2))


static func _draw_deposit(img: Image, at: Vector2i, color: Color) -> void:
	for p in [Vector2i(27, 13), Vector2i(35, 15), Vector2i(30, 19)]:
		_blob(img, at + p, 2, color.darkened(0.6), color.lightened(0.3), color)


## Filled circle with a dark rim and a top-left highlight pixel.
static func _blob(img: Image, c: Vector2i, r: int, rim: Color, hi: Color, fill: Color = Color(0, 0, 0, 0)) -> void:
	var body := fill if fill.a > 0 else rim.lightened(0.25)
	for dy in range(-r - 1, r + 2):
		for dx in range(-r - 1, r + 2):
			var d2 := dx * dx + dy * dy
			if d2 <= (r + 1) * (r + 1):
				img.set_pixelv(c + Vector2i(dx, dy), body if d2 <= r * r else rim)
	img.set_pixelv(c + Vector2i(-r / 2, -r / 2), hi)
