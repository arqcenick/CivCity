# Art

Building sprites are rendered from 3D models by Blender (design doc §19).

## Re-render

```powershell
tools\render_sprites.ps1          # all buildings -> art/buildings/*.png, plus art/preview.png
```

Blender is found via `$env:BLENDER`, then `blender` on PATH, then the newest install under
Program Files / Steam. One sprite by hand:

```powershell
blender -b --python-exit-code 1 -P tools/blender/render_sprite.py -- placeholder:hut art/buildings/hut.png 1
blender -b --python-exit-code 1 -P tools/blender/render_sprite.py -- art/models/hall.glb art/buildings/hall.png 2
```

## Sprite contract (the game code relies on this)

- 2:1 isometric; one tile is a 64x32 px diamond; a building covers N x N tiles.
- `art/buildings/<id>.png`: RGBA, transparent background, width exactly `64*N`, height cropped to content.
- The footprint diamond's bottom vertex is at the bottom-centre (`x = width/2`, `y = height-1`; the bottom row is
  4 px wide, x = width/2-2 .. width/2+1) and its widest rows (`y = height-1-16N` and the row above) span the full width.
  Row widths are 4, 8, ... 64N ... 8, 4 px, the usual pixel-art tile diamond.
- Nothing is drawn outside the diamond below its widest row, so tiles in front are never covered.
- Every pixel is a colour from `palette.gpl` (32 colours, `palette.png` shows them); 1 px `outline` colour on the
  silhouette edge. Light comes from the screen's top-left: tops lightest, left walls mid, right walls darkest.
- Current sizes: hut, house 64x51; shrine 64x44; herbalist 64x46; levee 64x37; watermill 64x52; windmill 64x69;
  granary 128x97; hall, monastery 128x93; university 128x97; forum 192x120; castle 192x132; cathedral 192x159.
- Godot import: Nearest filter, no mipmaps.

## How a sprite is made (`tools/blender/render_sprite.py`)

1 Blender unit = 1 tile. Orthographic camera at rotation (60°, 0, 45°), which gives an exact 2:1 ground diamond;
`ortho_scale = N*sqrt(2)` makes the footprint 64N px wide. A sun casts hard shadows; every material is turned into
3-band toon shading (lit/mid/shadow brightness matches the `_1/_2/_3` ramps in the palette). It renders at 4x,
snaps each pixel to the palette, then downsizes by majority vote per 4x4 block. Majority vote looked cleaner than
nearest-neighbour picking of one sample: thin parts don't come and go with sub-pixel phase.
Then the lot is snapped to the exact diamond, the outline is drawn, and the top is cropped.
An earth "lot" slab is always added under the model; it catches the building's shadow.

## Dropping in a Gemini model

Save it as `art/models/<id>.glb` and run `tools\render_sprites.ps1`; that id then uses the .glb instead of its
placeholder. The model is scaled uniformly so its x/y bounding box fits the footprint (minus a small inset),
centred, and stood on the lot. Its Principled base colour (value or texture) is kept and toon-shaded, then
palette-snapped. Model conventions: +Z up, doors facing -Y (that wall shows on the screen's left, in light).
Footprints live in `tools/render_sprites.ps1` (`$buildings`). New ids go there too.

Placeholders (`tools/blender/placeholder_models.py`): procedural boxes, cylinders and tiered thatch roofs.
Each material name is a palette ramp, e.g. `mat("thatch")` takes the base colour from `thatch_1`.
