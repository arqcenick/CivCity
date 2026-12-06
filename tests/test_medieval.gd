extends "res://tests/test_case.gd"
## M7: Early and High Medieval ages, landmarks, mills, religion, traditions, scenarios.

const T := preload("res://tests/test_tiles.gd")


## A free buildable tile of the capital, `near` tiles from its centre or more.
static func free_tile(g: Game, near := 4) -> Vector2i:
	var w := g.world
	var s := g.settlements[0]
	for r in range(near, 14):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c := s.center + Vector2i(dx, dy)
				var i := w.idx(c.x, c.y)
				if w.owner[i] == s.id and w.building[i] < 0 and w.road[i] == 0 and w.zone[i] == 0 \
						and w.terrain[i] != World.Terrain.RIVER and w.terrain[i] != World.Terrain.MOUNTAIN:
					return c
	return Vector2i(-1, -1)


static func learn_age(p: Polity, age: int) -> void:
	for id in Defs.INNOVATIONS:
		if Defs.INNOVATIONS[id].age <= age:
			p.known[id] = true


func test_medieval_ages_advance_with_landmarks() -> void:
	var g := T.new_game()
	var p := g.player()
	var s := g.settlements[0]
	p.age = 2
	learn_age(p, 2)
	check(not Progress.available(p, "heavy_plough"), "Early Medieval ideas wait for the age")
	s.pop = 3000.0
	check(Progress.age_missing(g, p) == ["the Forum"], "only the Forum missing: %s" % [Progress.age_missing(g, p)])
	g._force_building("forum", free_tile(g), s.id, 0)
	var cap := Governance.admin_capacity(g, p)
	Progress._check_age(g, p)
	check(p.age == 3 and p.gov_pending and p.tradition_pending, "entered the Early Medieval; government and tradition to choose")
	check(Progress.available(p, "heavy_plough") and cap == Governance.admin_capacity(g, p), "new ideas; the Forum gave its admin already")
	learn_age(p, 3)
	s.pop = 7000.0
	check(Progress.age_missing(g, p) == ["the Royal Castle"], "the Castle to leave the Early Medieval: %s" % [Progress.age_missing(g, p)])
	g._force_building("castle", free_tile(g), s.id, 0)
	Progress._check_age(g, p)
	check(p.age == 4 and Progress.age_missing(g, p)[0].begins_with("the last"), "High Medieval is the last age")
	learn_age(p, 4)
	check(Progress.farm_bonus(p) >= 2.2 and War.quality(p) >= 2.6, "medieval farming and stirrups add up (%.2f, %.2f)" % [Progress.farm_bonus(p), War.quality(p)])


func test_mills_raise_field_yield() -> void:
	var g := T.new_game()
	T.starter_town(g)
	for i in 6:
		g.step()
	var s := g.settlements[0]
	check(s.farm_jobs > 0.0, "fields are worked")
	var before := s.farm_mult
	g.player().known["windmill"] = true
	g.player().treasury = 5000.0
	var c := g.world.start_site + Vector2i(0, 1)  # among the fields
	g._clear_zone(g.world.idx(c.x, c.y))
	g._force_building("windmill", c, s.id, 0)
	Tiles.recompute_coverage(g)
	Tiles.recount(g)
	check(s.farm_mult > before * 1.15, "a windmill's fields yield more (%.2f -> %.2f)" % [before, s.farm_mult])


func test_creed_arrives_spreads_and_rivals_convert() -> void:
	var g := T.new_game()
	var them := g.polities[1]
	var town := g.settlements_of(1)[0]
	Religion.step(g)
	check(g.creed_tick < 0 and Religion.share(town, "creed") == 0.0, "no Creed before the Early Medieval")
	them.age = 3
	for i in 24:
		Religion.step(g)
	check(g.creed_tick >= 0, "the Creed arrives when anyone enters the Early Medieval")
	check(Religion.share(town, "creed") > 0.05, "missionaries win followers (%.2f)" % Religion.share(town, "creed"))
	check(is_equal_approx(Religion.share(town, "creed") + Religion.share(town, "old"), 1.0), "shares add up")
	them.personality = "pious"
	town.faith = {"old": 0.6, "creed": 0.4}
	Religion.step(g)
	check(them.religion == "creed", "a pious rival adopts the Creed at 30% followers")
	check(Religion.relation(g, g.player(), them) == -Defs.RELIGION_FRICTION, "different faiths: friction")
	check(Religion.adopt(g, g.player(), "creed") == "" and Religion.relation(g, g.player(), them) == Defs.RELIGION_KINSHIP, "shared Creed: kinship")


