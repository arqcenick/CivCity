# CivCity — Design Document (draft v0.2)

A civilization builder from the Neolithic to the High Medieval age, played on **one shared
map of a river valley**. SimCity-style zoning, but the unit of play is a small civilization:
a capital, outposts that slowly become towns, rival towns to absorb, and the roads, rivers
and walls that hold it together.

Engine: **Godot 4.7 (GDScript)**. Art: Claude-made pixel art + Gemini 3D models rendered as
pixelated isometric sprites.

All numbers are **starting values for tuning**. Formulas get tested in the headless
prototype (M0.5) before any tile code is built on them.

**v0.2 changes:**
- one shared map instead of a region layer plus separate city maps;
- settlement tiers and admin capacity;
- three ways to take over rival towns;
- an early economy of storehouses and tribute, with markets arriving later;
- fixes from the design review: the trade, control and migration formulas, transport, milestone order, and scope cuts.

---

## 1. Pillars

1. **Geography is destiny, planning is how you beat it.** Rivers, floodplains, ore, forest and
   hills decide what each spot *can* be. Where you settle and how you connect it matters more
   than any single building.
2. **Layout is the civ-level game.** One map, so the road, the bridge, the wall circuit and the
   outpost's location are civ decisions, not just city decorations.
3. **People decide, the ruler shapes.** You zone and build; people move in, take jobs, upgrade,
   migrate and revolt. You never place a citizen or a merchant.
4. **Every growth lever has a delayed cost.** Expansion strains admin, trade spreads disease,
   levies empty the fields, clearing forests floods the valley downstream.
5. **Every effect names its cause.** Each system has an overlay or a breakdown tooltip
   ("Unrest +12: no market within reach"; "Famine: road to Riverbend cut by raiders").
   If a player can't see why something happened, the system is wrong.

## 2. The map

- **One isometric tile map** of the whole valley. Default **384×384** tiles; Small = 256, Large = 512.
  Tiles are 2:1 isometric, 64×32 px.
- **Scale is abstract.** One tile ≈ one house plot, and distances are compressed. Farm tiles are far more
  productive than real fields would be (a real town of 10,000 needed over 100 km² of farmland).
- **Strategic zoom.** Zooming far out switches to a simplified render of the same map: settlement icons,
  routes, armies, borders and overlays. There is no separate region screen.
- **Map edges** carry 1–3 **off-map connections** (a road, the river mouth, a mountain pass) to distant
  markets and powers. These supply tin and luxuries, bring ideas and buyers, and can bring plague and
  invasions.
- **Map generation**: a river system with floodplains, hills, a mountain edge, forest, ore, stone,
  clay and tin deposits (tin is rare or absent, so it must be imported), plus 2–3 rival town sites
  and wild zones (forest tribes, steppe edge).

## 3. Time

- **1 tick = 1 month.** Speeds: pause / 1× = 3 s per tick / 2× = 1.5 s / 4× = 0.75 s.
- Seasons: sowing in spring, harvest in autumn, winter eats stores. Campaigns happen in summer.
- Target length: ~300 game years, about 3 h of pure sim at 1×, much longer with pauses.
  The displayed calendar is narrative: each age converts game years to calendar years at its own rate
  (Neolithic 1 game year ≈ 25 calendar years, High Medieval ≈ 1).
- **Performance budget**: at 4×, the sim step must finish within 0.75 s, spread across frames.
  Aim for under 50 ms of actual sim work per tick.

## 4. Settlements

Every settlement has a **center building** and a **control radius**. You can zone only inside the
radius. Outside it you can build only roads, walls and the few buildings allowed in the open
(extraction camps, watchtowers, bridges).

| Tier | Center | Radius | Can do |
|---|---|---|---|
| Outpost | Camp | 8 | 1–2 extraction buildings, storehouse, a few worker huts. No zoning. Fed by its parent. |
| Hamlet | Hall | 14 | housing and farmland zones, local granary, shrine |
| Village | Hall | 22 | all zones, services |
| Town | Palace or Keep | 32 | everything except landmarks |
| City | Palace or Keep (capital only, Iron+) | 45 | landmarks |

- **The capital starts as a Hamlet.** Everything else starts as an Outpost.
- **Founding**: costs 20 settlers + 100 Food + 20 Tools from the parent. The new center must be at least 30 tiles from another settlement's center.
- **Admin capacity** (the main early brake). The capital can oversee 2 settlements at the start.
  Writing adds 1, a Palace adds 2, and each **Governor's Seat** (a building in a Town) adds 2.
  An outpost costs 1 slot, a village or town costs 2. Each slot over the limit gives −10 control to every
  settlement. The UI always shows "settlements 3/2 — admin exceeded".
