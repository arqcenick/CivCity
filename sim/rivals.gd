class_name Rivals
extends RefCounted
## Rival polities. Their towns are real tiles, stamped from a district template as they grow
## (no auto-zoner: _grow skips AI polities), so a town you take keeps its streets and houses.
## Also: relations, influence (economic route), culture pressure (cultural route), the
## seasonal AI and the player's diplomatic actions.


static func setup(g: Game) -> void:
	var names: Array = Defs.RIVAL_NAMES.duplicate()
	for k in g.world.rival_sites.size():
		var site: Vector2i = g.world.rival_sites[k]
		var pname: String = names[g.rng.randi_range(0, names.size() - 1)]
		names.erase(pname)
		var p := g.add_polity("the " + pname, false, Defs.RIVAL_COLORS[k % Defs.RIVAL_COLORS.size()])
		p.personality = Defs.PERSONALITIES[g.rng.randi_range(0, Defs.PERSONALITIES.size() - 1)]
		p.treasury = 300.0
		p.known["irrigation"] = true  # established farming towns
		for id in ["pottery", "weaving", "mining", "trade"]:
			if g.rng.randf() < 0.30:
				p.known[id] = true
		var s := g.add_settlement(p.id, site, Defs.Tier.HAMLET, pname + "dun")
		s.pop = g.rng.randf_range(Defs.RIVAL_START_POP.x, Defs.RIVAL_START_POP.y)
		s.stock = {"food": s.pop * 10.0, "wood": 80.0, "stone": 40.0, "tools": 20.0}
		g._force_building("hall", site, s.id, p.id)
		g._force_building("watch", site + Vector2i(3, -3), s.id, p.id)
		stamp(g, s)
	for p in g.polities:
		for q in g.polities:
			if p != q:
				p.relations[q.id] = Defs.PERSONALITY_RELATION.get(p.personality, 0.0) * 0.5


# --- Towns from a template -----------------------------------------------------------

## Grows a rival town's tiles until housing and farmland fit its people.
static func stamp(g: Game, s: Settlement) -> void:
	var w := g.world
	var p := g.polities[s.polity]
	var cap: float = Defs.RIVAL_POP_CAP[p.age] * (Defs.RIVAL_EXPANSIONIST_CAP if p.personality == "expansionist" else 1.0)
	var want_housing := minf(s.pop * Defs.RIVAL_HOUSING_SLACK, cap)
	var want_farm := s.workers() * Defs.RIVAL_FARM_SHARE
	var level := 2 if g.polities[s.polity].knows("pottery") or s.pop > 250.0 else 1
	var housing := 0.0
	var farm := 0.0
	var markets := 0
	var want_markets := 2 if p.knows("trade") else 0
	var cur_housing := s.housing_total()
	for i in g.zoned.keys():
		if w.owner[i] != s.id:
			continue
		if w.zone[i] == World.Zone.HOUSING:
			var gain: float = Defs.HOUSING_PER_LEVEL[level - 1] - Defs.HOUSING_PER_LEVEL[w.level[i] - 1]
			if w.level[i] < level and cur_housing + gain <= cap:  # older quarters are rebuilt as the town prospers
				w.level[i] = level
				cur_housing += gain
				g.changed[i] = true
			housing += Defs.HOUSING_PER_LEVEL[w.level[i] - 1]
		elif w.zone[i] == World.Zone.FARM:
			farm += _farm_jobs(w, i)
		elif w.zone[i] == World.Zone.MARKET:
			markets += 1
	housing += 20.0  # the hall
	var roads: Array[Vector2i] = []
	for c in _template(g, s):
		if housing >= want_housing and markets >= want_markets:
			break
		var i := w.idx(c.x, c.y)
		if w.owner[i] != s.id or w.building[i] >= 0 or w.terrain[i] == World.Terrain.RIVER or w.terrain[i] == World.Terrain.MOUNTAIN:
			continue
		if w.zone[i] == World.Zone.FARM:
			farm -= _farm_jobs(w, i)
			g._clear_zone(i)
		var d := c - s.center
		if d.x % 4 == 0 or d.y % 4 == 0:
			if w.road[i] == 0:
				w.set_road(c, 1)
				roads.append(c)
				g.changed[i] = true
			continue
		if w.zone[i] != 0:
			continue
		if markets < want_markets:
			_set_lot(g, i, World.Zone.MARKET, 1)
			markets += 1
			continue
		_set_lot(g, i, World.Zone.HOUSING, level)
		housing += Defs.HOUSING_PER_LEVEL[level - 1]
	# Farmland in a ring outside the houses.
	var r0 := maxi(6, ceili(sqrt(want_housing / 6.0)) + 3)
	for c in _template(g, s):
		if farm >= want_farm:
			break
		var i := w.idx(c.x, c.y)
		if (c - s.center).length() < r0 or w.owner[i] != s.id or w.zone[i] != 0 or w.road[i] > 0 or w.building[i] >= 0:
			continue
		var t := w.terrain[i]
		if t == World.Terrain.RIVER or t == World.Terrain.MOUNTAIN:
			continue
		_set_lot(g, i, World.Zone.FARM, 1)
		farm += _farm_jobs(w, i)
	if not roads.is_empty():
		g.routes.roads_changed(roads)


