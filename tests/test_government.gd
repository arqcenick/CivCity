extends "res://tests/test_case.gd"
## M5: estates, demands and crises, laws, governments, fiefs, secession.

const T := preload("res://tests/test_tiles.gd")


static func two_towns() -> Game:
	var g := T.new_game()
	g.settlements[0].pop = 200.0
	g.player().treasury = 5000.0
	g.settlements[0].stock = {"food": 5000.0, "tools": 100.0, "wood": 500.0, "stone": 200.0}
	var site := preload("res://tests/test_frontier.gd").outpost_site(g)
	assert(g.found(site) != null, "test setup: outpost founded")
	return g


func test_estates_have_influence_and_loyalty() -> void:
	var g := T.new_game()
	for i in 24:
		g.step()
	var p := g.player()
	var total := 0.0
	for e in Defs.ESTATES:
		total += Estates.estate(p, e).influence
	check(absf(total - 100.0) < 15.0, "influence shares add up to ~100 (%d)" % total)
	check(not Estates.present(g, p, "elite"), "no elite in the Neolithic")
	check(Estates.estate(p, "commons").loyalty > Defs.DEMAND_LOYALTY, "fed commons are content (%d)" % Estates.estate(p, "commons").loyalty)


func test_laws_change_loyalty_and_effects() -> void:
	var g := T.new_game()
	var p := g.player()
	var before := Estates.loyalty_target(g, p, "commons")
	Estates.set_law(p, "corvee", true)
	check(Estates.loyalty_target(g, p, "commons") < before, "corvée angers the commons")
	var c := g.world.start_site + Vector2i(5, 5)
	check(g.road_cost(c, 1).get("wealth", 0.0) == Defs.ROAD_COST[1].wealth * 0.5, "corvée halves road wealth")
	check(Estates.set_law(p, "market_charter", true) != "", "market charter needs Trade")
	g.settlements[0].pop = 400.0
	Estates.set_law(p, "conscription", true)
	var a := War.raise_levy(g, g.settlements[0])
	check(a.men == floorf(200.0 * 0.45), "conscription levies 45%")


func test_refused_demand_triggers_crisis() -> void:
	var g := T.new_game()
	var p := g.player()
	var d := Estates.estate(p, "makers")
	d.influence = 50.0
	d.loyalty = 10.0
	p.age = 1  # makers exist
	Estates._demands(g, p, "makers", d)
	check(not d.demand.is_empty(), "unhappy, influential makers demand")
	Estates.refuse(g, p, "makers")
	check(Estates.on_strike(g, p) and Trade.tax_rate(g, p) == 0.0, "refusal: merchants' strike")
	d.demand = {"wealth": 100.0, "text": "x"}
	var t := p.treasury
	check(Estates.grant(g, p, "makers") == "" and p.treasury == t - 100.0 and d.bonus > 0.0, "granting pays and pleases")


func test_government_needs_backing() -> void:
	var g := T.new_game()
	var p := g.player()
	check(Estates.choose_government(g, p, "kingship") != "", "only at an age change")
	p.gov_pending = true
	p.age = 1
	Estates.estate(p, "elite").influence = 10.0
	check(Estates.choose_government(g, p, "kingship").contains("influence"), "kingship needs an influential elite")
	Estates.estate(p, "elite").influence = 40.0
	var cap := Governance.admin_capacity(g, p)
	check(Estates.choose_government(g, p, "kingship") == "" and Governance.admin_capacity(g, p) == cap + 1, "kingship: +1 admin")
	check(Estates.choose_government(g, p, "feudal") != "", "feudal needs the Early Medieval age")


func test_fief_holds_far_land_at_half_tax() -> void:
	var g := two_towns()
	var s := g.settlements_of(0)[1]
	var used := Governance.admin_used(g, g.player())
	check(Estates.grant_fief(g, s) == "" and Governance.admin_used(g, g.player()) < used, "fiefs cost no admin")
	g.step()
	check(s.control == Defs.FIEF_CONTROL, "fief control is fixed (%d)" % s.control)
	s.fief_influence = 95.0
	g.tick = (g.tick / 12 + 1) * 12  # January: lords grow yearly
	g.step()
	check(s.fief_demand, "a full fief demands more")
	check(Estates.pay_fief(g, s) == "" and s.fief_influence == Defs.FIEF_PAYOFF_RESET, "paying resets the lord")


func test_neglected_settlement_secedes() -> void:
	var g := two_towns()
	var s := g.settlements_of(0)[1]
	var n := g.polities.size()
	Estates.estate(g.player(), "commons").loyalty = 20.0
	s.low_control_months = Defs.SECEDE_MONTHS
	Estates._secession(g, g.player())
	check(s.polity != 0 and g.polities.size() == n + 1, "the town breaks away as a new polity")
	check(g.polities[s.polity].relations.get(0, 0.0) < 0.0, "and resents you")
