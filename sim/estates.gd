class_name Estates
extends RefCounted
## The player's estates (commons, makers, priests, elite): influence from their economic base,
## loyalty from needs, laws, government and privileges. Unhappy, influential estates make
## demands; refusing one triggers its crisis. Also laws, government forms, fiefs and secession.
## Rivals are simulated as totals and have no estates.


static func estate(p: Polity, e: String) -> Dictionary:
	if not p.estates.has(e):
		p.estates[e] = {"influence": 0.0, "loyalty": 50.0, "bonus": 0.0, "demand": {}, "demand_tick": -999, "last_demand": -999}
	return p.estates[e]


static func present(g: Game, p: Polity, e: String) -> bool:
	match e:
		"makers":
			if p.age >= 1:
				return true
			for s in g.settlements_of(p.id):
				if s.employed.get("workshop", 0.0) + s.employed.get("market", 0.0) > 0.0:
					return true
			return false
		"elite":
			return p.age >= 1 or fief_count(g, p) > 0 or p.government in ["kingship", "feudal"]
	return true


static func estate_name(p: Polity, e: String) -> String:
	return Defs.ESTATE_NAMES[e][p.age]


static func fief_count(g: Game, p: Polity) -> int:
	var n := 0
	for s in g.settlements_of(p.id):
		if s.fief:
			n += 1
	return n


static func step(g: Game) -> void:
	var p := g.player()
	if g.settlements_of(0).is_empty():
		return
	var base := _bases(g, p)
	var total := 0.0
	for e in base:
		total += base[e]
	for e in Defs.ESTATES:
		var d := estate(p, e)
		var target: float = base.get(e, 0.0) / total * 100.0 if total > 0.0 else 0.0
		d.influence += (target - d.influence) * 0.1
		d.bonus = move_toward(d.bonus, 0.0, 1.0)
		d.loyalty += (loyalty_target(g, p, e) - d.loyalty) * Defs.LOYALTY_DRIFT
		_demands(g, p, e, d)
	_fiefs(g, p)
	_secession(g, p)


## Economic base of each present estate, in comparable "people-weight" units.
static func _bases(g: Game, p: Polity) -> Dictionary:
	var b := {}
	var commons := 0.0
	var makers := 0.0
	var faith := 0.0
	var elite := 0.0
	for s in g.settlements_of(p.id):
		var em := s.employed
		commons += (em.get("farm", 0.0) + em.get("pasture", 0.0) + em.get("extract", 0.0) + em.get("idle", 0.0)) * 0.5
		makers += (em.get("workshop", 0.0) + em.get("market", 0.0)) * 2.0 + s.trade_income * 5.0
		elite += s.garrison * 3.0 + (s.workers() * 0.05 if p.age >= 1 else 0.0) + (40.0 if s.fief else 0.0)
	for bd in g.buildings:
		if bd != null and bd.polity == p.id:
			var d: Dictionary = Defs.BUILDINGS[bd.type]
			if d.get("effect", "") == "faith" or d.has("learning"):
				faith += 25.0 if d.get("unique", false) else 8.0
	b["commons"] = commons
	b["priests"] = faith + 5.0
	if present(g, p, "makers"):
		b["makers"] = makers + 2.0
	if present(g, p, "elite"):
		b["elite"] = elite + 5.0
	return b


