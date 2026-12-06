class_name World
extends RefCounted
## State of the whole valley map. One packed array per field, indexed y * width + x.

enum Terrain { RIVER, FLOODPLAIN, GRASS, FOREST, HILLS, MOUNTAIN }
enum Deposit { NONE, STONE, ORE, CLAY, TIN }
enum Zone { NONE, HOUSING, FARM, WORKSHOP, MARKET }

const ACCESS_RADIUS := 3  # zones need a road within this many tiles

var width: int
var height: int
var map_seed: int
var terrain := PackedByteArray()
var elevation := PackedByteArray()  # 0..255
var deposit := PackedByteArray()
# Built layers
var road := PackedByteArray()        # 0 none, 1 path, 2 road, 3 paved
var road_access := PackedByteArray() # number of road tiles within ACCESS_RADIUS (capped at 255)
var zone := PackedByteArray()        # Zone
var level := PackedByteArray()       # development level of a zone tile, 0 = empty lot
var recipe := PackedByteArray()      # workshop recipe index + 1, 0 = none yet
var building := PackedInt32Array()   # building instance id, -1 = none
var owner := PackedInt32Array()      # settlement id whose radius covers the tile, -1 = none
var wall := PackedByteArray()        # 0 none, else wall tier
var inside := PackedByteArray()      # 1 if enclosed by walls
var burning := PackedByteArray()     # months left burning
var cleared := PackedByteArray()     # 1 where forest was cut down (the watershed remembers)
var start_site := Vector2i.ZERO
var rival_sites: Array[Vector2i] = []
var edge_links: Array[Dictionary] = []  # {pos: Vector2i, kind: String}


func _init(w: int, h: int, s: int) -> void:
	width = w
	height = h
	map_seed = s
	terrain.resize(w * h)
	terrain.fill(Terrain.GRASS)
	elevation.resize(w * h)
	elevation.fill(0)
	deposit.resize(w * h)
	deposit.fill(Deposit.NONE)
	road.resize(w * h)
	road_access.resize(w * h)
	zone.resize(w * h)
	level.resize(w * h)
	recipe.resize(w * h)
	wall.resize(w * h)
	inside.resize(w * h)
	burning.resize(w * h)  # Packed arrays resize with zeros
	cleared.resize(w * h)
	building.resize(w * h)
	building.fill(-1)
	owner.resize(w * h)
	owner.fill(-1)


func idx(x: int, y: int) -> int:
	return y * width + x


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height


func inb(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


## Sets a road tile and keeps road_access counts in step. Returns true if it changed.
func set_road(c: Vector2i, tier: int) -> bool:
	var i := idx(c.x, c.y)
	if road[i] == tier:
		return false
	var delta := (1 if tier > 0 else 0) - (1 if road[i] > 0 else 0)
	road[i] = tier
	if delta != 0:
		for dy in range(-ACCESS_RADIUS, ACCESS_RADIUS + 1):
			for dx in range(-ACCESS_RADIUS, ACCESS_RADIUS + 1):
				if in_bounds(c.x + dx, c.y + dy):
					var j := idx(c.x + dx, c.y + dy)
					road_access[j] = clampi(road_access[j] + delta, 0, 255)
	return true


func has_road_access(c: Vector2i) -> bool:
	return road_access[idx(c.x, c.y)] > 0


## Walls enclose tiles that cannot be reached from the map edge without crossing a wall.
## Wall tiles on roads are gates (closed to raiders, so still part of the circuit).
@warning_ignore("integer_division")
func recompute_inside() -> void:
	inside.fill(1)
	var queue: Array[int] = []
	for x in width:
		queue.append(idx(x, 0))
		queue.append(idx(x, height - 1))
	for y in height:
		queue.append(idx(0, y))
		queue.append(idx(width - 1, y))
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		if inside[i] == 0 or wall[i] > 0:
			continue
		inside[i] = 0
		var x := i % width
		var y := i / width
		if x > 0: queue.append(i - 1)
		if x < width - 1: queue.append(i + 1)
		if y > 0: queue.append(i - width)
		if y < height - 1: queue.append(i + width)


## Cuts down a forest tile (farmland, buildings, lumber). Returns true if there was forest.
func clear_forest(i: int) -> bool:
	if terrain[i] != Terrain.FOREST:
		return false
	terrain[i] = Terrain.GRASS
	cleared[i] = 1
	return true
