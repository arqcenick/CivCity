extends Node2D
## Entry point: generates a valley and shows it.
## User args (after `--`): --seed=N --size=256|384|512 --zoom=Z --at=X,Y --shot=path.png --bench

var world: World
var args := {}
var map_view: MapView
var cam: MapCamera
var hud: Label


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	map_view = MapView.new()
	add_child(map_view)
	cam = MapCamera.new()
	add_child(cam)
	cam.zoom_changed.connect(_on_zoom_changed)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(10, 8)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 5)
	layer.add_child(hud)

	_generate(int(args.get("seed", randi() % 1000000)), int(args.get("size", 384)))
	if args.has("at"):
		var xy: PackedStringArray = args.at.split(",")
		cam.position = map_view.ground.map_to_local(Vector2i(int(xy[0]), int(xy[1])))
	if args.has("bench"):
		_run_bench()
	elif args.has("shot"):
		_take_shot(args.shot)


func _generate(map_seed: int, size: int) -> void:
	var t0 := Time.get_ticks_msec()
	world = WorldGen.generate(size, map_seed)
	var t1 := Time.get_ticks_msec()
	map_view.build(world)
	print("map %dx%d seed %d: generate %d ms, build view %d ms" % [size, size, map_seed, t1 - t0, Time.get_ticks_msec() - t1])
	cam.bounds = map_view.bounds()
	cam.position = map_view.ground.map_to_local(world.start_site)
	cam.set_zoom_level(float(args.get("zoom", 0.5)))


func _on_zoom_changed(z: float) -> void:
	map_view.set_zoom(z)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		_generate(randi() % 1000000, world.width)


func _process(_delta: float) -> void:
	var cell := map_view.cell_at_mouse()
	var info := "-"
	if world.in_bounds(cell.x, cell.y):
		var i := world.idx(cell.x, cell.y)
		info = World.Terrain.keys()[world.terrain[i]].capitalize()
		if world.deposit[i] != World.Deposit.NONE:
			info += " + " + World.Deposit.keys()[world.deposit[i]].capitalize()
	hud.text = "Seed %d  |  %dx%d  |  zoom %.2f  |  %d fps\nTile (%d, %d): %s\nWASD / arrows / right-drag: pan   wheel: zoom   R: new map\nGold: start   Red: rival towns   Cyan: off-map links" % [
		world.map_seed, world.width, world.height, cam.zoom.x, Engine.get_frames_per_second(), cell.x, cell.y, info]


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
		print("bench %dx%d zoom %.2f: avg %.0f fps, worst frame %.1f ms" % [world.width, world.height, z, frames / t, worst * 1000.0])
	get_tree().quit()
