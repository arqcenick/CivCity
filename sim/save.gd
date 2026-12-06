class_name Save
extends RefCounted
## Save files: the sim state as plain dictionaries, written with FileAccess.store_var
## (binary, keeps 64-bit ints exact; JSON would turn them into floats).

const VERSION := 1


static func to_dict(g: Game) -> Dictionary:
	var ps := []
	for p in g.polities:
		ps.append(_props(p))
	var ss := []
	for s in g.settlements:
		ss.append(_props(s))
	return {
		"version": VERSION,
		"world": _props(g.world),
		"game": {"tick": g.tick, "rng_seed": g.rng.seed, "rng_state": g.rng.state, "drought": g.drought,
			"buildings": g.buildings, "events": g.events, "zoned": g.zoned, "extra": g.save_extra()},
		"polities": ps,
		"settlements": ss,
	}


static func from_dict(src: Dictionary) -> Game:
	assert(src.version == VERSION, "unsupported save version")
	var d := src.duplicate(true)  # never share arrays/dicts (buildings, armies) with the source game
	var wd: Dictionary = d.world
	var w := World.new(wd.width, wd.height, wd.map_seed)
	_apply(w, wd)
	var g := Game.new(w, 0)
	var gd: Dictionary = d.game
	g.tick = gd.tick
	g.rng.seed = gd.rng_seed
	g.rng.state = gd.rng_state
	g.drought = gd.drought
	g.buildings = gd.buildings
	g.events.assign(gd.events)
	g.zoned = gd.zoned
	for pd in d.polities:
		var p := Polity.new(pd.id, pd.name, pd.is_player, pd.color)
		_apply(p, pd)
		g.polities.append(p)
	for sd in d.settlements:
		var s := Settlement.new(sd.id, sd.name, sd.polity, sd.center, sd.tier)
		_apply(s, sd)
		g.settlements.append(s)
	g.load_extra(gd.extra)
	g.cover_dirty = true
	return g


static func save_file(g: Game, path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_var(to_dict(g))
	return true


static func load_file(path: String) -> Game:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var d = f.get_var()
	if not d is Dictionary or d.get("version", -1) != VERSION:
		return null
	return from_dict(d)


static func _props(o: Object) -> Dictionary:
	var d := {}
	for prop in o.get_property_list():
		if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			d[prop.name] = o.get(prop.name)
	return d


static func _apply(o: Object, d: Dictionary) -> void:
	for k in d:
		var cur = o.get(k)
		if cur is Array:
			cur.assign(d[k])
		else:
			o.set(k, d[k])
