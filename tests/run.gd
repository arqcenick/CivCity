extends SceneTree
## Headless test runner: godot --headless --path . -s tests/run.gd


func _initialize() -> void:
	var total := 0
	var failed := 0
	for f in DirAccess.get_files_at("res://tests"):
		if not (f.begins_with("test_") and f.ends_with(".gd")) or f == "test_case.gd":
			continue
		var script = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			total += 1
			failed += 1
			print("  FAIL %s does not compile" % f)
			continue
		var suite = script.new()
		for m in suite.get_method_list():
			var name: String = m.name
			if not name.begins_with("test_"):
				continue
			total += 1
			suite.errors.clear()
			var t0 := Time.get_ticks_msec()
			suite.call(name)
			var ms := Time.get_ticks_msec() - t0
			if suite.errors.is_empty():
				print("  ok   %s.%s (%d ms)" % [f.get_basename(), name, ms])
			else:
				failed += 1
				print("  FAIL %s.%s" % [f.get_basename(), name])
				for e in suite.errors:
					print("       - " + e)
	print("%d/%d passed" % [total - failed, total])
	quit(1 if failed > 0 else 0)
