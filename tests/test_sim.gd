extends "res://tests/test_case.gd"
## M0.5: settlements as totals — food, harvest, porters, control, migration.


static func make_game(map_seed := 1) -> Game:
	var g := Game.new(WorldGen.generate(256, map_seed), map_seed)
	g.add_polity("Us", true, Color.GOLD)
	return g


## A floodplain farming town: 100 housing tiles, 40 field tiles.
static func farming_town(g: Game, at: Vector2i, pop := 400.0) -> Settlement:
	var s := g.add_settlement(0, at, Defs.Tier.HAMLET, "Town")
	s.tile_sim = false  # capacities are set by hand here, not counted from tiles
	s.housing = [600.0, 0.0, 0.0]
	s.farm_jobs = 200.0
	s.farm_mult = 1.3
	s.pop = pop
	s.add("food", pop * 12.0)
	return s


static func lay_road(g: Game, a: Vector2i, b: Vector2i, tier: int) -> void:
	var cells: Array[Vector2i] = []
	var c := a
	while c != b:
		if c.x != b.x:
			c.x += signi(b.x - c.x)
		else:
			c.y += signi(b.y - c.y)
		if g.world.set_road(c, tier):
			cells.append(c)
	g.routes.roads_changed(cells)


static func run_years(g: Game, years: int) -> void:
	for i in years * 12:
		g.step()


func test_farming_town_is_stable() -> void:
	var g := make_game()
	var s := farming_town(g, g.world.start_site)
	var min_pop := INF
	for i in 30 * 12:
		g.step()
		if i > 24:
			min_pop = minf(min_pop, s.pop)
	check(min_pop > 300.0, "a balanced farming town should not collapse (min pop %.0f)" % min_pop)
	check(s.pop <= s.housing_total() * 1.02, "population should stay within housing (pop %.0f / %.0f)" % [s.pop, s.housing_total()])
	check(g.player().treasury > 500.0, "taxes should accumulate")


func test_no_farms_starves() -> void:
	var g := make_game()
	var s := farming_town(g, g.world.start_site)
	s.farm_jobs = 0.0
	run_years(g, 2)
	check(s.pop < 200.0, "a town without fields should starve (pop %.0f)" % s.pop)


func test_harvest_carries_through_winter() -> void:
	var g := make_game()
	var s := farming_town(g, g.world.start_site)
	g.drought_chance = 0.0
	run_years(g, 3)
	var short := 0
	for i in 5 * 12:
		g.step()
		if s.food_shortfall > 0.0:
			short += 1
	check(short == 0, "a balanced town should never run short between harvests (%d short months)" % short)


func test_drought_halves_harvest() -> void:
	var a := make_game(3)
	var b := make_game(3)
	var sa := farming_town(a, a.world.start_site)
	var sb := farming_town(b, b.world.start_site)
	while a.month() != Defs.HARVEST_MONTH:
		a.step()
		b.step()
	a.drought = false
	b.drought = true
	a.step()
	b.step()
	check(sb.produced.get("food", 0.0) < sa.produced.get("food", 0.0) * 0.65, "drought should roughly halve the harvest")


func _big_farming_town(g: Game) -> Settlement:
	var c := farming_town(g, g.world.start_site, 600.0)
	c.housing = [800.0, 0.0, 0.0]
	c.farm_jobs = 300.0
	return c


func _outpost(g: Game, capital: Settlement, pop: float) -> Settlement:
	var at := capital.center + Vector2i(40, 0)
	var o := g.add_settlement(0, at, Defs.Tier.OUTPOST, "Camp")
	o.tile_sim = false
	o.housing = [pop, 0.0, 0.0]
	o.pop = pop
	o.extract_jobs = {"wood": 40.0}
	o.add("food", pop * 2.0)
	capital.add("food", pop * 12.0)  # the capital starts with a year's food for its outpost too
	return o


func test_porters_feed_outpost_by_road_only() -> void:
	# Off-road capacity (60/month) cannot feed 150 people; a path (300/month) can.
	var g1 := make_game(2)
	g1.drought_chance = 0.0  # about roads, not weather
	var c1 := _big_farming_town(g1)
	var o1 := _outpost(g1, c1, 150.0)
	run_years(g1, 3)
	var g2 := make_game(2)
	g2.drought_chance = 0.0
	var c2 := _big_farming_town(g2)
	var o2 := _outpost(g2, c2, 150.0)
	lay_road(g2, c2.center, o2.center, 1)
	run_years(g2, 3)
	check(o1.pop < 100.0, "an outpost of 150 without a road should starve (pop %.0f)" % o1.pop)
	check(o2.pop > 120.0, "an outpost of 150 on a path should be fed (pop %.0f)" % o2.pop)
	check(c2.get_stock("wood") > 50.0, "outpost wood should reach the capital (%.0f)" % c2.get_stock("wood"))


func test_control_falls_with_distance_and_admin() -> void:
	var g := make_game(2)
	var c := farming_town(g, g.world.start_site)
	var near := g.add_settlement(0, c.center + Vector2i(30, 0), Defs.Tier.OUTPOST, "Near")
	var far := g.add_settlement(0, c.center + Vector2i(30, 60), Defs.Tier.OUTPOST, "Far")
	lay_road(g, c.center, near.center, 2)
	Governance.update(g)
	check(near.control > far.control, "a near, road-linked outpost should have more control (%.0f vs %.0f)" % [near.control, far.control])
	var before := near.control
	g.add_settlement(0, c.center + Vector2i(-40, 0), Defs.Tier.OUTPOST, "Third")  # 3 slots used, capacity 2
	Governance.update(g)
	check(is_equal_approx(near.control, before - Defs.CONTROL_ADMIN_OVER), "exceeding admin capacity should cost control everywhere")
	check(far.control_terms.distance >= -Defs.CONTROL_DISTANCE_CAP, "distance penalty should be capped")


func test_migration_is_capped() -> void:
	var g := make_game(2)
	var a := farming_town(g, g.world.start_site)
	var b := g.add_settlement(0, a.center + Vector2i(30, 0), Defs.Tier.HAMLET, "B")
	b.tile_sim = false
	b.housing = [5000.0, 0.0, 0.0]
	a.attractiveness = 0.0
	b.attractiveness = 1.0
	var before := a.pop
	Economy._migrate(g)
	check(before - a.pop <= before * Defs.MIGRATION_CAP + 0.001, "monthly migration should be capped")
	check(b.culture.has(0), "migrants carry culture")
