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


## Atlas rows: 0 terrain, 1 deposits, 2-4 roads by tier (16 neighbour masks), 5 lots
## (see LOT_*), all 64x32 flat diamonds.
const ROW_ROAD := 2
const ROW_LOT := 5
enum { LOT_FIELD, LOT_PASTURE, LOT_HOUSING, LOT_FARM, LOT_WORKSHOP, LOT_MARKET, LOT_FIRE, LOT_BRIDGE, LOT_RUBBLE }
const LOT_COUNT := 9
const ZONE_TINT := [Color(0, 0, 0, 0), Color(0.3, 0.8, 0.3, 0.45), Color(0.9, 0.8, 0.2, 0.45), Color(0.9, 0.5, 0.2, 0.45), Color(0.3, 0.5, 0.95, 0.45)]
const ROAD_COLORS := [Color(), Color(0.55, 0.42, 0.28), Color(0.68, 0.58, 0.42), Color(0.62, 0.62, 0.6)]


static func build_tileset() -> TileSet:
	var terrains := World.Terrain.size()
	var img := Image.create(TILE.x * 16, TILE.y * 6, false, Image.FORMAT_RGBA8)
	for t in terrains:
		_draw_terrain(img, Vector2i(t * TILE.x, 0), t)
	for d in range(1, World.Deposit.size()):
		_draw_deposit(img, Vector2i((d - 1) * TILE.x, TILE.y), DEPOSIT_COLORS[d])
	for tier in range(1, 4):
		for mask in 16:
			_draw_road(img, Vector2i(mask * TILE.x, (ROW_ROAD + tier - 1) * TILE.y), mask, ROAD_COLORS[tier], tier)
	_draw_lots(img, Vector2i(0, ROW_LOT * TILE.y))
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(img)
	src.texture_region_size = TILE
	for t in terrains:
		src.create_tile(Vector2i(t, 0))
	for d in range(1, World.Deposit.size()):
		src.create_tile(Vector2i(d - 1, 1))
	for row in range(ROW_ROAD, ROW_ROAD + 3):
		for mask in 16:
			src.create_tile(Vector2i(mask, row))
	for k in LOT_COUNT:
		src.create_tile(Vector2i(k, ROW_LOT))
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
			img.set_pixel(x, y, overview_color(w, w.idx(x, y)))
	return img


## One pixel of the strategic map: what the player built wins over terrain.
static func overview_color(w: World, i: int) -> Color:
	if w.wall[i] > 0:
		return Color(0.3, 0.22, 0.15)
	if w.building[i] >= 0:
		return Color(0.85, 0.82, 0.75)
	if w.road[i] > 0:
		return ROAD_COLORS[w.road[i]].darkened(0.2)
	if w.zone[i] > 0:
		var t: Color = ZONE_TINT[w.zone[i]]
		return Color(t, 1.0).darkened(0.1 if w.level[i] > 0 else 0.35)
	if w.deposit[i] != World.Deposit.NONE:
		return DEPOSIT_COLORS[w.deposit[i]]
	return TERRAIN_COLORS[w.terrain[i]]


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


## Road arms from the tile centre toward each connected neighbour.
## Mask bits: 1 = +x (screen down-right), 2 = +y (down-left), 4 = -x (up-left), 8 = -y (up-right).
static func _draw_road(img: Image, at: Vector2i, mask: int, color: Color, tier: int) -> void:
	var centre := Vector2(32, 16)
	var ends := [Vector2(48, 24), Vector2(16, 24), Vector2(16, 8), Vector2(48, 8)]
	var half := 5.0 + tier
	var segs: Array[Vector2] = []
	for k in 4:
		if mask & (1 << k):
			segs.append(ends[k])
	for py in TILE.y:
		for px in TILE.x:
			if not _in_diamond(px, py):
				continue
			var p := Vector2(px + 0.5, py + 0.5)
			var d := (p - centre) * Vector2(0.5, 1.0)
			var on := d.length() * 2.0 < half * 0.9
			for e in segs:
				var q := Geometry2D.get_closest_point_to_segment(p, centre, e)
				if ((p - q) * Vector2(0.5, 1.0)).length() * 2.0 < half * 0.9:
					on = true
			if on:
				var c := color
				var h := ((px * 7919) ^ (py * 104729)) & 0xff
				if tier == 3 and (px + py * 2) % 6 == 0:
					c = color.darkened(0.25)  # paving joints
				elif h < 30:
					c = color.darkened(0.1)
				img.set_pixelv(at + Vector2i(px, py), c)


