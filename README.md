# CivCity

A civilization city-builder from the Neolithic to the High Medieval age, played on one shared
map of a river valley. Built with Godot 4.7 (GDScript).

Status: **M0** — map generator and map view. See [docs/DESIGN.md](docs/DESIGN.md) for the design.

**Play in the browser:** https://arqcenick.github.io/CivCity/

Controls: WASD / arrows / right-drag to pan, mouse wheel to zoom, R for a new map.

## Development

- Run tests: `godot --headless --path . -s tests/run.gd`
- Run with options: `godot --path . -- --seed=42 --size=512 --zoom=0.5` (also `--bench`, `--shot=out.png`)
- Deploy the web build to GitHub Pages: `powershell -File tools/deploy_web.ps1`