- **Promotion** to the next tier needs a road link to the capital (or a seat), a local granary and shrine,
  a population threshold, and a free admin slot.
- An outpost that can't feed itself lives on supply carts from its parent. If raiders cut the road, it starves.

So early outposts are resource camps (a quarry, a fishing camp, a copper mine). They grow into towns
only when admin capacity and roads can hold them.

## 5. People

Population per settlement is counted per **class**, plus **culture shares** stored as a separate map
(not a cross-product). Faith shares are a second map of the same kind (M7, §22).

### Classes (renamed per age; the names live in the data files)
| Role | Neolithic | Bronze / Iron | Medieval |
|---|---|---|---|
| Common workers | Kin | Commoners | Peasants |
| Makers and traders | — | Craftsmen / Merchants | Burghers |
| Religious | Elders (combined role) | Priesthood | Clergy |
| Warrior elite | — | Aristocracy | Nobility |

Workers promote into the makers-and-traders class when workshop or market jobs exist and that class's needs are met.
The religious class gets slots from temples. The elite class comes from land grants and conquest.

### Needs → housing upgrades
Needs are met by **coverage**. A storehouse, and later a market, distributes goods within its radius.
Stockpiles are per settlement.

| Tier | Needs |
|---|---|
| 1 Hut / cottage | Food, water |
| 2 House | + Cloth, Tools, storehouse/market coverage, shrine/temple |
| 3 Manor / townhouse | + Luxuries, protection (inside walls), prestige buildings |

Unmet needs mean no upgrade, then lower output, then emigration.

### Food ceiling on urbanization
At most `food_surplus_per_farmer` of a settlement's population can hold non-farm jobs.
The plough and rotation innovations raise that number. Advancing farming is therefore what lets cities grow,
and migration can't empty the farms.

## 6. Economy

### Goods (deliberately few)
- **Raw:** Food, Wood, Stone, Ore, Tin, Wool
- **Crafted:** Tools (Wood+Ore), Bronze (Ore+Tin; until Iron Working replaces the need), Cloth (Wool),
  Weapons (Ore or Bronze + Wood), Luxuries (Cloth + metal + off-map imports)
- Food spoils 5% per season, 2% in a granary.

### Phase 1: Storehouses and tribute (Neolithic → early Bronze)
- **No prices.** All your road-connected settlements share one pooled store.
  **Porters** move surplus to deficit along roads, limited by route capacity.
- The player sets **priorities** per settlement and per good. For example: "Copper Camp food first".
- Taxes are **tribute in kind**, and 30% of it is lost to inefficiency until *Coinage*.
- This is how early economies actually worked, and it lets players learn logistics before markets.

### Phase 2: Markets and merchants (from the *Trade* innovation, Bronze)
- Each settlement with a Market zone sets its own prices from its own stock:
  ```
  target  = consumption × (months_to_next_harvest + reserve_months)   # seasonal for food
  ratio   = target / max(stock, 0.05 × target)
  price   = base × clamp(ratio^0.7, 0.2, 8)
  ```
- **Merchants** move goods from A to B when
  `price_B × (1 − transit_loss) − price_A > haul_cost + tariff`.
  - Monthly volume = min(route capacity, market capacity at both ends, **the amount that would close half the price gap**).
    This keeps goods from bouncing back and forth.
  - Merchants only sell what is **above the reserve**. The player sets `reserve_months` per good per settlement, so the harvest can't be sold off before winter.
- Each settlement has a **merchant purse**. Exports fill it and imports drain it. A specialized exporter gets rich instead of drained.
  The state takes a trade tax.
- **Player levers:** reserve months, an export ban per good, tariffs per partner, and **requisition**
  (the state moves goods directly for armies, a grain dole, or famine relief, at a fixed haul cost).
- The **flow overlay** shows each route's volume and **names its choke**: route capacity, market capacity, price gap, reserve, or ban.

### Transport (on the real map)
Carts and boats travel on the actual roads and rivers. Speed is in tiles per day:

| Mode | Tiles/day | Capacity (loads/month) |
|---|---|---|
| Path | 20 | 20 |
| Road | 30 | 60 |
| Paved road (Iron) | 45 | 150 |
| River (down / up) | 60 / 30 | 200 (needs docks) |
| Off-road | 8 | 5 |

- `travel_days` = path cost along the network. It is used by trade, control, armies and supply.
- **Food loss in transit**: 1% per travel day overland, 0.2% by water. No loss inside a settlement's own radius.
- Carts and boats are shown as moving sprites. Their number is scaled to the volume, as decoration.

