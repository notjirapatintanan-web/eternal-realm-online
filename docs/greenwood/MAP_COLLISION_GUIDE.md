# Map Collision Guide — Greenwood Village

## Rules
- **Grid** from `collision_rows` (`#` blocked, `.` walkable), with the overrides in `layout_overrides.json`.
- **Objects** block by **footprint**, not by sprite rectangle (06 §10): buildings block their base, trees/lanterns block a
  small trunk circle, the bridge deck is walkable and the river beside it is blocked. The builder fails if a blocking
  footprint is not on `#` cells.
- **Movement:** A* on 8 neighbours with **no diagonal corner-cutting**; click on a blocked cell (house, water) → the
  path ends at the nearest walkable point; clicks outside the map are refused with a message. Closed gates and map
  edges are blocked.

## Validator results (`tools/asset_validator/validate_greenwood.py`, 2026-12-12)
- 1501 walkable cells, **1501 reachable** from the spawn (no islands) — revision 3 (5×5 houses); 32/32 NPC, spawn and portal targets reachable.
- **21 / 21 targets reachable:** 10 NPC markers, 3 slime spawn markers, 2 portal markers, spawn, bridge, training ground, South link …
- Every water cell is blocked; 0 errors, 0 warnings.

## Runtime tests (real Godot scene, `tests/capture/capture_greenwood.tscn`)
| Test | Result |
|---|---|
| 8 scripted walks around the town | 0 frames inside blocked cells |
| click on the blacksmith footprint | stopped outside at (16.50, 11.53) |
| walk north into the well | stops at y = 23.26 (edge 23.0 + radius) |
| cross the bridge | crossed (24.0, 33.8 → 37.5) |
| push east off the bridge deck | stops at x = 24.74 (deck ends at 25.0) |
| click in the river | ended at walkable (10.47, 34.50) |
Unit tests `tests/unit/test_greenwood_village.gd` (9 tests) cover the same rules headless.

## Editing
Change collision in the layout or `layout_overrides.json` (with a reason), rebuild, re-run the validator and the unit tests.
