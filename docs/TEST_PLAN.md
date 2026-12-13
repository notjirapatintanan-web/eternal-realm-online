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

| test_scene_acceptance | real iso scene: idle 6 frames + loop, SE route (8 walk frames, loop, constant pivot, 135 px/s, straight line, idle→walk→idle, footsteps), collision with props and map edge, Y-sort + occlusion fade, missing direction shown unmirrored with HUD banner |
| test_studio_acceptance | Studio FPS/scale/zoom/backgrounds/toggles/frame step, Idle→Walk→Idle transition test, 30-scene-load leak probe |

| test_content_rules | content files load and validate; duplicate ids, broken references, bad ranges are rejected; EXP table; rarity weights |
| test_world_sim | click/path movement around obstacles, collision, portals, combat hit/miss/crit, monster AI + leash, kill rewards, loot owner rights/expiry/no double pickup, level-up, death + respawn, inventory/equipment rules, save round trip, determinism |
| test_game_scene | the real game scene driven by clicks/keys: HUD on screen, move + NPC dialogue, attack + kill, loot pickup, inventory/equipment UI, save + Continue, 5-reload leak probe |
| test_action_animations | action pack: 6 animations/frame counts/fps/loop/hold/impact event, idle+walk untouched, frames load at 512, feet on ground after corrections, size vs idle, PlayerView: run loops, attack once + return + speed fit, hit rules, death hold until respawn |
| test_local_save | save/load/delete, newest copy wins (browser mirror vs stale file), corrupt main file → backup |

Filter one suite: `ER_TEST_FILTER=world_sim godot --headless --path . res://tests/run_tests.tscn`.

