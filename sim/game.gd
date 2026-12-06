class_name Game
extends RefCounted
## The whole simulation: state plus the monthly tick. The view reads state and sends
## commands through public methods; it never edits state directly.

var world: World
var routes: Routes
var rng := RandomNumberGenerator.new()
var tick := 0
var polities: Array[Polity] = []
var settlements: Array[Settlement] = []
var buildings: Array = []          # building id -> Dictionary, or null once demolished
var events: Array[Dictionary] = []
var flows: Array[Dictionary] = []  # goods moved last tick: {from, to, good, amount} (carts in the view)
var drought := false
var drought_chance := Defs.DROUGHT_CHANCE
# Tile-sim state
var zoned := {}                 # tile index -> true for every zoned tile
var changed := {}               # tile index -> true; the view redraws these and clears the set
var cover := {}                 # effect -> PackedByteArray (see Tiles.COVER_EFFECTS)
var cover_dirty := true
var wall_dirty := false
var river_water := PackedByteArray()
var armies: Array = []          # see War
var next_army := 0
var pending_capture: Array = []   # settlement ids the player took and must decide about
var petitions: Array = []         # settlement ids asking to join the player
var game_over := false
var plague := {}               # {eta: months} while news of a plague is spreading
var scenario := "valley"       # Defs.SCENARIOS id
var outcome := ""              # "won" / "lost" once the scenario is decided
var peaceful_gains := 0        # towns won by petition or defection
var creed_tick := -1           # when the Creed reached the valley (-1: not yet)
var offmap_routes := {}         # Vector2i(settlement, edge link) -> route (cache)


func _init(w: World, game_seed: int) -> void:
	world = w
	routes = Routes.new(w)
	rng.seed = game_seed
	tick = Defs.HARVEST_MONTH + 1  # games start in October, right after the harvest


func month() -> int:
	return tick % 12


@warning_ignore("integer_division")
func year() -> int:
	return tick / 12


func player() -> Polity:
	return polities[0]


func add_polity(pname: String, is_player: bool, color: Color) -> Polity:
	var p := Polity.new(polities.size(), pname, is_player, color)
	polities.append(p)
	return p


func add_settlement(pid: int, at: Vector2i, tier: int, sname: String) -> Settlement:
	var s := Settlement.new(settlements.size(), sname, pid, at, tier)
	settlements.append(s)
	var p := polities[pid]
	if p.capital < 0:
		p.capital = s.id
	paint_owner(s)
	return s


func settlements_of(pid: int) -> Array[Settlement]:
	var out: Array[Settlement] = []
	for s in settlements:
		if s.polity == pid and not s.abandoned:
			out.append(s)
	return out


## Claims tiles within the settlement's radius, unless a nearer settlement already owns them.
func paint_owner(s: Settlement) -> void:
	var r := s.radius()
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := s.center + Vector2i(dx, dy)
			if dx * dx + dy * dy > r * r or not world.inb(c):
				continue
			var i := world.idx(c.x, c.y)
			var cur := world.owner[i]
			if cur < 0 or cur == s.id or settlements[cur].center.distance_squared_to(c) > s.center.distance_squared_to(c):
				world.owner[i] = s.id


func log_event(text: String, pos := Vector2i(-1, -1), kind := "info") -> void:
	events.append({"tick": tick, "text": text, "pos": pos, "kind": kind})
	if events.size() > 200:
		events.pop_front()


func step() -> void:
	if month() == 0:
		drought = rng.randf() < drought_chance
		if drought:
			log_event("Drought this year: harvests will be poor.", Vector2i(-1, -1), "warn")
	flows.clear()
	Economy.produce(self)
	Logistics.porters(self)
	Trade.step(self)
	Economy.consume(self)
	Economy.population(self)
	Ecology.step(self)
	Health.step(self)
	Culture.step(self)
	Religion.step(self)
	Governance.update(self)
	Economy.taxes(self)
	Progress.step(self)
	Rivals.step(self)
	Estates.step(self)
	War.step(self)
	Raids.step(self)
	Tiles.step(self)
	routes.refresh()
	Scenarios.check(self)
	tick += 1


## Total of a good across a polity's settlements that are linked to `at` by a route.
func available(pid: int, good: String) -> float:
	var total := 0.0
	for s in settlements_of(pid):
		total += s.get_stock(good)
	return total


