extends Node2D
## Entry point and controller: owns the Game, runs the clock, turns mouse/keys into commands.
## User args (after `--`): --seed=N --size=256|384|512 --scenario=valley|bronze|merchant|hard --zoom=Z --at=X,Y --demo --ticks=N --log
##   --shot=path.png (screenshot and quit) --bench (scroll benchmark and quit)

const TICK_SECONDS := [0.0, 3.0, 1.5, 0.75]
const SAVE_PATH := "user://save1.dat"

var game: Game
var args := {}
var map_view: MapView
var cam: MapCamera
var ui: GameUI
var tool := {"key": "select", "kind": "select", "arg": ""}
var speed := 1
var acc := 0.0
var dragging := false
var drag_start := Vector2i.ZERO
var overlay_index := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	map_view = MapView.new()
	add_child(map_view)
	cam = MapCamera.new()
	add_child(cam)
	cam.zoom_changed.connect(func(z: float) -> void: map_view.set_zoom(z))
	ui = GameUI.new()
	add_child(ui)
	ui.tool_selected.connect(_select_tool)
	ui.speed_selected.connect(_set_speed)
	ui.command.connect(_command)
	ui.set_tools(_tools())

	var g := Game.new(WorldGen.generate(int(args.get("size", 384)), int(args.get("seed", randi() % 1000000))), randi())
	g.start_new()
	Scenarios.setup(g, args.get("scenario", "valley"))
	if args.has("demo"):
		_demo_town(g)
	for i in int(args.get("ticks", 0)):
		g.step()
	if args.has("log"):  # dev aid: print the event log of the fast-forwarded game
		for e in g.events:
			print("%d/%d %s" % [e.tick / 12 + 1, e.tick % 12 + 1, e.text])
		for s in g.settlements:
			print("%s polity %d pop %d food %d control %d abandoned %s" % [s.name, s.polity, s.pop, s.get_stock("food"), s.control, s.abandoned])
	_set_game(g)
	if args.get("at", "") == "rival":
		cam.position = map_view.ground.map_to_local(g.settlements_of(1)[0].center)
	elif args.has("at"):
		var xy: PackedStringArray = args.at.split(",")
		cam.position = map_view.ground.map_to_local(Vector2i(int(xy[0]), int(xy[1])))
	_set_speed(0 if args.has("shot") else 1)
	if args.has("cmd"):
		_command(args.cmd)
	if args.has("bench"):
		_run_bench()
	elif args.has("shot"):
		_take_shot(args.shot)


func _set_game(g: Game) -> void:
	game = g
	map_view.build(g)
	cam.bounds = map_view.bounds()
	cam.position = map_view.ground.map_to_local(g.settlements[g.player().capital].center)
	cam.set_zoom_level(float(args.get("zoom", 0.75)))
	ui.game = g
	ui.selected = null
	ui.reset_log()
	_after_change()


func _tools() -> Array:
	var t := [
		{"key": "select", "label": "Select", "kind": "select", "arg": "", "group": "Tools"},
		{"key": "bulldoze", "label": "Bulldoze", "kind": "bulldoze", "arg": "", "group": "Tools"},
	]
	t.append({"key": "found", "label": "Outpost", "kind": "found", "arg": "", "group": "Tools"})
	for tier in [1, 2, 3]:
		t.append({"key": "road%d" % tier, "label": Defs.ROAD_NAMES[tier], "kind": "road", "arg": tier, "group": "Roads & walls"})
	for tier in [1, 2]:
		t.append({"key": "wall%d" % tier, "label": Defs.WALL_NAMES[tier], "kind": "wall", "arg": tier, "group": "Roads & walls"})
	for z in [1, 2, 3, 4]:
		t.append({"key": "zone%d" % z, "label": Defs.ZONE_NAMES[z], "kind": "zone", "arg": z, "group": "Zones"})
	for type in Defs.BUILDINGS:
		if not Defs.BUILDINGS[type].get("center", false):
			t.append({"key": type, "label": Defs.BUILDINGS[type].get("short", Defs.BUILDINGS[type].name), "kind": "build", "arg": type,
				"group": Defs.BUILDINGS[type].get("group", "Buildings")})
	return t


func _tooltips() -> Dictionary:
	var out := {}
	var p := game.player()
	for tier in [1, 2, 3]:
		var why := game.road_problem(tier)
		out["road%d" % tier] = ["%s: %s per tile, %d tiles/day, carries %d/month%s" % [Defs.ROAD_NAMES[tier], _cost_text(Defs.ROAD_COST[tier]),
			Defs.ROAD_TILES_PER_DAY[tier], Defs.ROUTE_CAPACITY[tier], ("\n" + why) if why != "" else ""], why == ""]
	var fp := "Found an outpost (click a spot): %d settlers leave a settlement of %d+ within %d tiles; costs %s.
