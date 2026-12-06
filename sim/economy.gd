class_name Economy
extends RefCounted
## Production, consumption, population and taxes for every settlement.


static func produce(g: Game) -> void:
	var harvest := g.month() == Defs.HARVEST_MONTH
	for s in g.settlements:
		if not s.abandoned:
			_produce(g, s, harvest)


## Runs after porters, so in a shortage every settlement shares it (see Logistics rationing).
static func consume(g: Game) -> void:
	var season_end := g.month() % 3 == 2
	for s in g.settlements:
		if s.abandoned:
			continue
		_consume(g, s)
		if season_end:
			s.add("food", -s.get_stock("food") * (Defs.SPOIL_GRANARY if s.has_granary else Defs.SPOIL))


static func _produce(g: Game, s: Settlement, harvest: bool) -> void:
	var p := g.polities[s.polity]
	var free := s.workers()
	s.employed.clear()
	s.produced.clear()

	var farmers := minf(free, s.farm_jobs)
	free -= farmers
	var tools_bonus := 1.0
	var tools_use := farmers * Defs.TOOLS_PER_FARMER
	if tools_use > 0.0 and s.get_stock("tools") >= tools_use:
		s.add("tools", -tools_use)
		tools_bonus = Defs.TOOLS_FARM_BONUS
	s.crop += farmers * Defs.FARM_YIELD * s.farm_mult * Progress.farm_bonus(p) * tools_bonus
	if harvest:
		_gain(s, "food", s.crop * (Defs.DROUGHT_YIELD if g.drought else 1.0) * (1.0 + s.silt))
		s.crop = 0.0
		s.silt = 0.0
	s.employed["farm"] = farmers

	var herders := minf(free, s.pasture_jobs)
	free -= herders
	_gain(s, "food", herders * Defs.PASTURE_FOOD)
	_gain(s, "wool", herders * Defs.PASTURE_WOOL)
	s.employed["pasture"] = herders

	var miners := 0.0
	for good in s.extract_jobs:
		var n := minf(free, s.extract_jobs[good])
		free -= n
		miners += n
		var out: float = n * Defs.EXTRACT_RATE[good]
		if good == "food":
			out *= 1.5 if p.knows("sailing") else 1.0
			s.produced["fish"] = s.produced.get("fish", 0.0) + out
		_gain(s, good, out)
	s.employed["extract"] = miners

	var crafters := 0.0
	for rid in s.workshop_jobs:
		var r: Dictionary = Defs.RECIPES[rid]
		if not p.knows(r.requires):
			continue
		var batches := minf(free, s.workshop_jobs[rid])
		for good in r["in"]:
			batches = minf(batches, s.get_stock(good) / r["in"][good])
		free -= batches
		crafters += batches
		for good in r["in"]:
			s.add(good, -batches * r["in"][good])
		for good in r["out"]:
			_gain(s, good, batches * r["out"][good] * Progress.craft_bonus(p, rid))
	s.employed["workshop"] = crafters

	var traders := minf(free, s.market_jobs)
	free -= traders
	s.employed["market"] = traders
	s.employed["idle"] = free


static func _gain(s: Settlement, good: String, amount: float) -> void:
	s.add(good, amount)
	s.produced[good] = s.produced.get(good, 0.0) + amount


static func _consume(g: Game, s: Settlement) -> void:
	var p := g.polities[s.polity]
	var need := s.pop * Defs.FOOD_PER_PERSON * (1.1 if p.has_law("grain_dole") else 1.0)
	var eaten := minf(need, s.get_stock("food"))
	s.add("food", -eaten)
	s.food_shortfall = (need - eaten) / need if need > 0.0 else 0.0
	s.recipe_demand.clear()
	for level in [1, 2]:
		var res := s.residents(level)
		var met := 1.0
		for good in Defs.NEEDS[level]:
			if not can_get(p, s, good):
				continue  # nobody can make it yet: not a need
			var want: float = res * Defs.NEEDS[level][good]
			var got := minf(want, s.get_stock(good))
			s.add(good, -got)
			if want > 0.0:
				met = minf(met, got / want)
			s.recipe_demand[good] = s.recipe_demand.get(good, 0.0) + want - got
		s.needs_met[level] = met


