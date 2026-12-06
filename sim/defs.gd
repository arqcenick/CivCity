class_name Defs
extends RefCounted
## Game data tables. All numbers are starting values for tuning (see docs/DESIGN.md).

# --- Time -------------------------------------------------------------------
const HARVEST_MONTH := 8  # September (months are 0-based)
const MONTH_NAMES := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

const AGE_NAMES := ["Neolithic", "Bronze Age", "Iron Age", "Early Medieval", "High Medieval"]

# --- Settlements --------------------------------------------------------------
enum Tier { OUTPOST, HAMLET, VILLAGE, TOWN, CITY }
const TIER_NAMES := ["Outpost", "Hamlet", "Village", "Town", "City"]
const TIER_RADIUS := [8, 14, 22, 32, 45]
const TIER_ADMIN_BASE := [40, 45, 50, 55, 60]
const TIER_ADMIN_COST := [1, 2, 2, 2, 2]
const TIER_MIN_POP := [0, 30, 150, 600, 2000]
const TIER_UP_COST := [  # cost to promote *from* this tier
	{"wealth": 150, "wood": 40},
	{"wealth": 300, "wood": 80, "stone": 20},
	{"wealth": 800, "wood": 120, "stone": 120},
	{"wealth": 2000, "stone": 300},
	{},
]
const FOUND_COST := {"pop": 20, "food": 100, "tools": 10, "wealth": 100}
const MIN_SETTLEMENT_SPACING := 30
const BASE_ADMIN := 2

# --- People -----------------------------------------------------------------
const WORK_SHARE := 0.5           # share of population that works
const FOOD_PER_PERSON := 1.0      # food per person per month
const HOUSING_PER_LEVEL := [6.0, 12.0, 20.0]  # residents per housing tile, levels 1..3
const TAX := [0.05, 0.12, 0.4]    # wealth per resident per month, by housing level
const TRIBUTE_LOSS := 0.3         # share of tax lost before Coinage
const BIRTH_RATE := 0.002         # per month
const SETTLER_INFLOW := 0.1       # share of free housing filled per month at attractiveness 1
const FAMINE_LOSS := 0.1          # share of the unfed who die or flee per month (the rest ration and forage)
const MIGRATION_RATE := 0.001
const MIGRATION_CAP := 0.0015

# Goods needed per resident per month at housing levels 2 and 3 (level 1 needs food + water only).
const NEEDS := [{}, {"pottery": 0.05, "cloth": 0.05, "tools": 0.03}, {"luxuries": 0.05}]

# --- Goods ------------------------------------------------------------------
const GOODS := ["food", "wood", "stone", "clay", "ore", "tin", "wool",
	"pottery", "cloth", "tools", "bronze", "weapons", "luxuries"]
const BASE_PRICE := {"food": 1.0, "wood": 1.0, "stone": 1.5, "clay": 0.8, "ore": 2.0, "tin": 4.0, "wool": 1.5,
	"pottery": 2.5, "cloth": 3.0, "tools": 4.0, "bronze": 6.0, "weapons": 8.0, "luxuries": 12.0}

const FARM_YIELD := 2.2           # food per farmer per month worked, delivered at harvest
const PASTURE_FOOD := 1.6         # food per herder per month
const PASTURE_WOOL := 0.3
const TOOLS_PER_FARMER := 0.01    # tools used per farmer per month for the tools bonus
const TOOLS_FARM_BONUS := 1.2
const SPOIL := 0.05               # food lost per season
const SPOIL_GRANARY := 0.02
const RESERVE_MONTHS := 3         # food kept back beyond what is needed until the next harvest
const DROUGHT_CHANCE := 0.08
const DROUGHT_YIELD := 0.6

const EXTRACT_RATE := {"wood": 2.0, "stone": 1.0, "clay": 2.0, "ore": 1.0, "tin": 0.5, "food": 2.0}

## Workshop recipes: inputs and outputs per worker per month; `requires` is an innovation id ("" = none).
const RECIPES := {
	"pottery": {"in": {"clay": 1.0}, "out": {"pottery": 1.0}, "requires": "pottery"},
	"cloth": {"in": {"wool": 1.0}, "out": {"cloth": 1.0}, "requires": "weaving"},
	"tools": {"in": {"wood": 1.0, "stone": 1.0}, "out": {"tools": 1.0}, "requires": ""},
	"bronze": {"in": {"ore": 1.0, "tin": 1.0}, "out": {"bronze": 2.0}, "requires": "bronze_working"},
	"weapons": {"in": {"wood": 1.0, "bronze": 1.0}, "out": {"weapons": 1.0}, "requires": "bronze_working"},
	"luxuries": {"in": {"cloth": 1.0, "bronze": 1.0}, "out": {"luxuries": 1.0}, "requires": "bronze_working"},
}

