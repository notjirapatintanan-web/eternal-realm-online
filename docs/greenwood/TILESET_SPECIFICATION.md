# Tileset Specification — Greenwood ground

Atlas: `assets/environments/greenwood_village/tilesets/greenwood_ground_atlas.png` — 8 columns of 160 × 160 px cells,
tile anchor (80, 56) inside the cell. Runtime iso cell: **128 × 64 px (2:1)**, `screen_x=(x−y)·64`, `screen_y=(x+y)·32`.
Drawn by `client/world/ground_layer.gd` back-to-front at z −10, one draw per cell from `ground_rules.json` (seed 4801).

## What the sheet contains (62 tiles)
grass 15 · cobblestone 14 · dirt 11 · rock/cliff 9 · riverbank 6 · plaza 3 · water 2 · waterfall 2.

## How tiles were cut
The top face of each tile was measured (first row reaching 97 % of the maximum width). The source tiles are
**1.5–1.8 : 1 diamonds, not 2 : 1**. Following 06 §06 ("ห้ามบีบยืดภาพเพียงเพื่อให้ตรงตัวเลข") they were scaled
**uniformly** to ~133 px wide, never squashed; as a result neighbouring tiles overlap vertically a little.
8 tiles whose shape is far from a diamond (cobble T, curve 02, cliffs 03/06/08/09, riverbank 03, water rocks 02) are
**Needs Alignment** and are not used.

## Map → tile rules (`maps/greenwood_village/ground_rules.json`)
| Layout symbol | Tiles |
|---|---|
| `g` grass | grass_01–05 + flowers / stones variants (weighted random) |
| `c` cobblestone | cobble_01–03 |
| `d` dirt | dirt_01 (the only plain dirt tile) |
| `w` water | riverbank_05 + water_rocks_01; row 35 (north bank) riverbank_01/02 |
| `b` bridge | same as water (the bridge sprite is drawn on top) |

## 10 × 10 tests (06 §06)
`previews/tile_test_10x10_{grass,cobblestone,dirt,water}.jpg`, produced by the validator.
| Set | Result |
|---|---|
| grass | no gaps; variants differ in brightness → visible checker pattern |
| cobblestone | no gaps; mild seams |
| dirt | one variant only → obvious repeating grid |
| water | **fails**: there is no seamless open-water tile and no south-bank tile; the river is built from riverbank tiles and reads as "rocky stream", not water |

Autotiling/transitions: the sheet has a few grass↔dirt / cobble↔grass pieces but not a full set (no corners in every
direction), so transitions are **not** used and are not reported as complete. Needed tiles are in MISSING_ASSETS.md.