func can_pay(pid: int, cost: Dictionary) -> bool:
	for k in cost:
		var have: float = polities[pid].treasury if k == "wealth" else available(pid, k)
		if have < cost[k]:
			return false
	return true


## Takes goods from `at` first, then from the polity's other settlements (porters fetch them).
func pay(pid: int, cost: Dictionary, at: Settlement = null) -> bool:
	if not can_pay(pid, cost):
		return false
	for k in cost:
		if k == "wealth":
			polities[pid].treasury -= cost[k]
			continue
		var left: float = cost[k]
		var order := settlements_of(pid)
		if at != null:
			order.erase(at)
			order.push_front(at)
		for s in order:
			var take := minf(left, s.get_stock(k))
			s.add(k, -take)
			left -= take
	return true


# --- Commands (called by the view) ---------------------------------------------

## Sets up a new game: the player's capital hamlet at the map's start site.
func start_new() -> void:
	add_polity("Your people", true, Color(1.0, 0.82, 0.25))
	var s := add_settlement(0, world.start_site, Defs.Tier.HAMLET, "Capital")
	_force_building("hall", world.start_site, s.id, 0)
	s.pop = 20.0
	s.stock = {"food": 1500.0, "wood": 120.0, "stone": 40.0, "tools": 20.0}
	player().treasury = 600.0
	Rivals.setup(self)
	Tiles.step(self)


func settlement_at(c: Vector2i) -> Settlement:
	if not world.inb(c):
		return null
	var sid := world.owner[world.idx(c.x, c.y)]
	return settlements[sid] if sid >= 0 else null


func _buildable(c: Vector2i) -> bool:
	if not world.inb(c):
		return false
	var i := world.idx(c.x, c.y)
	var t := world.terrain[i]
	return t != World.Terrain.MOUNTAIN and t != World.Terrain.RIVER and world.building[i] < 0


## "" if the player can zone tile c as z, else the reason.
func zone_problem(c: Vector2i, z: int) -> String:
	if not _buildable(c):
		return "can't build here"
	var i := world.idx(c.x, c.y)
	var s := settlement_at(c)
	if s == null or s.polity != 0:
		return "outside your settlements"
	if s.tier == Defs.Tier.OUTPOST:
		return "outposts can't zone; promote to a hamlet"
	if world.road[i] > 0:
		return "road"
	if Defs.ZONE_REQUIRES.has(z) and not player().knows(Defs.ZONE_REQUIRES[z]):
		return "needs %s" % Defs.ZONE_REQUIRES[z].capitalize()
	if z == World.Zone.FARM and world.terrain[i] == World.Terrain.FOREST:
		return ""  # clearing the forest is part of zoning farmland
	return ""


func zone_cells(cells: Array[Vector2i], z: int) -> int:
	var n := 0
	for c in cells:
		if zone_problem(c, z) != "":
			continue
		var i := world.idx(c.x, c.y)
		if world.zone[i] == z:
			continue
		if world.clear_forest(i):
			settlement_at(c).add("wood", Defs.FOREST_CLEAR_WOOD)
			routes.roads_changed([c])
		world.zone[i] = z
		world.level[i] = 0
		world.recipe[i] = 0
		zoned[i] = true
		changed[i] = true
		n += 1
	return n


## Cost of a road on tile c ({} if impossible). Rivers need a bridge.
func road_cost(c: Vector2i, tier: int) -> Dictionary:
	if not world.inb(c):
		return {}
	var i := world.idx(c.x, c.y)
	if world.terrain[i] == World.Terrain.MOUNTAIN or world.building[i] >= 0 or world.road[i] >= tier:
		return {}
	var cost: Dictionary = Defs.ROAD_COST[tier].duplicate()
	if player().has_law("corvee") and cost.has("wealth"):
		cost.wealth *= 0.5
	if world.terrain[i] == World.Terrain.RIVER:
		for k in Defs.BRIDGE_COST:
			cost[k] = cost.get(k, 0.0) + Defs.BRIDGE_COST[k]
	return cost


func road_problem(tier: int) -> String:
	var req: String = Defs.ROAD_REQUIRES[tier]
	return "" if player().knows(req) else "needs %s" % req.capitalize()