static func _draw_lots(img: Image, at: Vector2i) -> void:
	for k in LOT_COUNT:
		var o := at + Vector2i(k * TILE.x, 0)
		for py in TILE.y:
			for px in TILE.x:
				if not _in_diamond(px, py):
					continue
				var c := Color(0, 0, 0, 0)
				var edge := not _in_diamond(px - 2, py) or not _in_diamond(px + 2, py) or not _in_diamond(px, py - 1) or not _in_diamond(px, py + 1)
				match k:
					LOT_FIELD:
						c = Color(0.78, 0.68, 0.32) if (px - 2 * py) % 5 < 2 else Color(0.6, 0.62, 0.25)
					LOT_PASTURE:
						c = Color(0.45, 0.62, 0.3)
						if (px * 31 + py * 17) % 97 < 3:
							c = Color(0.95, 0.95, 0.9)  # sheep
					LOT_HOUSING, LOT_FARM, LOT_WORKSHOP, LOT_MARKET:
						var tint: Color = ZONE_TINT[k - LOT_HOUSING + 1]
						c = tint if edge else Color(tint, tint.a * 0.35)
					LOT_FIRE:
						c = Color(0.95, 0.45 + 0.3 * float((px * py) % 3 == 0), 0.1, 0.9) if (px + py) % 3 != 0 else Color(0.2, 0.15, 0.1, 0.9)
					LOT_BRIDGE:
						c = Color(0.45, 0.32, 0.2) if px % 4 != 0 else Color(0.3, 0.2, 0.12)
					LOT_RUBBLE:
						c = Color(0.35, 0.3, 0.27) if (px * 13 + py * 7) % 5 < 2 else Color(0.5, 0.45, 0.4)
				img.set_pixelv(o + Vector2i(px, py), c)


## Placeholder iso block on an n x n footprint: walls of height h and a pyramid roof.
## Returns an image following the sprite contract (width 64n, footprint bottom vertex at bottom centre).
static func block(n: int, fill: float, h: int, wall: Color, roof: Color) -> Image:
	var w := TILE.x * n
	var foot_h := TILE.y * n
	var roof_h := int(12 * fill * n)
	var img := Image.create(w, foot_h + h + roof_h, false, Image.FORMAT_RGBA8)
	var base_y := img.get_height() - foot_h  # top of the footprint diamond in the image
	var cx := w / 2.0
	var hw := w / 2.0 * fill     # half width of the block's base diamond
	var hh := foot_h / 2.0 * fill
	var cy := base_y + foot_h / 2.0
	for py in img.get_height():
		for px in w:
			var x := px + 0.5 - cx
			var y := py + 0.5
			var c := Color(0, 0, 0, 0)
			# walls: the lower half of the base diamond extruded up by h
			var gy := cy + hh * (1.0 - absf(x) / hw) if absf(x) <= hw else -1.0
			if absf(x) <= hw and y <= gy and y >= gy - h:
				c = wall.darkened(0.25) if x > 0 else wall
			# roof: pyramid over the top diamond
			var top_cy := cy - h
			var d := absf(x) / hw + absf(y - top_cy) / hh if hw > 0 else 9.0
			var apex := top_cy - roof_h
			if y < top_cy and absf(x) <= hw * (y - apex) / (top_cy - apex):
				c = roof if x < 0 else roof.darkened(0.2)
			elif d <= 1.0:
				c = roof.lightened(0.1) if y < top_cy else roof
			img.set_pixel(px, py, c)
	_outline(img)
	return img


static func _outline(img: Image) -> void:
	var src: Image = img.duplicate()
	for py in img.get_height():
		for px in img.get_width():
			if src.get_pixel(px, py).a == 0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(px, py) + d
				if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height() or src.get_pixelv(q).a == 0:
					img.set_pixel(px, py, Color(0.12, 0.1, 0.08))
					break
