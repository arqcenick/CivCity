class_name Logistics
extends RefCounted
## Porters: the state moves goods between its own settlements to keep each one at its
## target stock (food until the next harvest plus a reserve, workshop inputs, needs).
## Limited by route capacity; food spoils on the way.


static func months_to_harvest(month: int) -> int:
	var m := (Defs.HARVEST_MONTH - month + 12) % 12
	return 12 if m == 0 else m


## Stock a settlement wants to hold. `urgent` = the minimum: food to reach the next harvest
## (one month for fieldless outposts), half the target for other goods.
static func target(g: Game, s: Settlement, good: String, urgent := false) -> float:
	var p := g.polities[s.polity]
	if good == "food":
		if s.farm_jobs <= 0.0:
			return s.pop * Defs.FOOD_PER_PERSON * (1 if urgent else s.reserve_months)
		return s.pop * Defs.FOOD_PER_PERSON * (months_to_harvest(g.month()) + (0 if urgent else s.reserve_months))
	if urgent:
		return target(g, s, good) * 0.5
	var t := 0.0
	for rid in s.workshop_jobs:
		var r: Dictionary = Defs.RECIPES[rid]
		if p.knows(r.requires) and r["in"].has(good):
			t += s.workshop_jobs[rid] * r["in"][good] * 2.0
	for level in [1, 2]:
		t += s.residents(level) * Defs.NEEDS[level].get(good, 0.0) * 3.0
	if good == "tools":
		t += s.farm_jobs * Defs.TOOLS_PER_FARMER * 3.0
	if s.id == p.capital and (good == "wood" or good == "stone"):
		t += 100.0  # building materials gather at the capital
	return t


static func porters(g: Game) -> void:
	for p in g.polities:
		var group := g.settlements_of(p.id).filter(func(s: Settlement) -> bool: return not s.besieged)
		if group.size() < 2:
			continue
		var used := {}  # route key -> loads moved this month
		# Pass 1 covers everyone's minimum before pass 2 fills reserves.
		for urgent in [true, false]:
			for good in Defs.GOODS:
				_move(g, group, good, urgent, used)


static func _move(g: Game, group: Array[Settlement], good: String, urgent: bool, used: Dictionary) -> void:
	var targets := {}
	var total_target := 0.0
	var total_stock := 0.0
	for s in group:
		targets[s] = target(g, s, good, urgent)
		total_target += targets[s]
		total_stock += s.get_stock(good)
	# In a shortage everyone's minimum shrinks by the same share (rationing), so nobody hoards.
	var scale := minf(1.0, total_stock / total_target) if urgent and total_target > 0.0 else 1.0
	var want := {}
	var spare := {}
	for s in group:
		var d: float = s.get_stock(good) - targets[s] * scale
		if d < -0.5:
			want[s] = -d
		elif d > 0.5:
			spare[s] = d
	if want.is_empty() or spare.is_empty():
		return
	var needers: Array = want.keys()
	needers.sort_custom(func(a: Settlement, b: Settlement) -> bool:
		return a.priority and not b.priority or (a.priority == b.priority and want[a] > want[b]))
	for s in needers:
		var sources: Array = spare.keys()
		sources.sort_custom(func(a: Settlement, b: Settlement) -> bool:
			return g.routes.between(a, s).days < g.routes.between(b, s).days)
		for src in sources:
			if want[s] <= 0.0:
				break
			var r := g.routes.between(src, s)
			var key := Vector2i(mini(src.id, s.id), maxi(src.id, s.id))
			# Food spoils on the way, so porters send extra to make the wanted amount arrive.
			var keep: float = maxf(0.05, 1.0 - r.loss * r.days) if good == "food" else 1.0
			var cap: float = r.cap * (1.5 if g.polities[s.polity].knows("horse_collar") else 1.0)
			var amount := minf(minf(want[s] / keep, spare[src]), cap - used.get(key, 0.0))
			if amount <= 0.0:
				continue
			src.add(good, -amount)
			spare[src] -= amount
			want[s] -= amount * keep
			used[key] = used.get(key, 0.0) + amount
			s.add(good, amount * keep)
			g.flows.append({"from": src.id, "to": s.id, "good": good, "amount": amount})


## True when the polity's total food covers every settlement's target (urgent: until the
## next harvest, with a margin for spoilage; otherwise including reserves).
static func food_secure(g: Game, pid: int, urgent := false) -> bool:
	var have := 0.0
	var need := 0.0
	for s in g.settlements_of(pid):
		have += s.get_stock("food")
		need += target(g, s, "food", urgent)
	return have >= need * (1.15 if urgent else 1.0)
