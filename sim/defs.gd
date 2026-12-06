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
const FOUND_COST := {"food": 100.0, "tools": 5.0, "wealth": 100.0}
const FOUND_SETTLERS := 20.0      # people who leave the source settlement
const FOUND_MIN_SOURCE_POP := 60.0
const FOUND_MAX_DISTANCE := 100   # tiles from the source settlement
const MIN_SETTLEMENT_SPACING := 30
const BASE_ADMIN := 2
## Requirements to promote *from* each tier, beyond TIER_MIN_POP and TIER_UP_COST:
## road = a road link to the capital, buildings = must stand in the settlement,
## walls = share of housing inside walls.
const PROMOTE_NEEDS := [
	{"road": true},
	{"road": true, "buildings": ["granary", "shrine"]},
	{"road": true, "buildings": ["elders", "storehouse"], "walls": 0.5},
	{"road": true, "walls": 0.8},
	{},
]
const SETTLEMENT_NAMES := ["Ashford", "Brennig", "Caldor", "Dunmere", "Eskby", "Fennick", "Galwen", "Harrow",
	"Ivelde", "Jorvan", "Kelda", "Lindum", "Morrow", "Nethby", "Oswin", "Penmar", "Rathe", "Selby", "Tarn",
	"Ulmen", "Varrow", "Wendle", "Yarrow"]

# --- Innovations and ages ------------------------------------------------------
## driver = activity that advances it, measured per person (see Progress.activity);
## a list means the best of them counts. cost = points; a driver at its norm gives ~1 point/month.
const INNOVATIONS := {
	# Neolithic
	"pottery": {"name": "Pottery", "age": 0, "cost": 45.0, "driver": ["clay"], "desc": "Workshops make pottery from clay."},
	"weaving": {"name": "Weaving", "age": 0, "cost": 45.0, "driver": ["wool"], "desc": "Workshops weave cloth from wool."},
	"irrigation": {"name": "Irrigation", "age": 0, "cost": 55.0, "driver": ["farm"], "desc": "+20% harvests."},
	"mining": {"name": "Mining", "age": 0, "cost": 45.0, "driver": ["stone"], "desc": "Ore and tin mines."},
	"copper_working": {"name": "Copper Working", "age": 0, "cost": 55.0, "needs": ["mining"], "driver": ["ore"], "desc": "+50% tool making."},
	"sailing": {"name": "Sailing", "age": 0, "cost": 55.0, "driver": ["fish", "trade"], "desc": "Docks carry twice as much."},
	"trade": {"name": "Trade", "age": 0, "cost": 55.0, "driver": ["goods", "trade"], "desc": "Market zones, merchants and off-map trade."},
	# Bronze Age
	"bronze_working": {"name": "Bronze Working", "age": 1, "cost": 75.0, "needs": ["copper_working"], "driver": ["tin", "ore"], "desc": "Bronze, weapons and luxuries."},
	"writing": {"name": "Writing", "age": 1, "cost": 75.0, "driver": ["learning", "trade"], "desc": "+1 admin capacity."},
	"plough": {"name": "Plough", "age": 1, "cost": 75.0, "needs": ["irrigation"], "driver": ["farm"], "desc": "+30% harvests."},
	"masonry": {"name": "Masonry", "age": 1, "cost": 75.0, "driver": ["stone"], "desc": "Roads and stone walls."},
	"horse_riding": {"name": "Horse Riding", "age": 1, "cost": 75.0, "driver": ["herd"], "desc": "Faster armies (M4)."},
	"calendar": {"name": "Calendar", "age": 1, "cost": 75.0, "driver": ["learning", "farm"], "desc": "+10% harvests."},
	# Iron Age
	"iron_working": {"name": "Iron Working", "age": 2, "cost": 105.0, "needs": ["bronze_working"], "driver": ["ore"], "desc": "+50% tool making; iron weapons."},
	"coinage": {"name": "Coinage", "age": 2, "cost": 105.0, "needs": ["trade"], "driver": ["trade"], "desc": "No tribute loss on taxes; trade tax doubled."},
	"paved_roads": {"name": "Paved Roads", "age": 2, "cost": 105.0, "needs": ["masonry"], "driver": ["stone", "trade"], "desc": "Paved roads."},
	"aqueducts": {"name": "Aqueducts", "age": 2, "cost": 105.0, "needs": ["masonry"], "driver": ["learning"], "desc": "Wells water twice as far."},
	"philosophy": {"name": "Philosophy", "age": 2, "cost": 105.0, "needs": ["writing"], "driver": ["learning"], "desc": "+50% learning."},
	"two_field": {"name": "Two-field Rotation", "age": 2, "cost": 105.0, "needs": ["plough"], "driver": ["farm"], "desc": "+20% harvests."},
	# Early Medieval
	"heavy_plough": {"name": "Heavy Plough", "age": 3, "cost": 140.0, "needs": ["plough"], "driver": ["farm"], "desc": "+20% harvests."},
	"watermill": {"name": "Watermill", "age": 3, "cost": 140.0, "needs": ["masonry"], "driver": ["farm", "goods"], "desc": "Watermills on the river: +25% harvest for fields within 6 tiles."},
	"stirrup": {"name": "Stirrup", "age": 3, "cost": 140.0, "needs": ["horse_riding"], "driver": ["herd"], "desc": "+0.2 army quality."},
	"monasticism": {"name": "Monasticism", "age": 3, "cost": 140.0, "needs": ["writing"], "driver": ["learning"], "desc": "Monasteries (for followers of the Creed): faith and learning."},
	"three_field": {"name": "Three-field Rotation", "age": 3, "cost": 140.0, "needs": ["two_field"], "driver": ["farm"], "desc": "+20% harvests."},
	"horse_collar": {"name": "Horse Collar", "age": 3, "cost": 140.0, "needs": ["horse_riding"], "driver": ["herd", "farm"], "desc": "Porters and carts carry 50% more."},
	# High Medieval
	"windmill": {"name": "Windmill", "age": 4, "cost": 180.0, "needs": ["watermill"], "driver": ["farm", "goods"], "desc": "Windmills anywhere: +25% harvest for fields within 6 tiles."},
	"gothic": {"name": "Gothic Vaulting", "age": 4, "cost": 180.0, "needs": ["masonry"], "driver": ["stone", "learning"], "desc": "The Cathedral."},
	"guilds": {"name": "Guilds", "age": 4, "cost": 180.0, "needs": ["trade"], "driver": ["goods"], "desc": "+20% workshop output."},
	"universities": {"name": "Universities", "age": 4, "cost": 180.0, "needs": ["philosophy"], "driver": ["learning"], "desc": "Universities: much learning."},
	"bookkeeping": {"name": "Bookkeeping", "age": 4, "cost": 180.0, "needs": ["coinage"], "driver": ["trade"], "desc": "+1 admin capacity; trade tax +25%."},
	"trebuchet": {"name": "Trebuchet", "age": 4, "cost": 180.0, "needs": ["masonry"], "driver": ["stone", "goods"], "desc": "Enemy walls count half against your armies."},
}
## Per-person monthly activity that counts as "at norm" for each driver.
const DRIVER_NORM := {"farm": 0.25, "herd": 0.08, "clay": 0.05, "wool": 0.02, "stone": 0.04, "ore": 0.03, "tin": 0.015,
	"fish": 0.05, "goods": 0.05, "trade": 0.05, "learning": 0.01}
