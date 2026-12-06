class_name Buildings
extends RefCounted
## Building instances: {id, type, pos, size, settlement, polity}. Definitions live in Defs.BUILDINGS.


static func count(g: Game, pid: int, type: String) -> int:
	var n := 0
	for b in g.buildings:
		if b != null and b.polity == pid and b.type == type:
			n += 1
	return n


static func count_at(g: Game, sid: int, type: String) -> int:
	var n := 0
	for b in g.buildings:
		if b != null and b.settlement == sid and b.type == type:
			n += 1
	return n
