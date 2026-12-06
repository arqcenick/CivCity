class_name Raids
extends RefCounted
## Raiders from the wild lands beyond the map edge strike in the warm months. Wealthier and
## more remote settlements are hit more often; garrisons, walls and militia decide the outcome.


static func step(g: Game) -> void:
	if g.tick < Defs.RAID_START_TICK or not Defs.RAID_MONTHS.has(g.month()):
		return
	for s in g.settlements:
		if s.abandoned or s.pop <= 0.0 or g.rng.randf() >= chance(g, s):
			continue
		var strength := Defs.RAID_STRENGTH + Defs.RAID_GROWTH * g.year()
		strength = minf(strength, Defs.RAID_STRENGTH_CAP) * g.rng.randf_range(0.5, 1.5)
		resolve(g, s, strength)


## Monthly raid chance: higher for rich settlements and those near the wild map edge.
static func chance(g: Game, s: Settlement) -> float:
	var w := g.world
	var edge := mini(mini(s.center.x, s.center.y), mini(w.width - 1 - s.center.x, w.height - 1 - s.center.y))
	var remote := clampf(1.6 - edge / 120.0, 0.6, 1.6)
	return Defs.RAID_CHANCE * remote * (1.0 + minf(loot_value(s) / 3000.0, 2.0))


static func defence(s: Settlement) -> float:
	return s.garrison * Defs.GARRISON_DEFENCE + s.walled_share * Defs.WALL_DEFENCE + s.pop * Defs.MILITIA_PER_PERSON


static func loot_value(s: Settlement) -> float:
	var v := 0.0
	for k in s.stock:
		v += s.stock[k] * Defs.BASE_PRICE.get(k, 1.0)
	return v


## Returns true if the raid was beaten off.
static func resolve(g: Game, s: Settlement, strength: float) -> bool:
	var d := defence(s)
	var mine := s.polity == 0
	if d >= strength:
		if mine:
			g.log_event("Raiders driven off at %s (defence %d vs %d)." % [s.name, d, strength], s.center, "good")
		return true
	var share := clampf(1.0 - d / strength, 0.1, Defs.RAID_LOOT_CAP)
	for k in s.stock.keys():
		s.add(k, -s.stock[k] * share)
	var dead := s.pop * share * 0.08
	s.pop -= dead
	var burned := 0
	if s.tile_sim:
		for i in g.zoned.keys():
			if burned >= int(share * 8.0):
				break
			if g.world.owner[i] == s.id and g.world.level[i] > 0 and g.world.inside[i] == 0 and g.rng.randf() < 0.05:
				g.world.burning[i] = Defs.FIRE_MONTHS
				g.changed[i] = true
				burned += 1
	if mine:
		g.log_event("RAID on %s: %d%% of stores taken, %d killed%s (defence %d vs %d)." % [s.name, share * 100, dead,
			", %d lots burned" % burned if burned > 0 else "", d, strength], s.center, "raid")
	return false
