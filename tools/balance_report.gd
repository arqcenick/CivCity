extends SceneTree
## Prints how the sim behaves over time for a few scenarios.
## godot --headless --path . -s tools/balance_report.gd [-- --years=N --monthly]

const T := preload("res://tests/test_sim.gd")


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var years := int(args.get("years", 10))
	var monthly := args.has("monthly")

	print("== Farming town: 600 housing, 200 field jobs (floodplain) ==")
	var g := T.make_game()
	var s := T.farming_town(g, g.world.start_site)
	_run(g, [s], years, monthly)

	print("\n== Capital + outpost of 150, 40 tiles away on a path ==")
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
	_run(g, [c, o], years, monthly)
	quit()


func _route(r: Dictionary) -> String:
	return "%.1f days, tier %d, cap %.0f" % [r.days, r.tier, r.cap]


func _run(g: Game, list: Array, years: int, monthly: bool) -> void:
	for i in years * 12:
		g.step()
		if monthly or g.month() == Defs.HARVEST_MONTH + 1:
			var line := "y%02d %s" % [g.year(), Defs.MONTH_NAMES[(g.tick - 1) % 12]]
			for s in list:
				line += " | %s pop %4.0f food %5.0f crop %5.0f short %.2f ctl %3.0f attr %.2f" % [
					s.name, s.pop, s.get_stock("food"), s.crop, s.food_shortfall, s.control, s.attractiveness]
			print(line)
	print("treasury %.0f" % g.player().treasury)
