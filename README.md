# CivCity

A civilization city-builder from the Neolithic to the High Medieval age, played on one shared
map of a river valley. Built with Godot 4.7 (GDScript).

Status: **M7**: a zoned capital, outposts and camps, five ages (Neolithic → High Medieval) with their
landmarks, markets and off-map trade, three rival towns, diplomacy and war, estates, laws, government forms,
fiefs and secession, a living valley (floods, levees, sickness, plague, culture drift), and now religion
(the Creed), traditions and four scenarios. New buildings still use placeholder blocks.
See [docs/DESIGN.md](docs/DESIGN.md) for the design.

**Play in the browser:** https://arqcenick.github.io/CivCity/ (if you see an old build, hard-refresh with Ctrl+Shift+R)

## How to play

- **Roads and zones**: lay a *Path* (drag), then drag *Housing* and *Farmland* beside it; lots develop
  within 3 tiles of a road. Hover a tile to see why it isn't growing.
- **Services**: wells, storehouses and shrines let huts become houses (with pottery, cloth and tools).
- **Food**: harvest is in September. Porters move food and goods between your settlements over roads.
- **Outposts**: *Outpost* founds a new settlement (20 settlers, admin capacity, 30+ tiles from others).
  Put *Camps* (lumber, quarry, clay, mines, fishery) on resources; promote outposts from their panel.
- **Raids** come in spring and summer: watch posts, palisades (drag a closed ring) and people defend.
- **Progress** (I): innovations come from what your people do. Build the age's landmark to advance.
- **Diplomacy** (P): gifts, trade pacts, war. Take rival towns by trade (Trading Post, influence → petition),
  by culture (shrines nearby → they defect) or by war (levies storm or besiege; then occupy, sack or vassalize).
- **Government** (G): four estates gain influence from their trades and lose loyalty to hunger, bad laws
  and neglect. Grant or refuse their demands, enact laws, pick a government form at each new age, and grant
  far settlements as fiefs (no admin cost, half the taxes). Neglected towns can break away.
- **Living valley**: cutting forest upstream makes spring floods likelier (overlay *flood*: brown = cleared,
  blue = floodplain at risk, green = behind a levee). Wells and herbalists keep sickness down; plague news
  gives you months to enact Quarantine before it arrives with off-map traders.
- **Scenarios**: *New map* offers The Valley (build the Cathedral), Bronze Chiefdom, Merchant Prince and
  Hard Times. The goal, deadline and score are at the top of the Progress panel (I).
- **Medieval ages**: the Forum leads to the Early Medieval, the Royal Castle to the High Medieval, and the
  Cathedral crowns the game. Watermills (on the river) and windmills raise nearby harvests; universities
  and monasteries bring learning.
- **Faith**: with the Early Medieval, missionaries of the Creed reach the valley. Adopt it in the
  Government panel when enough of your people follow it: towns lose control for people not of your faith,
  rivals of the same faith grow friendlier, and only Creed rulers build monasteries.
- **Traditions**: at each new age pick one tradition backed by an estate with 15%+ influence
  (harvest festivals, master craftsmen, pilgrimage, warrior code...).

Controls: WASD / arrows / right-drag to pan, wheel to zoom, Space pause, 1–3 speed, O overlays,
I progress, P diplomacy, G government, F5 save, F9 load, Esc select tool.

## Development

- Run tests: `godot --headless --path . -s tests/run.gd`
- Balance report: `godot --headless --path . -s tools/balance_report.gd -- --years=10`
- Run with options: `godot --path . -- --seed=42 --size=512 --scenario=bronze --zoom=0.5 --demo --ticks=120 --cmd=diplomacy --at=rival`
  (also `--bench`, `--shot=out.png`)
- Deploy the web build to GitHub Pages: `powershell -File tools/deploy_web.ps1`
