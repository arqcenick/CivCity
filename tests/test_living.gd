extends "res://tests/test_case.gd"
## M6: watershed and floods, levees, lumber, health and disease, plague, culture drift.

const T := preload("res://tests/test_tiles.gd")


## Free tiles of the capital to stand in for floodplain lots.
static func lots(g: Game, n: int) -> Array[int]:
	var w := g.world
	var s := g.settlements[0]
	var out: Array[int] = []
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var c := s.center + Vector2i(dx, dy)
			var i := w.idx(c.x, c.y)
			if out.size() < n and w.owner[i] == s.id and w.building[i] < 0 and w.road[i] == 0 and w.terrain[i] != World.Terrain.RIVER:
				out.append(i)
	return out


func test_cleared_forest_upstream_raises_flood_risk() -> void:
	var g := T.new_game()
	var s := g.settlements[0]
	var before := Ecology.flood_chance(g, s)
	var w := g.world
	for y in range(maxi(0, s.center.y - Defs.CATCHMENT_UP), s.center.y):
		for x in range(maxi(0, s.center.x - 20), mini(w.width, s.center.x + 20)):
			w.clear_forest(w.idx(x, y))
	check(Ecology.flood_chance(g, s) > before + 0.3, "clearing the catchment raises the flood chance (%.2f -> %.2f)" % [before, Ecology.flood_chance(g, s)])


func test_flood_ruins_lots_but_not_behind_levees() -> void:
	var g := T.new_game()
	var s := g.settlements[0]
	var w := g.world
	var l := lots(g, 3)
	for k in 3:
		var i := l[k]
		w.terrain[i] = World.Terrain.FLOODPLAIN
		w.zone[i] = World.Zone.FARM if k == 2 else World.Zone.HOUSING
		w.level[i] = 2
		g.zoned[i] = true
	Tiles.recompute_coverage(g)
	g.cover.levee[l[0]] = 1
	Ecology.flood(g, s)
	check(w.level[l[0]] == 2, "a levee protects its lot")
	check(w.level[l[1]] == 1, "an unprotected lot is damaged")
	check(s.silt > 0.0, "flooded fields are silted (%.2f)" % s.silt)


func test_lumber_camp_cuts_forest_then_closes() -> void:
	var g := T.new_game()
	var s := g.settlements[0]
	var w := g.world
	var site := Vector2i(-1, -1)
	for r in range(3, 25):
		for dx in range(-r, r + 1):
			var c := s.center + Vector2i(dx, r)
			if site.x < 0 and w.inb(c) and w.terrain[w.idx(c.x, c.y)] == World.Terrain.FOREST:
				site = c
	check(site.x >= 0, "test setup: forest near the capital")
	g._force_building("lumber", site, s.id, 0)
	var b: Dictionary = g.buildings[-1]
	s.employed["extract"] = 10.0
	for m in Defs.LUMBER_CUT_MONTHS * 3:
		Ecology._lumber(g)
	var cut := 0
	for i in w.cleared.size():
		cut += w.cleared[i]
	check(cut >= 3, "the camp cuts the forest around it (%d tiles)" % cut)
	for dy in range(-Defs.LUMBER_RANGE, Defs.LUMBER_RANGE + 1):
		for dx in range(-Defs.LUMBER_RANGE, Defs.LUMBER_RANGE + 1):
			if w.inb(site + Vector2i(dx, dy)):
				w.clear_forest(w.idx(site.x + dx, site.y + dy))
	for m in Defs.LUMBER_CUT_MONTHS:
		Ecology._lumber(g)
	check(b.get("exhausted", false), "with no forest left the camp closes")


func test_sickness_grows_in_poor_health_and_dies_out_in_good() -> void:
	var g := T.new_game()
	var s := g.settlements[0]
	s.pop = 1000.0
	s.water_share = 0.0
	s.health = Health.health(s)
	Health.infect(g, s, 0.02, 1.0)
	var peak := 0.0
	for m in 8:
		Health._progress(g, s)
		peak = maxf(peak, s.sick)
	check(peak > 0.1 and s.pop < 1000.0, "an unhealthy town suffers an epidemic (peak %d%%, %d left)" % [peak * 100, s.pop])
	var h := g.settlements[0]
	h.pop = 300.0
	h.sick = 0.0
	h.immunity = 0.0
	h.water_share = 1.0
	h.healer_share = 1.0
	h.health = Health.health(h)
	Health.infect(g, h, 0.02, 1.0)
	for m in 18:
		Health._progress(g, h)
	check(h.sick == 0.0, "wells and healers stamp it out (health %d%%)" % [h.health * 100])


func test_sickness_travels_with_goods() -> void:
	var g := preload("res://tests/test_government.gd").two_towns()
	var a := g.settlements_of(0)[0]
	var b := g.settlements_of(0)[1]
	a.sick = 0.2
	g.flows.append({"from": a.id, "to": b.id, "good": "food", "amount": 30.0})
	Health.step(g)
	check(b.sick > 0.0, "porters carry the sickness along")


func test_plague_comes_through_offmap_trade_unless_quarantined() -> void:
	var g := T.new_game()
	var s := g.settlements[0]
	s.offmap_loads = 20.0
	g.player().laws["quarantine"] = true
	g.plague = {"eta": 1}
	Health._plague(g)
	check(s.sick == 0.0 and g.plague.is_empty(), "quarantine keeps the plague out")
	g.player().laws.erase("quarantine")
	g.plague = {"eta": 2}
	Health._plague(g)
	check(s.sick == 0.0, "announced months before it arrives")
	Health._plague(g)
	check(s.sick > 0.0 and s.virulence > 1.0, "then it arrives where goods come in from off-map")


func test_culture_assimilates_over_decades() -> void:
	var g := T.new_game()
	var s := g.settlements[0]
	s.culture = {1: 1.0}
	for m in 120:
		Culture.step(g)
	var share := Culture.share(s, 0)
	check(share > 0.1 and share < 0.3, "a decade takes the ruler's culture only partway (%d%%)" % [share * 100])