func test_faith_mismatch_costs_control_and_conversion_angers_priests() -> void:
	var g := T.new_game()
	var p := g.player()
	var s := g.settlements[0]
	p.known["monasticism"] = true
	p.treasury = 5000.0
	check(Religion.adopt(g, p, "creed") != "", "can't adopt the Creed before it comes")
	check(g.build_problem("monastery").contains("faith"), "monasteries need the Creed: " + g.build_problem("monastery"))
	g.creed_tick = 0
	s.faith = {"old": 0.4, "creed": 0.6}
	Governance.update(g)
	check(is_equal_approx(s.control_terms.faith, -Defs.CONTROL_FAITH * 0.6), "60%% not of your faith: -9 control (%.1f)" % s.control_terms.faith)
	var bonus: float = Estates.estate(p, "priests").bonus
	check(Religion.adopt(g, p, "creed") == "", "adopt the Creed")
	Governance.update(g)
	check(is_equal_approx(s.control_terms.faith, -Defs.CONTROL_FAITH * 0.4), "now the old-faith 40%% are the problem")
	check(Estates.estate(p, "priests").bonus == bonus - Defs.CONVERT_PRIESTS, "the old priesthood is bitter")
	check(not g.build_problem("monastery").contains("faith"), "monasteries for the faithful: " + g.build_problem("monastery"))


func test_traditions_chosen_at_new_ages() -> void:
	var g := T.new_game()
	var p := g.player()
	for i in 24:
		g.step()
	check(Traditions.choose(g, p, "harvest_festivals") != "", "only at the start of an age")
	Traditions.on_age(p)
	check(Traditions.problem(g, p, "warrior_code") != "", "no warrior tradition without an influential elite")
	var farm := Progress.farm_bonus(p)
	check(Traditions.choose(g, p, "harvest_festivals") == "" and not p.tradition_pending, "the commons back harvest festivals")
	check(is_equal_approx(Progress.farm_bonus(p), farm + 0.1), "+10% harvests")
	var them := g.polities[1]
	them.personality = "aggressive"
	Traditions.on_age(them)
	Traditions.on_age(them)
	check(them.traditions.has("warrior_code") and them.traditions.has("stone_keeps"), "rivals take their personality's traditions")


func test_walls_keeps_and_trebuchets() -> void:
	var g := T.new_game()
	var s := g.settlements_of(1)[0]
	s.walled_share = 1.0
	var base := War.defence(g, s, 0)
	g.polities[s.polity].traditions["stone_keeps"] = true
	var keeps := War.defence(g, s, 0)
	g.player().known["trebuchet"] = true
	var treb := War.defence(g, s, 0)
	check(keeps > base and treb < keeps * 0.75, "keeps strengthen walls, trebuchets halve them (%d, %d, %d)" % [base, keeps, treb])


func test_scenarios_set_up_and_decide() -> void:
	var g := T.new_game()
	Scenarios.setup(g, "bronze")
	check(g.player().age == 1 and g.player().knows("pottery") and g.polities[1].age == 1, "Bronze Chiefdom starts everyone in the Bronze Age")
	Scenarios.check(g)
	check(g.outcome == "", "undecided at the start")
	g.tick += 25 * 12
	Scenarios.check(g)
	check(g.outcome == "lost", "deadline passed without the Iron Age")
	var h := T.new_game()
	Scenarios.setup(h, "bronze")
	h.player().age = 2
	Scenarios.check(h)
	check(h.outcome == "won" and Scenarios.score(h, 0) > 0, "Iron Age reached: won")
	var v := T.new_game()
	Scenarios.setup(v, "valley")
	v._force_building("cathedral", free_tile(v), 0, 0)
	Scenarios.check(v)
	check(v.outcome == "won", "the Cathedral wins The Valley")
	var m := T.new_game()
	Scenarios.setup(m, "hard")
	check(m.drought_chance == Defs.DROUGHT_CHANCE * 2.0 and m.polities[1].personality == "aggressive", "Hard Times: droughts and hostile rivals")


func test_medieval_state_saves() -> void:
	var g := T.new_game()
	Scenarios.setup(g, "merchant")
	g.creed_tick = 5
	g.peaceful_gains = 1
	g.player().religion = "creed"
	g.player().traditions["scriptoria"] = true
	g.settlements[0].faith = {"old": 0.25, "creed": 0.75}
	var h := Save.from_dict(Save.to_dict(g))
	check(h.scenario == "merchant" and h.creed_tick == 5 and h.peaceful_gains == 1, "game state saved")
	check(h.player().religion == "creed" and h.player().traditions.has("scriptoria"), "faith and traditions saved")
	check(is_equal_approx(h.settlements[0].faith.creed, 0.75), "settlement faith saved")
