class_name Settlement
extends RefCounted
## One settlement, simulated as totals. Capacities are written by Tiles.recount for
## tile-simulated settlements, or set directly for rivals and headless tests.

var id: int
var name: String
var polity: int
var center: Vector2i
var tier := Defs.Tier.OUTPOST
var pop := 0.0
var stock := {}                 # good -> amount
var crop := 0.0                 # food growing in the fields, delivered at harvest
var culture := {}               # polity id -> share (0..1)
var faith := {"old": 1.0}       # religion id -> share (see Religion)
var abandoned := false
var tile_sim := true            # false: rival town, grown as totals and stamped onto the map

# Capacities
var housing := [0.0, 0.0, 0.0]  # residents per housing level 1..3
var farm_jobs := 0.0
var farm_mult := 1.0            # average field fertility x innovation multiplier
var pasture_jobs := 0.0
var extract_jobs := {}          # good -> jobs
var workshop_jobs := {}         # recipe id -> jobs
var market_jobs := 0.0
var has_granary := false
var has_dock := false
var garrison := 0.0             # control/defence points from guard buildings
var walled_share := 0.0          # share of housing tiles inside walls
var protection := 0.0           # 0..1: share of the town inside walls / defended
var learning := 0.0             # learning points from schools

# Player levers
var priority := false
var reserve_months := Defs.RESERVE_MONTHS

# Results of the last tick (read by tiles, UI and tests)
var employed := {}
var produced := {}
var needs_met := [1.0, 1.0, 1.0]
var food_shortfall := 0.0
var attractiveness := 0.5
var control := 50.0
var control_terms := {}
var tax_last := 0.0
var demand := {"housing": 0.0, "farm": 0.0, "workshop": 0.0, "market": 0.0}
var prices := {}               # good -> price, for settlements with a market
var traded := 0.0              # loads bought + sold by merchants last month
var imported := {}             # good -> loads brought in by merchants last month
var trade_income := 0.0        # state's trade tax from here last month
var purse := 0.0
var influence := {}            # polity id -> 0..100: how much another polity's merchants and gifts sway this town
var unrest := 0.0              # control penalty after a conquest, decays
var besieged := false
var fief := false              # granted to a noble: fixed control, half the taxes, no admin cost
var fief_influence := 0.0      # the lord's power, 0..100; at 100 they demand more
var fief_demand := false
var low_control_months := 0    # consecutive months under Defs.SECEDE_CONTROL
var offmap_loads := 0.0         # loads traded with off-map partners last month
var flood_risk := 0.0           # chance of a flood next spring
var silt := 0.0                 # harvest bonus from this spring's flood
var water_share := 1.0          # share of housing lots with water
var healer_share := 0.0         # ...and with a herbalist
var health := 0.5
var sick := 0.0                 # share of people ill
var immunity := 0.0             # share recently recovered
var virulence := 1.0            # 1 fever, 2 plague
var sick_dead := 0.0            # deaths in the current outbreak
var recipe_demand := {}         # recipe id -> unmet demand, guides workshop growth


func _init(sid: int, sname: String, pid: int, at: Vector2i, t: int) -> void:
	id = sid
	name = sname
	polity = pid
	center = at
	tier = t
	culture = {pid: 1.0}


func get_stock(good: String) -> float:
	return stock.get(good, 0.0)


func add(good: String, amount: float) -> void:
	stock[good] = maxf(0.0, get_stock(good) + amount)


func housing_total() -> float:
	return housing[0] + housing[1] + housing[2]


## Residents living at housing level 0..2. Population is spread over capacity.
func residents(level: int) -> float:
	var cap := housing_total()
	if cap <= 0.0:
		return pop if level == 0 else 0.0
	return pop * housing[level] / cap


func radius() -> int:
	return Defs.TIER_RADIUS[tier]


func workers() -> float:
	return pop * Defs.WORK_SHARE