const DRIVER_FLOOR := 0.22        # every available innovation creeps forward a little
const DIFFUSION := 0.20           # points/month per neighbour that knows it (x2 with a trade pact)
const OFFMAP_DIFFUSION := 0.006   # points per load traded off-map, for innovations up to one age ahead
const PATRONAGE_COST := 120.0     # wealth, x (1 + uses this age)
const PATRONAGE_SHARE := 0.35     # of the innovation's cost
const AGE_KEYS := 4               # innovations of the current age needed to advance
const AGE_MIN_POP := [350, 1000, 2800, 7000]  # to leave age k
const LANDMARKS := ["stones", "temple", "forum", "castle", "cathedral"]  # built in age k to leave it (the last one wins)

# --- Markets and trade -----------------------------------------------------------
const MARKET_LOADS_PER_JOB := 8.0  # loads a market job handles per month
const PRICE_MIN := 0.2
const PRICE_MAX := 8.0
const HAUL_COST_PER_DAY := 0.025   # x base price per load per travel day
const TRADE_TAX := 0.15            # of merchant profit, to the state (x2 with Coinage)
const OFFMAP_CAP := 40.0           # loads per month per edge link
## Off-map partners: what they sell (at base x OFFMAP_SELL) and buy (anything, at base x OFFMAP_BUY).
const OFFMAP_SELL := 1.3
const OFFMAP_BUY := 0.8
const OFFMAP_GOODS := {"mountain_pass": ["ore", "tin", "wool"], "river_mouth": ["luxuries", "cloth", "pottery", "tin"],
	"road": ["tools", "bronze", "wool"]}
const OFFMAP_NAMES := {"mountain_pass": "Highland traders", "river_mouth": "Sea traders", "road": "Caravans"}

