class_name Religion
extends RefCounted
## Faith shares per settlement (religion id -> share), like culture. Everyone follows the Old
## Gods until the Creed reaches the valley (when anyone enters Defs.CREED_AGE). Missionaries
## wander everywhere and travel with off-map traders; faith buildings hold or spread their
## owner's faith; people drift to their ruler's faith. A polity may adopt the Creed: rivals do
## once enough of their people follow it, the player chooses when.


static func share(s: Settlement, r: String) -> float:
	return s.faith.get(r, 0.0)


static func mix(s: Settlement, r: String, amount: float) -> void:
	amount = clampf(amount, 0.0, 1.0)
	for k in s.faith:
		s.faith[k] *= 1.0 - amount
	s.faith[r] = s.faith.get(r, 0.0) + amount


## Average share of religion `r` among a polity's people.
static func polity_share(g: Game, pid: int, r: String) -> float:
	var n := 0.0
	var t := 0.0
	for s in g.settlements_of(pid):
		t += share(s, r) * s.pop
		n += s.pop
	return t / n if n > 0.0 else 0.0


static func step(g: Game) -> void:
	if g.creed_tick < 0:
		var top := 0
		for p in g.polities:
			if p.alive:
				top = maxi(top, p.age)
		if top < Defs.CREED_AGE:
			return
		g.creed_tick = g.tick
		g.log_event("Missionaries of the Creed reach the valley. Its faith will spread along trade roads; you may adopt it (Government).", Vector2i(-1, -1), "info")
	var pushes := {}  # settlement id -> {religion: amount}
	for b in g.buildings:
		if b == null:
			continue
		var d: Dictionary = Defs.BUILDINGS[b.type]
		if d.get("effect", "") != "faith":
			continue
		var owner := g.polities[b.polity]
		var amount := Defs.FAITH_PUSH * (3.0 if d.get("unique", false) else (2.0 if b.type == "monastery" else 1.0))
		amount *= (1.5 if owner.traditions.has("pilgrimage") else 1.0) * (2.0 if owner.has_law("tithe") else 1.0)
		for s in g.settlements:
			if not s.abandoned and Vector2(b.pos).distance_to(Vector2(s.center)) < Defs.FAITH_RANGE:
				var m: Dictionary = pushes.get(s.id, {})
				m[owner.religion] = m.get(owner.religion, 0.0) + amount
				pushes[s.id] = m
	for s in g.settlements:
		if s.abandoned:
			continue
		mix(s, g.polities[s.polity].religion, Defs.FAITH_ASSIMILATION)
		mix(s, "creed", Defs.CREED_TRICKLE + minf(s.offmap_loads * Defs.CREED_PER_LOAD, Defs.CREED_SEED_MAX))
		var m: Dictionary = pushes.get(s.id, {})
		for r in m:
			mix(s, r, m[r])
	for p in g.polities:
		if p.alive and not p.is_player and p.religion != "creed" and not g.settlements_of(p.id).is_empty():
			if polity_share(g, p.id, "creed") >= Defs.CONVERT_SHARE.get(p.personality, Defs.CONVERT_SHARE[""]):
				adopt(g, p, "creed")


## Makes `r` the polity's faith. Returns "" or why not.
static func adopt(g: Game, p: Polity, r: String) -> String:
	if g.creed_tick < 0:
		return "the Creed has not reached the valley"
	if p.religion == r:
		return "already your faith"
	p.religion = r
	if p.is_player:
		var d := Estates.estate(p, "priests")
		d.bonus -= Defs.CONVERT_PRIESTS
		g.log_event("You adopt %s. The old priesthood is bitter; towns that keep the old faith grow restless until they turn." % Defs.RELIGIONS[r], Vector2i(-1, -1), "warn")
	else:
		g.log_event("%s adopt %s." % [p.name.capitalize(), Defs.RELIGIONS[r]], Vector2i(-1, -1), "info")
	return ""


## Relations modifier between two polities' rulers.
static func relation(g: Game, p: Polity, q: Polity) -> float:
	if g.creed_tick < 0:
		return 0.0
	if p.religion != q.religion:
		return -Defs.RELIGION_FRICTION
	return Defs.RELIGION_KINSHIP if p.religion == "creed" else 0.0