static func loyalty_target(g: Game, p: Polity, e: String) -> float:
	var t: float = 50.0 + estate(p, e).bonus
	for law in p.laws:
		t += Defs.LAWS[law].reactions.get(e, 0.0)
	t += Defs.GOVERNMENTS[p.government].reactions.get(e, 0.0)
	var group := g.settlements_of(p.id)
	match e:
		"commons":
			var hungry := 0.0
			for s in group:
				hungry = maxf(hungry, s.food_shortfall)
			t += 10.0 if hungry <= 0.0 else -10.0 - 40.0 * hungry
			if Logistics.food_secure(g, p.id, true):
				t += 5.0
			if not p.at_war.is_empty():
				t -= 10.0
		"makers":
			var income := 0.0
			var needs := 0.0
			for s in group:
				income += s.trade_income
				needs += s.needs_met[1]
			t += 10.0 if income > 0.5 else 0.0
			t += 10.0 * (needs / maxf(group.size(), 1) - 0.5)
		"priests":
			var with_faith := {}
			for b in g.buildings:
				if b != null and b.polity == p.id and b.settlement >= 0 and Defs.BUILDINGS[b.type].get("effect", "") == "faith":
					with_faith[b.settlement] = true
			t += 20.0 * (float(with_faith.size()) / maxf(group.size(), 1) - 0.5)
			if g.creed_tick >= 0:  # once there is a choice, the faithful back their priests
				t += 20.0 * (Religion.polity_share(g, p.id, p.religion) - 0.75)
		"elite":
			t += minf(5.0 * fief_count(g, p), 15.0)
			for q in p.war_score:
				t += clampf(p.war_score[q] / 3.0, -10.0, 10.0)
	return clampf(t, 0.0, 100.0)


# --- Demands and crises ---------------------------------------------------------------

static func _demands(g: Game, p: Polity, e: String, d: Dictionary) -> void:
	if not d.demand.is_empty():
		if g.tick - d.demand_tick >= Defs.DEMAND_MONTHS:
			refuse(g, p, e)
		return
	if not present(g, p, e) or d.influence < Defs.DEMAND_INFLUENCE or d.loyalty >= Defs.DEMAND_LOYALTY:
		return
	if g.tick - d.last_demand < Defs.DEMAND_COOLDOWN:
		return
	var want: Dictionary = Defs.DEMANDS[e].duplicate()
	if want.has("law") and (p.has_law(want.law) or law_problem(p, want.law) != ""):
		want = {"wealth": want.get("alt_wealth", 200.0), "text": "gifts (%d wealth)" % want.get("alt_wealth", 200.0)}
	d.demand = want
	d.demand_tick = g.tick
	d.last_demand = g.tick
	g.log_event("The %s demand %s. Grant it or face their anger (Government)." % [estate_name(p, e), want.text], Vector2i(-1, -1), "warn")


static func grant(g: Game, p: Polity, e: String) -> String:
	var d := estate(p, e)
	if d.demand.is_empty():
		return "no demand"
	if d.demand.has("wealth"):
		if p.treasury < d.demand.wealth:
			return "needs %d wealth" % d.demand.wealth
		p.treasury -= d.demand.wealth
	else:
		p.laws[d.demand.law] = true
	d.demand = {}
	d.bonus += Defs.GRANT_LOYALTY
	g.log_event("You grant the %s their demand." % estate_name(p, e), Vector2i(-1, -1), "good")
	return ""


static func refuse(g: Game, p: Polity, e: String) -> void:
	var d := estate(p, e)
	d.demand = {}
	d.bonus -= 20.0
	crisis(g, p, e)


static func crisis(g: Game, p: Polity, e: String) -> void:
	g.log_event(Defs.CRISES[e], Vector2i(-1, -1), "raid")
	match e:
		"commons":
			for s in g.settlements_of(p.id):
				s.unrest += 20.0
				s.pop *= 0.97
		"makers":
			p.strike_until = g.tick + Defs.CRISIS_MONTHS
		"priests":
			for s in g.settlements_of(p.id):
				s.unrest += 15.0
		"elite":
			var target: Settlement = null
			for s in g.settlements_of(p.id):
				if s.id != p.capital and (target == null or s.pop > target.pop):
					target = s
			if target != null:
				g.secede(target)
			else:
				g.settlements[p.capital].unrest += 25.0


static func on_strike(g: Game, p: Polity) -> bool:
	return g.tick < p.strike_until


# --- Laws and government ---------------------------------------------------------------

