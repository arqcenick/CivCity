class_name Game
extends RefCounted
## The whole simulation: state plus the monthly tick. The view reads state and sends
## commands through public methods; it never edits state directly.

var world: World
var routes: Routes
var rng := RandomNumberGenerator.new()
var tick := 0
var polities: Array[Polity] = []
var settlements: Array[Settlement] = []
var buildings: Array = []          # building id -> Dictionary, or null once demolished
var events: Array[Dictionary] = []
var flows: Array[Dictionary] = []  # goods moved last tick: {from, to, good, amount} (carts in the view)
var drought := false
var drought_chance := Defs.DROUGHT_CHANCE


func _init(w: World, game_seed: int) -> void:
	world = w
	routes = Routes.new(w)
	rng.seed = game_seed
	tick = Defs.HARVEST_MONTH + 1  # games start in October, right after the harvest


func month() -> int:
	return tick % 12


@warning_ignore("integer_division")
func year() -> int:
	return tick / 12


func player() -> Polity:
	return polities[0]


func add_polity(pname: String, is_player: bool, color: Color) -> Polity:
	var p := Polity.new(polities.size(), pname, is_player, color)
	polities.append(p)
	return p


func add_settlement(pid: int, at: Vector2i, tier: int, sname: String) -> Settlement:
	var s := Settlement.new(settlements.size(), sname, pid, at, tier)
	settlements.append(s)
	var p := polities[pid]
	if p.capital < 0:
		p.capital = s.id
	paint_owner(s)
	return s


func settlements_of(pid: int) -> Array[Settlement]:
	var out: Array[Settlement] = []
	for s in settlements:
		if s.polity == pid and not s.abandoned:
			out.append(s)
	return out


## Claims tiles within the settlement's radius, unless a nearer settlement already owns them.
func paint_owner(s: Settlement) -> void:
	var r := s.radius()
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := s.center + Vector2i(dx, dy)
			if dx * dx + dy * dy > r * r or not world.inb(c):
				continue
			var i := world.idx(c.x, c.y)
			var cur := world.owner[i]
			if cur < 0 or cur == s.id or settlements[cur].center.distance_squared_to(c) > s.center.distance_squared_to(c):
				world.owner[i] = s.id


func log_event(text: String, pos := Vector2i(-1, -1), kind := "info") -> void:
	events.append({"tick": tick, "text": text, "pos": pos, "kind": kind})
	if events.size() > 200:
		events.pop_front()


func step() -> void:
	if month() == 0:
		drought = rng.randf() < drought_chance
		if drought:
			log_event("Drought this year: harvests will be poor.", Vector2i(-1, -1), "warn")
	flows.clear()
	Economy.produce(self)
	Logistics.porters(self)
	Economy.consume(self)
	Economy.population(self)
	Governance.update(self)
	Economy.taxes(self)
	routes.refresh()
	tick += 1


## Total of a good across a polity's settlements that are linked to `at` by a route.
func available(pid: int, good: String) -> float:
	var total := 0.0
	for s in settlements_of(pid):
		total += s.get_stock(good)
	return total


func can_pay(pid: int, cost: Dictionary) -> bool:
	for k in cost:
		var have: float = polities[pid].treasury if k == "wealth" else available(pid, k)
		if have < cost[k]:
			return false
	return true


## Takes goods from `at` first, then from the polity's other settlements (porters fetch them).
func pay(pid: int, cost: Dictionary, at: Settlement = null) -> bool:
	if not can_pay(pid, cost):
		return false
	for k in cost:
		if k == "wealth":
			polities[pid].treasury -= cost[k]
			continue
		var left: float = cost[k]
		var order := settlements_of(pid)
		if at != null:
			order.erase(at)
			order.push_front(at)
		for s in order:
			var take := minf(left, s.get_stock(k))
			s.add(k, -take)
			left -= take
	return true
