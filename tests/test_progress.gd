extends "res://tests/test_case.gd"
## M3: innovations from activity, patronage, ages, markets and off-map trade.

const S := preload("res://tests/test_sim.gd")


func test_innovation_from_activity() -> void:
	var g := S.make_game()
	var s := S.farming_town(g, g.world.start_site)
	S.run_years(g, 3)
	var p := g.player()
	check(p.knows("irrigation"), "farming towns discover irrigation (progress %s)" % [p.progress])
	check(not p.knows("pottery") or p.progress.is_empty(), "no clay, pottery only from the floor rate")
	check(p.progress.get("pottery", 0.0) < p.progress.get("irrigation", 99.0) or p.knows("irrigation"), "drivers matter")
	check(s.pop > 0.0, "town alive")


func test_patronage() -> void:
	var g := S.make_game()
	S.farming_town(g, g.world.start_site)
	var p := g.player()
	p.treasury = 1000.0
	check(Progress.patronize(g, p, "pottery") == "", "first patronage")
	check(Progress.patronage_cost(p) > Defs.PATRONAGE_COST, "patronage gets dearer")
	Progress.patronize(g, p, "pottery")
	Progress.patronize(g, p, "pottery")
	check(p.knows("pottery"), "three patronages finish pottery")
	check(Progress.patronize(g, p, "bronze_working") != "", "can't patronize a later age")


func test_age_up_needs_landmark() -> void:
	var g := S.make_game()
	var s := S.farming_town(g, g.world.start_site, 400.0)
	var p := g.player()
	for id in ["pottery", "weaving", "irrigation", "mining"]:
		p.known[id] = true
	check(g.build_problem("temple").begins_with("needs the"), "temple needs the Bronze Age: " + g.build_problem("temple"))
	var missing := Progress.age_missing(g, p)
	check(missing.size() == 1 and missing[0].contains("Standing Stones"), "only the landmark missing: %s" % [missing])
	g._force_building("stones", s.center + Vector2i(4, 4), s.id, 0)
	g.step()
	check(p.age == 1, "entered the Bronze Age")
	check(Progress.available(p, "writing"), "Bronze innovations open up")


func test_merchants_cross_border() -> void:
	var g := S.make_game()
	var a := S.farming_town(g, g.world.start_site)
	var them := g.add_polity("Them", false, Color.RED)
	var far := g.world.start_site + Vector2i(30, 0)
	var b := g.add_settlement(them.id, far, Defs.Tier.HAMLET, "Other")
	b.tile_sim = false
	b.housing = [600.0, 0.0, 0.0]
	b.pop = 400.0
	b.add("food", 300.0)
	a.farm_jobs = 150.0
	for s in [a, b]:
		s.market_jobs = 20.0
		g.polities[s.polity].known["trade"] = true
	a.add("food", 20000.0)
	var t0 := g.player().treasury
	var t1 := them.treasury
	var fa := a.get_stock("food")
	Economy.produce(g)
	Trade.step(g)
	check(a.get_stock("food") < fa and b.imported.get("food", 0.0) > 0.0, "food flows to the dear market")
	check(g.player().treasury > t0 and them.treasury > t1, "both states tax the trade")


func test_offmap_trade() -> void:
	var g := S.make_game()
	var s := S.farming_town(g, g.world.start_site)
	var p := g.player()
	p.known["trade"] = true
	p.known["bronze_working"] = true
	s.market_jobs = 20.0
	s.farm_jobs = 150.0
	s.workshop_jobs = {"bronze": 10.0}  # wants ore and tin
	s.add("food", 30000.0)
	s.add("wood", 2000.0)
	for link in g.world.edge_links:  # off-road hauls to the edge don't pay: build roads
		S.lay_road(g, s.center, link.pos, 2)
	for i in 6:
		Economy.produce(g)
		Trade.step(g)
	check(p.offmap_traded > 0.0 or s.imported.has("tin") or s.purse > 0.0, "trades with off-map partners (purse %d)" % s.purse)
	check(s.get_stock("tin") > 0.0, "imports tin it has no mine for")