### Treasury
One currency, **Wealth**: tribute is converted to it in Phase 1, and it is paid in coin after *Coinage*.
Upkeep is charged for buildings, garrisons and roads (per tile, by tier).

## 7. Inside a settlement

### Zones (people build)
| Zone | Available | Grows into | Notes |
|---|---|---|---|
| Housing | all ages | tiers 1–3, density low/med/high | look changes per age |
| Farmland | all ages | fields, orchards, pasture (by terrain) | **fallow is automatic**; the rotation innovations shrink the fallow share |
| Workshops | all ages | potter, smith, weaver, tannery | need inputs; −desirability nearby |
| Market | Bronze+ | stalls → bazaar → merchant halls | market capacity, coverage, +desirability |

Demand bars come from jobs vs. workers, the food ceiling, unmet goods demand and trade margins.

### Buildings (ruler builds)
| Category | Progression | Effect |
|---|---|---|
| Center | Camp → Hall → Palace / Keep | tier, radius, admin, laws |
| Governor's Seat | (Town) | +2 admin capacity; settlements near it measure distance to it instead of to the capital |
| Water | Well → Cistern → Aqueduct | water coverage, health, firefighting |
| Order | Watch post → Guardhouse | crime, unrest |
| Health | Herbalist → Bathhouse → Infirmary | health, plague resistance |
| Faith | Shrine → Temple → Monastery / Cathedral | faith need, priest slots, culture, prestige |
| Learning | Elder's hut → Scribe school → Library → University | innovation multiplier |
| Storage | Storehouse → Granary | distribution coverage, spoilage, siege endurance |
| Extraction | Lumber camp, Quarry, Mine, Clay pit, Fishing camp | raw goods; allowed outside the radius |
| Military | Levy hall → Barracks → Stable / Armory | raise and train troops |
| Defense | Palisade → Mud wall → Stone wall, towers, gatehouse; Watchtower | protection, siege defense, raid warning |
| Water works | Dock → Port; Levee / Dike | river routes; flood protection |
| Trade | Trading post | market capacity; **can be built in a foreign town** (§10) |
| Landmark | one per age | required for age-up; large prestige |

### Streets and walls
- Streets are drawn like SimCity roads (path → road → paved → stone street). Zones need a street within 3 tiles.
- **Walls are drawn as tile lines.** A closed circuit marks its inside as *protected*, and gates go where streets cross.
  Tier-3 housing needs protection. Suburbs outside the walls are what raiders hit first,
  so you choose between expensive new walls and a cramped core.

### Desirability
Per tile, from:
- **+** water access, river view, markets and temples nearby, being inside walls
- **−** workshops and tanneries, pasture smell, crime, recent fire or raid, flood risk

## 8. Control and expansion limits

Per settlement, 0–100. Each term is capped so no single lever fixes everything:

```
control = clamp(
    admin_base(center tier)                       # 30..60
  − min(3 × travel_days_to_capital_or_seat, 40)
  + min(garrison_effect, 20)
  + min(culture_match, 15)
  + min(road_link_quality, 15)
  − 10 × admin_slots_over
  , 0, 100)
tax_yield = 40% + 0.6 × control%
```

- Below 30, unrest builds. Below 10 with a disloyal elite, the settlement can **secede** and become a rival town.
- The **control breakdown** tooltip lists every term.
- **Fiefs**: grant a settlement to a noble.
  - It gets a fixed control of 60, provides troops, and pays you 50% of its taxes.
  - The holder's **influence grows yearly** on a visible bar.
  - When the bar is full, the holder demands more, and refusing can lead to revolt.
  - Fiefs are a good way to hold land far from the capital, and a bad idea everywhere else.
- The tax floor and the term caps prevent the death spiral of lost tax → lost garrison → lost control.

## 9. Migration

- Each settlement and rival town has
  `attractiveness = Σ w_k × norm_k`. Each term `norm_k` is normalized to 0–1:
  jobs, food security, housing, protection, freedoms (laws), unrest, culture match.
- Monthly flow from A to B = `pop_A × 0.1% × max(0, attr_B − attr_A − distance_penalty)`.
  It is capped at 0.15% of A per month.
- The food ceiling (§5) limits moves from farms to towns.
- Every settlement has a **"why people arrive / leave"** breakdown.
- Rival towns take part in migration, so a well-run civ pulls people away from badly run rivals, and the reverse.

## 10. Rival towns and takeovers

- The valley holds **2–3 rival towns**, each an independent polity, plus wild zones that spawn raiders.
  Off-map powers are reached through the edge connections.
