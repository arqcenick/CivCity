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
	if p.government == "kingship":
		cap += 1
	if p.knows("bookkeeping"):
		cap += 1
	cap += Buildings.count(g, p.id, "forum")
	return cap


static func admin_used(g: Game, p: Polity) -> int:
	var used := 0
	for s in g.settlements_of(p.id):
		if s.id != p.capital and not s.fief:  # a lord runs a fief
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
			if g.creed_tick >= 0:
				t["faith"] = -Defs.CONTROL_FAITH * (1.0 - Religion.share(s, p.religion))
			if p.is_player:
				var law := 0.0
				if p.has_law("curfew"): law += 5.0
				if p.has_law("grain_dole"): law += 5.0
				if p.government == "republic": law -= 5.0
				t["laws"] = law
				t["estates"] = clampf((Estates.estate(p, "commons").loyalty - 50.0) / 5.0, -10.0, 5.0)
			if s.fief:
				t = {"fief": Defs.FIEF_CONTROL + (10.0 if p.government == "feudal" else 0.0), "unrest": -s.unrest}
			var total := 0.0
			for k in t:
				total += t[k]
			s.control_terms = t
			s.control = clampf(total, 0.0, 100.0)
			s.low_control_months = s.low_control_months + 1 if s.control < Defs.SECEDE_CONTROL else 0