# --- Rivals and diplomacy ----------------------------------------------------------
const RIVAL_NAMES := ["Arveni", "Belcor", "Cadmen", "Durrow", "Eskari", "Folwen"]
const RIVAL_COLORS := [Color(0.85, 0.3, 0.3), Color(0.35, 0.6, 0.95), Color(0.75, 0.45, 0.9), Color(0.3, 0.8, 0.7)]
const PERSONALITIES := ["aggressive", "mercantile", "pious", "expansionist"]
const PERSONALITY_RELATION := {"aggressive": -25.0, "mercantile": 10.0, "pious": 0.0, "expansionist": -10.0}
const RIVAL_START_POP := Vector2(110, 170)
const RIVAL_HOUSING_SLACK := 1.06   # stamped housing per resident
const RIVAL_POP_CAP := [400, 1050, 1500, 2800, 5500]  # per town, by age: rivals stop stamping houses here
const RIVAL_EXPANSIONIST_CAP := 1.2
const RIVAL_FARM_SHARE := 0.88      # of workers they plan farm jobs for
const RELATION_DRIFT := 0.05        # per month toward the target
const BORDER_RANGE := 70.0          # settlements this close rub against each other
const BORDER_FRICTION := 15.0
const WAR_GRUDGE := 40.0
const GIFT_COST := 100.0
const GIFT_RELATIONS := 8.0
const GIFT_INFLUENCE := 6.0
const PACT_MIN_RELATIONS := 20.0
const TARIFF := 0.15                # x base price per load across a border without a trade pact
const TRADEPOST_INFLUENCE := 55.0
const INFLUENCE_TRADE := 115.0      # target influence at 100% of their trade being with you
const INFLUENCE_DRIFT := 0.025
const PETITION_INFLUENCE := 75.0
const CULTURE_PUSH := 0.0045        # share per month per faith building within range
const CULTURE_RANGE := 75.0
const DEFECT_SHARE := 0.6
const OCCUPATION_UNREST := 30.0     # control penalty after conquest, -1 per month
const TRIBUTE_SHARE := 0.25         # of a vassal's taxes

# --- War ----------------------------------------------------------------------
const LEVY_SHARE := 0.3             # of a settlement's workers
const MARCH_SLOWDOWN := 3.0         # armies travel at a third of cart speed
const ATTRITION := 0.02             # per month in the field
const WINTER_ATTRITION := 0.06      # Nov..Feb
const HUNGER_ATTRITION := 0.15
const STORM_RATIO := 1.8            # attack must beat defence x (1 + walls) x this to storm
const SIEGE_MILITIA := 0.22         # of pop fights when besieged
const WAR_MIN_MONTHS := 12          # before the AI considers peace while not losing
const WAR_GRACE_TICKS := 129        # first 10 years before AI declares war on the player
const WAR_POWER_RATIO := 1.4        # AI needs this power advantage to declare war
const WAR_REL_MAX := -25.0          # AI relations threshold for declaring war

# --- Estates, laws and government (M5) ----------------------------------------------
const ESTATES := ["commons", "makers", "priests", "elite"]
## Names by age (Neolithic .. High Medieval).
const ESTATE_NAMES := {
	"commons": ["Kin", "Commoners", "Commoners", "Peasants", "Peasants"],
	"makers": ["Makers", "Craftsmen", "Merchants", "Burghers", "Burghers"],
	"priests": ["Elders", "Priesthood", "Priesthood", "Clergy", "Clergy"],
	"elite": ["Chieftains", "Aristocracy", "Aristocracy", "Nobility", "Nobility"],
}
const LOYALTY_DRIFT := 0.06          # per month toward the target
const DEMAND_INFLUENCE := 25.0       # an estate this influential...
const DEMAND_LOYALTY := 40.0         # ...and this unhappy makes demands
const DEMAND_COOLDOWN := 24          # months between demands of one estate
const DEMAND_MONTHS := 12            # unanswered demands count as refused
const CRISIS_MONTHS := 12
const GRANT_LOYALTY := 25.0
const SECEDE_CONTROL := 10.0
const SECEDE_MONTHS := 6
## What each estate asks for when unhappy: a law to enact or a payment.
const DEMANDS := {
	"commons": {"law": "grain_dole", "text": "a grain dole"},
	"makers": {"law": "market_charter", "alt_wealth": 250.0, "text": "a market charter"},
	"priests": {"law": "tithe", "text": "a tithe"},
	"elite": {"wealth": 300.0, "text": "gifts of land and silver (300 wealth)"},
}
const CRISES := {
	"commons": "Peasant revolt: unrest everywhere, people flee.",
	"makers": "Merchants' tax strike: taxes and trade tax fall for a year.",
	"priests": "Priestly unrest: control falls for a year.",
	"elite": "The elite revolt: a town breaks away.",
}

