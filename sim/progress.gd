class_name Progress
extends RefCounted
## Innovations appear from activity, not from a research menu: each one has drivers
## (per-capita activity such as farming, stone cut, trade) plus diffusion from neighbours
## and off-map partners. Ages advance with enough key innovations, people and a landmark.


static func farm_bonus(p: Polity) -> float:
	var b := 1.0
	if p.knows("irrigation"): b += 0.2
	if p.knows("plough"): b += 0.3
	if p.knows("two_field"): b += 0.2
	if p.knows("calendar"): b += 0.1
	if p.knows("heavy_plough"): b += 0.2
	if p.knows("three_field"): b += 0.2
	if p.traditions.has("harvest_festivals"): b += 0.1
	return b


static func craft_bonus(p: Polity, recipe: String) -> float:
	var b := 1.0
	if p.has_law("guild_monopoly"):
		b += 0.15
	if p.knows("guilds"): b += 0.2
	if p.traditions.has("master_crafts"): b += 0.15
	if recipe == "tools":
		if p.knows("copper_working"): b += 0.5
		if p.knows("iron_working"): b += 0.5
	return b


static func step(g: Game) -> void:
	for p in g.polities:
		if not p.alive or g.settlements_of(p.id).is_empty():
			continue
		var act := activity(g, p)
		for id in Defs.INNOVATIONS:
			if not available(p, id):
				continue
			p.progress[id] = p.progress.get(id, 0.0) + rate(g, p, id, act)
			if p.progress[id] >= Defs.INNOVATIONS[id].cost:
				learn(g, p, id)
		_check_age(g, p)


## Not known, of the polity's age or earlier, prerequisites known.
static func available(p: Polity, id: String) -> bool:
	var d: Dictionary = Defs.INNOVATIONS[id]
	if p.known.has(id) or d.age > p.age:
		return false
	for n in d.get("needs", []):
		if not p.known.has(n):
			return false
	return true


static func learn(g: Game, p: Polity, id: String) -> void:
	p.known[id] = true
	p.progress.erase(id)
	if p.is_player:
		g.log_event("Innovation: %s. %s" % [Defs.INNOVATIONS[id].name, Defs.INNOVATIONS[id].desc], Vector2i(-1, -1), "good")


## Monthly activity per person, by driver.
static func activity(g: Game, p: Polity) -> Dictionary:
	var pop := 0.0
	var a := {}
	for k in Defs.DRIVER_NORM:
		a[k] = 0.0
	for s in g.settlements_of(p.id):
		pop += s.pop
		a.farm += s.employed.get("farm", 0.0)
		a.herd += s.employed.get("pasture", 0.0)
		for good in ["clay", "wool", "stone", "ore", "tin"]:
			a[good] += s.produced.get(good, 0.0) + s.imported.get(good, 0.0)
		a.fish += s.produced.get("fish", 0.0)
		for rid in Defs.RECIPES:
			for good in Defs.RECIPES[rid].out:
				a.goods += s.produced.get(good, 0.0)
		a.trade += s.traded
		a.learning += s.learning
	if p.knows("philosophy"):
		a.learning *= 1.5
	if p.government == "theocracy":
		a.learning *= 1.25
	if p.traditions.has("scriptoria"):
		a.learning *= 1.25
	for k in a:
		a[k] /= maxf(pop, 50.0)
	return a


## Points per month toward innovation `id`.
static func rate(g: Game, p: Polity, id: String, act: Dictionary) -> float:
	var d: Dictionary = Defs.INNOVATIONS[id]
	var drive := 0.0
	for k in d.driver:
		drive = maxf(drive, clampf(act[k] / Defs.DRIVER_NORM[k], 0.0, 2.0))
	var learning_mult := 1.0 + 0.25 * clampf(act.learning / Defs.DRIVER_NORM.learning, 0.0, 2.0)
	var r: float = (Defs.DRIVER_FLOOR + drive) * learning_mult
	for q in g.polities:
		if q != p and q.alive and q.known.has(id) and not p.at_war.has(q.id):
			r += Defs.DIFFUSION * (2.0 if p.trade_pact.has(q.id) else 1.0)
	if d.age <= p.age + 1:
		r += Defs.OFFMAP_DIFFUSION * p.offmap_traded
	return r


static func patronage_cost(p: Polity) -> float:
	return Defs.PATRONAGE_COST * (1 + p.patronage_uses)


## Spends wealth to push one innovation forward. Returns "" or the reason it can't.
static func patronize(g: Game, p: Polity, id: String) -> String:
	if not available(p, id):
		return "not available"
	var cost := patronage_cost(p)
	if p.treasury < cost:
		return "needs %d wealth" % cost
	p.treasury -= cost
	p.patronage_uses += 1
	p.progress[id] = p.progress.get(id, 0.0) + Defs.INNOVATIONS[id].cost * Defs.PATRONAGE_SHARE
	if p.progress[id] >= Defs.INNOVATIONS[id].cost:
		learn(g, p, id)
	return ""


## Unmet requirements to leave the current age (empty = ready).
static func age_missing(g: Game, p: Polity) -> Array[String]:
	var out: Array[String] = []
	var next_exists := false
	for id in Defs.INNOVATIONS:
		next_exists = next_exists or Defs.INNOVATIONS[id].age == p.age + 1
	if not next_exists:
		out.append("the last age in this version")
		return out
	var keys := 0
	for id in p.known:
		if Defs.INNOVATIONS[id].age == p.age:
			keys += 1
	if keys < Defs.AGE_KEYS:
		out.append("%d/%d %s innovations" % [keys, Defs.AGE_KEYS, Defs.AGE_NAMES[p.age]])
	var pop := 0.0
	for s in g.settlements_of(p.id):
		pop += s.pop
	var need: float = Defs.AGE_MIN_POP[p.age]
	if not p.is_player:  # a rival is one capped town (Defs.RIVAL_POP_CAP); it must still be able to advance
		need = minf(need, Defs.RIVAL_POP_CAP[p.age] * 0.9)
	if pop < need:
		out.append("population %d/%d" % [pop, need])
	var landmark: String = Defs.LANDMARKS[p.age]
	if landmark != "" and p.is_player and Buildings.count(g, p.id, landmark) == 0:  # rivals' landmarks are implied
		out.append("the " + Defs.BUILDINGS[landmark].name)
	return out


static func _check_age(g: Game, p: Polity) -> void:
	if not age_missing(g, p).is_empty():
		return
	p.age += 1
	p.patronage_uses = 0
	if p.is_player:
		p.gov_pending = true
	Traditions.on_age(p)
	g.log_event("%s %s the %s!" % [p.name.capitalize(), "enter" if p.is_player else "enters", Defs.AGE_NAMES[p.age]], Vector2i(-1, -1), "good" if p.is_player else "info")
