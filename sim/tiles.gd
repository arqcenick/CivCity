class_name Tiles
extends RefCounted
## Tile-level simulation for settlements with tile_sim: coverage, lot growth, fire,
## and recounting tiles into the settlement capacities the economy runs on.

const COVER_EFFECTS := ["water", "store", "faith", "guard", "health", "levee", "mill"]


static func step(g: Game) -> void:
	if g.wall_dirty:
		g.world.recompute_inside()
		g.wall_dirty = false
	if g.cover_dirty:
		recompute_coverage(g)
	_grow(g)
	_fire(g)
	recount(g)
	demand(g)


static func recompute_coverage(g: Game) -> void:
	var w := g.world
	var n := w.width * w.height
	if g.river_water.is_empty():
		g.river_water.resize(n)
		var r := Defs.WATER_FROM_RIVER
		for i in n:
			if w.terrain[i] == World.Terrain.RIVER:
				var c := Vector2i(i % w.width, i / w.width)
				for dy in range(-r, r + 1):
					for dx in range(-r, r + 1):
						if w.inb(c + Vector2i(dx, dy)):
							g.river_water[w.idx(c.x + dx, c.y + dy)] = 1
	var maps := {}
	for e in COVER_EFFECTS:
		var a := PackedByteArray()
		a.resize(n)
		maps[e] = a
	maps["water"] = g.river_water.duplicate()
	for b in g.buildings:
		if b == null:
			continue
		var d: Dictionary = Defs.BUILDINGS[b.type]
		if not d.has("effect"):
			continue
		var a: PackedByteArray = maps[d.effect]
		var centre: Vector2 = Vector2(b.pos) + Vector2.ONE * (d.size - 1) * 0.5
		var r: int = d.radius
		if d.effect == "water" and g.polities[b.polity].knows("aqueducts"):
			r *= 2
		for dy in range(-r - 1, r + 2):
			for dx in range(-r - 1, r + 2):
				var c := Vector2i(roundi(centre.x) + dx, roundi(centre.y) + dy)
				if w.inb(c) and Vector2(c).distance_to(centre) <= r + 0.5:
					a[w.idx(c.x, c.y)] = 1
		maps[d.effect] = a
	g.cover = maps
	g.cover_dirty = false


static func covered(g: Game, effect: String, i: int) -> bool:
	return g.cover[effect][i] == 1


@warning_ignore("integer_division")
static func _grow(g: Game) -> void:
	var w := g.world
	for i in g.zoned.keys():
		if (i + g.tick) % 3 != 0 or w.burning[i] > 0:
			continue
		var sid := w.owner[i]
		if sid < 0:
			continue
		var s := g.settlements[sid]
		if not s.tile_sim or s.abandoned or not g.polities[s.polity].is_player:
			continue  # rival towns grow by template (Rivals.stamp), never by an auto-zoner
		var z := w.zone[i]
		var lv := w.level[i]
		var target := target_level(g, s, i) if w.road_access[i] > 0 else 0
		if lv < target:
			if lv == 0 and s.demand[zone_key(z)] <= 0.0:
				continue
			if g.rng.randf() < 0.5:
				if z == World.Zone.WORKSHOP and lv == 0:
					var rid := _pick_recipe(g, s)
					if rid < 0:
						continue
					w.recipe[i] = rid + 1
				w.level[i] = lv + 1
				g.changed[i] = true
		elif lv > target and g.rng.randf() < 0.3:
			w.level[i] = lv - 1
			if w.level[i] == 0:
				w.recipe[i] = 0
			g.changed[i] = true


static func zone_key(z: int) -> String:
	return ["", "housing", "farm", "workshop", "market"][z]