static func _farm_jobs(w: World, i: int) -> float:
	return Defs.FARM_JOBS_PER_TILE if Defs.FIELD_MULT.has(w.terrain[i]) else Defs.PASTURE_JOBS_PER_TILE


## AI towns keep one watch post per tier against raiders.
static func _guard(g: Game, s: Settlement) -> void:
	var have := Buildings.count_at(g, s.id, "watch")
	if have >= maxi(1, s.tier):
		return
	for c in _template(g, s):
		var i := g.world.idx(c.x, c.y)
		if (c - s.center).length() >= 3.0 and g.world.zone[i] == 0 and g.world.road[i] == 0 and g.world.building[i] < 0 				and g.world.owner[i] == s.id and g.world.terrain[i] != World.Terrain.RIVER and g.world.terrain[i] != World.Terrain.MOUNTAIN:
			g._force_building("watch", c, s.id, s.polity)
			return


static func _set_lot(g: Game, i: int, z: int, level: int) -> void:
	var w := g.world
	w.clear_forest(i)
	w.zone[i] = z
	w.level[i] = level
	g.zoned[i] = true
	g.changed[i] = true


## Cells of the settlement's radius, nearest first.
static func _template(g: Game, s: Settlement) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r := s.radius()
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy <= r * r and maxi(absi(dx), absi(dy)) >= 2 and g.world.inb(s.center + Vector2i(dx, dy)):
				out.append(s.center + Vector2i(dx, dy))
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - s.center).length_squared() < (b - s.center).length_squared())
	return out


# --- Monthly: relations, influence, culture, petitions ---------------------------------

static func step(g: Game) -> void:
	for p in g.polities:
		if not p.alive:
			continue
		for q in g.polities:
			if q != p and q.alive:
				var rel: float = p.relations.get(q.id, 0.0)
				p.relations[q.id] = rel + (relation_target(g, p, q) - rel) * Defs.RELATION_DRIFT
	for s in g.settlements:
		if s.abandoned:
			continue
		s.unrest = maxf(0.0, s.unrest - 1.0)
		if s.polity != 0:
			_influence(g, s)
			_culture(g, s)
	if g.month() % 3 == 0:
		for p in g.polities:
			if not p.is_player and p.alive:
				_ai(g, p)


static func relation_target(g: Game, p: Polity, q: Polity) -> float:
	var t: float = Defs.PERSONALITY_RELATION.get(p.personality, 0.0)
	for a in g.settlements_of(p.id):
		for b in g.settlements_of(q.id):
			if Vector2(a.center).distance_to(Vector2(b.center)) < Defs.BORDER_RANGE:
				t -= Defs.BORDER_FRICTION
	t += 20.0 * (_culture_match(g, p, q) - 0.2)
	t += Religion.relation(g, p, q)
	if p.trade_pact.has(q.id):
		t += 15.0
	if p.at_war.has(q.id):
		t -= Defs.WAR_GRUDGE
	if p.vassal_of == q.id:
		t += 10.0
	return clampf(t, -100.0, 100.0)