- **Rivals are simulated as totals** (population, stocks, army, relations, culture), with a seasonal
  utility AI that chooses between growing, trading, allying and going to war. Personalities: Aggressive, Mercantile, Pious, Expansionist.
  - Their towns are **drawn from district templates**: pre-made layouts per age and size, stamped onto the map as the rival grows.
  - Nothing simulates them tile by tile, and no auto-zoner exists anywhere in the game.
  - The tiles are still real, so a town you take keeps them, and they turn into normal zones and buildings under the full simulation.
- **Relations** (−100…100) come from trade dependency, border friction (overlapping radii), relative power,
  culture match, past wars, broken treaties and gifts.
- **Diplomatic actions**: envoy, gift, trade pact (lower tariffs), non-aggression, alliance, tribute (pay or demand), vassalize, declare war.

### Three ways to take a town
| Route | How | Cost |
|---|---|---|
| **Economic** (the main route) | Build a trading post there, grow their trade dependency on you, and buy favor with their merchants and elders. **Influence** (0–100) comes from your share of their trade + gifts to their elites + your trading post. At ≥75, with relations not hostile and low loyalty to their own ruler, they **petition to join**. | slow; your goods and roads must reach them; rivals and off-map powers can outbid you |
| **Cultural** | Temples, prestige and settlers push their culture share toward yours. At ≥60%, a faction **defects**. | slowest; works only on nearby towns |
| **Military** | Cut their supply roads, besiege, then starve them out or storm the walls. | losses; levies pull workers off your fields; afterward **occupy** (unrest), **sack** (loot, ruined town) or **vassalize** |

- Every new settlement, taken by any route, costs **admin slots**, the same as founding one.
- A town taken peacefully keeps its buildings and people intact, which is the reason to take the slow route.
- **Vassals** pay tribute and cost no admin. They rebel if you look weak.
- **The AI uses all three routes against you.** An outpost that depends on a rival's grain can be bought away.

## 11. Military

- **Armies** are units on the map. They move by `travel_days`, so roads and rivers speed them up.
- **Levies** are raised from a settlement's workers. Farm output drops in proportion, so a levy raised over the harvest costs food.
  Elite **retinues** are strong, but only as loyal as their estate.
  Professional troops are deferred (§16).
- **Supply**: armies eat Food. In your own land they draw it by requisition over roads. In enemy land they forage and strip the area.
  Winter campaigns cause attrition.
- **Battle** is auto-resolved, and you can watch it: `men × quality (age, weapons) × morale × terrain`.
  Casualties are workers lost at home.
- **Siege**: wall tier vs. siege tech. A town holds out for `food stock / consumption` months, and needs an inner well or river.
- **Raids** come from wild zones and target unprotected suburbs and outposts. Watchtowers give warning.

## 12. Innovation and ages

There is no research menu. Each innovation has prerequisites and **activity drivers**.

```
progress/month = (driver_activity / population) × learning_multiplier
               + diffusion (trade volume with polities that know it, incl. off-map)
```

- Drivers are **per capita**, so a large civ doesn't automatically out-research a small one.
- **Imported goods count as activity**: a civ with no ore can still learn Bronze Working by importing ore and tin.
- **Diffusion** is the main catch-up mechanism. Ideas travel along trade routes, so a closed civ falls behind.
- **Patronage** spends Wealth on one chosen innovation. Its cost grows with every use in the same age.
- **Age-up** needs 4 of the age's key innovations, a population threshold, and the age's landmark.

| Age | Key innovations |
|---|---|
| Neolithic | Pottery, Weaving, Irrigation, Copper Working, Sailing, Trade |
| Bronze | Bronze Working, Writing, Plough, Masonry, Horse Riding, Calendar |
| Iron / Classical | Iron Working, Coinage, Paved Roads, Aqueducts, Philosophy, Two-field Rotation |
| Early Medieval | Heavy Plough, Watermill, Stirrup, Monasticism, Three-field Rotation, Horse Collar |
| High Medieval | Windmill, Gothic Vaulting, Guilds, Universities, Bookkeeping, Trebuchet |

High Medieval is the final age. The game continues as a sandbox after its landmark.

## 13. Estates and government (M5)

- Each estate (the four classes of §5) has **influence** (from its economic base) and **loyalty** (needs, laws, privileges, events).
- When an estate has high influence and low loyalty, it makes **demands**: a charter, an exemption, land, a tithe.
  Refusing triggers its crisis: elite revolt, merchant tax strike, priestly unrest, or peasant revolt.
- **Government forms** are chosen at age-up. Only forms backed by an influential estate can be picked:
  - Chiefdom
  - Kingship (elite)
  - Theocracy (priests)
  - Oligarchic Republic (merchants)
  - Feudal Monarchy (elite + fiefs, Early Medieval)