## Laws: reactions = loyalty change per estate while the law stands. Effects are in the code
## that checks Polity.has_law(id).
const LAWS := {
	"corvee": {"name": "Corvée", "desc": "Labour duty: roads and walls cost half the wealth.", "reactions": {"commons": -12.0, "elite": 5.0}},
	"tithe": {"name": "Tithe", "desc": "A tenth of taxes to the temples: culture spreads twice as fast.", "reactions": {"priests": 15.0, "commons": -5.0, "makers": -5.0}},
	"conscription": {"name": "Conscription", "desc": "Levies take 45% of workers instead of 30%.", "reactions": {"commons": -10.0, "elite": 8.0}},
	"market_charter": {"name": "Market Charter", "desc": "Trade tax +50%.", "requires": "trade", "reactions": {"makers": 15.0, "elite": -5.0}},
	"curfew": {"name": "Curfew", "desc": "Half the fires, +5 control. Costs 1 wealth/month per settlement.", "reactions": {"commons": -5.0, "makers": -8.0}},
	"quarantine": {"name": "Quarantine", "desc": "No off-map or cross-border trade.", "reactions": {"makers": -15.0, "priests": 5.0}},
	"grain_dole": {"name": "Grain Dole", "desc": "Food handed out: +0.1 food per person per month, +5 control.", "reactions": {"commons": 15.0, "elite": -5.0}},
	"guild_monopoly": {"name": "Guild Monopoly", "desc": "Workshops make 15% more.", "min_age": 2, "reactions": {"makers": 10.0, "commons": -5.0}},
}
## Governments: backed_by = an estate that must hold this much influence to choose it.
const GOVERNMENTS := {
	"chiefdom": {"name": "Chiefdom", "desc": "Rule by the eldest kin. No bonuses.", "backed_by": "", "reactions": {}},
	"kingship": {"name": "Kingship", "desc": "+1 admin capacity, levies +0.1 quality.", "backed_by": "elite", "reactions": {"elite": 10.0, "makers": -5.0}},
	"theocracy": {"name": "Theocracy", "desc": "+25% learning, culture spreads faster.", "backed_by": "priests", "reactions": {"priests": 15.0, "makers": -5.0}},
	"republic": {"name": "Oligarchic Republic", "desc": "Trade tax +50%, -5 control.", "backed_by": "makers", "reactions": {"makers": 15.0, "elite": -10.0}},
	"feudal": {"name": "Feudal Monarchy", "desc": "Fiefs hold at 70 control and pay 60% of taxes.", "backed_by": "elite", "min_age": 3, "reactions": {"elite": 15.0, "commons": -5.0}},
}
const GOV_BACKING := 25.0

const TRADITION_BACKING := 15.0      # an estate this influential backs its traditions
## Traditions: one is chosen at each new age (the player from estates with enough influence,
## rivals by personality). Effects are in the code that checks Polity.traditions.
const TRADITIONS := {
	"harvest_festivals": {"name": "Harvest Festivals", "estate": "commons", "desc": "+10% harvests."},
	"hardy_folk": {"name": "Hardy Folk", "estate": "commons", "desc": "Half the deaths from famine and sickness."},
	"master_crafts": {"name": "Master Craftsmen", "estate": "makers", "desc": "+15% workshop output."},
	"far_traders": {"name": "Far Traders", "estate": "makers", "desc": "Trade tax +25%."},
	"pilgrimage": {"name": "Pilgrimage", "estate": "priests", "desc": "Faith buildings spread your culture and faith 50% faster."},
	"scriptoria": {"name": "Scriptoria", "estate": "priests", "desc": "+25% learning."},
	"warrior_code": {"name": "Warrior Code", "estate": "elite", "desc": "+0.15 army quality."},
	"stone_keeps": {"name": "Stone Keeps", "estate": "elite", "desc": "Walls defend 25% better."},
}
const PERSONALITY_TRADITIONS := {
	"aggressive": ["warrior_code", "stone_keeps", "hardy_folk", "harvest_festivals"],
	"mercantile": ["far_traders", "master_crafts", "harvest_festivals", "scriptoria"],
	"pious": ["pilgrimage", "scriptoria", "harvest_festivals", "stone_keeps"],
	"expansionist": ["harvest_festivals", "hardy_folk", "warrior_code", "master_crafts"],
}

