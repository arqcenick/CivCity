class_name Scenarios
extends RefCounted
## Start setups with a goal and an optional deadline (Defs.SCENARIOS). The outcome is logged
## once; play continues either way. The score sums people, wealth, landmarks, towns and ideas.


## Applies a scenario to a game made by Game.start_new().
static func setup(g: Game, id: String) -> void:
	var sc: Dictionary = Defs.SCENARIOS[id]
	g.scenario = id
	var age: int = sc.get("start_age", 0)
	for p in g.polities:
		for k in sc.get("start_known", []):
			p.known[k] = true
		if age > 0:
			p.age = age
			for inn in Defs.INNOVATIONS:
				if Defs.INNOVATIONS[inn].age < age:
					p.known[inn] = true
		if not p.is_player and sc.has("rivals"):
			p.personality = sc.rivals
	if age > 0:
		var me := g.player()
		me.treasury = 3000.0
		me.gov_pending = true
		me.tradition_pending = true
		var cap := g.settlements[me.capital]
		cap.pop = 60.0
		cap.stock = {"food": 3000.0, "wood": 400.0, "stone": 250.0, "tools": 80.0, "bronze": 40.0}
		for s in g.settlements:
			if s.polity != 0:
				Rivals.stamp(g, s)
	g.drought_chance = Defs.DROUGHT_CHANCE * sc.get("drought", 1.0)
	g.log_event("%s — %s" % [sc.name, sc.desc], Vector2i(-1, -1), "info")


static func years_played(g: Game) -> float:
	return float(g.tick - Defs.HARVEST_MONTH - 1) / 12.0


static func total_pop(g: Game, pid: int) -> float:
	var t := 0.0
	for s in g.settlements_of(pid):
		t += s.pop
	return t


static func score(g: Game, pid: int) -> int:
	var p := g.polities[pid]
	var landmarks := 0
	for id in Defs.LANDMARKS:
		landmarks += Buildings.count(g, pid, id)
	return int(total_pop(g, pid) / 10.0 + maxf(p.treasury, 0.0) / 100.0 + 100.0 * landmarks
		+ 25.0 * g.settlements_of(pid).size() + 10.0 * p.known.size())


## Goal text with progress, for the UI.
static func goal_text(g: Game) -> String:
	var sc: Dictionary = Defs.SCENARIOS[g.scenario]
	var t := ""
	match sc.goal:
		"cathedral": t = "build the Cathedral"
		"age": t = "reach the %s (now %s)" % [Defs.AGE_NAMES[sc.age], Defs.AGE_NAMES[g.player().age]]
		"peaceful": t = "win %d towns without war (%d so far)" % [sc.count, g.peaceful_gains]
		"pop": t = "have %d people at the deadline (now %d)" % [sc.pop, total_pop(g, 0)]
	if sc.years > 0:
		t += ", by year %d (%.0f left)" % [sc.years, maxf(sc.years - years_played(g), 0.0)]
	return t


static func check(g: Game) -> void:
	if g.outcome != "" or g.game_over:
		return
	var sc: Dictionary = Defs.SCENARIOS[g.scenario]
	var late: bool = sc.years > 0 and years_played(g) >= sc.years
	var won := false
	match sc.goal:
		"cathedral": won = Buildings.count(g, 0, "cathedral") > 0
		"age": won = g.player().age >= sc.age
		"peaceful": won = g.peaceful_gains >= sc.count
		"pop": won = late and total_pop(g, 0) >= sc.pop
	if won:
		g.outcome = "won"
		g.log_event("Victory: %s! Score %d. Play on as long as you like." % [goal_text(g).get_slice(",", 0), score(g, 0)], Vector2i(-1, -1), "good")
	elif late:
		g.outcome = "lost"
		g.log_event("Time is up: the goal (%s) was not met. Score %d. You may play on." % [goal_text(g).get_slice(",", 0), score(g, 0)], Vector2i(-1, -1), "raid")
