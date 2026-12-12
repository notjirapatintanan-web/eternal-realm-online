# Map Architecture — Greenwood Village

## Data flow
```
05_Map_Layout.json (owner, verbatim)          maps/greenwood_village/greenwood_village_001.layout.json
  + layout_overrides.json (documented deviations)
  + object_art.json   (layout object → processed sprite, scale, sort, pivot)
  + ground_rules.json (terrain symbol → tiles)
        │  tools/world_builder/build_greenwood.py
        ▼
data/content/maps/map_greenwood_village.json   (runtime map, revision 3; water_layer drawn by client/world/water_layer.gd)
assets/environments/greenwood_village/metadata/ASSET_MANIFEST.json
        │  tools/asset_validator/validate_greenwood.py  → metadata/validation_report.json
        ▼
shared/world/map_def.gd  (MapDef: collision, zones, portals — no rendering, server-reusable)
client/world/ground_layer.gd, env_prop.gd, map_debug_overlay.gd  (rendering only)
```
Rebuild after any change:
```bash
python3 tools/asset_importer/greenwood_slice.py && python3 tools/world_builder/build_greenwood.py && python3 tools/asset_validator/validate_greenwood.py
```

## Layers (06 §08)
| Layer | Implementation |
|---|---|
| Base ground / water / road | `GroundLayer`, z −10 (one atlas, back-to-front) |
| Ground-level structures (bridge) | `EnvProp` sort `ground`, z −5 (under entities) |
| Environment objects + dynamic entities | same Y-sorted world node; buildings use the footprint sort below |
| Foreground / occlusion | fade to 0.42 alpha when the player is behind and inside the sprite rect |
| Lighting / VFX | not in G02 (G04) |
| Gameplay metadata | `MapDebugOverlay`, hidden; **G** key shows blocked cells, zones, footprints, 10 NPC markers, 3 slime spawn markers, 2 disabled portal markers |

## Depth sorting (06 §09)
- `point` props (trees, lanterns, well, archways, stall) sort at their ground pivot.
- `footprint` props (buildings) use the exact iso relation with the player's position: in front if x ≥ fx1 or y ≥ fy1,
  behind if x ≤ fx0 or y ≤ fy0, corners by x+y against the centre, checked within 3 tiles. The node's y is placed at the
  player's y ± 0.5 and the sprite offset compensates, so Godot's Y-sort gives the right order.
- Tested in the real scene: in front of the blacksmith → player drawn after, alpha 1.0; behind → alpha 0.42; behind a tree → 0.42.

## Zones and saves
- Safe zone is per position (`MapDef.is_safe_at`): the village is safe, the Training Ground is not. Death penalty,
  aggro and attacks use it.
- Saves store `map_rev`. A save made on revision 1 (the old 24×24 placeholder village) drops its position with a warning
  and starts at the spawn, so old saves cannot place the player inside a new building.
- Old map archived at `docs/archive/map_greenwood_village_v1_placeholder.json`.

## Multiplayer readiness (06 §21)
Static map data (JSON) is separate from rendering; collision, zones and portals live in `shared/` and will run unchanged
on the authoritative server in Phase 03.