# --- Religion (M7) ----------------------------------------------------------------
const RELIGIONS := {"old": "the Old Gods", "creed": "the Creed"}
const CREED_AGE := 3                # the Creed reaches the valley when anyone enters this age
const CREED_TRICKLE := 0.004        # share per month: wandering missionaries, everywhere
const CREED_PER_LOAD := 0.0004      # share per off-map load per month (missionaries travel with traders)
const CREED_SEED_MAX := 0.02
const FAITH_PUSH := 0.003           # share per month per faith building within FAITH_RANGE (x3 landmarks, x2 monasteries)
const FAITH_RANGE := 40.0
const FAITH_ASSIMILATION := 0.004   # per month toward the ruler's faith
const CONTROL_FAITH := 15.0         # control lost when nobody follows the ruler's faith
const RELIGION_FRICTION := 15.0     # relations between polities of different faiths, once the Creed has come
const RELIGION_KINSHIP := 10.0      # between polities that both follow the Creed
const CONVERT_SHARE := {"pious": 0.3, "": 0.45}  # rivals adopt the Creed when this share of their people follow it
const CONVERT_PRIESTS := 25.0       # loyalty the old priesthood loses when you convert

# --- Scenarios (M7) -----------------------------------------------------------------
## goal: cathedral | age (reach `age`) | peaceful (win `count` towns by petition or defection) | pop (have `pop` people at the deadline).
## years = deadline (0 = none).
const SCENARIOS := {
	"valley": {"name": "The Valley", "goal": "cathedral", "years": 0,
		"desc": "The full game, from a Neolithic hamlet to the High Medieval. Goal: build the Cathedral."},
	"bronze": {"name": "Bronze Chiefdom", "goal": "age", "age": 2, "years": 25, "start_age": 1,
		"desc": "Start in the Bronze Age (rivals too) with a full treasury. Goal: reach the Iron Age within 25 years."},
	"merchant": {"name": "Merchant Prince", "goal": "peaceful", "count": 2, "years": 30, "start_known": ["trade", "pottery", "weaving"],
		"desc": "Start knowing Trade, Pottery and Weaving. Goal: win two rival towns without war (petitions or defections) within 30 years."},
	"hard": {"name": "Hard Times", "goal": "pop", "pop": 1000, "years": 20, "drought": 2.0, "rivals": "aggressive",
		"desc": "Droughts twice as often and every rival is aggressive. Goal: 1,000 people after 20 years."},
}

# --- Fiefs ----------------------------------------------------------------------
const FIEF_CONTROL := 60.0
const FIEF_TAX := 0.5                # share of a fief's taxes you receive
const FIEF_GARRISON := 5.0
const FIEF_INFLUENCE_PER_YEAR := 12.0
const FIEF_PAYOFF := 300.0           # wealth to settle a full fief's demands
const FIEF_PAYOFF_RESET := 30.0

# --- Raids ------------------------------------------------------------------
const RAID_MONTHS := [3, 4, 5, 6, 7, 8]   # Apr..Sep
const RAID_START_TICK := 33               # first raiding season: year 3
const RAID_CHANCE := 0.02                 # per settlement per raid month, before modifiers
const RAID_STRENGTH := 6.0                # + RAID_GROWTH per year
const RAID_GROWTH := 0.75
const RAID_STRENGTH_CAP := 30.0
const RAID_LOOT_CAP := 0.25               # max share of stores taken by a raid
const MILITIA_PER_PERSON := 0.04
const WALL_DEFENCE := 30.0                # at protection 1.0
const GARRISON_DEFENCE := 4.0             # per garrison point
const WALL_COST := [{}, {"wealth": 2.0, "wood": 3.0}, {"wealth": 6.0, "stone": 4.0}]
const WALL_NAMES := ["", "Palisade", "Stone wall"]
const WALL_REQUIRES := ["", "", "masonry"]

# --- People -----------------------------------------------------------------
const WORK_SHARE := 0.5           # share of population that works
const FOOD_PER_PERSON := 1.0      # food per person per month
const HOUSING_PER_LEVEL := [6.0, 12.0, 20.0]  # residents per housing tile, levels 1..3
const TAX := [0.07, 0.13, 0.4]    # wealth per resident per month, by housing level
const TRIBUTE_LOSS := 0.3         # share of tax lost before Coinage
const BIRTH_RATE := 0.002         # per month
const SETTLER_INFLOW := 0.1       # share of free housing filled per month at attractiveness 1
const FAMINE_LOSS := 0.1          # share of the unfed who die or flee per month (the rest ration and forage)
const MIGRATION_RATE := 0.001
const MIGRATION_CAP := 0.0015

# Goods needed per resident per month at housing levels 2 and 3 (level 1 needs food + water only).
const NEEDS := [{}, {"pottery": 0.05, "cloth": 0.05, "tools": 0.01}, {"luxuries": 0.05}]

