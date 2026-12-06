class_name Ecology
extends RefCounted
## The watershed. Rivers run from the top edge down, so a settlement's catchment is the land
## north of it. Forest cleared there (World.cleared) raises its spring flood chance. Floods ruin
## unprotected floodplain lots but silt the fields (a better harvest). Levees cover the
## floodplain around them. Lumber camps cut the forest around them and close when it is gone.


static func step(g: Game) -> void:
	_lumber(g)
	for s in g.settlements:
		if not s.abandoned:
			s.flood_risk = flood_chance(g, s)
	if g.month() == Defs.FLOOD_MONTH:
		for s in g.settlements:
			if not s.abandoned and g.rng.randf() < s.flood_risk:
				flood(g, s)


## Share of the forest in the catchment box upstream of `c` that has been cleared.
static func upstream_cleared(g: Game, c: Vector2i) -> float:
	var w := g.world
	var forest := 0
	var cut := 0
	for y in range(maxi(0, c.y - Defs.CATCHMENT_UP), mini(w.height, c.y + 6)):
		for x in range(maxi(0, c.x - Defs.CATCHMENT_HALF_WIDTH), mini(w.width, c.x + Defs.CATCHMENT_HALF_WIDTH + 1)):
			var i := w.idx(x, y)
			if w.cleared[i] == 1:
				cut += 1
			elif w.terrain[i] == World.Terrain.FOREST:
				forest += 1
	return float(cut) / (forest + cut) if forest + cut >= 50 else 0.0


static func flood_chance(g: Game, s: Settlement) -> float:
	return Defs.FLOOD_BASE + Defs.FLOOD_DEFOREST * upstream_cleared(g, s.center)


## The river rises: unprotected floodplain lots lose a level, flooded fields get silt.
static func flood(g: Game, s: Settlement) -> void:
	if g.cover_dirty or g.cover.is_empty():
		Tiles.recompute_coverage(g)
	var w := g.world
	var ruined := 0
	var fields := 0
	var farms := 0
	var held := 0
	for i in g.zoned.keys():
		if w.owner[i] != s.id:
			continue
		if w.zone[i] == World.Zone.FARM:
			farms += 1
		if w.terrain[i] != World.Terrain.FLOODPLAIN:
			continue
		if Tiles.covered(g, "levee", i):
			held += 1
		elif w.zone[i] == World.Zone.FARM:
			fields += 1
		elif w.level[i] > 0:
			w.level[i] -= 1
			g.changed[i] = true
			ruined += 1
	if fields + ruined + held == 0:
		return  # nothing on the floodplain
	s.silt = Defs.SILT_BONUS * fields / maxf(farms, 1.0)
	if s.polity == 0:
		var t := "Spring flood at %s: %d lots ruined" % [s.name, ruined]
		if fields > 0:
			t += ", flooded fields silted (+%d%% harvest)" % int(s.silt * 100)
		if held > 0:
			t += ", levees held %d lots" % held
		g.log_event(t + ".", s.center, "warn" if ruined > 0 else "info")


static func _lumber(g: Game) -> void:
	var w := g.world
	var r := Defs.LUMBER_RANGE
	for b in g.buildings:
		if b == null or b.type != "lumber" or b.get("exhausted", false) or b.settlement < 0:
			continue
		var s := g.settlements[b.settlement]
		if s.employed.get("extract", 0.0) <= 0.0:
			continue
		b["cut"] = b.get("cut", 0) + 1
		if b.cut < Defs.LUMBER_CUT_MONTHS:
			continue
		b.cut = 0
		var best := -1
		var best_d := 1 << 30
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var c: Vector2i = b.pos + Vector2i(dx, dy)
				if w.inb(c) and w.terrain[w.idx(c.x, c.y)] == World.Terrain.FOREST and dx * dx + dy * dy < best_d:
					best_d = dx * dx + dy * dy
					best = w.idx(c.x, c.y)
		if best < 0:
			b["exhausted"] = true
			g.changed[w.idx(b.pos.x, b.pos.y)] = true
			if s.polity == 0:
				g.log_event("The forest around the lumber camp at %s is cut down; the camp closes." % s.name, b.pos, "warn")
		else:
			w.clear_forest(best)
			g.changed[best] = true
			g.routes.roads_changed([Vector2i(best % w.width, best / w.width)])
