# World Builder Plan (G05 — not started)

G01/G02 built a **command-line** world builder; the visual World Builder Studio is G05 and needs owner approval.

## Already in place (reusable by the Studio)
- Data: layout JSON (terrain/collision rows, objects with footprint + anchor + hint), `layout_overrides.json`,
  `object_art.json`, `ground_rules.json`, ASSET_MANIFEST (stable ids, pivots, footprints, status).
- `tools/world_builder/build_greenwood.py` — layout → runtime map; `tools/asset_validator/validate_greenwood.py` —
  paths, alpha, bounds, reachability, water, 10×10 tile tests.
- Runtime: `MapDef`, `GroundLayer`, `EnvProp`, `MapDebugOverlay` (G key).
- GM Studio access gate, audit log and Validate/Publish/Revert flow from the Monster Editor.

## G05 scope (from 06 §17)
Create/open/save/duplicate/resize map · tile paint/erase · place/move/scale/delete/duplicate objects · layer management ·
searchable asset library from ASSET_MANIFEST · snap to grid · collision/navigation editor · NPC/monster/portal/safe-zone/light
placement · undo/redo · import/export · preview/playtest · draft → validate → publish with version history and rollback ·
RBAC as in GM Studio. Validation reuses the Python validator rules ported to GDScript.

## Suggested order
1. Port the builder + validator to GDScript (one source of truth inside Godot).
2. Read-only map viewer with layers and metadata.
3. Object placement and collision paint with undo/redo.
4. Publish/rollback using the GM audit log.