func road_cells(cells: Array[Vector2i], tier: int) -> int:
	if road_problem(tier) != "":
		return 0
	var done: Array[Vector2i] = []
	for c in cells:
		var cost := road_cost(c, tier)
		if cost.is_empty() or not pay(0, cost, settlement_at(c)):
			continue
		var i := world.idx(c.x, c.y)
		if world.zone[i] != 0:
			_clear_zone(i)
		world.set_road(c, tier)
		done.append(c)
		changed[i] = true
	if not done.is_empty():
		routes.roads_changed(done)
	return done.size()


func _clear_zone(i: int) -> void:
	world.zone[i] = 0
	world.level[i] = 0
	world.recipe[i] = 0
	world.burning[i] = 0
	zoned.erase(i)
	changed[i] = true


## Removes roads, zones and non-centre buildings on the given tiles.
func bulldoze(cells: Array[Vector2i]) -> int:
	var n := 0
	var roads: Array[Vector2i] = []
	for c in cells:
		if not world.inb(c):
			continue
		var i := world.idx(c.x, c.y)
		var s := settlement_at(c)
		if s != null and s.polity != 0:
			continue
		if world.building[i] >= 0:
			var b: Dictionary = buildings[world.building[i]]
			if b.polity == 0 and not Defs.BUILDINGS[b.type].get("center", false):
				remove_building(b.id)
				n += 1
		if world.zone[i] != 0:
			_clear_zone(i)
			n += 1
		if world.road[i] > 0:
			world.set_road(c, 0)
			roads.append(c)
			changed[i] = true
			n += 1
		if world.wall[i] > 0:
			world.wall[i] = 0
			changed[i] = true
			wall_dirty = true
			n += 1
	if not roads.is_empty():
		routes.roads_changed(roads)
	return n



## "" if the polity could build `type` somewhere (knowledge, age, uniqueness, cost), else the reason.
func build_problem(type: String, pid := 0) -> String:
	var d: Dictionary = Defs.BUILDINGS[type]
	var p := polities[pid]
	if not p.knows(d.get("requires", "")):
		return "needs %s" % Defs.INNOVATIONS[d.requires].name
	if d.has("religion") and p.religion != d.religion:
		return "needs %s as your faith" % Defs.RELIGIONS[d.religion]
	if p.age < d.get("min_age", 0):
		return "needs the %s" % Defs.AGE_NAMES[d.min_age]
	if d.get("unique", false) and Buildings.count(self, pid, type) > 0:
		return "you already have one"
	if not can_pay(pid, d.cost):
		return "can't afford"
	return ""


## "" if the player may place `type` with its top-left corner at c, else the reason.
func place_problem(type: String, c: Vector2i, pid := 0) -> String:
	var d: Dictionary = Defs.BUILDINGS[type]
	if d.get("center", false):
		return "founded, not built"
	if not polities[pid].knows(d.get("requires", "")):
		return "needs %s" % String(d.requires).capitalize()
	var size: int = d.size
	for dy in size:
		for dx in size:
			var p := c + Vector2i(dx, dy)
			if not world.inb(p):
				return "off the map"
			var i := world.idx(p.x, p.y)
			if world.building[i] >= 0 or world.road[i] > 0:
				return "occupied"
			var t := world.terrain[i]
			if t == World.Terrain.RIVER or (t == World.Terrain.MOUNTAIN and not d.get("on_mountain", false)):
				return "can't build here"
	var s := settlement_at(c)
	if d.get("outside", false):
		if _nearest_own(c, pid, 25) == null:
			return "must be within 25 tiles of your settlement"
	elif d.get("foreign", false):
		if s == null or s.polity == pid:
			return "build it inside a rival town"
		if polities[pid].at_war.has(s.polity):
			return "you are at war with them"
		if Buildings.count_at(self, s.id, type) > 0:
			return "already has one"
	elif s == null or s.polity != pid:
		return "outside your settlements"
	elif s.tier < d.get("min_tier", 0):
		return "needs a %s or larger" % Defs.TIER_NAMES[d.min_tier]
	elif d.get("not_capital", false) and s.id == polities[pid].capital:
		return "not in the capital"
	if d.get("unique", false) and Buildings.count(self, pid, type) > 0:
		return "you already have one"
	if polities[pid].age < d.get("min_age", 0):
		return "needs the %s" % Defs.AGE_NAMES[d.min_age]
	if d.has("religion") and polities[pid].religion != d.religion:
		return "needs %s as your faith" % Defs.RELIGIONS[d.religion]
	if s != null and d.get("one_per_settlement", false) and Buildings.count_at(self, s.id, type) > 0:
		return "already has one"
	var site: String = d.get("site", "")
	if site != "" and not _site_ok(site, c, size):
		return {"forest": "needs forest nearby", "stone": "needs stone or hills", "ore": "needs an ore deposit",
			"tin": "needs a tin deposit", "clay": "needs a clay deposit", "river": "needs to touch the river"}[site]
	if not can_pay(pid, d.cost):
		return "can't afford"
	return ""