- **Laws** play the part of SimCity's ordinances. Each has a cost and reactions from the estates. Examples:
  - corvée
  - tithe
  - conscription
  - market charter
  - curfew
  - quarantine
  - grain dole
  - guild monopoly

## 14. Living world (M6)

- **Watershed**:
  - Each river segment's flood chance scales with the deforested share of its upstream catchment.
  - Floods destroy low floodplain tiles but leave silt (+farm output).
  - **Levees** protect against floods.
  - The **flood-risk overlay** names the upstream areas that contribute.
- **Erosion**: cleared hills lose farm output.
- **Drought years**: random, across the whole valley. Granaries, reserves and off-map imports are the answer.
- **Health and disease**:
  - Health = water + sanitation + healers − density − dirty workshops.
  - Epidemics spread along trade routes in proportion to their volume. The *Quarantine* law cuts trade.
  - **Plague arrives through the off-map connections and is announced in advance**: news of it spreading appears a few seasons before it reaches you.
  - The late High Medieval great plague is the endgame test of an over-connected civ.
- **Culture drift**: culture shares shift through migration, conquest and trade contact. A mismatch with the ruling culture adds unrest until it is assimilated, which takes decades.

## 15. Planning tensions

| Decision | Upside | Delayed cost |
|---|---|---|
| Settle the floodplain | food, river transport | floods, plague |
| Settle the hill | sieges fail | small farmland, slow roads |
| Many outposts early | resources | admin limit, raids, supply lines |
| Specialize settlements | efficiency, trade profit | fragile to raids, blockades, rivals buying you out |
| Open trade | wealth, innovation diffusion, influence over rivals | disease, merchant power, dependency |
| Raise levies | cheap army | lost harvest |
| Grant fiefs | far land held cheaply | half the tax, a growing rival at home |
| Clear forests | wood, farmland | floods and erosion downstream |
| Grow past the walls | room | unprotected suburbs |
| Take a town by force | fast | ruins, unrest, enemies |

## 16. Scope

**First playable (through M4)**: three ages (Neolithic → Iron), culture without religion, levies and retinues.

**Deferred until after the first playable**: religion, traditions, scenarios and the Early and High Medieval
ages are in since M7. Still out:
- royal marriages and claims
- professional armies
- fish stocks
- soil fertility per tile
- erosion of cleared hills

## 17. Goals

- **Sandbox**: play to the end of High Medieval. Score: population, prestige, wealth, landmarks, settlements.
- **Defeat**: you lose your last settlement.
- **Scenarios** (M7): four start setups with a goal and an optional deadline (§22).

## 18. Technical architecture (Godot 4.7, GDScript)

```
res://
  data/        JSON definitions: goods, zones, buildings, innovations, ages, laws, class names, district templates
  sim/         pure simulation: RefCounted classes, no Node or scene dependencies
    world.gd (map + tick), settlement.gd, people.gd, economy.gd, transport.gd, control.gd,
    migration.gd, innovation.gd, rivals/, military.gd, ecology.gd, disease.gd
  view/        MapView (chunked TileMapLayer, iso 64x32 + y-sorted building sprites),
               strategic zoom, overlays, UI
  art/         sprites, palette, sprite sheets
  tests/       headless: godot --headless -s tests/run.gd
tools/         Blender render template, palette quantizer, balance report script
```

- **The sim is separate from the view.** The view reads sim state and listens to an event bus. Player actions are command objects.
- **Map data** is stored as one PackedArray per field (terrain, zone, building id, desirability, forest…). There are no per-tile objects.
  - Only settled tiles are simulated, staggered so each is evaluated once per quarter, keyed on `tick + tile index` (never frame time).
  - Wilderness updates yearly.
  - Settlements could later run on WorkerThreadPool with the world phase single-threaded. That's only if measurements show it's needed.
- **Determinism**: one seeded `RandomNumberGenerator` per subsystem.
- **Saves**: binary via `FileAccess.store_var`, with a save-version header.
  JSON is not used for saves, because Godot's JSON parser turns every number into a float and corrupts 64-bit RNG state.
- **Replays** need a command log plus sim versioning. They're not planned, just not ruled out.

## 19. Art pipeline

- Isometric 2:1 with 64×32 tiles. Shared ~32-color palette, light from the top-left, 1px dark outline.
- **Claude pixel art**: terrain, streets, walls, small zone props, UI and icons, generated by scripts so it can be regenerated.
- **Gemini 3D → Blender → sprite**: one locked Blender template (orthographic iso camera, fixed light, a door-height-in-pixels
  reference cube for scale). Render at 2–4× the final size, downscale nearest-neighbor, palette-quantize, add the outline pass, pack the sprite sheet.
  Scripted through the Blender MCP.