## The level a lot can reach given its surroundings. Explains itself via why_not().
static func target_level(g: Game, s: Settlement, i: int) -> int:
	var w := g.world
	match w.zone[i]:
		World.Zone.HOUSING:
			if not covered(g, "water", i) or not covered(g, "store", i) or not covered(g, "faith", i) or not _level2_goods(g, s):
				return 1
			if g.polities[s.polity].age < 1 or w.inside[i] == 0 or s.needs_met[2] < 0.7 or _near_workshop(w, i):
				return 2
			return 3
		World.Zone.FARM:
			return 1
		World.Zone.WORKSHOP:
			return 2 if covered(g, "store", i) and s.demand.workshop > 0.3 else 1
		World.Zone.MARKET:
			return 1 + int(covered(g, "store", i)) + int(s.demand.market > 0.5)
	return 0


## Why a lot is not growing further (for the tile tooltip).
static func why_not(g: Game, i: int) -> String:
	var w := g.world
	var sid := w.owner[i]
	if sid < 0:
		return "outside any settlement"
	var s := g.settlements[sid]
	if w.road_access[i] == 0:
		return "no road within %d tiles" % World.ACCESS_RADIUS
	if w.zone[i] == World.Zone.HOUSING:
		var missing: Array[String] = []
		for e in ["water", "store", "faith"]:
			if not covered(g, e, i):
				missing.append({"water": "water (well or river)", "store": "storehouse", "faith": "shrine"}[e])
		if not _level2_goods(g, s):
			missing.append("goods (pottery, cloth, tools)")
		if not missing.is_empty():
			return "level 2 needs: " + ", ".join(missing)
		if g.polities[s.polity].age < 1:
			return "level 3 needs the Bronze Age"
		if w.inside[i] == 0:
			return "level 3 needs to be inside walls"
		if _near_workshop(w, i):
			return "level 3: too close to workshops"
		if s.needs_met[2] < 0.7:
			return "level 3 needs luxuries"
	var z := zone_key(w.zone[i])
	if z != "" and s.demand[z] <= 0.0 and w.level[i] == 0:
		return "no demand"
	return ""


static func _level2_goods(g: Game, s: Settlement) -> bool:
	if s.residents(1) > 0.0:
		return s.needs_met[1] >= 0.7
	var p := g.polities[s.polity]
	for good in Defs.NEEDS[1]:
		if Economy.can_get(p, s, good) and g.available(s.polity, good) <= 0.0:
			return false
	return true


@warning_ignore("integer_division")
static func _near_workshop(w: World, i: int) -> bool:
	var c := Vector2i(i % w.width, i / w.width)
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var p := c + Vector2i(dx, dy)
			if w.inb(p) and w.zone[w.idx(p.x, p.y)] == World.Zone.WORKSHOP and w.level[w.idx(p.x, p.y)] > 0:
				return true
	return false


## Recipe with the largest unmet demand whose inputs the polity has. -1 if none.
static func _pick_recipe(g: Game, s: Settlement) -> int:
	var p := g.polities[s.polity]
	var best := -1
	var best_score := 0.0
	var ids: Array = Defs.RECIPES.keys()
	for k in ids.size():
		var r: Dictionary = Defs.RECIPES[ids[k]]
		if not p.knows(r.requires):
			continue
		var inputs := true
		for good in r["in"]:
			if g.available(s.polity, good) <= 0.0 and not _produced(g, s.polity, good):
				inputs = false
		if not inputs:
			continue
		var score := 0.1  # tools are always somewhat useful
		for good in r["out"]:
			for o in g.settlements_of(s.polity):
				score += o.recipe_demand.get(good, 0.0)
			score -= _craft_jobs(g, s.polity, ids[k]) * 0.5
		if score > best_score:
			best_score = score
			best = k
	return best


static func _produced(g: Game, pid: int, good: String) -> bool:
	for s in g.settlements_of(pid):
		if s.produced.get(good, 0.0) > 0.0:
			return true
	return false


static func _craft_jobs(g: Game, pid: int, rid: String) -> float:
	var n := 0.0
	for s in g.settlements_of(pid):
		n += s.workshop_jobs.get(rid, 0.0)
	return n