func place(type: String, c: Vector2i, pid := 0) -> int:
	if place_problem(type, c, pid) != "":
		return -1
	var d: Dictionary = Defs.BUILDINGS[type]
	var s := settlement_at(c)
	if d.get("outside", false) and (s == null or s.polity != pid):
		s = _nearest_own(c, pid, 25)
	pay(pid, d.cost, s if s.polity == pid else null)
	var bid := _force_building(type, c, s.id, pid)
	if type == "dock":
		s.has_dock = true
		routes.cache.clear()  # river links change this settlement's routes
	return bid


func _force_building(type: String, c: Vector2i, sid: int, pid: int) -> int:
	var d: Dictionary = Defs.BUILDINGS[type]
	var b := {"id": buildings.size(), "type": type, "pos": c, "size": d.size, "settlement": sid, "polity": pid}
	buildings.append(b)
	for dy in d.size:
		for dx in d.size:
			var i := world.idx(c.x + dx, c.y + dy)
			if world.zone[i] != 0:
				_clear_zone(i)
			world.clear_forest(i)
			world.building[i] = b.id
			changed[i] = true
	cover_dirty = true
	return b.id


func remove_building(bid: int) -> void:
	var b: Dictionary = buildings[bid]
	for dy in b.size:
		for dx in b.size:
			var i := world.idx(b.pos.x + dx, b.pos.y + dy)
			world.building[i] = -1
			changed[i] = true
	buildings[bid] = null
	cover_dirty = true


func _nearest_own(c: Vector2i, pid: int, max_dist: float) -> Settlement:
	var best: Settlement = null
	var best_d := max_dist
	for s in settlements_of(pid):
		var d := Vector2(c).distance_to(Vector2(s.center))
		if d <= best_d:
			best_d = d
			best = s
	return best


func _site_ok(site: String, c: Vector2i, size: int) -> bool:
	for dy in range(-2, size + 2):
		for dx in range(-2, size + 2):
			var p := c + Vector2i(dx, dy)
			if not world.inb(p):
				continue
			var i := world.idx(p.x, p.y)
			var inner := dx >= 0 and dy >= 0 and dx < size and dy < size
			match site:
				"forest":
					if world.terrain[i] == World.Terrain.FOREST: return true
				"stone":
					if inner and (world.deposit[i] == World.Deposit.STONE or world.terrain[i] == World.Terrain.HILLS or world.terrain[i] == World.Terrain.MOUNTAIN): return true
				"ore":
					if inner and world.deposit[i] == World.Deposit.ORE: return true
				"tin":
					if inner and world.deposit[i] == World.Deposit.TIN: return true
				"clay":
					if inner and world.deposit[i] == World.Deposit.CLAY: return true
				"river":
					if absi(dx - size / 2) <= size and absi(dy - size / 2) <= size and world.terrain[i] == World.Terrain.RIVER and (dx == -1 or dy == -1 or dx == size or dy == size): return true
	return false


func building_upkeep(pid: int) -> float:
	var t := 0.0
	for b in buildings:
		if b != null and b.polity == pid:
			t += Defs.BUILDINGS[b.type].get("upkeep", 0.0)
	return t


# --- Settlements: founding and promotion -------------------------------------------