static func law_problem(p: Polity, id: String) -> String:
	var d: Dictionary = Defs.LAWS[id]
	if not p.knows(d.get("requires", "")):
		return "needs " + Defs.INNOVATIONS[d.requires].name
	if p.age < d.get("min_age", 0):
		return "needs the " + Defs.AGE_NAMES[d.min_age]
	return ""


static func set_law(p: Polity, id: String, on: bool) -> String:
	if on:
		var why := law_problem(p, id)
		if why != "":
			return why
		p.laws[id] = true
	else:
		p.laws.erase(id)
	return ""


static func government_problem(g: Game, p: Polity, id: String) -> String:
	var d: Dictionary = Defs.GOVERNMENTS[id]
	if p.age < d.get("min_age", 0):
		return "needs the " + Defs.AGE_NAMES[d.min_age]
	var by: String = d.backed_by
	if by != "" and (not present(g, p, by) or estate(p, by).influence < Defs.GOV_BACKING):
		return "the %s need %d%% influence" % [estate_name(p, by), Defs.GOV_BACKING]
	return ""


## Governments change only when an age begins (Polity.gov_pending).
static func choose_government(g: Game, p: Polity, id: String) -> String:
	if not p.gov_pending:
		return "governments change only at the start of an age"
	var why := government_problem(g, p, id)
	if why != "":
		return why
	p.government = id
	p.gov_pending = false
	g.log_event("You rule now as a %s." % Defs.GOVERNMENTS[id].name, Vector2i(-1, -1), "good")
	return ""


# --- Fiefs and secession -----------------------------------------------------------------

static func grant_fief(g: Game, s: Settlement) -> String:
	var p := g.polities[s.polity]
	if s.id == p.capital:
		return "not the capital"
	if s.fief:
		return "already a fief"
	s.fief = true
	s.fief_influence = 0.0
	estate(p, "elite").bonus += 10.0
	g.log_event("%s is granted as a fief to a noble house." % s.name, s.center, "info")
	return ""


static func revoke_fief(g: Game, s: Settlement) -> void:
	var p := g.polities[s.polity]
	var risk := clampf(s.fief_influence / 100.0, 0.0, 1.0) * 0.6
	s.fief = false
	s.fief_demand = false
	s.fief_influence = 0.0
	estate(p, "elite").bonus -= 20.0
	if g.rng.randf() < risk:
		g.log_event("The lord of %s refuses to give it up!" % s.name, s.center, "raid")
		g.secede(s)
	else:
		g.log_event("You take %s back from its lord." % s.name, s.center, "warn")


static func pay_fief(g: Game, s: Settlement) -> String:
	var p := g.polities[s.polity]
	if p.treasury < Defs.FIEF_PAYOFF:
		return "needs %d wealth" % Defs.FIEF_PAYOFF
	p.treasury -= Defs.FIEF_PAYOFF
	s.fief_influence = Defs.FIEF_PAYOFF_RESET
	s.fief_demand = false
	return ""


static func _fiefs(g: Game, p: Polity) -> void:
	if g.month() != 0:
		return
	for s in g.settlements_of(p.id):
		if not s.fief:
			continue
		s.fief_influence = minf(100.0, s.fief_influence + Defs.FIEF_INFLUENCE_PER_YEAR)
		if s.fief_influence >= 100.0 and not s.fief_demand:
			s.fief_demand = true
			g.log_event("The lord of %s demands more: pay %d wealth or revoke the fief (Government)." % [s.name, Defs.FIEF_PAYOFF], s.center, "warn")


## A settlement under 10 control for half a year breaks away when the elite (or, before
## there is one, the commons) are disloyal.
static func _secession(g: Game, p: Polity) -> void:
	var who := "elite" if present(g, p, "elite") else "commons"
	if estate(p, who).loyalty >= 40.0:
		return
	for s in g.settlements_of(p.id):
		if s.id != p.capital and not s.fief and s.low_control_months >= Defs.SECEDE_MONTHS:
			g.log_event("%s, long neglected, declares itself free!" % s.name, s.center, "raid")
			g.secede(s)
			return