@warning_ignore("integer_division")
static func _fire(g: Game) -> void:
	var w := g.world
	var spreading: Array[int] = []
	for i in g.zoned.keys():
		if w.burning[i] > 0:
			w.burning[i] -= 1
			spreading.append(i)
			if w.burning[i] == 0:
				w.level[i] = 0
				w.recipe[i] = 0
			g.changed[i] = true
		elif w.level[i] > 0 and w.zone[i] != World.Zone.FARM:
			var chance := Defs.FIRE_CHANCE_WATER if covered(g, "water", i) else Defs.FIRE_CHANCE
			if w.owner[i] >= 0 and g.polities[g.settlements[w.owner[i]].polity].has_law("curfew"):
				chance *= 0.5
			if g.rng.randf() < chance * w.level[i]:
				w.burning[i] = Defs.FIRE_MONTHS
				g.changed[i] = true
				var sid := w.owner[i]
				if sid >= 0 and g.settlements[sid].polity == 0:
					g.log_event("Fire in %s!" % g.settlements[sid].name, Vector2i(i % w.width, i / w.width), "warn")
	for i in spreading:
		var c := Vector2i(i % w.width, i / w.width)
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var p: Vector2i = c + d
			if not w.inb(p):
				continue
			var j := w.idx(p.x, p.y)
			if w.level[j] > 0 and w.burning[j] == 0 and w.zone[j] != World.Zone.FARM:
				var chance := Defs.FIRE_SPREAD_WATER if covered(g, "water", j) else Defs.FIRE_SPREAD
				if g.rng.randf() < chance:
					w.burning[j] = Defs.FIRE_MONTHS
					g.changed[j] = true


## Writes tile and building capacities into each tile-simulated settlement.
@warning_ignore("integer_division")
static func recount(g: Game) -> void:
	var w := g.world
	var field_weight := {}
	var housing_tiles := {}
	var inside_tiles := {}
	var water_tiles := {}
	var healer_tiles := {}
	for s in g.settlements:
		if not s.tile_sim:
			continue
		s.housing = [0.0, 0.0, 0.0]
		s.farm_jobs = 0.0
		s.pasture_jobs = 0.0
		s.extract_jobs = {}
		s.workshop_jobs = {}
		s.market_jobs = 0.0
		s.has_granary = false
		s.has_dock = false
		s.garrison = 0.0
		s.learning = 0.0
		field_weight[s.id] = 0.0
		housing_tiles[s.id] = 0
		inside_tiles[s.id] = 0
		water_tiles[s.id] = 0
		healer_tiles[s.id] = 0
	var recipe_ids: Array = Defs.RECIPES.keys()
	for i in g.zoned.keys():
		var sid := w.owner[i]
		var lv := w.level[i]
		if sid < 0 or lv == 0 or w.burning[i] > 0 or not g.settlements[sid].tile_sim:
			continue
		var s := g.settlements[sid]
		match w.zone[i]:
			World.Zone.HOUSING:
				s.housing[lv - 1] += Defs.HOUSING_PER_LEVEL[lv - 1]
				housing_tiles[sid] += 1
				inside_tiles[sid] += w.inside[i]
				water_tiles[sid] += g.cover.water[i]
				healer_tiles[sid] += g.cover.health[i]
			World.Zone.FARM:
				var t := w.terrain[i]
				if Defs.FIELD_MULT.has(t):
					s.farm_jobs += Defs.FARM_JOBS_PER_TILE
					field_weight[sid] += Defs.FARM_JOBS_PER_TILE * Defs.FIELD_MULT[t] * (1.0 + Defs.MILL_BONUS * g.cover.mill[i])
				else:
					s.pasture_jobs += Defs.PASTURE_JOBS_PER_TILE
			World.Zone.WORKSHOP:
				if w.recipe[i] > 0:
					var rid: String = recipe_ids[w.recipe[i] - 1]
					s.workshop_jobs[rid] = s.workshop_jobs.get(rid, 0.0) + Defs.WORKSHOP_JOBS[lv]
			World.Zone.MARKET:
				s.market_jobs += Defs.MARKET_JOBS[lv]
	for b in g.buildings:
		if b == null or b.settlement < 0 or not g.settlements[b.settlement].tile_sim:
			continue
		var s := g.settlements[b.settlement]
		var d: Dictionary = Defs.BUILDINGS[b.type]
		s.housing[0] += d.get("housing", 0.0)
		s.garrison += d.get("garrison", 0.0)
		s.learning += d.get("learning", 0.0)
		if d.get("granary", false):
			s.has_granary = true
		if b.type == "dock":
			s.has_dock = true
		if d.has("extract") and not b.get("exhausted", false):
			s.extract_jobs[d.extract] = s.extract_jobs.get(d.extract, 0.0) + d.jobs
	for s in g.settlements:
		if not s.tile_sim:
			continue
		s.farm_mult = field_weight[s.id] / s.farm_jobs if s.farm_jobs > 0.0 else 1.0
		if s.fief:
			s.garrison += Defs.FIEF_GARRISON
		s.walled_share = float(inside_tiles[s.id]) / housing_tiles[s.id] if housing_tiles[s.id] > 0 else 0.0
		s.water_share = float(water_tiles[s.id]) / housing_tiles[s.id] if housing_tiles[s.id] > 0 else 1.0
		s.healer_share = float(healer_tiles[s.id]) / housing_tiles[s.id] if housing_tiles[s.id] > 0 else 0.0
		s.protection = maxf(s.walled_share, minf(s.garrison / 20.0, 1.0))


