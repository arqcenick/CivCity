extends "res://tests/test_case.gd"
## M4: rival towns, relations, the three takeover routes, armies and sieges.

const T := preload("res://tests/test_tiles.gd")


static func rival(g: Game) -> Settlement:
	return g.settlements_of(1)[0]


func test_rivals_are_real_towns() -> void:
	var g := T.new_game()
	check(g.polities.size() == 1 + g.world.rival_sites.size(), "one polity per rival site")
	var s := rival(g)
	check(s.housing_total() >= s.pop, "stamped housing fits the people (%d for %d)" % [s.housing_total(), s.pop])
	check(s.farm_jobs > 0.0, "stamped farmland")
	var pop := s.pop
	for i in 120:
		g.step()
	check(s.pop > pop * 0.8 and not s.abandoned, "rival survives ten years (%d -> %d)" % [pop, s.pop])


func test_gifts_and_pacts() -> void:
	var g := T.new_game()
	var p := g.player()
	var them := g.polities[1]
	p.treasury = 1000.0
	var r0: float = them.relations.get(0, 0.0)
	check(Rivals.gift(g, p, them) == "" and them.relations[0] > r0, "gifts raise relations")
	them.relations[0] = 50.0
	check(Rivals.sign_pact(g, p, them) == "" and p.trade_pact.has(1), "pact signed")


func test_economic_takeover() -> void:
	var g := T.new_game()
	var s := rival(g)
	var them := g.polities[s.polity]
	them.relations[0] = 30.0
	s.influence[0] = 90.0
	s.control = 0.0
	g.player().known["trade"] = true
	Rivals._influence(g, s)
	check(g.petitions.has(s.id), "high influence brings a petition")
	Rivals.accept_petition(g, s)
	check(s.polity == 0, "the town joins")
	check(not them.alive or g.settlements_of(them.id).size() > 0, "their polity ends with its last town")
	Tiles.recount(g)
	check(s.housing_total() > 0.0, "its stamped tiles count as your zones")


func test_cultural_defection() -> void:
	var g := T.new_game()
	var s := rival(g)
	s.culture = {0: 0.5995, s.polity: 0.4005}
	g._force_building("shrine", s.center + Vector2i(6, 6), 0, 0)
	Rivals._culture(g, s)
	check(s.polity == 0, "a town past 60% your culture defects")


func test_conquest_by_storm_and_siege() -> void:
	var g := T.new_game()
	var cap := g.settlements[0]
	var s := rival(g)
	var them := g.polities[s.polity]
	cap.pop = 2000.0
	cap.add("food", 50000.0)
	Rivals.declare_war(g, g.player(), them)
	var a := War.raise_levy(g, cap)
	check(not a.is_empty() and cap.pop < 2000.0, "levy takes men from home")
	check(War.send(g, a, s) == "", "army marches")
	for i in 6:
		g.step()
		if g.pending_capture.has(s.id):
			break
	check(g.pending_capture.has(s.id), "a big army takes the town (state %s, men %d, defence %d)" % [a.state, a.men, War.defence(g, s)])
	check(War.decide(g, s.id, "vassalize") == "" and them.vassal_of == 0 and not them.at_war.has(0), "vassalized, at peace")
	# A weak army must besiege; the town falls when its food runs out.
	var g2 := T.new_game()
	var s2 := rival(g2)
	Rivals.declare_war(g2, g2.player(), g2.polities[s2.polity])
	var b := {"id": 0, "polity": 0, "home": 0, "target": -1, "men": War.defence(g2, s2) * 0.6, "quality": 1.0,
		"days_left": 0.0, "days_total": 0.0, "path": [], "state": "home"}
	g2.armies.append(b)
	g2.settlements[0].add("food", 50000.0)
	War.send(g2, b, s2)
	for i in 4:
		if b.state == "march":
			g2.step()
	check(b.state == "siege", "too weak to storm: siege")
	s2.stock["food"] = 0.0
	g2.step()
	check(g2.pending_capture.has(s2.id), "starved town surrenders")
	War.decide(g2, s2.id, "occupy")
	check(s2.polity == 0 and s2.unrest > 0.0, "occupied, with unrest")


func test_ai_declares_war_and_attacks() -> void:
	var g := T.new_game()
	var them := g.polities[1]
	them.personality = "aggressive"
	them.relations[0] = -80.0
	g.settlements_of(1)[0].pop = 3000.0
	g.tick = 48
	for i in 12:
		Rivals._ai(g, them)
	check(not them.at_war.has(0), "AI should not declare war during the early grace period")
	g.tick = Defs.WAR_GRACE_TICKS + 12
	for i in 24:
		if them.at_war.has(0):
			break
		Rivals._ai(g, them)
	check(them.at_war.has(0), "aggressive, stronger, hostile rival declares war after grace period")
	g.tick = (int(Defs.WAR_GRACE_TICKS / 12.0) + 2) * 12 + 4  # May, months after the declaration: campaign season
	Rivals._ai(g, them)
	check(not War.armies_of(g, 1).is_empty(), "and raises an army")


func test_save_with_armies() -> void:
	var g := T.new_game()
	Rivals.declare_war(g, g.player(), g.polities[1])
	g.settlements[0].pop = 300.0
	var a := War.raise_levy(g, g.settlements[0])
	War.send(g, a, rival(g))
	var h := Save.from_dict(Save.to_dict(g))
	check(h.armies.size() == 1 and h.armies[0].men == a.men and h.polities[0].at_war.has(1), "armies and wars survive save/load")
	g.step()
	h.step()
	check(Save.to_dict(g).hash() == Save.to_dict(h).hash(), "deterministic after load")
