extends SceneTree
## Prints how the sim behaves over time across multiple seeds and scenarios.
## godot --headless --path . -s tools/balance_report.gd [-- --years=30 --seeds=1,5,11 --monthly --legacy]

const T := preload("res://tests/test_sim.gd")


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var years := int(args.get("years", 30))
	var monthly := args.has("monthly")
	var seeds: Array[int] = [1, 5, 11]
	if args.has("seeds"):
		seeds.clear()
		for part in String(args["seeds"]).split(","):
			if part.strip_edges().is_valid_int():
				seeds.append(int(part.strip_edges()))
	var map_size := int(args.get("size", 384))

	if args.has("legacy"):
		_run_legacy(years, monthly)

	var t0 := Time.get_ticks_msec()
	print("==========================================================================")
	print("CIVCITY BALANCE REPORT (%d years, %dx%d map, seeds %s)" % [years, map_size, map_size, str(seeds)])
	print("==========================================================================")

	_run_idle_scenarios(seeds, map_size, years)
	_run_active_scenarios(seeds, map_size, years)
	_run_raid_probe(seeds, map_size)
	_run_war_siege_probe(seeds, map_size)
	_run_takeover_probes(seeds, map_size, years)
	_run_offmap_probe(seeds, map_size)
	print("\nElapsed: %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit()


func _run_legacy(years: int, monthly: bool) -> void:
	print("== Legacy: Farming town: 600 housing, 200 field jobs (floodplain) ==")
	var g := T.make_game()
	var s := T.farming_town(g, g.world.start_site)
	_run_legacy_loop(g, [s], years, monthly)

	print("\n== Legacy: Capital + outpost of 150, 40 tiles away on a path ==")
	g = T.make_game(2)
	var c := T.farming_town(g, g.world.start_site, 600.0)
	c.housing = [800.0, 0.0, 0.0]
	c.farm_jobs = 300.0
	var o := g.add_settlement(0, c.center + Vector2i(40, 0), Defs.Tier.OUTPOST, "Camp")
	o.tile_sim = false
	o.housing = [150.0, 0.0, 0.0]
	o.pop = 150.0
	o.extract_jobs = {"wood": 40.0}
	o.add("food", 300.0)
	c.add("food", 150.0 * 12.0)
	T.lay_road(g, c.center, o.center, 1)
	print("route: %s" % _route(g.routes.between(c, o)))
	_run_legacy_loop(g, [c, o], years, monthly)


func _route(r: Dictionary) -> String:
	return "%.1f days, tier %d, cap %.0f" % [r.days, r.tier, r.cap]


func _run_legacy_loop(g: Game, list: Array, years: int, monthly: bool) -> void:
	for i in years * 12:
		g.step()
		if monthly or g.month() == Defs.HARVEST_MONTH + 1:
			var line := "y%02d %s" % [g.year(), Defs.MONTH_NAMES[(g.tick - 1) % 12]]
			for s in list:
				line += " | %s pop %4.0f food %5.0f crop %5.0f short %.2f ctl %3.0f attr %.2f" % [
					s.name, s.pop, s.get_stock("food"), s.crop, s.food_shortfall, s.control, s.attractiveness]
			print(line)
	print("treasury %.0f" % g.player().treasury)


# --- Scenario 1: Idle player & rival trajectories -----------------------------------

func _run_idle_scenarios(seeds: Array[int], map_size: int, years: int) -> void:
	print("\n## 1. IDLE PLAYER & RIVAL TRAJECTORIES (%d years)" % years)
	for map_seed in seeds:
		var g := Game.new(WorldGen.generate(map_size, map_seed), map_seed)
		g.start_new()
		var stats := _init_tracker(g)
		print("\n--- Seed %d (idle player) ---" % map_seed)
		print("  Yr | PlayerPop  Food  Treas  Age Tech | FirstWar | Rivals: Name(pers) pop/age/pwr")
		for m in range(1, years * 12 + 1):
			g.step()
			_track_events(g, stats)
			if m % 60 == 0 or m == years * 12:
				var yr: int = m / 12
				var p := g.player()
				var p_pop := _polity_pop(g, 0)
				var p_food := _polity_food(g, 0)
				var r_parts: Array[String] = []
				for r in g.polities:
					if r.is_player:
						continue
					var rpop := _polity_pop(g, r.id)
					var rpwr := War.power(g, r.id)
					var tag := "%s(%s):%d/A%d/P%d%s" % [
						r.name.replace("the ", ""), r.personality.substr(0, 3),
						roundi(rpop), r.age, roundi(rpwr),
						"*" if r.at_war.has(0) else ""]
					r_parts.append(tag)
				var fw_str := "-" if stats.first_war_yr < 0 else "y%d" % stats.first_war_yr
				print("  %2d | %9d %5d %6d  A%d   %2d  | %8s | %s" % [
					yr, roundi(p_pop), roundi(p_food), roundi(p.treasury), p.age, p.known.size(),
					fw_str, ", ".join(r_parts)])
		print("  Summary: game_over=%s first_war_yr=%d wars=%d raids=%d (held %d, lost %d) rival_age_yrs=%s" % [
			str(g.game_over), stats.first_war_yr, stats.wars_declared,
			stats.raids_won + stats.raids_lost, stats.raids_won, stats.raids_lost,
			str(stats.rival_age_yr)])


# --- Scenario 2: Scripted reasonable player -----------------------------------------

func _run_active_scenarios(seeds: Array[int], map_size: int, years: int) -> void:
	print("\n## 2. REASONABLE ACTIVE PLAYER (%d years)" % years)
	for map_seed in seeds:
		var g := Game.new(WorldGen.generate(map_size, map_seed), map_seed)
		g.start_new()
		var bot := ReasonablePlayer.new(g)
		bot.setup_initial()
		var stats := _init_tracker(g)
		var short_months := 0
		var min_treasury := g.player().treasury
		print("\n--- Seed %d (active player) ---" % map_seed)
		print("  Yr | Pop(Hsg)  Food  Treas  Tax  Trd  Upk | Age Tech Wall Gar | Set | Rivals (pop/age/pwr)")
		for m in range(1, years * 12 + 1):
			if m % 3 == 0:
				bot.step_quarterly(m)
			g.step()
			_track_events(g, stats)
			var p := g.player()
			min_treasury = minf(min_treasury, p.treasury)
			for s in g.settlements_of(0):
				if s.food_shortfall > 0.01:
					short_months += 1
					break
			if m % 60 == 0 or m == years * 12:
				var yr: int = m / 12
				var cap: Settlement = g.settlements[p.capital] if p.capital >= 0 and not g.settlements_of(0).is_empty() else null
				var hsg := 0.0
				var tax := 0.0
				var trd := 0.0
				for s in g.settlements_of(0):
					hsg += s.housing_total()
					tax += s.tax_last
					trd += s.trade_income
				var upk := g.building_upkeep(0)
				var wall_pct := roundi(cap.walled_share * 100.0) if cap != null else 0
				var gar := roundi(cap.garrison) if cap != null else 0
				var r_parts: Array[String] = []
				for r in g.polities:
					if r.is_player:
						continue
					r_parts.append("%s:%d/A%d/P%d%s" % [
						r.name.replace("the ", ""), roundi(_polity_pop(g, r.id)), r.age,
						roundi(War.power(g, r.id)), "*" if r.at_war.has(0) else ""])
				print("  %2d | %4d(%4d) %5d %6d %4.1f %4.1f %4.1f | A%d   %2d  %3d%%  %2d |  %d  | %s" % [
					yr, roundi(_polity_pop(g, 0)), roundi(hsg), roundi(_polity_food(g, 0)), roundi(p.treasury),
					tax, trd, upk, p.age, p.known.size(), wall_pct, gar, g.settlements_of(0).size(),
					", ".join(r_parts)])
		var p := g.player()
		var cap_def := Raids.defence(g.settlements[p.capital]) if p.capital >= 0 else 0.0
		print("  Summary: game_over=%s age=%d age_yrs=%s tech=%d/%d short_mo=%d min_tr=%.0f offmap=%.0f" % [
			str(g.game_over), p.age, str(stats.player_age_yr), p.known.size(), Defs.INNOVATIONS.size(),
			short_months, min_treasury, p.offmap_traded])
		print("           raids=%d (held %d, lost %d) cap_def=%.0f wars=%d first_war_yr=%d rival_age_yrs=%s" % [
			stats.raids_won + stats.raids_lost, stats.raids_won, stats.raids_lost,
			cap_def, stats.wars_declared, stats.first_war_yr, str(stats.rival_age_yr)])
		print("           player_pwr=%.0f stone=%.0f bronze=%.0f bw=%s ore=%.0f tin=%.0f quarry=%d mine=%d missing=%s" % [
			War.power(g, 0), g.available(0, "stone"), g.available(0, "bronze"), str(p.knows("bronze_working")),
			g.available(0, "ore"), g.available(0, "tin"),
			Buildings.count(g, 0, "quarry"), Buildings.count(g, 0, "mine"),
			str(Progress.age_missing(g, p))])


# --- Scenario 3: Raid defence probe -------------------------------------------------

func _run_raid_probe(seeds: Array[int], map_size: int) -> void:
	print("\n## 3. RAIDS PROBE (200 trials per config at years 3, 10, 20, 30)")
	var g := Game.new(WorldGen.generate(map_size, seeds[0]), seeds[0])
	g.start_new()
	var configs := [
		{"name": "Undefended cap (pop 120)", "pop": 120.0, "gar": 0.0, "wall": 0.0},
		{"name": "Undefended cap (pop 300)", "pop": 300.0, "gar": 0.0, "wall": 0.0},
		{"name": "Cap: 1 watch, no wall", "pop": 300.0, "gar": 5.0, "wall": 0.0},
		{"name": "Cap: 1 watch + palisade 50%", "pop": 300.0, "gar": 5.0, "wall": 0.50},
		{"name": "Cap: 1 watch + palisade 85%", "pop": 300.0, "gar": 5.0, "wall": 0.85},
		{"name": "Cap: 2 watch + palisade 85%", "pop": 300.0, "gar": 10.0, "wall": 0.85},
		{"name": "Outpost undefended (pop 30)", "pop": 30.0, "gar": 0.0, "wall": 0.0},
		{"name": "Outpost: 1 watch (pop 30)", "pop": 30.0, "gar": 5.0, "wall": 0.0},
	]
	print("  %-30s | Def  | y03 hold(loss) | y10 hold(loss) | y20 hold(loss) | y30 hold(loss)" % "Config")
	for cfg in configs:
		var s := g.settlements[0]
		s.tile_sim = false
		s.pop = cfg.pop
		s.garrison = cfg.gar
		s.walled_share = cfg.wall
		var def := Raids.defence(s)
		var cols: Array[String] = []
		for yr in [3, 10, 20, 30]:
			var rng := RandomNumberGenerator.new()
			rng.seed = 1000 + yr
			var held := 0
			var loss_sum := 0.0
			var lost := 0
			for tr in 200:
				s.pop = cfg.pop
				s.stock = {"food": 1000.0}
				var str_base := minf(Defs.RAID_STRENGTH + Defs.RAID_GROWTH * yr, Defs.RAID_STRENGTH_CAP)
				var strength := str_base * rng.randf_range(0.5, 1.5)
				if Raids.resolve(g, s, strength):
					held += 1
				else:
					lost += 1
					loss_sum += (1000.0 - s.get_stock("food")) / 1000.0
			var avg_loss := (loss_sum / lost * 100.0) if lost > 0 else 0.0
			cols.append("%3d%% (%2d%%)" % [roundi(held * 100.0 / 200.0), roundi(avg_loss)])
		print("  %-30s | %4.1f | %14s | %14s | %14s | %14s" % [cfg.name, def, cols[0], cols[1], cols[2], cols[3]])


# --- Scenario 4: War & Siege probe --------------------------------------------------

func _run_war_siege_probe(seeds: Array[int], map_size: int) -> void:
	print("\n## 4. WAR & SIEGE PROBE (storm vs siege thresholds)")
	var g := Game.new(WorldGen.generate(map_size, seeds[0]), seeds[0])
	g.start_new()
	var s := g.settlements[0]
	var p := g.player()
	var cases := [
		{"name": "Hamlet 200, 1 watch, unwalled", "pop": 200.0, "gar": 5.0, "wall": 0.0, "age": 0},
		{"name": "Village 400, 1 watch, 80% wall", "pop": 400.0, "gar": 5.0, "wall": 0.8, "age": 0},
		{"name": "Village 400, 2 watch, 80% wall", "pop": 400.0, "gar": 10.0, "wall": 0.8, "age": 1},
		{"name": "Rival 400, 2 watch, unwalled", "pop": 400.0, "gar": 10.0, "wall": 0.0, "age": 1},
		{"name": "Rival 800, 3 watch, unwalled", "pop": 800.0, "gar": 15.0, "wall": 0.0, "age": 2},
	]
	print("  %-32s | Def  | StormAtt | PopNeededToStorm (same age) | SiegeMinAtt" % "Defender")
	for c in cases:
		p.age = c.age
		s.pop = c.pop
		s.garrison = c.gar
		s.walled_share = c.wall
		var d := War.defence(g, s)
		var storm := d * Defs.STORM_RATIO
		var q := War.quality(p)
		var att_per_pop := Defs.WORK_SHARE * Defs.LEVY_SHARE * q
		var pop_needed := storm / att_per_pop
		print("  %-32s | %4.0f | %8.0f | %10.0f (%4.1fx def pop)   | %6.0f" % [
			c.name, d, storm, pop_needed, pop_needed / c.pop, d * 0.4])


# --- Scenario 5: Takeover routes probe (Economic & Cultural) ------------------------

func _run_takeover_probes(seeds: Array[int], map_size: int, years: int) -> void:
	print("\n## 5. TAKEOVER ROUTES PROBE (Economic petition & Cultural defection)")
	for map_seed in seeds:
		var ge := Game.new(WorldGen.generate(map_size, map_seed), map_seed)
		ge.start_new()
		var cap := ge.settlements[0]
		var target := _nearest_rival(ge, cap)
		var rival_p := ge.polities[target.polity]
		ge.player().known["trade"] = true
		ge.player().known["pottery"] = true
		ge.player().known["weaving"] = true
		rival_p.known["trade"] = true
		rival_p.known["pottery"] = true
		rival_p.relations[0] = 30.0
		Rivals.sign_pact(ge, ge.player(), rival_p)
		Rivals.stamp(ge, target)
		cap.tile_sim = false
		cap.housing = [400.0, 100.0, 0.0]
		cap.pop = 500.0
		cap.farm_jobs = 100.0
		cap.farm_mult = 1.3
		cap.market_jobs = 16.0
		cap.extract_jobs = {"clay": 15.0, "wood": 15.0, "stone": 12.0}
		cap.pasture_jobs = 45.0
		cap.workshop_jobs = {"pottery": 18.0, "cloth": 14.0, "tools": 12.0}
		cap.stock = {"food": 10000.0, "clay": 300.0, "wool": 300.0, "wood": 500.0, "stone": 300.0,
			"pottery": 300.0, "cloth": 300.0, "tools": 300.0}
		ge.player().treasury = 1000.0
		var r0 := ge.routes.between(cap, target)
		var road_cells: Array[Vector2i] = []
		for q in r0.path:
			road_cells.append(q)
		ge.road_cells(road_cells, 1)
		ge.routes.cache.clear()
		var tp_placed := _place_near(ge, "tradepost", target.center, 8)
		var pet_month := -1
		var max_inf := 0.0
		var avg_trade := 0.0
		var avg_trade_inc := 0.0
		for m in range(1, years * 12 + 1):
			ge.step()
			var inf: float = target.influence.get(0, 0.0)
			max_inf = maxf(max_inf, inf)
			avg_trade += target.traded
			avg_trade_inc += cap.trade_income
			if ge.petitions.has(target.id) and pet_month < 0:
				pet_month = m
				break
		var denom := float(pet_month if pet_month > 0 else years * 12)
		var pet_str := "y%.1f" % (pet_month / 12.0) if pet_month > 0 else "NEVER(max %.1f, ctl %.0f)" % [max_inf, target.control]

		var cult_results: Array[String] = []
		for cfg in [{"label": "2 shrines", "shrines": 2, "landmark": false}, {"label": "1 shrine+stones", "shrines": 1, "landmark": true}]:
			var gc := Game.new(WorldGen.generate(map_size, map_seed), map_seed)
			gc.start_new()
			var ccap := gc.settlements[0]
			var ctgt := _nearest_rival(gc, ccap)
			var dir := (Vector2(ccap.center) - Vector2(ctgt.center)).normalized()
			var spot := ctgt.center + Vector2i(roundi(dir.x * 34.0), roundi(dir.y * 34.0))
			for k in cfg.shrines:
				gc._force_building("shrine", spot + Vector2i(k * 2, 0), 0, 0)
			if cfg.landmark:
				gc._force_building("stones", spot + Vector2i(0, 3), 0, 0)
			var def_mo := -1
			for m in range(1, years * 12 + 1):
				Rivals._culture(gc, ctgt)
				if ctgt.polity == 0:
					def_mo = m
					break
			var cstr := "y%.1f" % (def_mo / 12.0) if def_mo > 0 else "NEVER(%.0f%%)" % (Culture.share(ctgt, 0) * 100.0)
			cult_results.append("%s: %s" % [cfg.label, cstr])

		print("  Seed %2d | Econ(%s, tp=%s, trd=%.1f/m, tax=%.1f/m): %s | Cult: %s" % [
			map_seed, target.name, str(tp_placed), avg_trade / denom, avg_trade_inc / denom,
			pet_str, ", ".join(cult_results)])


# --- Scenario 6: Off-map trade & river dock probe -----------------------------------

func _run_offmap_probe(seeds: Array[int], map_size: int) -> void:
	print("\n## 6. OFF-MAP TRADE PROBE (capital with market + path to nearest edge link, 2 years)")
	for map_seed in seeds:
		var g := Game.new(WorldGen.generate(map_size, map_seed), map_seed)
		g.start_new()
		var cap := g.settlements[0]
		var p := g.player()
		p.known["trade"] = true
		p.known["bronze_working"] = true
		cap.tile_sim = false
		cap.housing = [100.0, 400.0, 0.0]
		cap.pop = 400.0
		cap.farm_jobs = 150.0
		cap.farm_mult = 1.2
		cap.market_jobs = 16.0
		cap.workshop_jobs = {"bronze": 8.0}
		cap.extract_jobs = {"wood": 30.0, "ore": 10.0}
		cap.stock = {"food": 12000.0, "wood": 1500.0, "ore": 200.0}
		p.treasury = 2000.0
		# Connect to river_mouth (link 1) with a path, plus give a dock
		cap.has_dock = true
		var best_k := 1
		var r0 := Trade.offmap_route(g, cap, best_k)
		var road_cells: Array[Vector2i] = []
		for q in r0.path:
			road_cells.append(q)
		g.road_cells(road_cells, 1)
		g.offmap_routes.clear()
		var r1 := Trade.offmap_route(g, cap, best_k)
		var loads := 0.0
		var inc := 0.0
		var tin_imp := 0.0
		for m in 24:
			Economy.produce(g)
			Trade.step(g)
			loads += p.offmap_traded
			inc += cap.trade_income
			tin_imp += cap.imported.get("tin", 0.0)
		print("  Seed %2d | river_mouth route: %.1fd (tier %d, river=%s) | avg %.1f loads/m, tax %.1f/m, tin_imp %.1f, purse %.0f" % [
			map_seed, r1.days, r1.tier, str(r1.get("river", false)), loads / 24.0, inc / 24.0, tin_imp, cap.purse])


# --- Helpers ------------------------------------------------------------------------

static func _polity_pop(g: Game, pid: int) -> float:
	var t := 0.0
	for s in g.settlements_of(pid):
		t += s.pop
	return t


static func _polity_food(g: Game, pid: int) -> float:
	var t := 0.0
	for s in g.settlements_of(pid):
		t += s.get_stock("food")
	return t


static func _nearest_rival(g: Game, from_s: Settlement) -> Settlement:
	var best: Settlement = null
	var best_d := INF
	for s in g.settlements:
		if s.polity != 0 and not s.abandoned:
			var d := Vector2(s.center).distance_to(Vector2(from_s.center))
			if d < best_d:
				best_d = d
				best = s
	return best


static func _place_near(g: Game, type: String, center: Vector2i, max_r: int) -> bool:
	for r in range(1, max_r + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				if g.place(type, center + Vector2i(dx, dy)) >= 0:
					return true
	return false


func _init_tracker(g: Game) -> Dictionary:
	return {
		"last_ev": g.events.size(),
		"raids_won": 0,
		"raids_lost": 0,
		"wars_declared": 0,
		"first_war_yr": -1,
		"player_age_yr": {},
		"rival_age_yr": {},
	}


func _track_events(g: Game, st: Dictionary) -> void:
	for i in range(st.last_ev, g.events.size()):
		var e: Dictionary = g.events[i]
		var txt: String = e.text
		if txt.begins_with("Raiders driven off"):
			st.raids_won += 1
		elif txt.begins_with("RAID on "):
			st.raids_lost += 1
		elif txt.contains("declares war on Your people"):
			st.wars_declared += 1
			if st.first_war_yr < 0:
				st.first_war_yr = int((e.tick - 9) / 12) + 1
	st.last_ev = g.events.size()
	var yr_now: float = (g.tick - 9) / 12.0
	var p := g.player()
	if p.age > 0 and not st.player_age_yr.has(p.age):
		st.player_age_yr[p.age] = snappedf(yr_now, 0.1)
	for r in g.polities:
		if r.is_player:
			continue
		if r.age > 0:
			var key := "A%d" % r.age
			var arr: Array = st.rival_age_yr.get(key, [])
			var rkey := "%s:A%d" % [r.name, r.age]
			if not st.has(rkey):
				st[rkey] = true
				arr.append(snappedf(yr_now, 0.1))
				st.rival_age_yr[key] = arr


# --- Headless "Reasonable Player" Bot (adapted from view/main.gd:_demo_town) --------

class ReasonablePlayer extends RefCounted:
	var g: Game
	var walled := false
	var outposts_built := 0
	var edge_road_built := false
	var rival_road_built := false
	var market_zoned := false
	var expanded_village := false
	var expanded_town := false
	var patron_this_age := 0
	var last_age := 0
	var no_camp_at := {}
	var wall_bounds := Rect2i()

	func _init(game: Game) -> void:
		g = game

	func setup_initial() -> void:
		var c := g.world.start_site
		# Find dry side away from river so our housing block + palisade fits cleanly on land.
		var best_rect := _pick_dry_rect(c)
		wall_bounds = best_rect
		var x0 := best_rect.position.x + 1
		var x1 := best_rect.end.x - 1
		var y0 := best_rect.position.y + 1
		var y1 := best_rect.end.y - 1
		var road_y := (y0 + y1) / 2
		var road_x := (x0 + x1) / 2

		# Starter roads inside the walled core (cross + perimeter access for housing)
		var road: Array[Vector2i] = []
		for x in range(x0, x1 + 1):
			road.append(Vector2i(x, road_y))
		for y in range(y0 - 4, y1 + 5):
			road.append(Vector2i(road_x, y))
		g.road_cells(road, 1)

		var houses: Array[Vector2i] = []
		var farms: Array[Vector2i] = []
		var shops: Array[Vector2i] = []
		# Zone starter housing INSIDE wall_bounds (about 36 tiles = 216 L1 / 432 L2 housing)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				if y == road_y or x == road_x:
					continue
				if absi(y - road_y) <= 2 and absi(x - road_x) <= 5:
					houses.append(Vector2i(x, y))
		# Zone balanced starter farmland outside wall_bounds (16 tiles = 80 farm jobs)
		for dy in range(-4, 0):
			farms.append(Vector2i(road_x + 1, y0 + dy))
			farms.append(Vector2i(road_x + 2, y0 + dy))
			farms.append(Vector2i(road_x - 1, y0 + dy))
			farms.append(Vector2i(road_x - 2, y0 + dy))
		for dy in range(1, 3):
			shops.append(Vector2i(road_x + 1, y1 + dy))

		g.zone_cells(houses, World.Zone.HOUSING)
		g.zone_cells(farms, World.Zone.FARM)
		g.zone_cells(shops, World.Zone.WORKSHOP)

		_place_near_cap("well", Vector2i(road_x - 1, road_y + 1), 3)
		_place_near_cap("storehouse", Vector2i(road_x + 1, road_y + 1), 3)
		_place_near_cap("shrine", Vector2i(road_x - 2, road_y - 1), 3)
		_try_camp("lumber", c, 24)
		_try_camp("claypit", c, 24)
		_try_camp("quarry", c, 24)
		_try_camp("fishery", c, 24)

	func _pick_dry_rect(c: Vector2i) -> Rect2i:
		# Pick a roomy buildable rectangle near center for a closed palisade enclosing housing
		var candidates := [
			Rect2i(c + Vector2i(-8, -5), Vector2i(16, 11)),
			Rect2i(c + Vector2i(-8, -9), Vector2i(16, 11)),
			Rect2i(c + Vector2i(-2, -6), Vector2i(14, 11)),
			Rect2i(c + Vector2i(-12, -6), Vector2i(14, 11)),
			Rect2i(c + Vector2i(-6, -6), Vector2i(12, 11)),
		]
		for rect in candidates:
			if _perimeter_ok(rect):
				return rect
		return Rect2i(c + Vector2i(-5, -5), Vector2i(10, 10))

	func _perimeter_ok(rect: Rect2i) -> bool:
		var w := g.world
		for x in range(rect.position.x, rect.end.x + 1):
			for y in [rect.position.y, rect.end.y]:
				var pos := Vector2i(x, y)
				if not w.inb(pos):
					return false
				var t := w.terrain[w.idx(pos.x, pos.y)]
				if t == World.Terrain.RIVER or t == World.Terrain.MOUNTAIN or w.building[w.idx(pos.x, pos.y)] >= 0:
					return false
		for y in range(rect.position.y, rect.end.y + 1):
			for x in [rect.position.x, rect.end.x]:
				var pos := Vector2i(x, y)
				if not w.inb(pos):
					return false
				var t := w.terrain[w.idx(pos.x, pos.y)]
				if t == World.Terrain.RIVER or t == World.Terrain.MOUNTAIN or w.building[w.idx(pos.x, pos.y)] >= 0:
					return false
		return true

	func step_quarterly(_month_idx: int) -> void:
		if g.settlements_of(0).is_empty():
			return
		var p := g.player()
		var cap := g.settlements[p.capital]
		if p.age != last_age:
			last_age = p.age
			patron_this_age = 0

		# 1. Essential services & first watch post
		if Buildings.count_at(g, cap.id, "watch") < 1:
			_place_near_settlement(cap, "watch", 8)
		if Buildings.count_at(g, cap.id, "granary") < 1 and p.treasury > 180.0:
			_place_near_settlement(cap, "granary", 10)

		# 2. Found up to 2 outposts: #1 for stone/hills, #2 for ore/tin once mining unlocked
		var need_quarry := Buildings.count(g, 0, "quarry") == 0
		var need_mine := p.knows("mining") and Buildings.count(g, 0, "mine") == 0
		var want_outposts := 1 + (1 if need_mine else 0)
		if outposts_built < want_outposts and cap.pop >= Defs.FOUND_MIN_SOURCE_POP + 5.0 and p.treasury >= 115.0:
			if Governance.admin_used(g, p) < Governance.admin_capacity(g, p) and g.can_pay(0, Defs.FOUND_COST):
				_found_outpost(cap, need_quarry, need_mine and not need_quarry)
		# Ensure every outpost has a finished Tier-1 path to capital
		for s in g.settlements_of(0):
			if s.id != cap.id and g.routes.between(cap, s).tier < 1 and p.treasury > 100.0:
				var pcells: Array[Vector2i] = []
				for q in g.routes.between(cap, s).path:
					pcells.append(q)
				g.road_cells(pcells, 1)
				g.routes.cache.clear()

		# 3. Closed palisade ring around core housing once enough wood & wealth for FULL ring
		if not walled:
			_build_palisade()

		# 4. Secondary services & second watch post
		if Buildings.count_at(g, cap.id, "elders") < 1 and p.treasury > 200.0 and outposts_built >= 1:
			_place_near_settlement(cap, "elders", 10)
		if Buildings.count_at(g, cap.id, "watch") < 2 and cap.pop > 180.0 and p.treasury > 200.0 and outposts_built >= 1:
			_place_near_settlement(cap, "watch", 10)

		# 5. Extraction camps at capital & outposts
		if Buildings.count(g, 0, "lumber") < 1:
			_try_camp("lumber", cap.center, 24)
		if Buildings.count(g, 0, "quarry") < 2 and p.treasury > 100.0:
			_try_camp("quarry", cap.center, 24)
		if Buildings.count(g, 0, "claypit") < 1:
			_try_camp("claypit", cap.center, 24)
		if Buildings.count(g, 0, "fishery") < 1:
			_try_camp("fishery", cap.center, 24)
		if p.knows("mining") and Buildings.count(g, 0, "mine") < 1 and p.treasury > 100.0:
			_try_camp("mine", cap.center, 24)
		if p.knows("mining") and Buildings.count(g, 0, "tinmine") < 1 and p.treasury > 100.0:
			_try_camp("tinmine", cap.center, 24)

		for s in g.settlements_of(0):
			if s.id == cap.id:
				continue
			if Buildings.count_at(g, s.id, "watch") < 1 and p.treasury > 70.0:
				_place_near_settlement(s, "watch", 6)
			if Buildings.count(g, 0, "quarry") < 2:
				_try_camp("quarry", s.center, 24)
			if p.knows("mining") and Buildings.count(g, 0, "mine") < 1:
				_try_camp("mine", s.center, 24)
			if p.knows("mining") and Buildings.count(g, 0, "tinmine") < 1:
				_try_camp("tinmine", s.center, 24)
			if s.tier == Defs.Tier.OUTPOST and g.promote_missing(s).is_empty():
				g.promote(s)
				_zone_outpost_hamlet(s)

		# 5. Landmarks FIRST (prioritize stone/bronze for landmarks over town promotion!)
		var saving_for_lm := false
		if p.age == 0 and Buildings.count(g, 0, "stones") == 0:
			saving_for_lm = true
			if g.build_problem("stones") == "":
				_place_landmark(cap, "stones")
		elif p.age == 1 and Buildings.count(g, 0, "temple") == 0:
			saving_for_lm = true
			if g.build_problem("temple") == "":
				_place_landmark(cap, "temple")

		# 6. Promote capital & expand zones (keep housing inside wall_bounds first, don't over-zone farms!)
		if cap.tier < Defs.Tier.CITY and g.promote_missing(cap).is_empty():
			if not (saving_for_lm and cap.tier >= Defs.Tier.VILLAGE and g.available(0, "stone") < 260.0):
				g.promote(cap)
		if cap.tier >= Defs.Tier.VILLAGE and not expanded_village:
			_expand_capital(cap, 16)
			expanded_village = true
		if cap.tier >= Defs.Tier.TOWN and not expanded_town:
			_expand_capital(cap, 24)
			expanded_town = true
		if cap.pop > cap.housing_total() * 0.85 and cap.housing_total() < 1500.0:
			if not _zone_inside_walls(cap, World.Zone.HOUSING, 12):
				_zone_more(cap, World.Zone.HOUSING, 12)
		# Zone farms when annual food is below 1.25x annual need (keep at least ~15% workers free for crafts/markets)
		var total_pop := 0.0
		for s in g.settlements_of(0):
			total_pop += s.pop
		var ann_food := Tiles.annual_food(g, cap)
		var ann_need := (total_pop + 40.0) * 12.0 * Defs.FOOD_PER_PERSON * 1.25
		if ann_food < ann_need and cap.farm_jobs < maxf(80.0, cap.workers() * 0.82):
			_zone_more(cap, World.Zone.FARM, 8)
		if (cap.demand.get("workshop", 0.0) > 0.1 and g.available(0, "tools") < 60.0) or (p.knows("bronze_working") and cap.workshop_jobs.get("bronze", 0.0) == 0.0):
			_zone_more(cap, World.Zone.WORKSHOP, 2)

		# 7. Markets, docks, trade roads (connect to river_mouth for tin & mountain_pass for ore/tin)
		if p.knows("trade") and not market_zoned:
			_zone_more(cap, World.Zone.MARKET, 4)
			market_zoned = true
		if Buildings.count_at(g, cap.id, "dock") < 1 and p.treasury > 140.0:
			_place_near_settlement(cap, "dock", cap.radius())
		if p.knows("trade") and not edge_road_built and p.treasury > 250.0:
			if _connect_edge_link(cap, 1):  # river_mouth (sells tin, luxuries, cloth, pottery)
				edge_road_built = true
		if p.knows("trade") and edge_road_built and not rival_road_built and p.treasury > 300.0:
			if _connect_edge_link(cap, 0):  # mountain_pass (sells ore, tin, wool)
				rival_road_built = true
		# Ensure a bronze workshop exists once bronze_working is known (for Great Temple!)
		if p.knows("bronze_working") and cap.workshop_jobs.get("bronze", 0.0) == 0.0:
			_ensure_bronze_workshop(cap)
		# Stop making extra tools once we have plenty, so quarries save 300 stone for Great Temple
		if p.age == 1 and g.available(0, "tools") > 100.0 and g.available(0, "stone") < 320.0:
			_pause_excess_tools(cap)

		# 8. Occasional patronage (up to 2x per age when comfortably rich)
		var lm_reserve := 350.0 if (p.age == 0 and Buildings.count(g, 0, "stones") == 0) else (850.0 if (p.age == 1 and Buildings.count(g, 0, "temple") == 0) else 200.0)
		if patron_this_age < 2 and p.treasury > lm_reserve + Progress.patronage_cost(p):
			var best_id := ""
			var best_prog := -1.0
			for id in Defs.INNOVATIONS:
				if Defs.INNOVATIONS[id].age == p.age and Progress.available(p, id):
					var prog: float = p.progress.get(id, 0.0)
					if prog > best_prog:
						best_prog = prog
						best_id = id
			if best_id != "" and Progress.patronize(g, p, best_id) == "":
				patron_this_age += 1

		# 9. Offer peace only after war has lasted at least a few months
		for q in g.polities:
			if not q.is_player and q.alive and q.at_war.has(0):
				var wlen: int = g.tick - int(q.war_start.get(0, g.tick))
				if wlen >= Defs.WAR_MIN_MONTHS:
					Rivals.offer_peace(g, q)

	func _build_palisade() -> void:
		var rect := wall_bounds
		var ring: Array[Vector2i] = []
		var missing := 0
		for x in range(rect.position.x, rect.end.x + 1):
			ring.append(Vector2i(x, rect.position.y))
			ring.append(Vector2i(x, rect.end.y))
		for y in range(rect.position.y + 1, rect.end.y):
			ring.append(Vector2i(rect.position.x, y))
			ring.append(Vector2i(rect.end.x, y))
		for pos in ring:
			if g.world.inb(pos) and g.world.wall[g.world.idx(pos.x, pos.y)] == 0:
				missing += 1
		if missing == 0:
			walled = true
			return
		var need_wood: float = missing * Defs.WALL_COST[1].wood
		var need_wealth: float = missing * Defs.WALL_COST[1].wealth
		if g.available(0, "wood") < need_wood or g.player().treasury < need_wealth + 40.0:
			return
		g.wall_cells(ring, 1)
		var still_missing := 0
		for pos in ring:
			if g.world.inb(pos) and g.world.wall[g.world.idx(pos.x, pos.y)] == 0:
				still_missing += 1
		if still_missing == 0:
			walled = true

	func _place_landmark(cap: Settlement, type: String) -> bool:
		if _place_near_settlement(cap, type, cap.radius() - 3):
			return true
		# Clear a 3x3 patch of road/zone if crowded
		var r := cap.radius() - 4
		for dy in range(-r, r - 2, 3):
			for dx in range(-r, r - 2, 3):
				var base := cap.center + Vector2i(dx, dy)
				var ok := true
				var clr: Array[Vector2i] = []
				for oy in 3:
					for ox in 3:
						var pos := base + Vector2i(ox, oy)
						if not g.world.inb(pos):
							ok = false
							break
						var i := g.world.idx(pos.x, pos.y)
						var t := g.world.terrain[i]
						if g.world.owner[i] != cap.id or g.world.building[i] >= 0 or t == World.Terrain.RIVER or t == World.Terrain.MOUNTAIN:
							ok = false
							break
						clr.append(pos)
					if not ok:
						break
				if ok:
					g.bulldoze(clr)
					if g.place(type, base) >= 0:
						return true
		return false

	func _found_outpost(cap: Settlement, need_stone: bool, need_ore: bool) -> void:
		var c := cap.center
		var best_spot := Vector2i(-1, -1)
		var best_score := -1.0
		var max_r: int = Defs.FOUND_MAX_DISTANCE - 2
		for r in range(34, max_r, 4):
			for k in 32:
				var ang := TAU * k / 32.0
				var pos := c + Vector2i(roundi(cos(ang) * r), roundi(sin(ang) * r))
				if g.found_problem(pos) != "":
					continue
				var score := 1.0
				var has_stone := false
				var has_ore := false
				for dy in range(-24, 25, 2):
					for dx in range(-24, 25, 2):
						if dx * dx + dy * dy > 24 * 24:
							continue
						var q := pos + Vector2i(dx, dy)
						if not g.world.inb(q):
							continue
						var qi := g.world.idx(q.x, q.y)
						var dep := g.world.deposit[qi]
						var ter := g.world.terrain[qi]
						if dep == World.Deposit.ORE:
							score += 80.0 if need_ore else 15.0
							has_ore = true
						elif dep == World.Deposit.TIN:
							score += 60.0 if need_ore else 20.0
						elif dep == World.Deposit.STONE:
							score += 50.0 if need_stone else 4.0
							has_stone = true
						elif (ter == World.Terrain.HILLS or ter == World.Terrain.MOUNTAIN):
							if need_stone:
								score += 12.0
							has_stone = true
				if need_stone and has_stone:
					score += 200.0
				if need_ore and has_ore:
					score += 300.0
				if score > best_score:
					best_score = score
					best_spot = pos
		if best_spot.x < 0:
			return
		var o := g.found(best_spot)
		if o == null:
			return
		outposts_built += 1
		var path_cells: Array[Vector2i] = []
		for q in g.routes.between(cap, o).path:
			path_cells.append(q)
		g.road_cells(path_cells, 1)
		_place_near_settlement(o, "watch", 6)
		if need_ore:
			_try_camp("mine", o.center, 24)
			_try_camp("tinmine", o.center, 24)
		elif need_stone:
			_try_camp("quarry", o.center, 24)
		else:
			for type in ["quarry", "mine", "tinmine", "lumber"]:
				_try_camp(type, o.center, 24)

	func _zone_outpost_hamlet(s: Settlement) -> void:
		var c := s.center
		var road: Array[Vector2i] = []
		for dx in range(-8, 9):
			road.append(c + Vector2i(dx, 2))
		g.road_cells(road, 1)
		var houses: Array[Vector2i] = []
		var farms: Array[Vector2i] = []
		for dx in range(-7, 8):
			houses.append(c + Vector2i(dx, 3))
			farms.append(c + Vector2i(dx, 1))
			farms.append(c + Vector2i(dx, 0))
		g.zone_cells(houses, World.Zone.HOUSING)
		g.zone_cells(farms, World.Zone.FARM)
		_place_near_settlement(s, "well", 6)
		_place_near_settlement(s, "shrine", 6)
		_place_near_settlement(s, "storehouse", 6)

	func _zone_inside_walls(s: Settlement, z: int, count: int) -> bool:
		var cells: Array[Vector2i] = []
		for y in range(wall_bounds.position.y + 1, wall_bounds.end.y):
			for x in range(wall_bounds.position.x + 1, wall_bounds.end.x):
				var pos := Vector2i(x, y)
				if not g.world.inb(pos):
					continue
				var i := g.world.idx(pos.x, pos.y)
				if g.world.zone[i] != 0 or g.world.road_access[i] == 0:
					continue
				if g.zone_problem(pos, z) == "":
					cells.append(pos)
					if cells.size() >= count:
						g.zone_cells(cells, z)
						return true
		if not cells.is_empty():
			g.zone_cells(cells, z)
			return true
		return false

	func _expand_capital(cap: Settlement, rad: int) -> void:
		var c := cap.center
		var road: Array[Vector2i] = []
		for dx in range(-rad, rad + 1):
			road.append(c + Vector2i(dx, 10))
			road.append(c + Vector2i(dx, -10))
		for dy in range(-rad, rad + 1):
			road.append(c + Vector2i(10, dy))
			road.append(c + Vector2i(-10, dy))
		g.road_cells(road, 1)
		_place_near_cap("well", c + Vector2i(10, 10), 5)
		_place_near_cap("storehouse", c + Vector2i(-10, 10), 5)
		_place_near_cap("shrine", c + Vector2i(0, 11), 5)
		if not _zone_inside_walls(cap, World.Zone.HOUSING, 16):
			_zone_more(cap, World.Zone.HOUSING, 12)

	func _zone_more(s: Settlement, z: int, count: int) -> void:
		var cells: Array[Vector2i] = []
		var r := s.radius()
		for dist in range(2, r):
			for dy in range(-dist, dist + 1):
				for dx in range(-dist, dist + 1):
					if maxi(absi(dx), absi(dy)) != dist:
						continue
					var pos := s.center + Vector2i(dx, dy)
					if not g.world.inb(pos):
						continue
					var i := g.world.idx(pos.x, pos.y)
					if g.world.zone[i] != 0 or g.world.road_access[i] == 0:
						continue
					if g.zone_problem(pos, z) == "":
						cells.append(pos)
						if cells.size() >= count:
							g.zone_cells(cells, z)
							return
		if not cells.is_empty():
			g.zone_cells(cells, z)

	func _connect_edge_link(cap: Settlement, link_idx: int) -> bool:
		var r := Trade.offmap_route(g, cap, link_idx)
		if r.days < 14.0:
			return true
		var cells: Array[Vector2i] = []
		for q in r.path:
			cells.append(q)
		g.road_cells(cells, 1)
		g.offmap_routes.clear()
		var r2 := Trade.offmap_route(g, cap, link_idx)
		return r2.days < 14.0

	func _ensure_bronze_workshop(cap: Settlement) -> void:
		var bronze_idx := Defs.RECIPES.keys().find("bronze") + 1
		if bronze_idx <= 0:
			return
		var w := g.world
		for i in g.zoned.keys():
			if w.owner[i] == cap.id and w.zone[i] == World.Zone.WORKSHOP and w.level[i] > 0:
				w.recipe[i] = bronze_idx
				g.changed[i] = true
				return

	func _pause_excess_tools(cap: Settlement) -> void:
		var tools_idx := Defs.RECIPES.keys().find("tools") + 1
		var pot_idx := Defs.RECIPES.keys().find("pottery") + 1
		var w := g.world
		for i in g.zoned.keys():
			if w.owner[i] == cap.id and w.zone[i] == World.Zone.WORKSHOP and w.recipe[i] == tools_idx:
				if g.player().knows("pottery"):
					w.recipe[i] = pot_idx
					g.changed[i] = true

	func _connect_nearest_rival(cap: Settlement) -> bool:
		var best: Settlement = null
		var best_d := INF
		for s in g.settlements:
			if s.polity != 0 and not s.abandoned:
				var d := Vector2(cap.center).distance_to(Vector2(s.center))
				if d < best_d:
					best_d = d
					best = s
		if best == null:
			return false
		var r := g.routes.between(cap, best)
		var cells: Array[Vector2i] = []
		for q in r.path:
			cells.append(q)
		var built := g.road_cells(cells, 1)
		g.routes.cache.clear()
		return built > 0

	func _on_wall_edge(pos: Vector2i) -> bool:
		var r := wall_bounds
		if pos.x >= r.position.x and pos.x <= r.end.x and (pos.y == r.position.y or pos.y == r.end.y):
			return true
		if pos.y >= r.position.y and pos.y <= r.end.y and (pos.x == r.position.x or pos.x == r.end.x):
			return true
		return false

	func _place_near_cap(type: String, pref: Vector2i, max_r: int) -> bool:
		for r in range(0, max_r + 1):
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if r > 0 and maxi(absi(dx), absi(dy)) != r:
						continue
					var pos := pref + Vector2i(dx, dy)
					if _on_wall_edge(pos):
						continue
					if g.place(type, pos) >= 0:
						return true
		return false

	func _place_near_settlement(s: Settlement, type: String, max_r: int) -> bool:
		for r in range(2, max_r + 1):
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if maxi(absi(dx), absi(dy)) != r:
						continue
					var pos := s.center + Vector2i(dx, dy)
					if s.id == g.player().capital and _on_wall_edge(pos):
						continue
					if g.place(type, pos) >= 0:
						return true
		return false

	func _try_camp(type: String, center: Vector2i, max_r: int) -> bool:
		var key := "%s:%d,%d" % [type, center.x, center.y]
		if no_camp_at.has(key):
			return false
		if g.build_problem(type) != "":
			return false
		for r in range(3, max_r + 1):
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if maxi(absi(dx), absi(dy)) != r:
						continue
					if g.place(type, center + Vector2i(dx, dy)) >= 0:
						return true
		no_camp_at[key] = true
		return false