# --- Transport --------------------------------------------------------------
const ROAD_NAMES := ["", "Path", "Road", "Paved road"]
const ROAD_TILES_PER_DAY := [0, 20, 30, 45]
## Off-road tiles per day, by World.Terrain (RIVER = fording).
const OFFROAD_TILES_PER_DAY := [2, 8, 8, 5, 5, 2]
const ROUTE_CAPACITY := [60.0, 300.0, 1000.0, 3000.0]  # loads per month by the weakest link (0 = off-road)
const RIVER_TILES_PER_DAY := 40
const RIVER_CAPACITY := 5000.0
const LOSS_PER_DAY := 0.01        # overland food loss per travel day
const RIVER_LOSS_PER_DAY := 0.002
const NO_ROUTE_DAYS := 30.0

# --- Control ----------------------------------------------------------------
const CONTROL_DISTANCE_PER_DAY := 3.0
const CONTROL_DISTANCE_CAP := 40.0
const CONTROL_GARRISON_CAP := 20.0
const CONTROL_CULTURE := 15.0
const CONTROL_ROAD := [0.0, 5.0, 10.0, 15.0]
const CONTROL_ADMIN_OVER := 10.0
const TAX_FLOOR := 0.4

# --- Zones and tiles -----------------------------------------------------------
const ZONE_NAMES := ["", "Housing", "Farmland", "Workshops", "Market"]
const FARM_JOBS_PER_TILE := 5.0
const PASTURE_JOBS_PER_TILE := 4.0
const FIELD_MULT := {1: 1.4, 2: 1.0}   # World.Terrain FLOODPLAIN / GRASS
const WORKSHOP_JOBS := [0.0, 4.0, 8.0]  # by level
const MARKET_JOBS := [0.0, 4.0, 8.0, 12.0]
const FOREST_CLEAR_WOOD := 3.0
const ZONE_REQUIRES := {4: "trade"}     # zone -> innovation
const ROAD_COST := [{}, {"wealth": 1.0}, {"wealth": 4.0, "stone": 1.0}, {"wealth": 10.0, "stone": 3.0}]
const ROAD_REQUIRES := ["", "", "masonry", "paved_roads"]
const BRIDGE_COST := {"wealth": 20.0, "wood": 5.0}
const WATER_FROM_RIVER := 3            # tiles within this distance of a river have water
const FIRE_CHANCE := 0.0004            # per developed tile per month, no water nearby
const FIRE_CHANCE_WATER := 0.0001
const FIRE_SPREAD := 0.25
const FIRE_SPREAD_WATER := 0.08
const FIRE_MONTHS := 2

## Buildings. size = footprint; radius = coverage; effect = what the coverage gives.
## outside = may be built outside a settlement's radius (needs a settlement within 25 tiles).
const BUILDINGS := {
	"hall": {"name": "Chief's Hall", "size": 2, "cost": {}, "center": true, "housing": 20.0, "radius": 8, "effect": "store"},
	"camp": {"name": "Camp", "size": 1, "cost": {}, "center": true, "housing": 10.0, "radius": 5, "effect": "store"},
	"well": {"name": "Well", "size": 1, "cost": {"wealth": 30.0}, "radius": 6, "effect": "water", "upkeep": 0.3},
	"storehouse": {"name": "Storehouse", "size": 1, "cost": {"wealth": 40.0, "wood": 20.0}, "radius": 8, "effect": "store", "upkeep": 0.5},
	"granary": {"name": "Granary", "size": 2, "cost": {"wealth": 100.0, "wood": 40.0}, "granary": true, "upkeep": 1.0},
	"shrine": {"name": "Shrine", "size": 1, "cost": {"wealth": 60.0, "stone": 10.0}, "radius": 8, "effect": "faith", "upkeep": 0.5},
	"watch": {"name": "Watch Post", "size": 1, "cost": {"wealth": 50.0, "wood": 20.0}, "radius": 10, "effect": "guard", "garrison": 5.0, "upkeep": 1.0},
	"elders": {"name": "Elders' Hut", "size": 1, "cost": {"wealth": 80.0, "wood": 10.0}, "learning": 2.0, "upkeep": 1.0},
}

## Placeholder block sprites for buildings without art: [footprint fill 0..1, wall height px, wall colour, roof colour].
const BLOCK_STYLE := {
	"camp": [0.6, 8, Color(0.55, 0.42, 0.28), Color(0.62, 0.5, 0.3)],
	"well": [0.35, 4, Color(0.55, 0.55, 0.55), Color(0.3, 0.45, 0.7)],
	"storehouse": [0.7, 12, Color(0.5, 0.36, 0.22), Color(0.72, 0.58, 0.3)],
	"watch": [0.4, 30, Color(0.45, 0.33, 0.2), Color(0.6, 0.25, 0.2)],
	"elders": [0.6, 10, Color(0.6, 0.52, 0.4), Color(0.45, 0.4, 0.55)],
	"manor": [0.8, 16, Color(0.82, 0.76, 0.6), Color(0.6, 0.3, 0.22)],
	"workshop": [0.7, 10, Color(0.6, 0.45, 0.3), Color(0.5, 0.35, 0.25)],
	"market": [0.8, 6, Color(0.6, 0.5, 0.35), Color(0.8, 0.3, 0.25)],
}
