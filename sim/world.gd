class_name World
extends RefCounted
## State of the whole valley map. One packed array per field, indexed y * width + x.

enum Terrain { RIVER, FLOODPLAIN, GRASS, FOREST, HILLS, MOUNTAIN }
enum Deposit { NONE, STONE, ORE, CLAY, TIN }

var width: int
var height: int
var map_seed: int
var terrain := PackedByteArray()
var elevation := PackedByteArray()  # 0..255
var deposit := PackedByteArray()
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


func idx(x: int, y: int) -> int:
	return y * width + x


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height