## A good counts as a need once the polity knows how to make it or it is in stock.
static func can_get(p: Polity, s: Settlement, good: String) -> bool:
	if s.get_stock(good) > 0.0:
		return true
	return Defs.RECIPES.has(good) and p.knows(Defs.RECIPES[good].requires)


static func population(g: Game) -> void:
	var secure := {}
	var fed := {}
	for p in g.polities:
		secure[p.id] = Logistics.food_secure(g, p.id)
		fed[p.id] = Logistics.food_secure(g, p.id, true)
	for s in g.settlements:
		if s.abandoned or s.pop <= 0.0:
			continue
		# Growth needs food security, not just a full granary right after harvest:
		# births need food to last until the next harvest, settlers also need the reserve.
		var food := s.get_stock("food")
		if s.food_shortfall > 0.0:
			s.pop -= s.pop * s.food_shortfall * Defs.FAMINE_LOSS * (0.5 if g.polities[s.polity].traditions.has("hardy_folk") else 1.0)
		elif fed[s.polity] and food >= Logistics.target(g, s, "food", true):
			s.pop += s.pop * Defs.BIRTH_RATE
		s.attractiveness = attractiveness(s)
		var free := s.housing_total() - s.pop
		if free > 0.0 and secure[s.polity]:  # porters feed newcomers from the polity's stores
			s.pop += free * Defs.SETTLER_INFLOW * s.attractiveness
		elif free < 0.0:
			s.pop += free * 0.2  # overcrowded: people leave
	_migrate(g)


## 0..1, the mean of normalized terms. Each term is shown in the settlement panel.
static func attractiveness(s: Settlement) -> float:
	var t := attractiveness_terms(s)
	var total := 0.0
	for k in t:
		total += t[k]
	return total / t.size()


static func attractiveness_terms(s: Settlement) -> Dictionary:
	var w := s.workers()
	var idle: float = s.employed.get("idle", 0.0)
	var needs := 1.0
	if s.residents(1) + s.residents(2) > 0.0:
		needs = (s.needs_met[1] * s.residents(1) + s.needs_met[2] * s.residents(2)) / (s.residents(1) + s.residents(2))
	return {
		"jobs": 1.0 - idle / w if w > 0.0 else 1.0,
		"food": clampf(s.get_stock("food") / (s.pop * 3.0 + 1.0), 0.0, 1.0) * (1.0 - s.food_shortfall),
		"needs": needs,
		"safety": s.protection,
		"order": s.control / 100.0,
	}


static func _migrate(g: Game) -> void:
	for a in g.settlements:
		if a.abandoned or a.pop < 10.0:
			continue
		for b in g.settlements:
			if b == a or b.abandoned:
				continue
			var gap: float = b.attractiveness - a.attractiveness - g.routes.between(a, b).days / 60.0
			var room := b.housing_total() - b.pop
			if gap <= 0.0 or room <= 0.0:
				continue
			var flow := minf(minf(a.pop * Defs.MIGRATION_RATE * gap, a.pop * Defs.MIGRATION_CAP), room)
			Culture.mix(b, a.culture, flow, b.pop)
			a.pop -= flow
			b.pop += flow


static func taxes(g: Game) -> void:
	for s in g.settlements:
		if s.abandoned:
			continue
		var p := g.polities[s.polity]
		var t := 0.0
		for level in 3:
			t += s.residents(level) * Defs.TAX[level]
		t *= Defs.TAX_FLOOR + (1.0 - Defs.TAX_FLOOR) * s.control / 100.0
		if not p.knows("coinage"):
			t *= 1.0 - Defs.TRIBUTE_LOSS
		if p.has_law("tithe"):
			t *= 0.9
		if s.fief:
			t *= Defs.FIEF_TAX + (0.1 if p.government == "feudal" else 0.0)
		if Estates.on_strike(g, p):
			t *= 0.7
		if p.has_law("curfew"):
			t -= 1.0
		if p.vassal_of >= 0:
			g.polities[p.vassal_of].treasury += t * Defs.TRIBUTE_SHARE
			t *= 1.0 - Defs.TRIBUTE_SHARE
		s.tax_last = t
		p.treasury += t
	for p in g.polities:
		p.treasury -= g.building_upkeep(p.id)