# --- Goods ------------------------------------------------------------------
const GOODS := ["food", "wood", "stone", "clay", "ore", "tin", "wool",
	"pottery", "cloth", "tools", "bronze", "weapons", "luxuries"]
const BASE_PRICE := {"food": 1.0, "wood": 1.0, "stone": 1.5, "clay": 0.8, "ore": 2.0, "tin": 4.0, "wool": 1.5,
	"pottery": 2.5, "cloth": 3.0, "tools": 4.0, "bronze": 6.0, "weapons": 8.0, "luxuries": 12.0}

const FARM_YIELD := 2.2           # food per farmer per month worked, delivered at harvest
const PASTURE_FOOD := 1.6         # food per herder per month
const PASTURE_WOOL := 0.3
const TOOLS_PER_FARMER := 0.005   # tools used per farmer per month for the tools bonus
const TOOLS_FARM_BONUS := 1.2
const SPOIL := 0.05               # food lost per season
const SPOIL_GRANARY := 0.02
const RESERVE_MONTHS := 3         # food kept back beyond what is needed until the next harvest
const DROUGHT_CHANCE := 0.08
const DROUGHT_YIELD := 0.6

# --- Watershed (M6) -----------------------------------------------------------
const FLOOD_MONTH := 3                # April: spring floods
const FLOOD_BASE := 0.04              # chance per spring with the catchment untouched
const FLOOD_DEFOREST := 1.0           # + this x the cleared share of the upstream forest
const CATCHMENT_UP := 60              # rows upstream (north) of a settlement that drain to it
const CATCHMENT_HALF_WIDTH := 30
const MILL_BONUS := 0.25              # extra harvest on fields covered by a water- or windmill
const SILT_BONUS := 0.25              # next harvest +25% at 100% of the fields flooded
const LUMBER_CUT_MONTHS := 2          # a working lumber camp clears a forest tile this often
const LUMBER_RANGE := 6               # ...within this many tiles; none left -> it closes

# --- Health and disease (M6) ------------------------------------------------------
const OUTBREAK_CHANCE := 0.004        # per month, x (1.2 - health) x size
const OUTBREAK_MIN_POP := 150.0
const OUTBREAK_SEED := 0.02           # share sick when it starts
const INFECTION := 1.0                # growth x (1.3 - health); above RECOVERY it spreads
const RECOVERY := 0.5                 # share of the sick recovering (and immune) per month
const SICK_DEATHS := 0.06             # of the sick per month, x virulence
const IMMUNITY_LOSS := 0.01           # per month
const SPREAD_PER_LOAD := 0.002        # sick share carried per load moved from a sick town
const PLAGUE_CHANCE := [0.0, 0.03, 0.05, 0.08, 0.15]  # per year, by the most advanced age in the valley
const PLAGUE_WARNING := Vector2i(6, 10)  # months between the news and its arrival
const PLAGUE_VIRULENCE := 2.0
const PLAGUE_SEED_PER_LOAD := 0.002
const PLAGUE_SEED_MAX := 0.05

