class_name Health
extends RefCounted
## Health and disease. Health = water + healers - crowding - dirty workshops. A sick share of
## each settlement grows while health is poor and spreads along last month's flows (porters and
## merchants) in proportion to their volume; the recovered are immune for a while.
## Plague is announced months ahead and arrives where goods come in from off-map (Quarantine stops it).


static func health(s: Settlement) -> float:
	var crowd := clampf((s.pop - 300.0) / 3000.0, 0.0, 0.3)
	var dirty: float = 0.5 * s.employed.get("workshop", 0.0) / maxf(s.workers(), 1.0)
	return clampf(0.3 + 0.35 * s.water_share + 0.3 * s.healer_share - crowd - dirty, 0.05, 1.0)


static func step(g: Game) -> void:
	_plague(g)
	for s in g.settlements:
		if s.abandoned:
			continue
		s.health = health(s)
		if s.sick <= 0.0 and s.pop >= Defs.OUTBREAK_MIN_POP and g.rng.randf() < Defs.OUTBREAK_CHANCE * (1.2 - s.health) * minf(s.pop / 500.0, 2.0):
			infect(g, s, Defs.OUTBREAK_SEED, 1.0)
	for f in g.flows:
		var a := g.settlements[f.from]
		var b := g.settlements[f.to]
		var seed: float = f.amount * a.sick * Defs.SPREAD_PER_LOAD * (1.0 - b.immunity)
		if seed >= 0.001 and b.sick < a.sick:
			infect(g, b, seed, a.virulence)
	for s in g.settlements:
		if s.sick > 0.0 and not s.abandoned:
			_progress(g, s)


static func infect(g: Game, s: Settlement, share: float, virulence: float) -> void:
	if s.sick <= 0.0:
		s.sick_dead = 0.0
		if s.polity == 0:
			g.log_event(("Plague reaches %s!" if virulence > 1.0 else "Sickness breaks out in %s. Wells and herbalists help.") % s.name, s.center, "bad")
	s.sick = minf(s.sick + share, 1.0)
	s.virulence = maxf(s.virulence, virulence)


static func _progress(g: Game, s: Settlement) -> void:
	var spread := Defs.INFECTION * (1.3 - s.health) * (0.5 + 0.5 * s.virulence)
	var grown := maxf(0.0, s.sick * (1.0 - s.sick - s.immunity) * spread)
	var recovered := s.sick * Defs.RECOVERY
	var dead := s.pop * s.sick * Defs.SICK_DEATHS * s.virulence * (0.5 if g.polities[s.polity].traditions.has("hardy_folk") else 1.0)
	s.pop = maxf(s.pop - dead, 0.0)
	s.sick_dead += dead
	s.immunity = minf(1.0, s.immunity + recovered)
	s.sick = clampf(s.sick + grown - recovered, 0.0, 1.0)
	if s.sick < 0.002:
		if s.polity == 0:
			g.log_event("The sickness in %s has passed; %d died." % [s.name, s.sick_dead], s.center, "info")
		s.sick = 0.0
		s.virulence = 1.0


## Immunity fades, every month.
static func fade(g: Game) -> void:
	for s in g.settlements:
		s.immunity *= 1.0 - Defs.IMMUNITY_LOSS


static func _plague(g: Game) -> void:
	fade(g)
	if g.plague.is_empty():
		var age := 0
		for p in g.polities:
			if p.alive:
				age = maxi(age, p.age)
		if g.month() == 0 and g.rng.randf() < Defs.PLAGUE_CHANCE[age]:
			g.plague = {"eta": g.rng.randi_range(Defs.PLAGUE_WARNING.x, Defs.PLAGUE_WARNING.y)}
			g.log_event("News from the traders: a pestilence spreads beyond the valley. It may arrive in about %d months, wherever goods come in from off-map (Quarantine stops that trade)." % g.plague.eta, Vector2i(-1, -1), "warn")
		return
	g.plague.eta -= 1
	if g.plague.eta > 0:
		return
	g.plague = {}
	var hit := 0
	for s in g.settlements:
		if s.offmap_loads > 0.0 and not s.abandoned and not g.polities[s.polity].has_law("quarantine"):
			infect(g, s, minf(Defs.PLAGUE_SEED_MAX, s.offmap_loads * Defs.PLAGUE_SEED_PER_LOAD), Defs.PLAGUE_VIRULENCE)
			hit += 1
	if hit == 0:
		g.log_event("The pestilence passes the valley by.", Vector2i(-1, -1), "good")
