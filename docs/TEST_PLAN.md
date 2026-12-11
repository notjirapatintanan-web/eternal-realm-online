# Test Plan

## Automated (run before every commit)
```bash
godot --headless --path . --import
godot --headless --path . res://tests/run_tests.tscn
```
| Suite | Covers |
|---|---|
| test_direction_iso | iso round trip, world/screen → 8 directions, keyboard mapping |
| test_manifest | v1 load, frame counts 6/8, files exist, textures 512², 1-bit vs 8-bit alpha detection, legacy pack conversion, sheet slicing, invalid manifest errors |
| test_state_machine | locomotion, action lock/return, priorities, death/respawn, facing events |
| test_movement_renderer | click-to-move arrival, walk speed = config, missing-asset resolution without mirroring, per-animation pivot, fps override, uniform scale |
| test_studio | validation matrix, sprite-sheet import, legacy manifest import |

Last run 2026-12-11: **19 tests, 138 checks, 0 failed.**

## Asset audit
```bash
python3 -I tools/asset_audit/audit_character.py assets/characters/novice_male/manifest.json --md docs/reports/asset_audit_novice_male.md --json docs/reports/asset_audit_novice_male.json
```
Exit code 1 on errors (wrong canvas, non-transparent background, missing file).

## Visual capture (Linux)
```bash
xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --resolution 1600x900 --fixed-fps 30 res://tests/capture/capture.tscn -- /tmp/er_captures
```
Produces Studio and scene screenshots plus `route/route_NNN.png` (SE walk). Copies are in `docs/screenshots/`.

## Web export (run after every major system)
```bash
GODOT=godot tools/web/export_web.sh && python3 tools/web/serve.py &
node tools/web/smoke_test.js /tmp/er_web http://127.0.0.1:8060/index.html
```
Passes when the engine boots and the console has no errors. Last run 2026-12-11: ✅ booted in 723 ms, 0 errors.
CI also runs `tools/ci/check_secrets.sh` (✅ verified to fail on a planted fake key).

## Manual checklist for the owner (Phase 01 sign-off)
1. Main menu opens; language toggles EN/TH and Thai text renders.
2. Studio: idle SE plays 6 frames, walk SE 8 frames, loop; Pause/step; FPS slider (untick "Use manifest FPS"); scale; zoom; every background; grid/pivot/hitbox/collision/bounds/shadow/onion toggles.
3. Studio: click NW → red "MISSING ASSET" text, SE frames shown, not mirrored.
4. Studio: "Run transition test" → log shows idle → walk → idle; watch for pops.
5. Studio: tick "Ground motion" on walk SE; feet should stay roughly planted (vertical slide expected, A5).
6. Studio: Import Manifest → pick `assets/characters/novice_male/_source/Eternal_Realm_Novice_SE_Animation_Pack/manifest.json` → loads as "(legacy pack)".
7. Studio: Import Sprite Sheet → `sprites/novice_male_walk_se_sheet.png`, 4×2 → 8 frames.
8. Test scene: click to move; WASD; Shift; F3 SE route; walk behind and in front of the wall and pillars; F1 overlays; F2 shadow; zoom.
9. Note FPS shown in the HUD and your CPU/GPU (P1).

## Performance (P1 — open)
Target 60 FPS. Not yet measured on real hardware; container had only software rendering.