# --- Culture drift (M6) --------------------------------------------------------
const ASSIMILATION := 0.0015          # per month toward the ruler's culture (decades)
const TRADE_CONTACT := 0.00002        # culture carried per load across a border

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
	"camp": {"name": "Camp", "size": 1, "cost": {}, "center": true, "housing": 20.0, "radius": 5, "effect": "store"},
	"well": {"name": "Well", "size": 1, "cost": {"wealth": 30.0}, "radius": 6, "effect": "water", "upkeep": 0.3},
	"storehouse": {"name": "Storehouse", "size": 1, "cost": {"wealth": 40.0, "wood": 20.0}, "radius": 8, "effect": "store", "upkeep": 0.5},
	"granary": {"name": "Granary", "size": 2, "cost": {"wealth": 100.0, "wood": 40.0}, "granary": true, "upkeep": 1.0},
	"shrine": {"name": "Shrine", "size": 1, "cost": {"wealth": 60.0, "stone": 10.0}, "radius": 8, "effect": "faith", "upkeep": 0.5},
	"watch": {"name": "Watch Post", "size": 1, "cost": {"wealth": 50.0, "wood": 20.0}, "radius": 10, "effect": "guard", "garrison": 5.0, "upkeep": 1.0},
	"elders": {"name": "Elders' Hut", "size": 1, "cost": {"wealth": 80.0, "wood": 10.0}, "learning": 2.0, "upkeep": 1.0},
	"seat": {"name": "Governor's House", "short": "Governor", "size": 2, "cost": {"wealth": 250.0, "wood": 60.0, "stone": 40.0}, "upkeep": 3.0,
		"min_tier": 2, "not_capital": true, "one_per_settlement": true,
		"desc": "+2 admin capacity; the settlement becomes a control hub for its neighbours."},
	"dock": {"name": "Dock", "size": 1, "cost": {"wealth": 60.0, "wood": 30.0}, "site": "river", "upkeep": 0.5,
		"desc": "Goods travel by river between settlements that both have a dock."},
	"herbalist": {"name": "Herbalist", "size": 1, "cost": {"wealth": 50.0, "wood": 10.0}, "radius": 8, "effect": "health", "upkeep": 0.5,
		"desc": "Healers: better health for homes nearby, so sickness spreads less."},
	"levee": {"name": "Levee", "size": 1, "cost": {"wealth": 40.0, "wood": 20.0}, "radius": 5, "effect": "levee", "site": "river", "upkeep": 0.2,
		"desc": "Must touch the river. Protects floodplain lots within 5 tiles from spring floods (and from their silt)."},
	"monastery": {"name": "Monastery", "size": 2, "cost": {"wealth": 300.0, "wood": 40.0, "stone": 60.0}, "radius": 12, "effect": "faith",
		"learning": 4.0, "upkeep": 1.5, "requires": "monasticism", "religion": "creed",
		"desc": "Monks of the Creed: faith and learning. Needs the Creed as your faith."},
	"watermill": {"name": "Watermill", "size": 1, "cost": {"wealth": 150.0, "wood": 40.0, "stone": 20.0}, "radius": 6, "effect": "mill",
		"site": "river", "upkeep": 1.0, "requires": "watermill", "desc": "Must touch the river. Fields within 6 tiles yield 25% more."},
	"windmill": {"name": "Windmill", "size": 1, "cost": {"wealth": 180.0, "wood": 60.0}, "radius": 6, "effect": "mill",
		"upkeep": 1.0, "requires": "windmill", "desc": "Fields within 6 tiles yield 25% more."},
	"university": {"name": "University", "size": 2, "cost": {"wealth": 1200.0, "stone": 200.0}, "learning": 12.0, "upkeep": 6.0,
		"requires": "universities", "min_tier": 3, "desc": "Scholars: much learning. Needs a Town."},
	# Landmarks: one per polity; the age's landmark is needed to advance (Defs.LANDMARKS).
	"stones": {"name": "Standing Stones", "short": "Stones", "size": 3, "cost": {"wealth": 300.0, "stone": 120.0}, "radius": 14, "effect": "faith",
		"upkeep": 1.0, "unique": true, "group": "Landmarks", "desc": "Neolithic landmark: needed to enter the Bronze Age."},
	"temple": {"name": "Great Temple", "size": 3, "cost": {"wealth": 800.0, "stone": 300.0, "bronze": 40.0}, "radius": 18,
		"effect": "faith", "learning": 3.0, "upkeep": 3.0, "unique": true, "min_age": 1, "group": "Landmarks",
		"desc": "Bronze Age landmark: needed to enter the Iron Age."},
	"forum": {"name": "Forum", "size": 3, "cost": {"wealth": 1500.0, "stone": 400.0, "tools": 40.0}, "radius": 20, "effect": "store",
		"learning": 4.0, "upkeep": 4.0, "unique": true, "min_age": 2, "group": "Landmarks",
		"desc": "Iron Age landmark: needed to enter the Early Medieval age. +1 admin capacity."},
	"castle": {"name": "Royal Castle", "short": "Castle", "size": 3, "cost": {"wealth": 2500.0, "stone": 600.0, "tools": 60.0}, "radius": 22,
		"effect": "guard", "garrison": 25.0, "upkeep": 6.0, "unique": true, "min_age": 3, "group": "Landmarks",
		"desc": "Early Medieval landmark: needed to enter the High Medieval age. A strong garrison."},
	"cathedral": {"name": "Cathedral", "size": 3, "cost": {"wealth": 5000.0, "stone": 1000.0, "tools": 100.0}, "radius": 26, "effect": "faith",
		"learning": 6.0, "upkeep": 8.0, "unique": true, "min_age": 4, "requires": "gothic", "group": "Landmarks",
		"desc": "High Medieval landmark, the crowning work: completing it wins The Valley (play continues)."},
	# Extraction camps: outside = may stand beyond the settlement radius (within 25 tiles); housing = worker huts.
	"tradepost": {"name": "Trading Post", "short": "Trade post", "size": 1, "cost": {"wealth": 200.0, "wood": 40.0}, "upkeep": 1.0,
		"foreign": true, "requires": "trade", "group": "Diplomacy",
		"desc": "Built inside a rival town: +55 base influence there (the economic takeover route)."},
	"lumber": {"name": "Lumber Camp", "short": "Lumber", "size": 1, "cost": {"wealth": 30.0}, "outside": true, "site": "forest",
		"extract": "wood", "jobs": 10.0, "housing": 10.0, "upkeep": 0.3, "group": "Camps"},
	"quarry": {"name": "Quarry", "size": 1, "cost": {"wealth": 50.0, "wood": 10.0}, "outside": true, "site": "stone", "on_mountain": true,
		"extract": "stone", "jobs": 10.0, "housing": 10.0, "upkeep": 0.5, "group": "Camps"},
	"claypit": {"name": "Clay Pit", "size": 1, "cost": {"wealth": 30.0}, "outside": true, "site": "clay",
		"extract": "clay", "jobs": 10.0, "housing": 10.0, "upkeep": 0.3, "group": "Camps"},
	"mine": {"name": "Ore Mine", "size": 1, "cost": {"wealth": 80.0, "wood": 20.0}, "outside": true, "site": "ore", "on_mountain": true,
		"extract": "ore", "jobs": 10.0, "housing": 10.0, "upkeep": 0.8, "requires": "mining", "group": "Camps"},
	"tinmine": {"name": "Tin Mine", "size": 1, "cost": {"wealth": 80.0, "wood": 20.0}, "outside": true, "site": "tin", "on_mountain": true,
		"extract": "tin", "jobs": 10.0, "housing": 10.0, "upkeep": 0.8, "requires": "mining", "group": "Camps"},
	"fishery": {"name": "Fishery", "size": 1, "cost": {"wealth": 30.0, "wood": 10.0}, "outside": true, "site": "river",
		"extract": "food", "jobs": 10.0, "housing": 10.0, "upkeep": 0.3, "group": "Camps"},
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
	"seat": [0.75, 18, Color(0.75, 0.7, 0.6), Color(0.35, 0.3, 0.55)],
	"dock": [0.8, 3, Color(0.45, 0.32, 0.2), Color(0.5, 0.38, 0.24)],
	"herbalist": [0.55, 8, Color(0.62, 0.56, 0.45), Color(0.35, 0.6, 0.35)],
	"levee": [0.9, 2, Color(0.5, 0.42, 0.3), Color(0.42, 0.52, 0.3)],
	"lumber": [0.5, 8, Color(0.45, 0.32, 0.2), Color(0.3, 0.5, 0.25)],
	"quarry": [0.6, 5, Color(0.6, 0.6, 0.58), Color(0.7, 0.7, 0.68)],
	"claypit": [0.6, 3, Color(0.6, 0.45, 0.3), Color(0.72, 0.5, 0.35)],
	"mine": [0.5, 9, Color(0.35, 0.3, 0.28), Color(0.25, 0.22, 0.2)],
	"tinmine": [0.5, 9, Color(0.35, 0.3, 0.28), Color(0.6, 0.62, 0.7)],
	"fishery": [0.5, 6, Color(0.5, 0.4, 0.28), Color(0.35, 0.55, 0.7)],
	"monastery": [0.8, 14, Color(0.78, 0.72, 0.6), Color(0.55, 0.3, 0.25)],
	"watermill": [0.6, 12, Color(0.55, 0.45, 0.32), Color(0.4, 0.5, 0.65)],
	"windmill": [0.4, 28, Color(0.82, 0.78, 0.66), Color(0.55, 0.35, 0.25)],
	"university": [0.85, 18, Color(0.8, 0.74, 0.62), Color(0.35, 0.35, 0.6)],
	"forum": [0.9, 14, Color(0.9, 0.88, 0.8), Color(0.75, 0.4, 0.3)],
	"castle": [0.9, 30, Color(0.6, 0.58, 0.54), Color(0.45, 0.42, 0.4)],
	"cathedral": [0.85, 40, Color(0.85, 0.82, 0.72), Color(0.4, 0.42, 0.5)],
	"stones": [0.5, 22, Color(0.6, 0.6, 0.58), Color(0.5, 0.5, 0.48)],
	"temple": [0.85, 26, Color(0.85, 0.8, 0.65), Color(0.75, 0.45, 0.25)],
	"tradepost": [0.6, 10, Color(0.6, 0.5, 0.35), Color(0.95, 0.8, 0.3)],
	"wall": [0.9, 9, Color(0.45, 0.33, 0.2), Color(0.55, 0.42, 0.25)],
	"wall2": [0.95, 12, Color(0.62, 0.6, 0.56), Color(0.7, 0.68, 0.64)],
}