static func _culture_match(g: Game, p: Polity, q: Polity) -> float:
	var m := 0.0
	var n := 0
	for s in g.settlements_of(p.id):
		m += Culture.share(s, q.id)
		n += 1
	return m / n if n > 0 else 0.0


## Economic route: the player's share of the town's trade, trading posts and gifts.
static func _influence(g: Game, s: Settlement) -> void:
	var with_us := 0.0
	for f in g.flows:
		var other := -1
		if f.from == s.id:
			other = f.to
		elif f.to == s.id:
			other = f.from
		if other >= 0 and g.settlements[other].polity == 0:
			with_us += f.amount
	var share := with_us / maxf(s.traded, 20.0)
	var target := Defs.INFLUENCE_TRADE * minf(share, 1.0) + Defs.TRADEPOST_INFLUENCE * Buildings.count_at(g, s.id, "tradepost")
	target *= 1.0 - s.control / 200.0  # loyal towns are harder to win
	var cur: float = s.influence.get(0, 0.0)
	cur += (target - cur) * Defs.INFLUENCE_DRIFT if target > cur else (target - cur) * Defs.INFLUENCE_DRIFT * 0.3
	s.influence[0] = cur
	var p := g.polities[s.polity]
	if cur >= Defs.PETITION_INFLUENCE and p.relations.get(0, 0.0) >= 0.0 and not p.at_war.has(0) and not g.petitions.has(s.id):
		g.petitions.append(s.id)
		g.log_event("%s petitions to join you! (Diplomacy)" % s.name, s.center, "good")


## Cultural route: faith buildings near a town pull its culture toward yours.
static func _culture(g: Game, s: Settlement) -> void:
	var push := 0.0
	for b in g.buildings:
		if b == null or b.polity != 0:
			continue
		var d: Dictionary = Defs.BUILDINGS[b.type]
		if d.get("effect", "") == "faith" and Vector2(b.pos).distance_to(Vector2(s.center)) < Defs.CULTURE_RANGE:
			push += Defs.CULTURE_PUSH * (3.0 if d.get("unique", false) else 1.0)
	if push <= 0.0:
		return
	var me := g.player()
	push *= (2.0 if me.has_law("tithe") else 1.0) * (1.5 if me.government == "theocracy" else 1.0) * (1.5 if me.traditions.has("pilgrimage") else 1.0)
	Culture.mix(s, {0: 1.0}, push, 1.0)
	if Culture.share(s, 0) >= Defs.DEFECT_SHARE:
		g.log_event("%s's people now feel more yours than theirs: the town defects to you!" % s.name, s.center, "good")
		g.peaceful_gains += 1
		g.transfer(s, 0)


# --- AI (seasonal) ---------------------------------------------------------------

