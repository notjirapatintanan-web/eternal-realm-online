# World Builder Studio (G05 — built 2026-12-12, waiting for owner review)

Visual map editor required by the Greenwood spec (06 §17). Owner tool only:
it opens from the main menu (**World Builder Studio (local)**) when the game runs
from the project source in the Godot editor binary on a desktop (`GmAccess`), and
`tools/world_builder_studio/*` + `maps/_world_builder/*` are excluded from the Web
export — the public browser build does not contain it.

## Files
| File | Role |
|---|---|
| `tools/world_builder_studio/world_builder_model.gd` (`WorldBuilderModel`) | all editing, undo/redo, validation, draft/publish/history/rollback/audit (no UI, unit-tested) |
| `tools/world_builder_studio/world_builder_canvas.gd` | map view using the game's own `GroundLayer`, `WaterLayer`, `EnvProp` (what you see is what the game draws) + overlay |
| `tools/world_builder_studio/world_builder.gd/.tscn` | the studio screen |
| `client/game/game_scene.gd` | `playtest_map` mode (throw-away character, never saved) |
| `client/world/env_effects.gd` | renders the new map-level `lights` |

## What it does (06 §17 checklist)
| Requirement | How |
|---|---|
| Create / open / save / duplicate / resize map | New… (uses the Greenwood ground atlas, filled with the owner's grass tile), Open / Open draft, Save draft, Duplicate…, Resize… (crop/extend; removed items are listed; `revision`+1 so stale saved positions reset) |
| Tile paint / erase | ground tile palette from the map's atlas (owner art only); brush 1–9 cells; `[` `]` |
| Place / move / scale / delete / duplicate objects | asset library → click; Select tool → drag to move; Scale ±10 % (0.2–8×), Flip (environment only), Duplicate (Ctrl+D), Delete (Del) |
| Rotate | **disabled with the reason shown**: the painted isometric art has one view per asset |
| Layer management | toggle ground, water, grid, collision, markers, lights and each object layer (building, vegetation, decor, …) |
| Asset library + search | from `ASSET_MANIFEST.json` (objects + decor), search by id, name or category, thumbnails |
| Snap to grid | objects, NPCs, spawns, portals, zones snap to cells; lights snap to ¼ cell |
| Collision / navigation editor | paint/clear authored collision; cells blocked by objects/NPCs are shown in a lighter colour |
| NPC / monster spawn / portal / safe zone / PvP zone / light / spawn point | dedicated tools; fields (count, respawn, facing, target map/spawn, safe/pvp, light type/scale) editable in the inspector |
| Undo / redo | snapshot stack (50 steps); a paint drag is one step; Ctrl+Z / Ctrl+Y |
| Import / export | any map JSON file (import of another map id only when explicitly allowed) |
| Preview / playtest | **Playtest** runs the draft in the real game scene with a fresh character; nothing is saved; Esc → back to the builder |
| Draft → validate → publish, history, rollback | draft in `maps/_world_builder/<map>/draft.json`; **Validate** = grid sizes, tile indices, unique ids, textures exist, light types, every **ContentDB** rule on a copy of the content folder, and **reachability** (default spawn not blocked; spawn points, portals, NPCs reachable; unreachable monster spawns warned); **Publish** archives the live file to `history/<seq>_<UTC>_r<rev>.json`, writes the map and appends to `data/gm_audit_log.jsonl` (editor, time, summary of changes, old/new hash and revision); **Roll back** republishes any archived version (archiving the current one first) |
| RBAC | same gate as GM Studio until Phase 03 adds server roles |

The command-line generator (`tools/world_builder/build_greenwood.py`) now **refuses** to overwrite a map that was
published from the studio (`edited_by_world_builder: true`) unless run with `--force`.

## Not done / limits
- Editing terrain *type* rows (grass/road/water metadata) and the river surface is not in the studio yet; the water layer is kept and cropped on resize.
- Object footprint size and pivot come from the manifest; changing them needs the manifest (owner data), not the studio.
- One user at a time (local files). Server-side roles/RBAC arrive with Phase 03.
