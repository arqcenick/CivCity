class_name War
extends RefCounted
## Levies, marches, storms and sieges. Armies are men taken from a settlement's people:
## while away they don't farm, they eat from home stores, and the dead don't come back.
## Army: {id, polity, home, target, men, quality, days_left, days_total, path, state}
## state: "home" (raised, defending its home), "march", "siege", "return".


static func armies_of(g: Game, pid: int) -> Array:
	var out := []
	for a in g.armies:
		if a.polity == pid:
			out.append(a)
	return out


static func quality(p: Polity) -> float:
	var q := 1.0 + 0.25 * p.age
	if p.government == "kingship": q += 0.1
	if p.knows("bronze_working"): q += 0.1
	if p.knows("iron_working"): q += 0.2
	if p.knows("horse_riding"): q += 0.1
	if p.knows("stirrup"): q += 0.2
	if p.traditions.has("warrior_code"): q += 0.15
	return q


## Rough fighting strength: what the polity could raise plus armies already raised.
static func power(g: Game, pid: int) -> float:
	var q := quality(g.polities[pid])
	var t := 0.0
	for s in g.settlements_of(pid):
		t += s.workers() * Defs.LEVY_SHARE * q + s.garrison * Defs.GARRISON_DEFENCE
	for a in armies_of(g, pid):
		t += a.men * a.quality
	return t


static func raise_levy(g: Game, s: Settlement) -> Dictionary:
	var p := g.polities[s.polity]
	var men := floorf(s.workers() * (0.45 if p.has_law("conscription") else Defs.LEVY_SHARE))
	if men < 5.0:
		return {}
	var q := quality(p)
	if s.get_stock("weapons") >= men * 0.2:
		s.add("weapons", -men * 0.2)
		q += 0.5
	s.pop -= men
	var a := {"id": g.next_army, "polity": p.id, "home": s.id, "target": -1, "men": men, "quality": q,
		"days_left": 0.0, "days_total": 0.0, "path": [], "state": "home"}
	g.next_army += 1
	g.armies.append(a)
	if p.is_player:
		g.log_event("%d men levied at %s (quality %.1f)." % [men, s.name, q], s.center, "info")
	return a


static func send(g: Game, a: Dictionary, target: Settlement) -> String:
	var p := g.polities[a.polity]
	if not p.at_war.has(target.polity):
		return "not at war with %s" % g.polities[target.polity].name
	var r := g.routes.between(g.settlements[a.home], target)
	a.target = target.id
	a.path = r.path
	a.days_total = maxf(1.0, r.days * Defs.MARCH_SLOWDOWN)
	a.days_left = a.days_total
	a.state = "march"
	if p.is_player or target.polity == 0:
		g.log_event("%s's army (%d men) marches on %s, %d days away." % [p.name.capitalize(), a.men, target.name, a.days_total],
			target.center, "info" if p.is_player else "raid")
	return ""


static func disband(g: Game, a: Dictionary) -> void:
	var home := g.settlements[a.home]
	if home.polity == a.polity and not home.abandoned:
		home.pop += a.men
	g.armies.erase(a)


## Defence of a settlement against an army: garrison, militia, walls and armies at home.
## Stone Keeps make walls stronger; an attacker with the Trebuchet halves them.
static func defence(g: Game, s: Settlement, attacker := -1) -> float:
	var d := s.garrison * Defs.GARRISON_DEFENCE + s.pop * Defs.SIEGE_MILITIA
	for a in g.armies:
		if a.polity == s.polity and a.state == "home" and a.home == s.id:
			d += a.men * a.quality
	var walls := s.walled_share * (1.25 if g.polities[s.polity].traditions.has("stone_keeps") else 1.0)
	if attacker >= 0 and g.polities[attacker].knows("trebuchet"):
		walls *= 0.5
	return d * (1.0 + walls)


static func step(g: Game) -> void:
	for s in g.settlements:
		s.besieged = false
	var winter := g.month() >= 10 or g.month() <= 1
	for a in g.armies.duplicate():
		if a.state == "home":
			continue
		var p := g.polities[a.polity]
		var loss := Defs.WINTER_ATTRITION if winter else Defs.ATTRITION
		if not g.pay(p.id, {"food": a.men * Defs.FOOD_PER_PERSON}, g.settlements[a.home]):
			loss += Defs.HUNGER_ATTRITION
		a.men = floorf(a.men * (1.0 - loss))
		var target: Settlement = g.settlements[a.target] if a.target >= 0 else null
		match a.state:
			"march":
				a.days_left -= 30.0
				if a.days_left <= 0.0:
					if target.polity == a.polity or not p.at_war.has(target.polity):
						_go_home(g, a)
					else:
						_engage(g, a, target)
			"siege":
				if target.polity == a.polity or not p.at_war.has(target.polity):
					_go_home(g, a)
					continue
				target.besieged = true
				if a.men * a.quality < defence(g, target, a.polity) * 0.4 or a.men < 5.0:
					if p.is_player or target.polity == 0:
						g.log_event("The siege of %s is broken; %s's army falls back." % [target.name, p.name], target.center, "warn")
					_score(g, a.polity, target.polity, -10.0)
					_go_home(g, a)
				elif target.get_stock("food") < target.pop * 0.5:
					if p.is_player or target.polity == 0:
						g.log_event("%s, starving, surrenders to %s." % [target.name, p.name], target.center, "raid" if target.polity == 0 else "good")
					_capture(g, a, target)
			"return":
				a.days_left -= 30.0
				if a.days_left <= 0.0:
					disband(g, a)