- **Art slice first**: terrain, streets, a wall set (including corners and gates) and 5 buildings must look like one style
  before the pipeline is used at scale.
  Walls need their own autotiling sprite set, which is a large hidden budget item.
- Godot import: nearest filter, no mipmaps, pixel snap.
- Budget: ~50 sprites per age, plus district templates for rivals (these reuse the same sprites).

## 20. Milestones

| # | Goal | Done when |
|---|---|---|
| M0 | Scaffold + map | Godot project, headless test runner, 384 map generator (river, floodplain, hills, deposits, rival sites), chunked iso render, camera, strategic zoom; a 512 map scrolls smoothly |
| M0.5 | Headless sim | Settlements as totals: pooled storehouse economy, seasons, food, transport by travel days, migration, control, admin capacity, drought/famine. Formula tests + a balance report. **Proves planning matters before tile work begins.** |
| Art | Art slice (parallel) | Blender template + terrain + streets + walls + 5 buildings in one style |
| M1 | The capital | Tile sim for one settlement: streets, housing/farmland/workshops, center, wells, storehouse, granary, needs, demand bars, fire, drought, **save/load** |
| M2 | Outposts | Founding, tiers, admin capacity, promotion, porters on roads, supply, raiders, palisades, watchtowers |
| M3 | Progress | Innovations, ages Neolithic → Bronze → Iron, landmarks, markets, prices and merchants, off-map trade |
| M4 | Rivals | Rival towns (templates), relations, the three takeover routes, armies, sieges, vassals → **first playable** |
| M5 | Power | Estates, laws, government forms, fiefs, secession |
| M6 | Living world | Watershed and levees, disease, culture drift |
| M7 | Content | Early and High Medieval ages, religion, traditions, full art, scenarios, balance |

## 21. Decisions and open questions

**Decided:**
- **Setting**: loosely Western Eurasian (Mediterranean → Europe). The Forum, three-field rotation and Gothic cathedrals fit as written.
- **Strategic zoom**: below a zoom threshold, the tile layers are hidden. The map is then drawn as one overview texture, one pixel per tile,
  transformed onto the isometric grid. This is cheap at any map size.

- **Slavery / bondage**: left out of the game, as a decision about tone. No law, class or captive mechanic models it.

## 22. Implementation notes (M0.5–M7)

Where the build differs from the text above, and why:
- **Data lives in `sim/defs.gd` constants**, not JSON: typed, checked at compile time, one place to tune.
- **Porters stay after markets arrive.** The state keeps moving food and inputs between its own settlements;
  merchants trade on top of that (between markets and across borders) and their profit is taxed.
- **Merchant purse is for off-map trade only**: exports to the edge links fill it, imports spend it.
  Hauling off-road to the map edge doesn't pay, so off-map trade needs roads.
- **Innovations**: every available innovation advances in parallel (floor rate + best driver, × learning),
  plus diffusion from neighbours and off-map trade. Patronage adds 35% of the cost, dearer each use.
  Rivals advance ages without building landmarks (implied).
- **Rival towns** are real tiles stamped from one template (street grid every 4 tiles, houses outward,
  markets with Trade, farmland ring, one watch post per tier). Growth stops at a per-age population cap.
- **Armies** fight only at settlements (storm if attack ≥ `STORM_RATIO` × defence × (1 + walls), else siege until
  the town's food runs out). No field battles yet; marching takes route days × 3.
- **Culture route**: your faith buildings within `CULTURE_RANGE` tiles push a rival town's culture toward yours.
- **Raids** are resolved as totals (no raider units on the map); a red marker shows where they struck.
- **Estates (M5)** are the player's only; rivals stay totals. Influence follows each estate's economic base
  (commons: fields, herds, camps, idle; makers: workshops, markets, trade tax; priests: faith and learning
  buildings; elite: garrisons, a share of workers from the Bronze Age, fiefs). Loyalty drifts 6%/month toward a
  target set by laws, government, hunger (commons), trade and needs (makers), shrines (priests), fiefs and war (elite).
- **Demands**: an estate with 25%+ influence and loyalty under 40 asks once per 2 years. It waits 12 months;
  not granting counts as refusing. Crises: peasant revolt (unrest, 3% flee), merchants' strike (no trade tax
  for a year), priestly unrest, or the elite tear away your largest non-capital settlement.
- **Government** changes only at the start of an age (the player picks in the Government panel; until then
  the old form stays). The backing estate needs 25% influence.
- **Fiefs**: a granted settlement costs no admin, holds at 60 control (70 under feudal monarchy), pays 50%
  (60%) of its taxes and keeps a garrison of 5. Its lord gains 12 influence a year; at 100 they demand
  300 wealth. Revoking angers the elite and may make the lord secede.
