class_name Defs
extends RefCounted
## Game data tables. All numbers are starting values for tuning (see docs/DESIGN.md).

# --- Time -------------------------------------------------------------------
const HARVEST_MONTH := 8  # September (months are 0-based)
const MONTH_NAMES := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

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