Last run 2026-12-12: **65 tests, 456 checks, 0 failed** (Phase 01's 27 included). Leak probes: +0 nodes, +0 objects. test_game_scene now also checks in the real scene that damage lands on attack frame 6 (±1) and that death holds until respawn.

## Strict lint
```bash
GODOT=godot tools/ci/strict_gdscript.sh
```
Raises the default GDScript warnings to errors in a temp copy and loads every scene. Last run: passed.

## Performance probe
```bash
godot --path . res://tests/perf/perf_probe.tscn
```
Prints FPS, frame time avg/p95/max, draw calls and memory for 1/10/50 characters plus the GPU name. The test scene also prints `[perf] iso_test_scene: …` to the console when you leave it (also in the browser console). Last run (software rendering only): 43.3 / 37.4 / 24.8 FPS — see PROJECT_STATUS.md.

## Asset audit
```bash
python3 -I tools/asset_audit/audit_character.py assets/characters/novice_male/manifest.json --md docs/reports/asset_audit_novice_male.md --json docs/reports/asset_audit_novice_male.json
```
Exit code 1 on errors (wrong canvas, non-transparent background, missing file).

## Visual capture (Linux)
```bash
xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --resolution 1600x900 --fixed-fps 30 res://tests/capture/capture.tscn -- /tmp/er_captures
```
Produces Studio and scene screenshots plus `route/route_NNN.png` (SE walk). Phase 02: `res://tests/capture/capture_game.tscn` → g01–g10 (village, dialogue, inventory, field, combat, rewards, loot, death, respawn). Action animations: `res://tests/capture/capture_actions.tscn` → run / attack / hit / death / respawn sequence cropped around the player (`seq/`) + 3 screenshots. Copies are in `docs/screenshots/` (game_novice_actions_se.gif). Last run 2026-12-12: all three clean, no errors.

## Web export (run after every major system)
```bash
GODOT=godot tools/web/export_web.sh && python3 tools/web/serve.py &
node tools/web/smoke_test.js /tmp/er_web http://127.0.0.1:8060/index.html
```
Checks (updated for Greenwood G02): engine boots; Start → clicks walk south over the river bridge to the South Entrance link (autosave on map change); Tab combat; Esc → "Save and return to main menu"; **immediate page reload restores that save**; Continue; Phase 01 test scene, Studio and Thai menu still work; 0 console errors. Last run 2026-12-12 (0.3.0-greenwood-g02): ✅ 6/6 checks PASS, 0 console errors.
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

## Manual checklist for the owner (Phase 02)
1. Menu → Start — Greenwood. Village loads; welcome + controls in the system log.
2. Click around: the Novice walks around houses/well/fences (pathfinding), never through them. Hold the mouse to keep walking. WASD and Shift also work.
3. Click Old Bram (west of spawn) → dialogue, Next/Close. Click Sister Maren (north) → "Heal" restores HP/MP.
4. Walk east through the fence gap to the glowing portal → Greenwood Outskirts.
5. Click a slime (or Tab): the Novice walks into range and attacks; damage numbers, misses and criticals; target frame shows its HP. Slimes fight back when hit; run far away → it gives up and goes home.
6. Kill slimes: EXP + Gold in the log, EXP bar; level up at 32 EXP (HP/MP full, stats up). Loot appears on the ground; click to pick up; another player's loot would be locked 10 s; loot disappears after 60 s.
7. I: drag items to move/merge/swap; right-click → use/equip/split/drop; Sort; hover for tooltip + comparison with equipped. Drop a Rare item → confirmation. Drag a potion onto hotbar slot 2, press 2.
8. E: equip a dropped sword/gloves/boots → ATK/DEF/HIT/FLEE change (look stays the same — G4).
9. Let slimes kill you: death panel → Respawn in the village with half HP, −1 % EXP.
10. Esc → Save and return to main menu → menu shows your level/map → Continue restores everything. Close the tab and reopen → still there. "New character" asks before deleting.
11. Switch language to Thai in the menu or Esc menu; all game text is Thai.
11b. Action animations (facing SE looks right; other directions show SE frames + banner): hold Shift while moving → run loops; attack a slime → one swing, damage number appears on the downward slash, then idle; stand still and let a slime hit you → hit reaction; die → the Novice falls and stays down, the respawn panel appears below him after ~1.5 s.
12. Note FPS in the field with several slimes on screen and your CPU/GPU/browser.

## Manual checklist — Corrupted Slime + GM Studio (2026-12-12)
1. Browser build → Start/Continue → walk east into Greenwood Outskirts. Slimes idle (gentle wobble) and wander (hopping) in all directions.
2. Walk next to a slime: it ignores you (passive starter monster). Click it: a yellow "!" appears, it turns to you, then fights back. (GM Studio → Aggro: set the slime to aggressive to make it notice you within 3 tiles.)
3. Let it reach you: attack lunges toward you; your damage number appears at the lunge's peak.
4. Click it: it plays the hit reaction when struck (not in the middle of its own wind-up), dies, the puddle stays until it respawns ~12 s later in its area; you get EXP/Gold and can pick up the drop.
5. Run far away while it chases: it gives up, returns home and heals.
6. Press G: pivot (cross), hitbox (red) and collision (green) on you and on every slime.
7. Desktop only (Godot editor, project opened from source): main menu → *GM Studio — Monster Editor*. Change HP / ATK / drop rate → Validate → Publish; check `data/content/monsters.json` and `data/gm_audit_log.jsonl`; set Aggro > Chase → Validate shows the error and Publish refuses; Revert. The button does not exist in the browser build.
Automated: `test_corrupted_slime` (in `tests/run_tests.tscn`), captures `tests/capture/capture_slime.tscn` and `capture_gm.tscn` (Xvfb).

## Performance (P1 — open)
Target 60 FPS on the owner's PC, desktop and browser. Not yet measured on real hardware (container had only software rendering). Owner: run `tests/perf/perf_probe.tscn` from the editor (F6 on that scene) and send the `[perf]` lines from the Output panel; in the browser, open DevTools → Console, enter and leave the test scene, and send the `[perf]` line.

## Greenwood Village G01/G02 (2026-12-12)
Automated:
```bash
python3 tools/asset_importer/greenwood_slice.py && python3 tools/world_builder/build_greenwood.py && python3 tools/asset_validator/validate_greenwood.py
godot --path . --rendering-driver opengl3 res://tests/capture/capture_greenwood.tscn -- /tmp/gv   # screenshots + runtime collision/depth checks
godot --path . res://tests/perf/perf_greenwood.tscn
```
Last run: validator 0 errors (1575/1575 reachable, 21/21 targets); `test_greenwood_village` 9/9; capture: 0 frames inside blocked cells, depth/fade/bridge/river checks as in docs/greenwood/MAP_COLLISION_GUIDE.md.

Manual checklist for the owner:
1. Start → the Novice appears on the south side of the square, camera follows.
2. Walk around the square, into the well, into buildings, trees, the river → always stopped at the edge, never inside.
3. Walk behind the blacksmith / a tree → it fades; walk in front → the character is drawn in front.
4. Cross the stone bridge south; the river beside the deck is blocked.
5. Press **G** → blocked cells, zones, footprints, NPC / slime spawn / disabled portal markers; press G again to hide.
6. Talk to Old Bram and Sister Maren; walk to the South Entrance → Greenwood Outskirts → fight a slime → return.
7. Report FPS (HUD) while walking in the square.

## Greenwood Village G03 + asset fixes (2026-12-12)
Automated: same pipeline as above + `test_greenwood_g03` (10 tests: NPC roles on markers, shop buy/sell rules, teleport, territory, full combat loop, closed portal, asset-fix layers, bridge parapet, minimap colours). Capture adds `gv10_merchant_dialogue`, `gv11_shop_window`, `gv12_teleport_master`, `gv13_training_ground_kill`.
Last run: validator 0 errors (1501/1501 reachable, 32/32 targets); suite 102 tests / 1949 checks / 0 failed; capture: shop buy 300 → 190 G, Training Ground kill +14 EXP, 0 frames inside blocked cells; web smoke 6/6 PASS, 0 console errors.

Manual checklist for the owner:
1. The river looks like flowing water; lawns and roads have no checker pattern; houses are in proportion to the Novice.
2. Walk onto the bridge deck → the front railing covers the character's legs; south of the bridge → the character is in front.
3. Talk to each NPC (gold diamond = shop, blue = service on the minimap). Odda / Lysa / Garrick / innkeeper: buy (quantity), sell 1 / sell all; a Rare item asks before selling; buttons disable when Gold is short.
4. Planned services show greyed buttons with the phase; Mystic Forest teleport is greyed with "Lv 10".
5. Seren (south of the river): teleport to the Outskirts for 20 Gold.
6. Training Ground: fight a slime, get EXP/loot, watch it respawn inside the ground; run back over the bridge → slimes do not follow into town.
7. Walk into a closed portal ring → message with the reason, no scene change.
8. Report FPS (HUD) in the square and in the Training Ground.

## Greenwood Village G04 (2026-12-12)
Automated: `test_greenwood_g04` (6 tests: effects data, lighting/settings persistence, effects by quality in the real scene, emitter positions, camera zoom/bounds, trimmed slime frames). Capture adds `gv14_lighting_dusk/night` and logs effect counts per quality. Re-run `python3 tools/assets/trim_runtime_frames.py` after slime frames change.
Last run: 108 tests / 2063 checks / 0 failed; web smoke 6/6 PASS, 0 console errors.

Manual checklist for the owner:
1. Chimney smoke rises from every chimney; the forge flickers with embers; lanterns and windows glow softly; leaves drift down from the red/orange trees; trees and ferns sway; faint mist at the map edges.
2. Esc → **Effects: High / Low / Off** — Low removes leaves/dust/embers, Off removes all effects; the choice is remembered after a reload.
3. Esc → **Lighting: Day → Dusk → Night** — windows and lanterns light up at night; HUD stays normal.
4. Mouse wheel: zoom is smooth and stops at the limits; the view never leaves the map.
5. Slimes look exactly as before (size, feet on the ground).
6. Report FPS with Effects High and with Low.

## Greenwood G05 — World Builder Studio (2026-12-12)
Automated: `ER_TEST_FILTER=world_builder godot --headless --path . res://tests/run_tests.tscn` (7 tests / 151 checks, sandboxed in user://). Capture: `DISPLAY=:99 godot --path . --rendering-driver opengl3 --resolution 1600x900 res://tests/capture/capture_world_builder.tscn -- <out>`.
Owner checklist (Godot 4.3 editor → F5 → main menu → **World Builder Studio (local)**):
1. The village opens with buildings, trees, water and grid; wheel zooms, right-drag pans.
2. Paint tile / Erase / Collision block / clear with brush 1–9; Ctrl+Z / Ctrl+Y undo a whole drag.
3. Search "tree" in the asset library, place one, select it, drag it, Scale ±, Flip, Duplicate, Delete. Rotate shows why it is disabled.
4. Place an NPC, drag a monster spawn, a portal (target map/spawn), a safe zone and a PvP zone, a light; edit fields in the inspector.
5. Untick layers to hide them.
6. Validate: wall an NPC in with collision → error "cannot be reached"; fix it → VALID.
7. Playtest → walk around the draft → Esc → back in the builder with the draft.
8. Publish (type your name) → the game shows the change; History lists the old version; Roll back restores it. `data/gm_audit_log.jsonl` has the entries.
9. New… / Duplicate… / Resize… a map; Export / Import JSON.

## Phase 03 — Multiplayer foundation (2026-12-12)
Automated (no network): `ER_TEST_FILTER=p03 godot --headless --path . res://tests/run_tests.tscn` — multiplayer WorldSim (5), zone server over real WebSockets with an in-memory backend (3: join, see each other, move, chat, refused intent, save+lease release, bad token / not owner / command before hello kicked, duplicate login, portal transfer, kill + EXP, reconnect), accounts/name rules/codec/lobby (3).
Live (real Supabase, server running): `ER_LIVE_A_EMAIL=… ER_LIVE_A_PASSWORD=… ER_LIVE_B_EMAIL=… ER_LIVE_B_PASSWORD=… godot --headless --path . res://tests/live/live_two_players.tscn`.
Browser two tabs: `ER_A_EMAIL=… ER_A_PASSWORD=… ER_B_EMAIL=… ER_B_PASSWORD=… node tools/web/online_test.js <out> http://127.0.0.1:8060/index.html`.
Last run (2026-12-12): full suite 127 tests / 2613 checks / 0 failed; live two-player PASS; browser two-tab PASS (0 script errors).

Owner checklist (server running on your PC, two browser windows — one normal, one private/incognito):
1. Main menu → **Play Online** → Create account (real e-mail + password, at least 6 characters) → open the confirmation e-mail → back in the game press Sign in.
2. Create a character: try a 2-letter name, a symbol, a rude word, a name already used (any case) → each refused with a reason; a good Thai or English name works. 3 slots max.
3. Pick the server "local-dev" → Enter the world → you are in Greenwood.
4. In the second window sign in with another account, create a character, enter → both windows show each other with name tags; walking in one moves the character in the other.
5. Press Enter, type a chat message (Thai works) → shown in both windows.
6. Kill a slime in the Training Ground → EXP/loot in your window only; the other player sees the fight.
7. Teleport / walk through the portal → the other window no longer shows you; come back → visible again.
8. Esc → back to menu → sign in again → Enter → same place, level, items.
9. Log in with the same character in the second window → the first is told "logged in from another window".
10. Stop the server while playing → "connection lost, reconnecting…" banner; start it again → you are back.
11. Delete a character (type the name to confirm).

## 8-direction facing (2026-12-12)
Automated: `ER_TEST_FILTER=player_facing godot --headless --path . res://tests/run_tests.tscn` (7 tests) + `test_state_machine` facing-lock tests. Capture: `DISPLAY=:99 godot --path . --rendering-driver opengl3 --resolution 1600x900 res://tests/capture/capture_facing.tscn -- <out>` (8 crops). Last run: full suite 136 tests / 2692 checks / 0 failed; web smoke 6/6, 0 console errors.
Owner checklist: walk with W, A, S, D and diagonals → the gold arrow under the feet points where you go and the HUD names the missing direction (SE: no arrow, no notice); stop → arrow keeps the last direction; walk into a wall → arrow turns to the key; attack a slime behind you → arrow points at it.

## Placeholder direction stills (0.7.2, 2026-12-12)
Automated: `test_player_facing_8dir` (8 tests / 126 checks: every direction shows its still in the real scene with the PH label and HUD notice; stills 512×512, transparent, feet on the pivot line; death never uses a still; without stills the SE fallback remains). Full suite 137 tests / 2752 checks / 0 failed; strict lint; web smoke 6/6, 0 console errors. Capture: `capture_facing.tscn` → docs/screenshots/novice_direction_stills.jpg.
Owner checklist: walk in all 8 directions → the Novice faces the way he walks ("PLACEHOLDER (still)" under the feet except SE, which animates); stop → keeps facing; attack a slime on another side → he faces it; die → death animation (SE).

## Male Novice 8 directions — draft pack + Walk V2 (0.7.3, 2026-12-12)
**Run in this container (results are real):**
- Unit/integration suite **139 tests / 4387 checks / 0 failed**; strict GDScript lint passed; secret check passed.
- `test_player_facing_8dir` (10 tests): WASD 8 directions; click path turns per segment; attack turns to a target behind; **every direction walks with its own frames (walk_<DIR>), cycles ≥ 4 frames, never restarts mid-cycle, stops on idle_<DIR>, debug panel shows the key**; **run_<DIR> in all 8 directions; attack_normal_<DIR> toward a slime in all 8 directions, facing set before the swing, every frame of that direction shown (or cut by a hit only after the impact frame)**; per-direction height within 7 % of SE and feet on the pivot line; delivered counts (idle 6, walk 8, run 6/8, attack 9/10, hit 4; death SE only; no file listed twice; walk SE untouched).
- Real game capture in Greenwood (`tests/capture/capture_8dir_actions.tscn`): 40 shots (idle / 2 walk frames / run / attack at the impact frame × 8 directions), all showing the requested key → `docs/screenshots/novice_8dir_idle_walk_run_attack.jpg`; debug panel → `docs/screenshots/novice_anim_debug_panel.jpg`.
- Web export + Chromium smoke **6/6 PASS, 0 console errors**. `index.pck` 47.2 MB.
- Perf (Xvfb llvmpipe, **not representative**): Greenwood texture memory 155 MB (was 113), walk avg 15.5 FPS on the software renderer.
- **Not tested:** a person playing on real hardware (FPS, feel of the gait per direction, foot sliding per direction — KNOWN_ISSUES D12).

**Owner checklist (web link or START_WINDOWS.bat):**
1. Walk with WASD in all 8 directions (W = up = back to the camera, S = face, A/D = profile, diagonals): the character turns and animates every time; stopping keeps the direction.
2. Click-to-move around a building: the character turns at each corner.
3. Hold Shift: run in all 8 directions.
4. Attack slimes in the Training Ground from every side (also behind you): the character turns to the slime before swinging.
5. Press **G**: the panel on the left shows state / facing / animation / frame / art status. Press G again to hide it.
6. Look for: size jumps when stopping or attacking, feet sliding, sword or pauldron switching sides (known: Walk E pauldron, D11), the softer look of the draft frames when zoomed in (D10).
7. Let a slime kill you facing N: SE death is shown (death in other directions is still missing — D9).

## Walk V14 (0.7.4, 2026-12-13)
**Run in this container (results are real):**
- Full suite **148 tests / 4775 checks / 0 failed**; strict GDScript lint passed; secret check passed.
- `test_walk_v14` (9 tests): 224 cells equal the pack pixels (rgba sha256), 28 distinct frames per direction, 8-bit alpha; 25 fps, loop, 1.12 s, pivot (192,472), cell 384×512; runtime 0.75 copy keeps each silhouette within 3 px (no flip/warp/crop); walk → attack → walk → idle → walk → run → hit → walk → idle restores each animation's pivot and scale (N, SE, SW, E); turning in 8 steps keeps frame + progress, repeated play() never restarts, walk after idle starts at 0; keyboard move actions in 8 directions → walk_<DIR> at 25.0 fps, release → idle_<DIR> with the idle pivot; continuous turning through 8 directions without a restart; click-to-move ends on idle of the last direction; idle/run/attack/hit/death untouched.
- Updated tests for 28 frames / new pivot: manifest, renderer, scene acceptance (every one of the 28 SE frames shown on the SE route, pivot constant), Studio (437 frames, step back wraps at 28), 8-direction report.
- **Real game recording** (`tests/capture/capture_walk_v14.tscn`, Greenwood, `--fixed-fps 50`, zoom 1.3 / 2.0 for the slow clips): every direction shows its own walk_<DIR>; 0.5× N / SE / SW show all 28 frames in order — sword always in the right hand, never missing or doubled, elbows / wrists / pauldron stay attached; ground line equal for idle and walk (no vertical jump). Videos: `tools/assets/make_walk_v14_gifs.py`.
- Web export + Chromium smoke **6/6 PASS, 0 console errors**; `index.pck` 58.3 MB; only the runtime sheets are packed.
- Perf (Xvfb llvmpipe, **not representative**): Greenwood texture memory 251 MB (was 155).
- **Not tested:** a person on real hardware (FPS, feel); foot slide judged by numbers only (KNOWN_ISSUES W1).

**Owner checklist:**
1. WASD in all 8 directions, then let go: walk of that direction, then idle of that direction.
2. Change direction while walking (e.g. W → W+D → D): the legs keep going, no restart.
3. Click-to-move around a building; Shift to run; attack a slime and walk away.
4. Watch the feet on the ground in N/S and E/W (W1) and the size when stopping (W2).