## Demand bars, -1..1, per settlement. Food is pooled across the polity, so farm demand is too.
static func demand(g: Game) -> void:
	for p in g.polities:
		var group := g.settlements_of(p.id)
		var supply := 0.0
		var need := 0.0
		for s in group:
			supply += annual_food(g, s)
			need += (s.pop + 10.0) * 12.0 * Defs.FOOD_PER_PERSON * 1.1
		var ratio := supply / need if need > 0.0 else 2.0
		var farm := clampf((1.15 - ratio) * 4.0, -1.0, 1.0)
		var secure := Logistics.food_secure(g, p.id)
		for s in group:
			var w := s.workers()
			var jobs := s.farm_jobs + s.pasture_jobs + s.market_jobs
			for k in s.extract_jobs:
				jobs += s.extract_jobs[k]
			for rid in s.workshop_jobs:
				if p.knows(Defs.RECIPES[rid].requires):
					jobs += s.workshop_jobs[rid]
			var idle: float = s.employed.get("idle", 0.0)
			var housing := clampf((0.3 if secure else -0.3) + (jobs - w) / maxf(w, 10.0), -1.0, 1.0)
			if s.pop < 30.0:
				housing = maxf(housing, 0.6)
			var unmet := 0.0
			for k in s.recipe_demand:
				unmet += s.recipe_demand[k]
			var crafts := 0.0
			for rid in s.workshop_jobs:
				crafts += s.workshop_jobs[rid]
			var tools_gap := maxf(0.0, Logistics.target(g, s, "tools") - s.get_stock("tools"))
			var shop := clampf((unmet + tools_gap) / maxf(5.0, crafts) - 0.2 + (0.3 if idle > w * 0.15 else 0.0), -1.0, 1.0)
			if ratio < 1.0:
				shop = minf(shop, 0.0)  # the food ceiling: no new crafts while food is short
			var market := 0.0
			if p.knows("trade"):
				market = clampf(0.5 - s.market_jobs / maxf(10.0, s.pop * 0.05), -1.0, 1.0)
			s.demand = {"housing": housing, "farm": clampf(farm + (0.3 if idle > w * 0.15 else 0.0), -1.0, 1.0),
				"workshop": shop, "market": market}


## Food a settlement can produce in a year with its current jobs filled as far as workers allow.
static func annual_food(g: Game, s: Settlement) -> float:
	var p := g.polities[s.polity]
	var w := s.workers()
	var farmers := minf(w, s.farm_jobs)
	var herders := minf(w - farmers, s.pasture_jobs)
	var fishers := minf(w - farmers - herders, s.extract_jobs.get("food", 0.0))
	return 12.0 * (farmers * Defs.FARM_YIELD * s.farm_mult * Progress.farm_bonus(p)
		+ herders * Defs.PASTURE_FOOD + fishers * Defs.EXTRACT_RATE["food"])
