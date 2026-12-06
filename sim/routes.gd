class_name Routes
extends RefCounted
## Travel time and capacity between settlements over the real map (roads, terrain, rivers).
## Pathfinding runs in C++ (AStarGrid2D). Weights are scaled so the fastest tile costs 1,
## which keeps the Manhattan heuristic admissible.

const SCALE := 45.0  # = fastest tiles per day (paved road)
const REFRESH_PER_TICK := 6

var world: World
var land := AStarGrid2D.new()
var cache := {}      # Vector2i(lo_id, hi_id) -> {days, cap, tier, path, version}
var version := 0


func _init(w: World) -> void:
	world = w
	land.region = Rect2i(0, 0, w.width, w.height)
	land.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	land.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	land.update()
	for y in w.height:
		for x in w.width:
			land.set_point_weight_scale(Vector2i(x, y), tile_weight(x, y))


func tile_weight(x: int, y: int) -> float:
	var i := world.idx(x, y)
	var r := world.road[i]
	var per_day: float = Defs.ROAD_TILES_PER_DAY[r] if r > 0 else Defs.OFFROAD_TILES_PER_DAY[world.terrain[i]]
	return SCALE / per_day


## Call after road tiles change.
func roads_changed(cells: Array[Vector2i]) -> void:
	for c in cells:
		land.set_point_weight_scale(c, tile_weight(c.x, c.y))
	version += 1


## Route between two settlements; computed on first use, refreshed lazily after road changes.
func between(a: Settlement, b: Settlement) -> Dictionary:
	var key := Vector2i(mini(a.id, b.id), maxi(a.id, b.id))
	if not cache.has(key):
		cache[key] = _compute(a, b)
	return cache[key]


func between_cells(a: Vector2i, b: Vector2i) -> Dictionary:
	return _compute_cells(a, b)


## Recompute a few stale routes per tick so road edits never cause a long stall.
func refresh(budget: int = REFRESH_PER_TICK) -> void:
	for key in cache:
		if budget <= 0:
			return
		var r: Dictionary = cache[key]
		if r.version != version:
			cache[key] = _compute_cells(r.a, r.b, r.dock)
			budget -= 1


func _compute(a: Settlement, b: Settlement) -> Dictionary:
	return _compute_cells(a.center, b.center, a.has_dock and b.has_dock)


func _compute_cells(a: Vector2i, b: Vector2i, dock := false) -> Dictionary:
	var path := land.get_id_path(a, b)
	var cost := 0.0
	var tier := 3
	for k in range(1, path.size()):
		var c: Vector2i = path[k]
		cost += land.get_point_weight_scale(c)
		# The first and last few tiles are inside the settlements; ignore them for the weakest link.
		if k > 3 and k < path.size() - 4:
			tier = mini(tier, world.road[world.idx(c.x, c.y)])
	var r := {"a": a, "b": b, "dock": dock, "days": cost / SCALE, "tier": tier,
		"cap": Defs.ROUTE_CAPACITY[tier], "loss": Defs.LOSS_PER_DAY, "path": path, "version": version, "river": false}
	if path.is_empty():
		r.days = Defs.NO_ROUTE_DAYS
		r.tier = 0
		r.cap = 0.0
	if dock:
		var river := _river_days(a, b)
		if river >= 0.0 and river < r.days:
			r.days = river
			r.cap = Defs.RIVER_CAPACITY
			r.loss = Defs.RIVER_LOSS_PER_DAY
			r.river = true
	return r


## River distance between the river tiles nearest to a and b (BFS along the river), or -1.
func _river_days(a: Vector2i, b: Vector2i) -> float:
	var sa := _nearest_river(a)
	var sb := _nearest_river(b)
	if sa.x < 0 or sb.x < 0:
		return -1.0
	var seen := {sa: 0}
	var queue: Array[Vector2i] = [sa]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		if c == sb:
			return float(seen[c]) / Defs.RIVER_TILES_PER_DAY
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var nb: Vector2i = c + d
			if world.in_bounds(nb.x, nb.y) and not seen.has(nb) and world.terrain[world.idx(nb.x, nb.y)] == World.Terrain.RIVER:
				seen[nb] = seen[c] + 1
				queue.append(nb)
	return -1.0


func _nearest_river(c: Vector2i) -> Vector2i:
	for r in range(0, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := c + Vector2i(dx, dy)
				if world.in_bounds(p.x, p.y) and world.terrain[world.idx(p.x, p.y)] == World.Terrain.RIVER:
					return p
	return Vector2i(-1, -1)