## "" if the player can found an outpost at c, else the reason.
func found_problem(c: Vector2i, pid := 0) -> String:
	if not _buildable(c):
		return "can't build here"
	if world.owner[world.idx(c.x, c.y)] >= 0:
		return "inside another settlement's land"
	for s in settlements:
		if not s.abandoned and Vector2(s.center).distance_to(Vector2(c)) < Defs.MIN_SETTLEMENT_SPACING:
			return "too close to %s (min %d tiles)" % [s.name, Defs.MIN_SETTLEMENT_SPACING]
	var p := polities[pid]
	if Governance.admin_used(self, p) + Defs.TIER_ADMIN_COST[0] > Governance.admin_capacity(self, p):
		return "no admin capacity (%d/%d): learn Writing or build a Governor's House" % [Governance.admin_used(self, p), Governance.admin_capacity(self, p)]
	if found_source(c, pid) == null:
		return "needs a settlement of %d+ people within %d tiles" % [Defs.FOUND_MIN_SOURCE_POP, Defs.FOUND_MAX_DISTANCE]
	if not can_pay(pid, Defs.FOUND_COST):
		return "can't afford (%s)" % _cost_str(Defs.FOUND_COST)
	return ""


## The settlement that sends the settlers: the nearest one with enough people.
func found_source(c: Vector2i, pid := 0) -> Settlement:
	var best: Settlement = null
	for s in settlements_of(pid):
		var d := Vector2(s.center).distance_to(Vector2(c))
		if s.pop >= Defs.FOUND_MIN_SOURCE_POP and d <= Defs.FOUND_MAX_DISTANCE and (best == null or d < Vector2(best.center).distance_to(Vector2(c))):
			best = s
	return best


func found(c: Vector2i, pid := 0) -> Settlement:
	if found_problem(c, pid) != "":
		return null
	var src := found_source(c, pid)
	pay(pid, Defs.FOUND_COST, src)
	var s := add_settlement(pid, c, Defs.Tier.OUTPOST, _new_name())
	s.tile_sim = src.tile_sim
	src.pop -= Defs.FOUND_SETTLERS
	s.pop = Defs.FOUND_SETTLERS
	s.culture = src.culture.duplicate()
	s.stock = {"food": Defs.FOUND_COST.food, "tools": Defs.FOUND_COST.tools}
	_force_building("camp", c, s.id, pid)
	for i in world.owner.size():
		if world.owner[i] == s.id:
			changed[i] = true
	log_event("%s founded by settlers from %s." % [s.name, src.name], c, "good")
	return s


func _new_name() -> String:
	var used := {}
	for s in settlements:
		used[s.name] = true
	for n in Defs.SETTLEMENT_NAMES:
		if not used.has(n):
			return n
	return "Settlement %d" % settlements.size()


## Unmet promotion requirements for s (empty = can promote).
func promote_missing(s: Settlement) -> Array[String]:
	var out: Array[String] = []
	if s.tier >= Defs.Tier.CITY:
		out.append("already a city")
		return out
	if s.pop < Defs.TIER_MIN_POP[s.tier + 1]:
		out.append("population %d/%d" % [s.pop, Defs.TIER_MIN_POP[s.tier + 1]])
	var need: Dictionary = Defs.PROMOTE_NEEDS[s.tier]
	var p := polities[s.polity]
	if need.get("road", false) and s.id != p.capital:
		var r := routes.between(s, settlements[p.capital])
		if r.tier < 1 and not r.river:
			out.append("road to %s" % settlements[p.capital].name)
	for b in need.get("buildings", []):
		if Buildings.count_at(self, s.id, b) == 0:
			out.append(Defs.BUILDINGS[b].name)
	if need.has("walls") and s.walled_share < need.walls:
		out.append("%d%% of housing inside walls (now %d%%)" % [need.walls * 100, s.walled_share * 100])
	var extra: int = Defs.TIER_ADMIN_COST[s.tier + 1] - Defs.TIER_ADMIN_COST[s.tier]
	if s.id != p.capital and extra > 0 and Governance.admin_used(self, p) + extra > Governance.admin_capacity(self, p):
		out.append("admin capacity")
	if not can_pay(s.polity, Defs.TIER_UP_COST[s.tier]):
		out.append(_cost_str(Defs.TIER_UP_COST[s.tier]))
	return out


func promote(s: Settlement) -> bool:
	if not promote_missing(s).is_empty():
		return false
	pay(s.polity, Defs.TIER_UP_COST[s.tier], s)
	s.tier += 1
	paint_owner(s)
	for i in world.owner.size():
		if world.owner[i] == s.id:
			changed[i] = true
	log_event("%s is now a %s." % [s.name, Defs.TIER_NAMES[s.tier]], s.center, "good")
	return true