At least %d tiles from other settlements. Admin %d/%d." % [
		Defs.FOUND_SETTLERS, Defs.FOUND_MIN_SOURCE_POP, Defs.FOUND_MAX_DISTANCE, _cost_text(Defs.FOUND_COST), Defs.MIN_SETTLEMENT_SPACING,
		Governance.admin_used(game, p), Governance.admin_capacity(game, p)]
	out["found"] = [fp, Governance.admin_used(game, p) < Governance.admin_capacity(game, p)]
	for tier in [1, 2]:
		var why := game.wall_problem(tier)
		out["wall%d" % tier] = ["%s (drag a line): %s per tile. Housing inside a closed ring is protected from raids.%s" % [
			Defs.WALL_NAMES[tier], _cost_text(Defs.WALL_COST[tier]), ("
" + why) if why != "" else ""], why == ""]
	for z in [1, 2, 3, 4]:
		var req: String = Defs.ZONE_REQUIRES.get(z, "")
		out["zone%d" % z] = ["Zone %s (drag a rectangle)%s" % [Defs.ZONE_NAMES[z], ("\nNeeds " + req.capitalize()) if not p.knows(req) else ""], p.knows(req)]
	for type in Defs.BUILDINGS:
		var d: Dictionary = Defs.BUILDINGS[type]
		if d.get("center", false):
			continue
		var text := "%s — %s, upkeep %.1f/mo" % [d.name, _cost_text(d.cost), d.get("upkeep", 0.0)]
		if d.has("desc"):
			text += "\n" + d.desc
		var why := game.build_problem(type)
		if why != "":
			text += "\n" + why.capitalize()
		out[type] = [text, why == ""]
	return out


func _cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for k in cost:
		parts.append("%d %s" % [cost[k], k])
	return ", ".join(parts) if not parts.is_empty() else "free"


func _select_tool(t: Dictionary) -> void:
	tool = t
	ui.set_tool(t.key)
	dragging = false
	map_view.preview.clear()


func _set_speed(k: int) -> void:
	speed = k
	ui.set_speed(k)


func _command(name: String) -> void:
	match name:
		"save":
			ui.show_toast("Saved." if Save.save_file(game, SAVE_PATH) else "Save failed!")
		"load":
			var g := Save.load_file(SAVE_PATH)
			if g == null:
				ui.show_toast("No save found.")
			else:
				_set_game(g)
				ui.show_toast("Loaded.")
		"new":
			ui.show_extra(ui.scenarios_text(), "scenarios")
		"progress":
			if ui.extra_panel.visible and ui.extra_kind == "progress":
				ui.hide_extra()
			else:
				ui.show_extra(ui.progress_text(), "progress")
		"diplomacy":
			if ui.extra_panel.visible and ui.extra_kind == "diplomacy":
				ui.hide_extra()
			else:
				ui.show_extra(ui.diplomacy_text(), "diplomacy")
		"government":
			if ui.extra_panel.visible and ui.extra_kind == "government":
				ui.hide_extra()
			else:
				ui.show_extra(ui.government_text(), "government")
		"close":
			ui.hide_extra()
		"overlay":
			overlay_index = (overlay_index + 1) % MapView.OVERLAYS.size()
			map_view.set_overlay(MapView.OVERLAYS[overlay_index])
			ui.show_toast("Overlay: " + (MapView.OVERLAYS[overlay_index] if overlay_index > 0 else "off"))
		_:
			if name.begins_with("scenario:") and Defs.SCENARIOS.has(name.get_slice(":", 1)):
				var g := Game.new(WorldGen.generate(int(args.get("size", 384)), randi() % 1000000), randi())
				g.start_new()
				Scenarios.setup(g, name.get_slice(":", 1))
				_set_game(g)
				ui.hide_extra()
				return
			_settlement_command(name)


## Links in panels: "promote:<id>", "reserve:<id>:<delta>", "priority:<id>", "patron:<innovation>".: "promote:<id>", "reserve:<id>:<delta>", "priority:<id>".
func _settlement_command(name: String) -> void:
	var parts := name.split(":")
	if parts[0] == "patron" and parts.size() == 2:
		var why := Progress.patronize(game, game.player(), parts[1])
		ui.show_toast("Patronage granted." if why == "" else "Can't: " + why)
		ui.show_extra(ui.progress_text(), "progress")
		_after_change()
		return
	if parts.size() < 2 or not parts[1].is_valid_int():
		return
	if _government_command(parts):
		ui.show_extra(ui.government_text(), "government")
		_after_change()
		return
	if _diplomacy_command(parts):
		ui.show_extra(ui.diplomacy_text(), "diplomacy")
		_after_change()
		return
	var s := game.settlements[int(parts[1])]
	if s.polity != 0:
		return
	match parts[0]:
		"promote":
			if game.promote(s):
				ui.show_toast("%s is now a %s." % [s.name, Defs.TIER_NAMES[s.tier]])
			else:
				ui.show_toast("Can't promote: " + ", ".join(game.promote_missing(s)))
		"reserve":
			s.reserve_months = clampi(s.reserve_months + int(parts[2]), 0, 12)
		"priority":
			s.priority = not s.priority
	_after_change()


## Diplomacy panel links. Returns true if the command was one of them.
func _diplomacy_command(parts: PackedStringArray) -> bool:
	var me := game.player()
	var n := int(parts[1])
	var why := ""
	match parts[0]:
		"gift":
			why = Rivals.gift(game, me, game.polities[n])
			if why == "":
				why = "Gift sent to %s." % game.polities[n].name
		"pact":
			why = Rivals.sign_pact(game, me, game.polities[n])
			if why == "":
				why = "Trade pact signed."
		"war":
			Rivals.declare_war(game, me, game.polities[n])
		"peace":
			why = Rivals.offer_peace(game, game.polities[n])
			if why == "":
				why = "Peace."
		"attack":
			why = _attack(game.settlements[n])
		"recall":
			for a in game.armies:
				if a.id == n and a.polity == 0:
					if a.state == "home":
						War.disband(game, a)
					else:
						War._go_home(game, a)
					break
		"fate":
			why = War.decide(game, n, parts[2])
		"accept":
			why = Rivals.accept_petition(game, game.settlements[n])
		"decline":
			game.petitions.erase(n)
		_:
			return false
	if why != "":
		ui.show_toast(why)
	return true


## Government panel links: "gov|grant|refuse|law|trad|convert:0:<id>", "fief|revoke|pay:<settlement>".
func _government_command(parts: PackedStringArray) -> bool:
	var me := game.player()
	var why := ""
	match parts[0]:
		"gov":
			why = Estates.choose_government(game, me, parts[2])
		"grant":
			why = Estates.grant(game, me, parts[2])
		"refuse":
			Estates.refuse(game, me, parts[2])
		"law":
			why = Estates.set_law(me, parts[2], not me.has_law(parts[2]))
		"fief":
			why = Estates.grant_fief(game, game.settlements[int(parts[1])])
		"revoke":
			Estates.revoke_fief(game, game.settlements[int(parts[1])])
		"pay":
			why = Estates.pay_fief(game, game.settlements[int(parts[1])])
		"trad":
			why = Traditions.choose(game, me, parts[2])
		"convert":
			why = Religion.adopt(game, me, parts[2])
		_:
			return false
	if why != "":
		ui.show_toast("Can't: " + why)
	return true


## Sends an idle levy, or raises one at your settlement nearest to the target.
func _attack(target: Settlement) -> String:
	for a in game.armies:
		if a.polity == 0 and a.state == "home" and not game.pending_capture.has(a.target):
			return War.send(game, a, target)
	var home: Settlement = null
	for s in game.settlements_of(0):
		if s.workers() * Defs.LEVY_SHARE >= 5.0 and (home == null or Vector2(s.center).distance_to(Vector2(target.center)) < Vector2(home.center).distance_to(Vector2(target.center))):
			home = s
	if home == null:
		return "no settlement can raise a levy"
	var a := War.raise_levy(game, home)
	if a.is_empty():
		return "too few men"
	return War.send(game, a, target)


func _process(delta: float) -> void:
	if speed > 0:
		acc += delta
		if acc >= TICK_SECONDS[speed]:
			acc = 0.0
			game.step()
			_after_change()
	_update_hover()


func _after_change() -> void:
	map_view.refresh()
	ui.refresh()
	ui.refresh_tools(_tooltips())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE: _set_speed(0 if speed > 0 else 1)
			KEY_1: _set_speed(1)
			KEY_2: _set_speed(2)
			KEY_3: _set_speed(3)
			KEY_F5: _command("save")
			KEY_F9: _command("load")
			KEY_O: _command("overlay")
			KEY_I: _command("progress")
			KEY_P: _command("diplomacy")
			KEY_G: _command("government")
			KEY_ESCAPE:
				_select_tool({"key": "select", "kind": "select", "arg": ""})
				ui.hide_extra()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var cell := map_view.cell_at_mouse()
		if event.pressed:
			match tool.kind:
				"select":
					var s := game.settlement_at(cell)
					if s != null:
						ui.selected = s
						ui.refresh()

				"build", "found":
					_apply([cell] as Array[Vector2i])
				_:
					dragging = true
					drag_start = cell
		elif dragging:
			dragging = false
			_apply(_tool_cells(drag_start, cell))
			map_view.preview.clear()


func _tool_cells(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if tool.kind == "road" or tool.kind == "wall":
		# SimCity-style L: along x first, then along y.
		var c := a
		out.append(c)
		while c != b:
			if c.x != b.x:
				c.x += signi(b.x - c.x)
			else:
				c.y += signi(b.y - c.y)
			out.append(c)
	else:
		for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
			for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
				out.append(Vector2i(x, y))
	return out


func _apply(cells: Array[Vector2i]) -> void:
	var msg := ""
	match tool.kind:
		"road":
			var why := game.road_problem(tool.arg)
			var n := game.road_cells(cells, tool.arg)
			msg = why if why != "" else ("Built %d tiles." % n if n > 0 else "Nothing built (can't afford or blocked).")
		"zone":
			var n := game.zone_cells(cells, tool.arg)
			msg = "Zoned %d tiles." % n if n > 0 else "Can't zone there: " + game.zone_problem(cells[0], tool.arg)
		"bulldoze":
			msg = "Cleared %d." % game.bulldoze(cells)
		"build":
			var why := game.place_problem(tool.arg, cells[0])
			if why == "":
				game.place(tool.arg, cells[0])
				msg = "Built %s." % Defs.BUILDINGS[tool.arg].name
			else:
				msg = why
		"found":
			var why := game.found_problem(cells[0])
			if why == "":
				var st := game.found(cells[0])
				msg = "Founded %s." % st.name
				ui.selected = st
			else:
				msg = why
		"wall":
			var why := game.wall_problem(tool.arg)
			var n := game.wall_cells(cells, tool.arg)
			msg = why if why != "" else ("Built %d wall tiles." % n if n > 0 else "Nothing built (can't afford or blocked).")
	if msg != "":
		ui.show_toast(msg)
	_after_change()


func _update_hover() -> void:
	if game == null:
		return
	var cell := map_view.cell_at_mouse()
	if not game.world.inb(cell):
		ui.hover.text = ""
		map_view.preview.clear()
		return
	var w := game.world
	var i := w.idx(cell.x, cell.y)
	var text := "(%d, %d) %s" % [cell.x, cell.y, World.Terrain.keys()[w.terrain[i]].capitalize()]
	if w.deposit[i] != World.Deposit.NONE:
		text += " + " + World.Deposit.keys()[w.deposit[i]].capitalize()
	if w.road[i] > 0:
		text += " · " + Defs.ROAD_NAMES[w.road[i]]
	if w.zone[i] > 0:
		text += " · %s level %d" % [Defs.ZONE_NAMES[w.zone[i]], w.level[i]]
		if w.zone[i] == World.Zone.WORKSHOP and w.recipe[i] > 0:
			text += " (%s)" % Defs.RECIPES.keys()[w.recipe[i] - 1]
		var why := Tiles.why_not(game, i)
		if why != "":
			text += "\n  " + why
	if w.building[i] >= 0:
		text += " · " + Defs.BUILDINGS[game.buildings[w.building[i]].type].name
	if w.wall[i] > 0:
		text += " · " + Defs.WALL_NAMES[w.wall[i]]
	if w.inside[i] == 1:
		text += " · inside walls"
	var s := game.settlement_at(cell)
	if s != null:
		text += "\n%s (%s)" % [s.name, game.polities[s.polity].name]
	ui.hover.text = text
	_update_preview(cell)


func _update_preview(cell: Vector2i) -> void:
	if tool.kind == "select":
		map_view.preview.clear()
		return
	var cells: Array[Vector2i] = _tool_cells(drag_start if dragging else cell, cell)
	var ok: Array[bool] = []
	match tool.kind:
		"road":
			for c in cells:
				ok.append(game.road_problem(tool.arg) == "" and not game.road_cost(c, tool.arg).is_empty())
		"zone":
			for c in cells:
				ok.append(game.zone_problem(c, tool.arg) == "")
		"wall":
			for c in cells:
				ok.append(game.wall_problem(tool.arg) == "" and game.world.inb(c) and game.world.terrain[game.world.idx(c.x, c.y)] < World.Terrain.MOUNTAIN and game.world.terrain[game.world.idx(c.x, c.y)] != World.Terrain.RIVER)
		"bulldoze":
			for c in cells:
				ok.append(true)
		"build":
			var d: Dictionary = Defs.BUILDINGS[tool.arg]
			cells.clear()
			for dy in d.size:
				for dx in d.size:
					cells.append(cell + Vector2i(dx, dy))
			var good := game.place_problem(tool.arg, cell) == ""
			for c in cells:
				ok.append(good)
			map_view.preview.show_cells(cells, ok, cell + Vector2i.ONE * (d.size / 2), d.get("radius", 0))
			return
		"found":
			var good := game.found_problem(cell) == ""
			map_view.preview.show_cells([cell] as Array[Vector2i], [good] as Array[bool], cell, Defs.TIER_RADIUS[0])
			return
		_:
			for c in cells:
				ok.append(true)
	map_view.preview.show_cells(cells, ok)


## Builds a small town for screenshots and manual testing (--demo).
func _demo_town(g: Game) -> void:
	var c := g.world.start_site
	var road: Array[Vector2i] = []
	for dx in range(-10, 11):
		road.append(c + Vector2i(dx, 3))
	for dy in range(-6, 3):
		road.append(c + Vector2i(3, dy))
	g.road_cells(road, 1)
	var houses: Array[Vector2i] = []
	var farms: Array[Vector2i] = []
	var shops: Array[Vector2i] = []
	for dx in range(-10, 11):
		for dy in [4, 5]:
			houses.append(c + Vector2i(dx, dy))
		for dy in [1, 2]:
			(farms if absi(dx) > 4 else houses).append(c + Vector2i(dx, dy))
	for dy in range(-6, 1):
		farms.append(c + Vector2i(4, dy))
		farms.append(c + Vector2i(5, dy))
		shops.append(c + Vector2i(2, dy))
	g.place("well", c + Vector2i(-1, 6))
	g.place("shrine", c + Vector2i(1, 6))
	g.place("storehouse", c + Vector2i(-3, 6))
	g.zone_cells(houses, World.Zone.HOUSING)
	g.zone_cells(farms, World.Zone.FARM)
	g.zone_cells(shops, World.Zone.WORKSHOP)
	# A palisade around the housing rows, an outpost with a path and a lumber camp.
	var ring: Array[Vector2i] = []
	for dx in range(-12, 13):
		ring.append(c + Vector2i(dx, 7))
	g.wall_cells(ring, 1)
	for type in ["claypit", "quarry", "lumber"]:
		var done := false
		for r in range(4, 22):
			for dx in range(-r, r + 1):
				for dy in [-r, r]:
					if not done and g.place(type, c + Vector2i(dx, dy)) >= 0:
						done = true
	g.settlements[0].pop = 120.0
	g.player().treasury = 2000.0
	for r in range(35, 60):
		for k in 32:
			var p := c + Vector2i(roundi(cos(TAU * k / 32.0) * r), roundi(sin(TAU * k / 32.0) * r))
			if g.settlements.size() == 1 and g.found_problem(p) == "":
				var o := g.found(p)
				var path: Array[Vector2i] = []
				for q in g.routes.between(g.settlements[0], o).path:
					path.append(q)
				g.road_cells(path, 1)
				for d in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(3, 3), Vector2i(-3, -3)]:
					for type in ["lumber", "quarry", "fishery", "claypit"]:
						g.place(type, p + d)


func _take_shot(path: String) -> void:
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("saved " + path)
	get_tree().quit()


## Pans across the map at several zoom levels and prints frame times.
func _run_bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var b := map_view.bounds()
	for z in [1.0, 0.5, 0.31, 0.1]:
		cam.set_zoom_level(z)
		var frames := 0
		var worst := 0.0
		var t := 0.0
		while t < 3.0:
			cam.position = b.position.lerp(b.end, 0.2 + 0.6 * t / 3.0)
			await get_tree().process_frame
			var dt := get_process_delta_time()
			t += dt
			frames += 1
			worst = maxf(worst, dt)
		print("bench %dx%d zoom %.2f: avg %.0f fps, worst frame %.1f ms" % [game.world.width, game.world.height, z, frames / t, worst * 1000.0])
	get_tree().quit()