static func _engage(g: Game, a: Dictionary, s: Settlement) -> void:
	var att: float = a.men * a.quality
	var d := defence(g, s, a.polity)
	var mine: bool = a.polity == 0 or s.polity == 0
	if att >= d * Defs.STORM_RATIO:
		a.men = floorf(a.men * (1.0 - clampf(0.4 * d / att, 0.05, 0.5)))
		s.pop *= 0.9
		for b in g.armies.duplicate():
			if b.polity == s.polity and b.home == s.id and b.state == "home":
				g.armies.erase(b)  # the defenders' levy is destroyed
		if mine:
			g.log_event("%s's army storms %s (%d vs %d)!" % [g.polities[a.polity].name.capitalize(), s.name, att, d], s.center, "good" if a.polity == 0 else "raid")
		_capture(g, a, s)
	else:
		a.state = "siege"
		s.besieged = true
		if mine:
			g.log_event("%s is too strong to storm (%d vs %d): the army lays siege; it falls when its food runs out." % [s.name, att, d], s.center, "warn")


static func _capture(g: Game, a: Dictionary, s: Settlement) -> void:
	_score(g, a.polity, s.polity, 30.0)
	if a.polity == 0:
		if not g.pending_capture.has(s.id):
			g.pending_capture.append(s.id)
		a.state = "home"  # holds the town until you decide its fate
		a.target = s.id
	else:
		s.unrest = Defs.OCCUPATION_UNREST
		g.transfer(s, a.polity)
		_go_home(g, a)


static func _score(g: Game, winner: int, loser: int, points: float) -> void:
	var w := g.polities[winner]
	var l := g.polities[loser]
	w.war_score[loser] = w.war_score.get(loser, 0.0) + points
	l.war_score[winner] = l.war_score.get(winner, 0.0) - points


static func _go_home(g: Game, a: Dictionary) -> void:
	a.state = "return"
	a.days_left = a.days_total * 0.5
	a.target = -1


## What the player does with a captured town: "occupy", "sack" or "vassalize".
static func decide(g: Game, sid: int, fate: String) -> String:
	if not g.pending_capture.has(sid):
		return "nothing to decide"
	var s := g.settlements[sid]
	var them := g.polities[s.polity]
	g.pending_capture.erase(sid)
	var held: Array = []
	for a in g.armies:
		if a.polity == 0 and a.state == "home" and a.target == sid:
			held.append(a)
	match fate:
		"occupy":
			g.transfer(s, 0)
			s.unrest = Defs.OCCUPATION_UNREST
			g.log_event("You occupy %s. Expect unrest for a few years." % s.name, s.center, "good")
		"sack":
			var cap := g.settlements[g.player().capital]
			for k in s.stock.keys():
				cap.add(k, s.stock[k] * 0.6)
				s.add(k, -s.stock[k] * 0.6)
			s.pop *= 0.7
			for i in g.zoned.keys():
				if g.world.owner[i] == sid and g.world.level[i] > 1:
					g.world.level[i] -= 1
					g.changed[i] = true
			them.relations[0] = them.relations.get(0, 0.0) - 40.0
			g.log_event("You sack %s and carry its stores home." % s.name, s.center, "warn")
		"vassalize":
			them.vassal_of = 0
			Rivals.make_peace(g, them, g.player())
			them.relations[0] = maxf(them.relations.get(0, 0.0), 0.0)
			g.log_event("%s become your vassals and will pay tribute." % them.name.capitalize(), s.center, "good")
		_:
			return "unknown choice"
	for a in held:
		if g.armies.has(a):
			_go_home(g, a)
	return ""


## AI: levy at its biggest town and march on the nearest settlement of a polity it is at war with.
static func ai_attack(g: Game, p: Polity) -> void:
	var home: Settlement = null
	for s in g.settlements_of(p.id):
		if home == null or s.pop > home.pop:
			home = s
	if home == null:
		return
	var target: Settlement = null
	for q in p.at_war:
		for s in g.settlements_of(q):
			if target == null or Vector2(s.center).distance_to(Vector2(home.center)) < Vector2(target.center).distance_to(Vector2(home.center)):
				target = s
	if target == null:
		return
	var a := raise_levy(g, home)
	if not a.is_empty():
		send(g, a, target)
