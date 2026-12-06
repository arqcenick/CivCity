class_name Trade
extends RefCounted
## Phase 2 economy (after the Trade innovation): settlements with a market set prices from
## their own stock, merchants haul goods where the price gap beats the haul cost, and
## off-map partners at the edge links buy surplus and sell imports for the merchant purse.


static func step(g: Game) -> void:
	for p in g.polities:
		p.offmap_traded = 0.0
	var markets: Array[Settlement] = []
	var room := {}
	for s in g.settlements:
		s.traded = 0.0
		s.offmap_loads = 0.0
		s.imported = {}
		s.trade_income = 0.0
		s.prices = {}
		if s.abandoned or s.besieged or not g.polities[s.polity].knows("trade") or s.employed.get("market", 0.0) <= 0.0:
			continue
		markets.append(s)
		room[s] = s.employed.market * Defs.MARKET_LOADS_PER_JOB
		for good in Defs.GOODS:
			s.prices[good] = price(g, s, good)
	for i in markets.size():
		for j in markets.size():
			if i != j:
				_haul(g, markets[i], markets[j], room)
	for s in markets:
		if not g.polities[s.polity].has_law("quarantine"):
			_offmap(g, s, room)


## base × clamp((target / stock)^0.7): scarce goods are dear, unwanted ones cheap.
static func price(g: Game, s: Settlement, good: String) -> float:
	var base: float = Defs.BASE_PRICE[good]
	var target := Logistics.target(g, s, good)
	if target <= 0.0:
		return base * Defs.PRICE_MIN
	var ratio := target / maxf(s.get_stock(good), 0.05 * target)
	return base * clampf(pow(ratio, 0.7), Defs.PRICE_MIN, Defs.PRICE_MAX)


## Merchants carry goods from a (cheap) to b (dear) when the gap pays for the haul.
static func _haul(g: Game, a: Settlement, b: Settlement, room: Dictionary) -> void:
	var pa := g.polities[a.polity]
	if pa.at_war.has(b.polity):
		return
	if a.polity != b.polity and (pa.has_law("quarantine") or g.polities[b.polity].has_law("quarantine")):
		return
	var r := g.routes.between(a, b)
	if r.cap <= 0.0:
		return
	for good in Defs.GOODS:
		if room[a] <= 0.0 or room[b] <= 0.0:
			return
		var base: float = Defs.BASE_PRICE[good]
		var keep: float = maxf(0.05, 1.0 - r.loss * r.days) if good == "food" else 1.0
		var gap: float = b.prices[good] * keep - a.prices[good] - base * Defs.HAUL_COST_PER_DAY * r.days
		if a.polity != b.polity and not pa.trade_pact.has(b.polity):
			gap -= base * Defs.TARIFF
		if gap <= 0.0:
			continue
		# Only what is above the seller's reserve, and only half the buyer's shortfall (no ping-pong).
		var surplus := a.get_stock(good) - Logistics.target(g, a, good)
		var shortfall := (Logistics.target(g, b, good) - b.get_stock(good)) * 0.5
		var amount := minf(minf(surplus, shortfall), minf(minf(room[a], room[b]), r.cap))
		if amount < 1.0:
			continue
		a.add(good, -amount)
		b.add(good, amount * keep)
		room[a] -= amount
		room[b] -= amount
		a.traded += amount
		b.traded += amount
		b.imported[good] = b.imported.get(good, 0.0) + amount * keep
		_tax(g, a, b, amount * gap)
		g.flows.append({"from": a.id, "to": b.id, "good": good, "amount": amount})
		a.prices[good] = price(g, a, good)
		b.prices[good] = price(g, b, good)


## The state's cut of merchant profit; split between both polities when trade crosses a border.
static func tax_rate(g: Game, p: Polity) -> float:
	if Estates.on_strike(g, p):
		return 0.0
	var r := Defs.TRADE_TAX * (2.0 if p.knows("coinage") else 1.0)
	r *= (1.25 if p.knows("bookkeeping") else 1.0) * (1.25 if p.traditions.has("far_traders") else 1.0)
	if p.has_law("market_charter"):
		r *= 1.5
	if p.government == "republic":
		r *= 1.5
	return r


static func _tax(g: Game, a: Settlement, b: Settlement, profit: float) -> void:
	var pa := g.polities[a.polity]
	var pb := g.polities[b.polity]
	var ta := profit * tax_rate(g, pa)
	if pa == pb:
		pa.treasury += ta
		a.trade_income += ta
		return
	pa.treasury += ta * 0.5
	a.trade_income += ta * 0.5
	var tb := profit * tax_rate(g, pb) * 0.5
	pb.treasury += tb
	b.trade_income += tb


static func offmap_route(g: Game, s: Settlement, k: int) -> Dictionary:
	var key := Vector2i(s.id, k)
	var r: Dictionary = g.offmap_routes.get(key, {})
	if r.is_empty() or r.version != g.routes.version:
		r = g.routes.between_cells(s.center, g.world.edge_links[k].pos)
		g.offmap_routes[key] = r
	return r


## Sell surplus to off-map partners (filling the merchant purse), then buy their goods with it.
static func _offmap(g: Game, s: Settlement, room: Dictionary) -> void:
	var p := g.polities[s.polity]
	for k in g.world.edge_links.size():
		var link: Dictionary = g.world.edge_links[k]
		var r := offmap_route(g, s, k)
		if r.cap <= 0.0:
			continue
		var cap := minf(Defs.OFFMAP_CAP, r.cap)
		# Buy first with last month's earnings, then sell surplus for next month.
		for selling in [false, true]:
			for good in Defs.GOODS:
				if room[s] <= 0.0:
					return
				if cap < 1.0:
					break
				var base: float = Defs.BASE_PRICE[good]
				var haul: float = base * Defs.HAUL_COST_PER_DAY * r.days
				var keep: float = maxf(0.05, 1.0 - r.loss * r.days) if good == "food" else 1.0
				var amount := 0.0
				if selling and base * Defs.OFFMAP_BUY * keep - s.prices[good] > haul:
					amount = minf(minf(s.get_stock(good) - Logistics.target(g, s, good), room[s]), cap)
					if amount < 1.0:
						continue
					s.add(good, -amount)
					s.purse += amount * base * Defs.OFFMAP_BUY * keep
					_tax(g, s, s, amount * (base * Defs.OFFMAP_BUY * keep - s.prices[good] - haul))
				elif not selling and Defs.OFFMAP_GOODS[link.kind].has(good) and s.prices[good] - base * Defs.OFFMAP_SELL > haul:
					var unit := base * Defs.OFFMAP_SELL
					amount = minf(minf((Logistics.target(g, s, good) - s.get_stock(good)) * 0.5, s.purse / unit), minf(room[s], cap))
					if amount < 1.0:
						continue
					s.add(good, amount)
					s.purse -= amount * unit
					s.imported[good] = s.imported.get(good, 0.0) + amount
					_tax(g, s, s, amount * (s.prices[good] - unit - haul))
				else:
					continue
				room[s] -= amount
				cap -= amount
				s.traded += amount
				p.offmap_traded += amount
				s.offmap_loads += amount
				s.prices[good] = price(g, s, good)
