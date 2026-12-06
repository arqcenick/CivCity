extends "res://tests/test_case.gd"


func test_same_seed_same_map() -> void:
	var a := WorldGen.generate(256, 7)
	var b := WorldGen.generate(256, 7)
	check(a.terrain == b.terrain and a.deposit == b.deposit, "same seed should give the same map")
	check(a.rival_sites == b.rival_sites and a.start_site == b.start_site, "same seed should give the same sites")
	check(a.terrain != WorldGen.generate(256, 8).terrain, "different seeds should differ")


func test_river_is_one_system_from_source_to_mouth() -> void:
	for map_seed in [1, 2, 3, 4, 5]:
		var w := WorldGen.generate(256, map_seed)
		var total := w.terrain.count(World.Terrain.RIVER)
		var seen := {}
		var queue: Array[Vector2i] = []
		for x in w.width:
			if w.terrain[w.idx(x, 0)] == World.Terrain.RIVER:
				queue.append(Vector2i(x, 0))
				seen[Vector2i(x, 0)] = true
		var reaches_mouth := false
		while not queue.is_empty():
			var c: Vector2i = queue.pop_back()
			if c.y == w.height - 1:
				reaches_mouth = true
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var nb: Vector2i = c + d
				if w.in_bounds(nb.x, nb.y) and not seen.has(nb) and w.terrain[w.idx(nb.x, nb.y)] == World.Terrain.RIVER:
					seen[nb] = true
					queue.append(nb)
		check(reaches_mouth, "seed %d: river should run from the top edge to the bottom edge" % map_seed)
		check(seen.size() == total, "seed %d: all river tiles (incl. tributary) should connect, %d of %d" % [map_seed, seen.size(), total])


func test_terrain_mix() -> void:
	var w := WorldGen.generate(384, 11)
	var n := float(w.terrain.size())
	for t in World.Terrain.values():
		var share := w.terrain.count(t) / n
		check(share > 0.01, "%s should cover more than 1%% (got %.3f)" % [World.Terrain.keys()[t], share])
	check(w.terrain.count(World.Terrain.MOUNTAIN) / n < 0.35, "mountains should not dominate")


func test_deposits() -> void:
	for map_seed in [3, 4, 5]:
		var w := WorldGen.generate(384, map_seed)
		for d in [World.Deposit.STONE, World.Deposit.ORE, World.Deposit.CLAY]:
			check(w.deposit.count(d) > 0, "seed %d: should have %s" % [map_seed, World.Deposit.keys()[d]])
		check(w.deposit.count(World.Deposit.TIN) <= 5, "seed %d: tin should be rare" % map_seed)


func test_sites() -> void:
	for map_seed in [1, 2, 3, 4, 5, 6]:
		var w := WorldGen.generate(384, map_seed)
		check(w.rival_sites.size() >= 2, "seed %d: should place 2-3 rival sites, got %d" % [map_seed, w.rival_sites.size()])
		var all: Array[Vector2i] = [w.start_site]
		all.append_array(w.rival_sites)
		for a in all:
			var t := w.terrain[w.idx(a.x, a.y)]
			check(t == World.Terrain.GRASS or t == World.Terrain.FLOODPLAIN, "seed %d: site %s on bad terrain" % [map_seed, a])
			for b in all:
				if a != b:
					check(Vector2(a).distance_to(Vector2(b)) >= WorldGen.SITE_SPACING * w.width, "seed %d: sites too close" % map_seed)
		check(w.edge_links.size() == 3, "seed %d: should have 3 edge links" % map_seed)


func test_generation_time() -> void:
	for size in [256, 384, 512]:
		var t0 := Time.get_ticks_msec()
		WorldGen.generate(size, 42)
		print("       generate %d: %d ms" % [size, Time.get_ticks_msec() - t0])