- **Secession**: a non-fief settlement under 10 control for 6 months breaks away as a new polity when the
  elite (or, before there is one, the commons) are below 40 loyalty.
- **Watershed (M6)**: rivers run from the top edge down, so a settlement's catchment is a box 60 rows
  upstream and 61 tiles wide. Its flood chance each April is 4% + the cleared share of the forest in that box
  (`World.cleared` remembers every forest tile cut for farmland, buildings or lumber). A flood takes one level
  from unprotected floodplain lots; flooded fields give up to +25% at the next harvest. A Levee (touching the
  river) covers floodplain within 5 tiles. Lumber camps cut a forest tile within 6 every 2 working months and
  close when none is left. Erosion of cleared hills is not modelled yet.
- **Health (M6)** = 0.3 + 0.35 × water share + 0.3 × herbalist share − crowding (above 300 people) −
  dirty workshops. Sickness is one share per settlement: it grows by 1.0 × (1.3 − health) and half the sick
  recover (and are immune for a while) each month, so it spreads below ~80% health. It travels with porters'
  and merchants' loads. Plague (×2 deaths) is announced 6–10 months ahead, from the Bronze Age on, and lands
  where goods came in from off-map last month; Quarantine keeps it out.
- **Culture drift (M6)**: 0.15%/month of each settlement's culture turns to its ruler's (half-life ~40 years);
  cross-border trade carries a little culture. A foreign culture lowers control through the existing culture term.
- **Medieval ages (M7)**: six innovations each (Early: Heavy Plough, Watermill, Stirrup, Monasticism, Three-field,
  Horse Collar; High: Windmill, Gothic Vaulting, Guilds, Universities, Bookkeeping, Trebuchet), costing 140 and 180.
  Landmarks: Forum (Iron → Early Medieval, +1 admin), Royal Castle (Early → High Medieval, garrison 25),
  Cathedral (the last; it wins The Valley and play continues). Mills cover fields (+25% each covered field).
- **Religion (M7)**: two faiths, the Old Gods and the Creed. The Creed arrives when any polity enters the
  Early Medieval. Each month every settlement drifts 0.4% to its ruler's faith and 0.4% to the Creed
  (missionaries; more with off-map loads), and faith buildings within 40 tiles push their owner's faith
  (×3 landmarks, ×2 monasteries, ×2 tithe, ×1.5 pilgrimage). Control loses up to 15 for people not of the
  ruler's faith. Relations: −15 between different faiths once the Creed has come, +10 between Creed rulers.
  Rivals adopt it at 30% followers (pious) or 45% (others); the player chooses, and the old priesthood loses
  25 loyalty. Monasteries need the Creed. Migration doesn't carry faith (shortcut).
- **Traditions (M7)**: the estates' influence stands in for the identity meters. At each age-up the player picks
  one tradition backed by an estate with 15%+ influence; rivals take the next on their personality's list.
- **Scenarios (M7)**: The Valley (Cathedral, no deadline), Bronze Chiefdom (everyone starts in the Bronze Age;
  Iron Age in 25 years), Merchant Prince (Trade known; win 2 towns by petition or defection in 30 years),
  Hard Times (droughts ×2, all rivals aggressive; 1,000 people after 20 years). Outcome is logged once and play
  continues. Score = people/10 + wealth/100 + 100 per landmark + 25 per settlement + 10 per innovation.

### Balance pass

Measured over 30 years across 384×384 seeds `1, 5, 11` with `tools/balance_report.gd` (idle player, scripted active player, rival trajectories, raid/siege/takeover/off-map probes). Constants changed or added in `sim/defs.gd`:

- **Rival pacing** (keep AI rivals credible but beatable instead of hitting Iron Age at years 13–18 with ~2,700 pop):
  - `RIVAL_START_POP`: `(160, 280)` → `(110, 170)` — smaller starting lead over the 20-pop player capital.
  - `RIVAL_HOUSING_SLACK`: `1.12` → `1.06` — steadier rival population growth (~7–9%/yr instead of ~14%/yr).
  - `RIVAL_POP_CAP`: `[420, 1100, 2100, 4000, 8000]` → `[400, 1050, 1500, 2800, 5500]` and `RIVAL_EXPANSIONIST_CAP`: `1.3` → `1.2` — caps Iron Age rivals around ~1,200–1,800 instead of ~2,750.
  - `RIVAL_FARM_SHARE`: `1.0` → `0.88` — previously 100% of rival workers farmed, leaving zero workers to staff rival markets; 0.88 keeps rivals food-secure while freeing workers for trade.
  - Minimal tweaks in `sim/rivals.gd`: starting extra-tech chance `0.4` → `0.30`; `stamp()` respects `cap` when upgrading existing housing tiles to level 2; `_guard()` uses `have >= maxi(1, s.tier)` to match one watch post per tier.
