extends "res://tests/test_case.gd"
## M1: the capital's tiles grow from zoning, roads and coverage; fire; save/load.


static func new_game(map_seed := 5) -> Game:
	var g := Game.new(WorldGen.generate(256, map_seed), map_seed)
	g.start_new()
	g.drought_chance = 0.0
	return g


## Lays a road east from the hall and zones a block of housing and farmland along it.
static func starter_town(g: Game) -> Dictionary:
	var c := g.world.start_site
	var road: Array[Vector2i] = []
	for dx in range(-10, 11):
		road.append(c + Vector2i(dx, 3))
	g.road_cells(road, 1)
	var houses: Array[Vector2i] = []
	var farms: Array[Vector2i] = []
	for dx in range(-10, 11):
		for dy in [4, 5]:
			houses.append(c + Vector2i(dx, dy))
		for dy in [1, 2]:
			farms.append(c + Vector2i(dx, dy))
	g.place("well", c + Vector2i(-1, 6))
	g.place("shrine", c + Vector2i(1, 6))
	return {"houses": g.zone_cells(houses, World.Zone.HOUSING), "farms": g.zone_cells(farms, World.Zone.FARM)}


func test_zoned_lots_grow_and_people_arrive() -> void:
	var g := new_game()
	var z := starter_town(g)
	check(z.houses > 20 and z.farms > 10, "zoning near the hall should work (%d houses, %d farms)" % [z.houses, z.farms])
	for i in 36:
		g.step()
	var s := g.settlements[0]
	var built := 0
	for i in g.zoned:
		if g.world.level[i] > 0:
			built += 1
	check(built > 30, "most lots should develop within 3 years (%d)" % built)
	check(s.pop > 100.0, "people should move in (pop %.0f)" % s.pop)
	check(s.farm_jobs > 0.0 and s.housing_total() > 100.0, "capacities come from tiles")
	check(s.food_shortfall == 0.0, "the starter town should be fed")


func test_lots_without_road_stay_empty() -> void:
	var g := new_game()
	var far: Array[Vector2i] = []
	for dx in range(5, 9):
		far.append(g.world.start_site + Vector2i(dx, -8))
	g.zone_cells(far, World.Zone.HOUSING)
	for i in 12:
		g.step()
	for c in far:
		check(g.world.level[g.world.idx(c.x, c.y)] == 0, "a lot with no road nearby must not grow")
	check(Tiles.why_not(g, g.world.idx(far[0].x, far[0].y)).begins_with("no road"), "and it should say why")


func test_zoning_outside_radius_refused() -> void:
	var g := new_game()
	var c := g.world.start_site + Vector2i(40, 0)
	check(g.zone_problem(c, World.Zone.HOUSING) != "", "zoning outside the settlement radius must be refused")


func test_fire_spreads_and_burns_down() -> void:
	var g := new_game()
	starter_town(g)
	for i in 24:
		g.step()
	var lit := -1
	for i in g.zoned:
		if g.world.zone[i] == World.Zone.HOUSING and g.world.level[i] > 0:
			lit = i
			break
	g.world.burning[lit] = Defs.FIRE_MONTHS
	for i in Defs.FIRE_MONTHS:
		Tiles._fire(g)
	check(g.world.level[lit] == 0, "a burnt lot is cleared")


func test_save_load_roundtrip() -> void:
	var g := new_game()
	starter_town(g)
	for i in 18:
		g.step()
	var path := "user://test_save.dat"
	check(Save.save_file(g, path), "save should write")
	var h := Save.load_file(path)
	check(h != null, "load should read")
	if h == null:
		return
	check(h.world.level == g.world.level and h.world.road == g.world.road, "tiles survive")
	check(is_equal_approx(h.settlements[0].pop, g.settlements[0].pop), "settlements survive")
	check(h.rng.state == g.rng.state, "64-bit RNG state survives exactly")
	for i in 12:
		g.step()
		h.step()
	check(is_equal_approx(h.settlements[0].pop, g.settlements[0].pop) and h.world.level == g.world.level,
		"a loaded game continues exactly like the original")