func _cost_str(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for k in cost:
		parts.append("%d %s" % [cost[k], k])
	return ", ".join(parts)


# --- Walls ----------------------------------------------------------------------

func wall_problem(tier: int) -> String:
	var req: String = Defs.WALL_REQUIRES[tier]
	return "" if player().knows(req) else "needs %s" % req.capitalize()


func wall_cells(cells: Array[Vector2i], tier: int) -> int:
	if wall_problem(tier) != "":
		return 0
	var n := 0
	for c in cells:
		if not _buildable(c):
			continue
		var i := world.idx(c.x, c.y)
		var s := settlement_at(c)
		if world.wall[i] >= tier or (s != null and s.polity != 0) or _nearest_own(c, 0, 40) == null:
			continue
		var wcost: Dictionary = Defs.WALL_COST[tier].duplicate()
		if player().has_law("corvee"):
			wcost.wealth *= 0.5
		if not pay(0, wcost, s):
			break
		if world.zone[i] != 0:
			_clear_zone(i)
		world.wall[i] = tier
		changed[i] = true
		n += 1
	if n > 0:
		wall_dirty = true
	return n


## Hands a settlement (its tiles, buildings and people) to another polity.
func transfer(s: Settlement, pid: int) -> void:
	var old := polities[s.polity]
	s.polity = pid
	s.priority = false
	s.influence.clear()
	petitions.erase(s.id)
	pending_capture.erase(s.id)
	for b in buildings:
		if b != null and b.settlement == s.id:
			if b.type == "tradepost" and b.polity == pid:
				remove_building(b.id)
			else:
				b.polity = pid
	for a in armies.duplicate():
		if a.polity == old.id and a.home == s.id:
			armies.erase(a)
	if old.capital == s.id:
		var rest := settlements_of(old.id)
		old.capital = rest[0].id if not rest.is_empty() else -1
		if rest.is_empty():
			old.alive = false
			for q in polities:
				q.at_war.erase(old.id)
			log_event("%s are no more." % old.name.capitalize(), s.center, "warn")
	if polities[pid].capital < 0:
		polities[pid].capital = s.id
	for i in world.owner.size():
		if world.owner[i] == s.id:
			changed[i] = true
	cover_dirty = true
	if settlements_of(0).is_empty() and not game_over:
		game_over = true
		log_event("Your last settlement has fallen. Your people are scattered.", s.center, "raid")


## A settlement breaks away and becomes a new rival polity.
func secede(s: Settlement) -> Polity:
	var old := polities[s.polity]
	var p := add_polity("the free folk of " + s.name, false, Defs.RIVAL_COLORS[polities.size() % Defs.RIVAL_COLORS.size()].darkened(0.25))
	p.personality = Defs.PERSONALITIES[rng.randi_range(0, Defs.PERSONALITIES.size() - 1)]
	p.known = old.known.duplicate()
	p.age = old.age
	p.religion = old.religion
	p.treasury = 100.0
	for q in polities:
		if q != p:
			q.relations[p.id] = -40.0 if q == old else 0.0
			p.relations[q.id] = q.relations[p.id]
	s.fief = false
	s.fief_demand = false
	s.unrest = 0.0
	s.low_control_months = 0
	transfer(s, p.id)
	return p


## Extra state from later systems goes through these two hooks.
func save_extra() -> Dictionary:
	return {"armies": armies, "next_army": next_army, "pending_capture": pending_capture, "petitions": petitions, "game_over": game_over, "plague": plague,
		"scenario": scenario, "outcome": outcome, "peaceful_gains": peaceful_gains, "creed_tick": creed_tick}


func load_extra(d: Dictionary) -> void:
	armies = d.get("armies", [])
	next_army = d.get("next_army", 0)
	pending_capture = d.get("pending_capture", [])
	petitions = d.get("petitions", [])
	game_over = d.get("game_over", false)
	plague = d.get("plague", {})
	scenario = d.get("scenario", "valley")
	outcome = d.get("outcome", "")
	peaceful_gains = d.get("peaceful_gains", 0)
	creed_tick = d.get("creed_tick", -1)