- **Innovation pacing** (target ~10–15 years per age for an active player; stop idle polities from clearing Neolithic in 5 years):
  - `INNOVATIONS` costs: Neolithic `24/30` → `45/55`, Bronze Age `40` → `75`, Iron Age `60` → `105`.
  - `DRIVER_FLOOR`: `0.3` → `0.22` — reduces passive creep so real activity drivers govern progress.
  - `DIFFUSION`: `0.3` → `0.20` and `OFFMAP_DIFFUSION`: `0.01` → `0.006` — keeps diffusion a catch-up lever rather than overwhelming activity.
  - `PATRONAGE_COST`: `80.0` → `120.0` — matches the higher point value of 35% progress on costlier innovations.
  - `AGE_MIN_POP`: `[300, 1000, 3000, 8000]` → `[350, 1000, 2800, 7000]` — slightly firmer Bronze Age threshold and smoother Iron/Medieval curve.
- **Raids** (cap repeated store wipeouts; 1–2 watch posts + palisade hold most raids; outposts require a watch post):
  - `RAID_START_TICK`: `21` → `33` (first raiding season in year 3) and `RAID_CHANCE`: `0.025` → `0.02`.
  - `RAID_STRENGTH`: `8.0` → `6.0`, `RAID_GROWTH`: `1.5` → `0.75`, `RAID_STRENGTH_CAP`: `50.0` → `30.0` — keeps late raids dangerous to undefended towns without outscaling 1-watch outposts by year 10.
  - `RAID_LOOT_CAP`: added at `0.25` (used in `sim/raids.gd`, replacing hardcoded `0.5`) — undefended towns still sting without losing half their winter grain repeatedly.
  - `MILITIA_PER_PERSON`: `0.05` → `0.04` and `GARRISON_DEFENCE`: `2.0` → `4.0` — an undefended outpost loses raids, while a single watch post holds early/mid raids and 1–2 watch posts + palisade hold capital raids reliably.
- **War and sieges** (no early steamroll in the first ~10 years; make sieges matter over instant storming):
  - `WAR_GRACE_TICKS`: added at `129` (10 full game years after start tick 9), `WAR_POWER_RATIO`: added at `1.4` (was `1.2`), `WAR_REL_MAX`: added at `-25.0` (was `-20.0`), applied in `Rivals._ai` (with quarterly chance `0.3` → `0.25` and a `not player.alive` guard).
  - `STORM_RATIO`: `1.25` → `1.8` and `SIEGE_MILITIA`: `0.15` → `0.22` — same-age storming now requires ~2.4×–5.8× defender population (was ~1.0×–2.6×), so armies must besiege fortified towns.
- **Economy, expansion and takeover routes**:
  - `TAX`: `[0.05, 0.12, 0.4]` → `[0.07, 0.13, 0.4]` — prevents early level-1 hamlets from bleeding out on starter building upkeep.
  - `FOUND_COST` tools: `10.0` → `5.0`, `FOUND_MAX_DISTANCE`: `80` → `100`, `TOOLS_PER_FARMER`: `0.01` → `0.005`, `NEEDS[1].tools`: `0.03` → `0.01` — avoids early tool exhaustion soft-locking outpost founding before hills/stone are reached on 384×384 maps; `Tiles.demand` also adds unmet `tools` stock gap so workshops open before tools run out.
  - `HAUL_COST_PER_DAY`: `0.03` → `0.025`, `OFFMAP_BUY`: `0.7` → `0.8`, `OFFMAP_SELL`: `1.4` → `1.3` — improves long path trade viability across 384×384 valleys while keeping off-road hauls unprofitable.
  - `INFLUENCE_TRADE`: `70.0` → `115.0`, `TRADEPOST_INFLUENCE`: `25.0` → `55.0`, `INFLUENCE_DRIFT`: `0.05` → `0.025`, `GIFT_INFLUENCE`: `4.0` → `6.0` — previously high rival control (90–100) capped max influence at ~48–55, making the 75 petition threshold unreachable without gift-spam; now heavy trade (~50 loads/month) + trading post reaches petition in ~5 years; light trade needs gifts on top (drift slowed from the pass's 0.04 after review, which gave ~3 years).
  - `CULTURE_PUSH`: `0.002` → `0.0045` and `CULTURE_RANGE`: `60.0` → `75.0` — brings 60% cultural defection from ~19 years down to ~8.6 years with two border shrines (~4.3 years with a shrine + landmark).
