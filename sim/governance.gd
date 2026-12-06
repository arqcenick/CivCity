class_name Governance
extends RefCounted
## Control (0..100) per settlement and admin capacity per polity. Every term is capped,
## so no single lever fixes a settlement; tax yield has a floor (see Economy.taxes).


static func admin_capacity(g: Game, p: Polity) -> int:
	var cap := Defs.BASE_ADMIN
	if p.knows("writing"):
		cap += 1
	if p.capital >= 0 and g.settlements[p.capital].tier >= Defs.Tier.TOWN:
		cap += 2
	cap += 2 * Buildings.count(g, p.id, "seat")
	return cap


static func admin_used(g: Game, p: Polity) -> int:
	var used := 0
	for s in g.settlements_of(p.id):
		if s.id != p.capital:
			used += Defs.TIER_ADMIN_COST[s.tier]
	return used


static func update(g: Game) -> void:
	for p in g.polities:
		if p.capital < 0:
			continue
		var over := maxi(0, admin_used(g, p) - admin_capacity(g, p))
		var hubs: Array[Settlement] = [g.settlements[p.capital]]
		for s in g.settlements_of(p.id):
			if s.id != p.capital and Buildings.count_at(g, s.id, "seat") > 0:
				hubs.append(s)
		for s in g.settlements_of(p.id):
			var days := 0.0
			var road_tier := 3
			if not hubs.has(s):
				days = INF
				for h in hubs:
					var r := g.routes.between(s, h)
					if r.days < days:
						days = r.days
						road_tier = r.tier if not r.river else 2
			var t := {
				"base": float(Defs.TIER_ADMIN_BASE[s.tier]),
				"distance": -minf(Defs.CONTROL_DISTANCE_PER_DAY * days, Defs.CONTROL_DISTANCE_CAP),
				"garrison": minf(s.garrison, Defs.CONTROL_GARRISON_CAP),
				"culture": Defs.CONTROL_CULTURE * Culture.share(s, p.id),
				"roads": Defs.CONTROL_ROAD[road_tier],
				"admin": -Defs.CONTROL_ADMIN_OVER * over,
				"unrest": -s.unrest,
			}
			var total := 0.0
			for k in t:
				total += t[k]
			s.control_terms = t
			s.control = clampf(total, 0.0, 100.0)
