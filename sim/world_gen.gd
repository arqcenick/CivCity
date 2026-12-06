class_name WorldGen
extends RefCounted
## Generates the valley: a main river (top to bottom) plus one tributary, terrain shaped by
## distance to the river, deposits, the start site, rival town sites and off-map edge links.
## Deterministic for a given (size, seed).

const RIVAL_COUNT := 3
const SITE_SPACING := 0.22  # min distance between sites, as a fraction of map size
const REF_AREA := 384.0 * 384.0  # deposit counts are tuned for a 384 map and scale with area


static func generate(size: int, map_seed: int) -> World:
	var w := World.new(size, size, map_seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed
	var tributary_side := _carve_rivers(w, rng)
	var dist := _river_distance(w)
	_shape_terrain(w, dist)
	_place_deposits(w, rng, dist)
	_place_sites(w, rng, dist)
	_place_edge_links(w, tributary_side)
	return w


## Returns which side the tributary enters from (-1 left, 1 right).
static func _carve_rivers(w: World, rng: RandomNumberGenerator) -> int:
	var n := w.width
	var meander := FastNoiseLite.new()
	meander.seed = w.map_seed
	meander.frequency = 3.0 / n
	var main := _river_path(
		Vector2(n * rng.randf_range(0.4, 0.6), 0),
		Vector2(n * rng.randf_range(0.35, 0.65), n - 1),
		meander, n * 0.12, 0.0, n)
	_paint_river(w, main, 2)
	var side := -1 if rng.randf() < 0.5 else 1
	var join := main[int(rng.randf_range(0.5, 0.7) * (main.size() - 1))]
	var trib := _river_path(
		Vector2(0 if side < 0 else n - 1, n * rng.randf_range(0.15, 0.4)),
		Vector2(join), meander, n * 0.06, 1000.0, n)
	_paint_river(w, trib, 1)
	return side


## Dense, 4-connected tile path from a to b that meanders sideways.
static func _river_path(a: Vector2, b: Vector2, noise: FastNoiseLite, amp: float,
		noise_offset: float, n: int) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = [Vector2i(roundi(a.x), roundi(a.y))]
	var length := a.distance_to(b)
	var perp := (b - a).normalized().orthogonal()
	var steps := int(length * 2)
	for s in range(1, steps + 1):
		var t := float(s) / steps
		# Meander fades out at both ends so the river hits its endpoints exactly.
		var p := a.lerp(b, t) + perp * amp * sin(PI * t) * noise.get_noise_1d(noise_offset + t * length)
		var c := Vector2i(clampi(roundi(p.x), 0, n - 1), clampi(roundi(p.y), 0, n - 1))
		var cur := tiles[-1]
		while cur != c:  # step one axis at a time so the river stays 4-connected
			if cur.x != c.x:
				cur.x += signi(c.x - cur.x)
			else:
				cur.y += signi(c.y - cur.y)
			tiles.append(cur)
	return tiles


## Widens downstream: half-width goes 0 .. max_half_width along the path.
static func _paint_river(w: World, path: Array[Vector2i], max_half_width: int) -> void:
	for k in path.size():
		var hw := mini(int(float(k) / path.size() * (max_half_width + 1)), max_half_width)
		var c := path[k]
		for dy in range(-hw, hw + 1):
			for dx in range(-hw, hw + 1):
				if dx * dx + dy * dy <= hw * hw + hw and w.in_bounds(c.x + dx, c.y + dy):
					w.terrain[w.idx(c.x + dx, c.y + dy)] = World.Terrain.RIVER


## Multi-source BFS: tile distance (4-neighbour) to the nearest river tile.
@warning_ignore("integer_division")
static func _river_distance(w: World) -> PackedInt32Array:
	var count := w.width * w.height
	var dist := PackedInt32Array()
	dist.resize(count)
	dist.fill(-1)
	var queue := PackedInt32Array()
	for i in count:
		if w.terrain[i] == World.Terrain.RIVER:
			dist[i] = 0
			queue.append(i)
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var x := i % w.width
		var y := i / w.width
		var d := dist[i] + 1
		if x > 0 and dist[i - 1] < 0:
			dist[i - 1] = d
			queue.append(i - 1)
		if x < w.width - 1 and dist[i + 1] < 0:
			dist[i + 1] = d
			queue.append(i + 1)
		if y > 0 and dist[i - w.width] < 0:
			dist[i - w.width] = d
			queue.append(i - w.width)
		if y < w.height - 1 and dist[i + w.width] < 0:
			dist[i + w.width] = d
			queue.append(i + w.width)
	return dist


static func _shape_terrain(w: World, dist: PackedInt32Array) -> void:
	var n := w.width
	var relief := FastNoiseLite.new()
	relief.seed = w.map_seed + 1
	relief.fractal_octaves = 4
	relief.frequency = 6.0 / n
	var woods := FastNoiseLite.new()
	woods.seed = w.map_seed + 2
	woods.frequency = 10.0 / n
	for y in w.height:
		var down := float(y) / (w.height - 1)  # 0 at the source edge, 1 at the mouth
		var floodplain_width := 2 + int(8 * down)
		var source_wall := 0.35 * clampf(1.0 - down / 0.15, 0.0, 1.0)  # mountains around the source
		for x in w.width:
			var i := w.idx(x, y)
			var d := dist[i]
			var e := 0.1 + 0.9 * clampf(d / (n * 0.5), 0.0, 1.0) + 0.3 * relief.get_noise_2d(x, y) + source_wall
			e = clampf(e, 0.0, 1.0)
			w.elevation[i] = int(e * 255)
			if d == 0:
				continue
			if e > 0.8:
				w.terrain[i] = World.Terrain.MOUNTAIN
			elif e > 0.62:
				w.terrain[i] = World.Terrain.HILLS
			elif d <= floodplain_width and e < 0.45:
				w.terrain[i] = World.Terrain.FLOODPLAIN
			elif woods.get_noise_2d(x, y) > 0.05:
				w.terrain[i] = World.Terrain.FOREST
			else:
				w.terrain[i] = World.Terrain.GRASS


static func _place_deposits(w: World, rng: RandomNumberGenerator, dist: PackedInt32Array) -> void:
	var area := w.width * w.height / REF_AREA
	var hard := func(i: int) -> bool:
		return w.terrain[i] == World.Terrain.HILLS or w.terrain[i] == World.Terrain.MOUNTAIN
	var riverbank := func(i: int) -> bool:
		return dist[i] > 0 and dist[i] <= 6 and (w.terrain[i] == World.Terrain.FLOODPLAIN or w.terrain[i] == World.Terrain.GRASS)
	_scatter(w, rng, World.Deposit.STONE, maxi(1, roundi(10 * area)), 3, hard)
	_scatter(w, rng, World.Deposit.ORE, maxi(1, roundi(6 * area)), 2, hard)
	_scatter(w, rng, World.Deposit.CLAY, maxi(1, roundi(8 * area)), 2, riverbank)
	if rng.randf() < 0.5:  # tin is rare: half the maps must import it
		_scatter(w, rng, World.Deposit.TIN, 1, 1, func(i: int) -> bool: return w.terrain[i] == World.Terrain.MOUNTAIN)


static func _scatter(w: World, rng: RandomNumberGenerator, kind: int, count: int, radius: int, ok: Callable) -> void:
	for c in count:
		for attempt in 300:
			var x := rng.randi_range(0, w.width - 1)
			var y := rng.randi_range(0, w.height - 1)
			var i := w.idx(x, y)
			if w.deposit[i] != World.Deposit.NONE or not ok.call(i):
				continue
			for dy in range(-radius, radius + 1):
				for dx in range(-radius, radius + 1):
					if dx * dx + dy * dy > radius * radius or not w.in_bounds(x + dx, y + dy):
						continue
					var j := w.idx(x + dx, y + dy)
					if w.deposit[j] == World.Deposit.NONE and ok.call(j):
						w.deposit[j] = kind
			break


static func _place_sites(w: World, rng: RandomNumberGenerator, dist: PackedInt32Array) -> void:
	var margin := 12
	var candidates: Array[Vector2i] = []
	for attempt in 800:
		var x := rng.randi_range(margin, w.width - 1 - margin)
		var y := rng.randi_range(margin, w.height - 1 - margin)
		var i := w.idx(x, y)
		var t := w.terrain[i]
		if (t == World.Terrain.GRASS or t == World.Terrain.FLOODPLAIN) and dist[i] >= 2 and dist[i] <= 10:
			candidates.append(Vector2i(x, y))
	assert(not candidates.is_empty(), "no settlement candidates near the river")
	var centre := Vector2(w.width, w.height) / 2.0
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a).distance_squared_to(centre) < Vector2(b).distance_squared_to(centre))
	w.start_site = candidates[0]
	var placed: Array[Vector2i] = [w.start_site]
	var spacing := SITE_SPACING * w.width
	while w.rival_sites.size() < RIVAL_COUNT:
		var valid: Array[Vector2i] = []
		for c in candidates:
			var near := false
			for p in placed:
				if Vector2(c).distance_to(Vector2(p)) < spacing:
					near = true
					break
			if not near:
				valid.append(c)
		if valid.is_empty():
			break
		var pick := valid[rng.randi_range(0, valid.size() - 1)]
		w.rival_sites.append(pick)
		placed.append(pick)


static func _place_edge_links(w: World, tributary_side: int) -> void:
	var top := -1
	var bottom := -1
	for x in w.width:
		if top < 0 and w.terrain[w.idx(x, 0)] == World.Terrain.RIVER:
			top = x
		if w.terrain[w.idx(x, w.height - 1)] == World.Terrain.RIVER:
			bottom = x
	w.edge_links.append({"pos": Vector2i(top, 0), "kind": "mountain_pass"})
	w.edge_links.append({"pos": Vector2i(bottom, w.height - 1), "kind": "river_mouth"})
	# A road leaves the valley on the side without the tributary, at its lowest point.
	var col := w.width - 1 if tributary_side < 0 else 0
	var best_y := w.height / 2
	for y in range(w.height / 4, w.height * 3 / 4):
		if w.elevation[w.idx(col, y)] < w.elevation[w.idx(col, best_y)]:
			best_y = y
	w.edge_links.append({"pos": Vector2i(col, best_y), "kind": "road"})
