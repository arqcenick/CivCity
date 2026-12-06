extends "res://tests/test_case.gd"
## M2: founding outposts, extraction camps, promotion, raids, walls.

const T := preload("res://tests/test_tiles.gd")


static func rich_game() -> Game:
	var g := T.new_game()
	var cap := g.settlements[0]
	cap.pop = 200.0
	cap.stock = {"food": 5000.0, "wood": 500.0, "stone": 500.0, "tools": 100.0}
	g.player().treasury = 5000.0
	return g


## First tile 35..70 tiles from the capital where an outpost may be founded.
static func outpost_site(g: Game, near := Vector2i(-1, -1)) -> Vector2i:
	var c := g.world.start_site
	for r in range(35, 70):
		for k in 64:
			var a := TAU * k / 64.0
			var p := c + Vector2i(roundi(cos(a) * r), roundi(sin(a) * r))
			if g.found_problem(p) == "" and (near.x < 0 or Vector2(p).distance_to(Vector2(near)) < 1000):
				return p
	return Vector2i(-1, -1)


func test_found_outpost() -> void:
	var g := rich_game()
	var site := outpost_site(g)
	check(site.x >= 0, "no outpost site found")
	var s := g.found(site)
	check(s != null and s.tier == Defs.Tier.OUTPOST and s.pop == Defs.FOUND_SETTLERS, "outpost founded with settlers")
	check(g.settlements[0].pop == 200.0 - Defs.FOUND_SETTLERS, "settlers leave the capital")
	check(g.found_problem(site + Vector2i(5, 0)).begins_with("too close") or g.found_problem(site + Vector2i(5, 0)).begins_with("inside"), "spacing enforced")
	check(g.zone_problem(site + Vector2i(1, 1), World.Zone.HOUSING) != "", "outposts can't zone")
	# Admin capacity 2, each outpost costs 1: the third fails.
	var s2 := g.found(outpost_site(g))
	check(s2 != null, "second outpost")
	var third := outpost_site(g)
	check(third.x < 0 or g.found_problem(third).begins_with("no admin"), "third outpost blocked by admin: " + (g.found_problem(third) if third.x >= 0 else ""))


func test_extraction_camp_produces() -> void:
	var g := rich_game()
	var cap := g.settlements[0]
	# Find a tile near the capital where a lumber camp fits.
	var at := Vector2i(-1, -1)
	for r in range(4, 20):
		for dx in range(-r, r + 1):
			for dy in [-r, r]:
				var p := cap.center + Vector2i(dx, dy)
				if at.x < 0 and g.place_problem("lumber", p) == "":
					at = p
	check(at.x >= 0, "no lumber site near the capital")
	check(g.place("lumber", at) >= 0, "placed lumber camp")
	Tiles.recount(g)
	check(cap.extract_jobs.get("wood", 0.0) == 10.0, "lumber camp adds 10 wood jobs")
	var wood := cap.get_stock("wood")
	g.step()
	check(cap.produced.get("wood", 0.0) > 0.0 and cap.get_stock("wood") > wood - 1.0, "wood produced")


func test_promote_outpost() -> void:
	var g := rich_game()
	var site := outpost_site(g)
	var s := g.found(site)
	s.pop = 40.0
	var missing := g.promote_missing(s)
	check(missing.size() >= 1 and missing[0].begins_with("road"), "needs a road first: %s" % [missing])
	g.road_cells(_line(g.world.start_site, site), 1)
	g.routes.cache.clear()
	missing = g.promote_missing(s)
	check(missing.is_empty(), "promotable after the road: %s" % [missing])
	var r0 := s.radius()
	check(g.promote(s) and s.tier == Defs.Tier.HAMLET and s.radius() > r0, "promoted to hamlet")


func test_raids() -> void:
	var g := rich_game()
	var s := g.settlements[0]
	s.garrison = 0.0
	s.walled_share = 0.0
	s.pop = 100.0
	var food := s.get_stock("food")
	check(not Raids.resolve(g, s, 50.0), "undefended town loses")
	check(s.get_stock("food") < food and s.pop < 100.0, "raid takes stores and lives")
	s.garrison = 30.0
	food = s.get_stock("food")
	check(Raids.resolve(g, s, 50.0) and s.get_stock("food") == food, "garrison beats the raid")


func test_walls_enclose() -> void:
	var g := rich_game()
	var c := g.world.start_site
	var ring: Array[Vector2i] = []
	for k in range(-6, 7):
		ring.append(c + Vector2i(k, -6))
		ring.append(c + Vector2i(k, 6))
		ring.append(c + Vector2i(-6, k))
		ring.append(c + Vector2i(6, k))
	var built := g.wall_cells(ring, 1)
	Tiles.step(g)
	var w := g.world
	var closed := built == 48
	check(not closed or w.inside[w.idx(c.x, c.y)] == 1, "centre inside a closed ring (%d walls)" % built)
	check(w.inside[w.idx(c.x + 10, c.y)] == 0, "outside stays outside")
	g.bulldoze([c + Vector2i(0, -6)] as Array[Vector2i])
	Tiles.step(g)
	check(w.inside[w.idx(c.x, c.y)] == 0, "a breach opens the ring")


static func _line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var c := a
	while c != b:
		if c.x != b.x:
			c.x += signi(b.x - c.x)
		else:
			c.y += signi(b.y - c.y)
		out.append(c)
	return out