static func _ai(g: Game, p: Polity) -> void:
	for s in g.settlements_of(p.id):
		if s.tier < Defs.Tier.CITY and s.pop >= Defs.TIER_MIN_POP[s.tier + 1] * 1.1:
			s.tier += 1
			g.paint_owner(s)
		stamp(g, s)
		_guard(g, s)
	var player := g.player()
	var rel: float = p.relations.get(0, 0.0)
	var power := War.power(g, p.id)
	var ours := War.power(g, 0)
	if p.at_war.has(0):
		var months: int = g.tick - p.war_start.get(0, g.tick)
		var score: float = p.war_score.get(0, 0.0)
		if (score < -20.0 or months > Defs.WAR_MIN_MONTHS * 2 or (months > Defs.WAR_MIN_MONTHS and score <= 0.0)) and g.rng.randf() < 0.5:
			make_peace(g, p, player)
			return
		if War.armies_of(g, p.id).is_empty() and Defs.RAID_MONTHS.has(g.month()):
			War.ai_attack(g, p)
		return
	if p.vassal_of >= 0 or not player.alive:
		return
	var hostile := p.personality == "aggressive" or p.personality == "expansionist"
	if hostile and rel < Defs.WAR_REL_MAX and power > ours * Defs.WAR_POWER_RATIO and g.tick > Defs.WAR_GRACE_TICKS and g.rng.randf() < 0.25:
		declare_war(g, p, player)
	elif p.personality == "mercantile" and rel > Defs.PACT_MIN_RELATIONS and not p.trade_pact.has(0) and g.rng.randf() < 0.3:
		sign_pact(g, p, player)
		g.log_event("%s offer a trade pact, and you accept." % p.name.capitalize(), Vector2i(-1, -1), "good")


# --- Diplomatic actions (player and AI) ------------------------------------------------

static func gift(g: Game, from: Polity, to: Polity) -> String:
	if from.treasury < Defs.GIFT_COST:
		return "needs %d wealth" % Defs.GIFT_COST
	from.treasury -= Defs.GIFT_COST
	to.treasury += Defs.GIFT_COST
	to.relations[from.id] = to.relations.get(from.id, 0.0) + Defs.GIFT_RELATIONS
	for s in g.settlements_of(to.id):
		s.influence[from.id] = s.influence.get(from.id, 0.0) + Defs.GIFT_INFLUENCE
	return ""


static func sign_pact(_g: Game, a: Polity, b: Polity) -> String:
	if a.relations.get(b.id, 0.0) < Defs.PACT_MIN_RELATIONS and b.relations.get(a.id, 0.0) < Defs.PACT_MIN_RELATIONS:
		return "they need relations of %d+" % Defs.PACT_MIN_RELATIONS
	if a.at_war.has(b.id):
		return "at war"
	a.trade_pact[b.id] = true
	b.trade_pact[a.id] = true
	return ""


static func declare_war(g: Game, a: Polity, b: Polity) -> void:
	a.at_war[b.id] = true
	b.at_war[a.id] = true
	a.trade_pact.erase(b.id)
	b.trade_pact.erase(a.id)
	a.war_start[b.id] = g.tick
	b.war_start[a.id] = g.tick
	a.war_score[b.id] = 0.0
	b.war_score[a.id] = 0.0
	b.relations[a.id] = b.relations.get(a.id, 0.0) - 30.0
	g.log_event("%s declares war on %s!" % [a.name.capitalize(), b.name], Vector2i(-1, -1), "raid")


static func make_peace(g: Game, a: Polity, b: Polity) -> void:
	a.at_war.erase(b.id)
	b.at_war.erase(a.id)
	for army in War.armies_of(g, a.id) + War.armies_of(g, b.id):
		War.disband(g, army)
	g.log_event("Peace between %s and %s." % [a.name, b.name], Vector2i(-1, -1), "good")


## The player asks for peace: accepted when the war is old or going badly for them.
static func offer_peace(g: Game, p: Polity) -> String:
	var months: int = g.tick - p.war_start.get(0, g.tick)
	if p.war_score.get(0, 0.0) > 15.0 and months < Defs.WAR_MIN_MONTHS * 2:
		return "%s think they are winning" % p.name
	make_peace(g, p, g.player())
	return ""


static func accept_petition(g: Game, s: Settlement) -> String:
	if not g.petitions.has(s.id):
		return "no petition"
	g.petitions.erase(s.id)
	var p := g.player()
	if Governance.admin_used(g, p) + Defs.TIER_ADMIN_COST[s.tier] > Governance.admin_capacity(g, p):
		g.log_event("You accept %s even though your administration is stretched." % s.name, s.center, "warn")
	g.log_event("%s joins you peacefully, its houses and people intact." % s.name, s.center, "good")
	g.peaceful_gains += 1
	g.transfer(s, 0)
	return ""
