# Environment Asset Specification — Greenwood Village

## Pipeline (06 §04)
`tools/asset_importer/greenwood_slice.py` (Python 3 + Pillow + numpy, re-runnable):
1. **Inspect** — sha256 of the source sheets is checked; the sheets are RGBA but the background is not clean (red/yellow halo).
2. **Identify / crop** — explicit, eye-checked rectangles per object (no equal grid). Listed in `OBJECTS` / `TILES` in the script and in `metadata/slice_report.json`.
3. **Cleanup** — halo removal only on pixels with alpha < 160 **and** saturated red/yellow; alpha < 10 → 0, alpha ≥ 244 → 255.
   Fire, red cloth and red/orange leaves are opaque and therefore untouched (1848 halo-coloured edge pixels remain, mostly real leaves).
4. **Isolate** — keep the largest connected silhouette (removes neighbouring objects that leaked into a crop).
5. **Trim** padding, assign a stable id (`gv_<cat>_<name>`), ground pivot = bottom-centre of the base.
6. **Metadata** — `metadata/ASSET_MANIFEST.json` (written by the world builder), validated by `tools/asset_validator/validate_greenwood.py`.

Raw sources (`source/`) and processed files are kept apart. Previews (`previews/*.jpg`) show every object on light, dark and in-game ground.

## Output
| Folder | Content |
|---|---|
| `buildings/` | 6 buildings + 5 building parts (roofs, door, window) |
| `market/` | 2 stalls, hay cart |
| `structures/` | well, archway, bridge, wall, 3 fences, shrine, stream/waterfall |
| `furniture/` | crates, barrels, sacks, bench |
| `vegetation/` | 2 bushes, red / autumn / dead tree, stump |
| `rocks/` | boulders |
| `decorations/`, `lighting/` | signpost, 2 lantern posts, 14 small decor sprites |
| `tilesets/greenwood_ground_atlas.png` | 62 ground tiles (see TILESET_SPECIFICATION.md) |

Total: **40 objects + 14 decor + 62 tiles**. Every entry has `asset_status` **Prototype** (8 tiles **Needs Alignment**) —
nothing is marked Ready because of the resolution and tile-ratio problems below.

## Manifest fields (06 §19)
Objects: `asset_id, asset_name, category, file_path, width, height, pivot (px), footprint (tiles), collision, default_scale,
render_layer, occlusion_enabled, walkable, interactive, animation, asset_status, used_in_greenwood_g02, version, source`.
Tiles: `tile_id, terrain_type, tile_width, tile_height, runtime_size, transition_type, walkable, movement_cost,
atlas_position, atlas_cell, atlas_anchor, diamond_ratio, asset_status, issues, used_in_greenwood_g02, source`.

## Scale relative to the Male Novice
Reference: the Novice is ~170 px tall on screen; a door should be ~190 px. Buildings are fitted to their layout
footprint (`object_art.json`, mode `fit`) which lands the big buildings at ×2.1–3.5 of the sheet size, with doors around
the target height. **The source sheet is about one third of the resolution needed**, so upscaled buildings look soft
next to the 512 px character. The 3×3 house footprints in the layout force small cottages (doors ~92 px) — an
inconsistency the owner must decide on (bigger footprints, or redrawn houses).
