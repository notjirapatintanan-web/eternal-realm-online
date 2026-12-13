# Project Status

**Platform:** browser-based MMORPG (owner directive 2026-12-11) — see WEB_PLATFORM_PLAN.md.
**Current milestone:** **Phase 03 — Multiplayer foundation** — built and tested 2026-12-12, **waiting for owner review.**
**Approved:** Phase 01 + W0, Phase 02, Greenwood G01–G05, Phase 03 start (owner, 2026-12-12). Repository made public by the owner on 2026-12-12; GitHub Pages deploy succeeded (https://notjirapatintanan-web.github.io/eternal-realm-online/). Online play from Pages still needs a reachable wss game server (KNOWN_ISSUES MP2).
**Next (NOT started):** Phase 04 — RPG & Class system (stats, job level, class change, Swordsman/Mage/Archer, skills). Needs owner approval.
Last updated: 2026-12-13 · version 0.7.4 (Walk V14 installed, owner approved). Repository: https://github.com/notjirapatintanan-web/eternal-realm-online


## Walk V14 (0.7.4, 2026-12-13) — installed, waiting for owner review
Owner-approved **Walk V14** is the walk in **all 8 directions (SE included)**: 28 frames each (224), 25 fps, 1.12 s loop, pivot (192, 472), pixels exactly as delivered (all 224 cell hashes verified). Only `animations.walk` changed; idle / run / attack / hit / death, speeds, collision, shadow, combat and network untouched. Turning keeps the walk frame and its progress; stopping shows the idle of the last direction.
Tests: **148 / 4775 / 0 failed** (new `test_walk_v14`, 9 tests), strict lint, secret check, web smoke 6/6 (0 console errors), real-game recording in Greenwood at fixed 50 fps → review videos (8 directions, 0.5× N / SE / SW, turning, walk-stop-idle, walk-run-attack).
**Open (owner decision):** feet slide ≈1.6–3.3× depending on direction (KNOWN_ISSUES W1); walk 3.5–7.8 % shorter than the draft idle (W2); pauldron on the right shoulder in V14 vs left in the reference (W3); texture memory 155 → 251 MB (W4).
**Rollback to the previous walk:**
```
python3 tools/assets/switch_walk_set.py pre_v14
python3 -I tools/assets/trim_runtime_frames.py
godot --headless --path . --import
```
(`python3 tools/assets/switch_walk_set.py v14` re-installs V14. The V14 tests expect V14 and will fail while the old set is installed.)

## Male Novice 8 directions (0.7.3, 2026-12-12)
Two owner packs imported (both "review required" drafts): **7-direction draft V1** (idle 6, run 6, attack 9, hit 4 per direction) and **Walk V2** (8 per direction, replaces the draft walk). The Novice now **turns and animates in all 8 directions** for idle, walk, run, attack and hit; death is SE only. SE frames untouched. No frame mirrored, rotated, redrawn or duplicated; per-direction pivot and size corrections live in `manifest.json` (tool: `tools/assets/import_novice_direction_pack.py`). New: animation debug panel (G). Fixed: attack/hit playback length now uses the direction shown.
Tests: 139 / 4387 / 0 failed, strict lint, secret check, web smoke 6/6 (0 console errors), real-game capture of 8 directions × idle/walk/run/attack (TEST_PLAN "Male Novice 8 directions").
**Missing art:** death × 7 directions (70 frames), run 2 and attack 1 more frame per non-SE direction (21), final-quality pass of all non-SE directions (drafts are 3× upscales; Walk E pauldron on the wrong shoulder; V1/V2 face style differs) — ASSET_REQUIREMENTS B, KNOWN_ISSUES D7–D12. **Not production ready.**
Cost: `index.pck` 25.8 → 47.2 MB, Greenwood texture memory 113 → 155 MB (lossless 384 px runtime copies).

## 8-direction facing check (2026-12-12, owner report)
The Novice "always faces the same way" because **only SE frames exist**; the facing logic is correct in every layer (tests `test_player_facing_8dir`). Added: facing lock during attacks, turning when pressing into a wall, a gold ground arrow + HUD notice for directions without art. The remaining 7 directions (322 frames) are drop-in (ASSET_REQUIREMENTS B). **0.7.2 (owner approval):** until then each missing direction shows a labelled still cut from the owner's 8-direction draft, so the Novice faces the right way (no leg motion in those directions). Full suite 137 / 2752 / 0 failed; strict lint; web smoke 6/6.

## Phase 03 — Multiplayer foundation (2026-12-12)
**What works:** main menu → *Play Online* → sign up / sign in (Supabase Auth) → 3 character slots (create with server-checked name rules: 3–16 Thai/English letters + digits, unique ignoring case, banned words; delete with typed confirmation) → pick server → enter Greenwood with other players. The **zone server** (Godot headless, WebSocket) runs every rule: movement, combat, monsters, EXP, drops, gold, shops, teleport, portals; clients only send intents and draw interpolated snapshots. Chat per map, name tags, duplicate-login protection (lease), auto-reconnect, saves to Supabase every 30 s + on map change + on logout (never per frame). Offline single-player mode is unchanged.
Architecture and protocol: SERVER_ARCHITECTURE.md · security: SECURITY.md · DB: DATA_SCHEMA.md.
**Supabase:** new project `fswxnwnrrilfwafbeaxc` (free, Singapore; the owner's other project untouched). RLS on all tables. The server uses its own `game_server` account — no secret key exists in the repo or on the server.
**Tests run 2026-12-12:**
- Unit/integration suite: **127 tests / 2613 checks / 0 failed**, strict lint and secret check passed (Phase 03 adds 11 tests: multiplayer sim 5, real-WebSocket server 3, accounts/codec/lobby 3).
- Live against real Supabase with the server running: two accounts sign in, RLS lists only own characters, create LiveAria / LiveBram, join with JWT, see each other, B sees A walk, chat, logout releases the lease, save written, saved position matches (checked in SQL: version 3, lease cleared).
- Desktop: two real client windows through the lobby — each sees the other with a name tag; Thai chat shown.
- Browser (Chromium, two tabs, web export): sign-in, character list, enter world, B sees A walk and A's chat; 0 script errors. Offline web smoke 6/6.
- **Not tested:** two different computers over the internet (needs wss hosting), more than 3 simultaneous players, a person playing with mouse/keyboard online. No player-count claim.
Known limits: KNOWN_ISSUES MP1–MP11 (no client prediction, ws only on LAN, 30 s crash window, per-map chat).

## Greenwood G05 — World Builder Studio (2026-12-12)
Local owner tool (main menu → *World Builder Studio (local)*; Godot editor binary on desktop only; excluded from the web export). Edits the same map file the game loads; drafts never touch the live map until **Publish** (validate → archive in history → write → audit log); **Rollback** to any archived version; **Playtest** runs the draft in the real game without saving. Full checklist: docs/greenwood/WORLD_BUILDER_PLAN.md.
Art for NPCs / dirt tiles / VFX: brief in docs/ART_BRIEF_G05.md; NPC sprites + portraits are drop-in (`assets/npcs/<npc_id>/`).
Tested: full suite **115 tests / 2214 checks, 0 failed** (new `test_world_builder_g05`: 8 tests / 179 checks incl. NPC art drop-in), strict lint, secret check, web export + Chromium smoke 6/6 with 0 console errors (studio not in the package), generator guard (refuses an edited map, exit 3, file unchanged), real-window capture `docs/screenshots/greenwood_g05_*.jpg`. Not tried by a person yet: owner checklist in TEST_PLAN "Greenwood G05".

## Phase 02 — what is playable
Main menu → **Start / Continue — Greenwood** opens the game:
- **Greenwood Village** (safe zone, 24×24 tiles): Old Bram (guide, dialogue), Sister Maren (heals to full), buildings/trees/fences with collision, portal to the field.
- **Greenwood Outskirts** (32×28): 10 **Corrupted Slimes** in two spawn areas, rocks/ruins/trees, portal back.
- Click-to-move with **A\* pathfinding** around obstacles, hold mouse to keep walking, WASD, Shift run, collision with props and map edges, depth sorting + fade of props in front of the player/monsters/loot.
- **Combat:** click a monster (or Tab) → walk into range and auto-attack; hit/miss/critical from stats; damage numbers, target frame, monster HP bars; slime AI idle → wander → chase → attack → leash back home and heal → death → respawn 12 s.
- **Progression:** EXP + Gold per kill, level-up (stats grow, full heal), EXP bar; death → 1 % EXP penalty → respawn in the village with 50 % HP.
- **Loot:** drops on the ground (owner-only 10 s, disappear after 60 s), click to pick up; equipment drops roll rarity separately (Common 65 … Mythic 0.01 %, scaled stats).
- **Inventory** (40 slots, I): drag & drop move/merge/swap, split, sort, use, equip, drop with confirmation for Rare+; tooltips compare with equipped gear. **Equipment + status** window (E). Hotbar 1–4 (drag items onto it).
- **Save:** autosave every 30 s + on map change, level-up, respawn, leaving to menu, closing; Continue from the menu; New character (with confirmation). In the browser the save is kept in IndexedDB **and** localStorage (see bug B1 below).
- EN/TH everywhere (121 strings).

Everything lives in data: `data/content/` (balance, class, EXP table 1–99, monster, items, drop table, NPCs, 2 maps). Game rules run in `shared/sim/WorldSim` — a fixed-tick (30 Hz), deterministic, rendering-free simulation that takes player **intents** (`cmd_move`, `cmd_attack`, `cmd_pickup`, `cmd_equip` …) and emits events. The client only draws and sends intents, so Phase 03 can run the same WorldSim on the authoritative server unchanged.

## Novice SE action pack (2026-12-12, owner request within Phase 02)
`Eternal_Realm_Novice_SE_Action_Animation_Pack.zip` (README + manifest read first) merged into `assets/characters/novice_male/`: **run 8, attack 10, hit 4, death 10** frames (SE), alongside the untouched idle 6 / walk 8. The zip and its original files are archived in `_source/`; the frames were renamed to the project convention, pixels untouched. The character now has **46 / 368** core frames (SE only).
- **State machine in the game:** run loops (Shift); attack plays once and returns, its impact frame (6) lands exactly when the simulation resolves damage (verified in the real scene); hit plays once when standing or after the impact frame (flash only while moving or before impact); death plays once, holds the last frame until respawn, and the respawn panel now waits 1.5 s and sits below the character so the animation is visible.
- **Checked per animation:** pivot (body centre aligned to idle), feet on the ground line (per-frame offsets), size (attack ×1.12, death ×0.92), FPS from the pack (90/90/100/120 ms), loop/one-shot/hold, transitions — all in the manifest, no art edited.
- **Art problems found** (need redraws, see KNOWN_ISSUES AP1–AP8): run floats with no ground contact; pauldron on the opposite shoulder from walk/reference; hit/death are upscaled with a halo/blur; idle's chibi style pops against the rest.
- Tests: new suite `test_action_animations` (8 tests) + in-scene test (damage on impact frame, death hold, respawn); capture `tests/capture/capture_actions.tscn` → `docs/screenshots/game_novice_actions_se.gif`.

## Corrupted Slime pack + Monster Animation Controller + GM Studio (2026-12-12, owner request within Phase 02)
`Eternal_Realm_Corrupted_Slime_Asset_Pack_v01.zip` (README.md, CLAUDE_IMPORT_TH.md and manifest.json read first) imported into `assets/monsters/corrupted_slime/`: **8 directions × idle 6 / move 8 / attack 8 / hit 4 / death 10 = 288 frames**, 512×512 transparent PNG, pivot (256, 490) from the pack manifest. Pixels untouched (frames renamed to the project convention; pack README/manifest/reference/sprites kept in `_source/pack/`; the 82.7 MB zip itself is not stored in git, its sha256 is in the manifest). Manifest converted by `tools/assets/convert_slime_pack.py`. The placeholder slime drawing is no longer used.
- **Monster Animation Controller** (`WorldViews.MonsterView` + `data/animation/monster_animation_states.json`): idle/move loop (hop speed follows ground speed), attack once with its impact frame (index 4) on the simulation's damage moment, hit once (never cancels an attack before impact), death once and **holds the last frame until the simulation respawns the monster**, then idle with a short fade-in. Facing from the simulation in 8 directions — **never mirrored** (all 8 are real art).
- **Monster AI (WorldSim, server-ready):** Idle ↔ Wander → **Detect** (stops, turns to the player, "!" for `detect_time` 0.6 s) → Chase → Attack (per-monster timing 0.72 s / hit at 0.36 s) → **Take damage** (`hit_stun` 0.3 s, no movement) → Return to spawn past `chase_range` (heals) → Death → Item drop (drop table) → Respawn after `respawn_time` in its spawn area. The starter slime stays **passive**: it detects whoever hits it, then fights back. Set to `aggressive` (GM editor) it also detects players within `aggro_range` (3 tiles), never inside safe zones.
- **Bug found by the browser smoke test and fixed (B5):** while the slime was briefly `aggressive`, two slimes ganged up on the Lv 1 Novice and killed him before the first kill. Reverted to passive (Phase 02 balance) and routed every aggro through Detect instead; smoke test re-run twice: PASS.
- **Monster Database:** `data/content/monsters.json` (new fields `detect_time`, `hit_stun`, `attack_motion_time`, `attack_hit_delay`, validated by ContentDB); collision radius 0.3 → 0.4 tiles to match the art.
- **Game Master Studio — Monster Editor** (`tools/gm_studio/`, local owner tool): edit Level, Max HP, ATK, DEF, Base/Job EXP, Gold, drop rates (per item + equipment roll), respawn time, aggro/chase range, move speed, AI type; 8-direction animation preview; **Validate** with the game's ContentDB rules, **Publish** to the JSON files with an audit log (`data/gm_audit_log.jsonl`: who, when, old, new), **Revert**. Access: only from the project source in the Godot editor on a desktop (`GmAccess`); the menu button is hidden and the studio files are **excluded from the web export** (verified: not in `index.pck`). Server roles/RBAC come with Phase 03 accounts.
- Tests: new suite `test_corrupted_slime` (14 tests: manifest, 288 source PNGs, 256 px import + pivot, controller flows in 8 directions, AI states, GM editor publish/audit/reject/revert, access gate). Captures: `tests/capture/capture_slime.tscn` (8-direction ring + real combat), `tests/capture/capture_gm.tscn`.

## World & Equipment Asset Pack v0.1 (2026-12-12, owner approved as the next task)
README, CLAUDE_IMPORT_PROMPT_TH.txt and manifest.json read first. What was done with each part:
- **24 item icons** → `assets/icons/items/<icon_id>.png` (unchanged 192×192 RGB with painted frame), bound to item IDs in `data/content/items.json` (`assets/icons/items/icon_registry.json`). 5 existing items now use them (Red Potion, Slime Gel, both iron swords share `iron_sword`, Traveler's Boots); **18 new item records** use the rest (Blue Potion restores MP, Bread restores HP, 8 materials, dagger, helmet, kite shield, ruby ring, star pendant, 3 quest items, Dark Wolf Card). `bomb` has no item yet (needs throw/AoE skills). New items are in the database but **not obtainable yet** (no drop table / shop uses them); the inventory/hotbar/equipment UI shows the icons for every item that has one (seen in the game capture).
- **10 monster IDs** registered in `data/content/monster_registry.json` (`mon_<id>`, EN/TH names). Only the slime is `in_game`; the other 9 are `concept_only` — their concepts (opaque background) are archived in `assets/monsters/<id>/concept/` (not imported, not exported) and are **not used as sprites**.
- **Weapon / armor concept sheets** archived as the visual standard; `data/animation/equipment_layers.json` prepares slot → layer → attachment point. **Equipment still changes stats only** — no layer art exists, so nothing claims a visual change (test enforces `visual_asset` is null or built-in).
- **Village concept + environment reference sheet** archived in `assets/_packs/world_equipment_v01/`. The village concept is byte-identical to `01_Concept_Art.png` of the Greenwood Village Complete Pack, which supersedes this part (see the Greenwood section).
- Tests: `test_world_equipment_pack` (4 tests). Full suite 83 tests, 871 checks, 0 failed.

## Greenwood Village — G01 Asset Preparation + G02 Playable Map (2026-12-12, owner request)
Input: `Greenwood_Village_Complete_Pack_V1.0.zip` (01–07 read first; 06 followed as the spec). Kept unchanged in
`assets/environments/greenwood_village/source/`. The second zip (`Eternal_Realm_Greenwood_Village_Asset_Pack.zip`) holds the same 3 images (identical sha256).
Full documentation: `docs/greenwood/` (GREENWOOD_VILLAGE_DESIGN, ENVIRONMENT_ASSET_SPEC, TILESET_SPECIFICATION, MAP_ARCHITECTURE, MAP_COLLISION_GUIDE, MISSING_ASSETS, WORLD_BUILDER_PLAN) and `assets/environments/greenwood_village/metadata/ASSET_MANIFEST.json`.
- **G01:** re-runnable importer (eye-checked crop rects, halo cleanup that keeps fire/red cloth/leaves, largest-silhouette isolate, trim, ground pivots) → **40 objects + 14 decor + 62 ground tiles** in an atlas; manifest with every 06 §19 field; validator (paths, alpha, bounds, ids); 10×10 tile tests. Status: all **Prototype**, 8 tiles **Needs Alignment** — nothing Ready (tile ratio 1.5–1.8:1 not 2:1, no open-water tile, one dirt tile, buildings ~1/3 of needed resolution).
- **G02:** the old 24×24 placeholder village is replaced by the **48×48 layout from 05_Map_Layout.json** (same map id `map_greenwood_village`, revision 2): hand-painted ground, square + well, roads, blacksmith, potion shop, tavern, market, houses, shrine, gates, trees, lanterns, river and stone bridge, Training Ground south of the river. Collision from `collision_rows` + footprints, A* with no corner cutting, exact footprint depth sort + fade, G-key metadata overlay (10 NPC, 3 slime spawn, 2 portal markers — **both layout portals disabled**). Male Novice spawns at [24,27] with the existing controller and animations.
- **Kept working:** Old Bram and Sister Maren stand on the Elder / Potion Merchant markers; a documented **prototype link at the South Entrance** leads to the existing Greenwood Outskirts so the slime combat loop still works until G03. Old saves made on the old map fall back to the spawn (map revision check).
- **Deviations from the layout** (with reasons, `layout_overrides.json`): bridge narrowed to the 2 cells the deck art covers; the South link above.
- **Results:** validator 1575/1575 walkable cells reachable, 21/21 targets, 0 errors; unit suite **92 tests, 1659 checks, 0 failed**; strict lint + secret scan passed; real-scene capture: 0 frames inside blocked cells on 8 walks, front/behind blacksmith correct (alpha 1.0 / 0.42), tree fade, well stop, bridge crossed, deck edge stop at x 24.74, river click → nearest walkable; web export + Chromium smoke **6/6 PASS, 0 console errors** (walk over the bridge → South link → Outskirts → combat → save → reload).
- **Web size/memory:** `index.pck` 25.5 MB (was 19.2), `index.wasm` 35.4 MB. Desktop probe (Xvfb llvmpipe, Xeon 2.1 GHz × 4, **not representative**): scene ready ~435 ms, walk avg 23 FPS, ≤ 80 draw calls (minimap now one mesh; was 813), texture memory 85.9 MB (mostly the 512 px Novice frames). Please measure FPS on your PC.
- Screenshots: `docs/screenshots/greenwood_*.jpg`.

## Greenwood Village — G04 Visual Enhancement (2026-12-12, owner approved "3": G04)
- **Effects** from data (`maps/greenwood_village/effects.json`): 35 lights (6 lantern posts + tavern lamp, 25 windows, forge, potion glow) with gentle flicker; forge embers; chimney smoke ×10; falling leaves ×12 trees (leaf textures cut from the owner's tree sprites); dust motes; drifting ground mist denser at the map edge; wind sway on 24 trees/plants; soft contact shadows. The hand-painted art stays readable (lights are additive and faint by day).
- **Lighting presets** Day / Dusk / Night (`data/config/lighting.json`), previewable in the Esc menu; HUD never tinted. Full day/night cycle is prepared, not built (06 §14).
- **Settings** in the Esc menu: Effects Off / Low / High (remembered), Lighting preview.
- **Camera:** smooth wheel zoom 0.6–2.2, bounds = map + 260 px, follow smoothing — all in `data/config/camera.json`.
- **Performance:** slime frames trimmed losslessly (same 256 px runtime size, border removed; masters excluded from the web build): texture memory 183 → 113 MB, `index.pck` 24.9 MB.
- **Results (this container):** unit suite **108 tests, 2063 checks, 0 failed**; strict lint + secret scan passed; validator 0 errors; capture: effects counts off/low/high = 0 / 35 lights+10 smoke+24 wind+33 shadows+fog / + 12 leaves + embers + dust; slimes identical after trimming; web export + Chromium smoke **6/6 PASS, 0 console errors**. Perf probe (llvmpipe, not representative): walk avg 17.5 FPS (G03 19.6), draw calls ≤ 159. **Please measure FPS on your PC with Effects High and Low.**
- Screenshots: `docs/screenshots/greenwood_g04_*.jpg`.

## Greenwood Village — G03 NPC/Shops/Training Ground + asset fixes (2026-12-12, owner: "ทำข้อ1 และ 2 ต่อเลย", "แก้ปัญหาได้เลย")
**Asset problems fixed in the engine (owner pixels only, nothing redrawn):**
- GV2 water: seamless flowing water derived from the pack's own river pixels (quilted, tileability checked by the validator) under the bank tiles. A real open-water tile set is still wanted for final art.
- GV3/GV4 ground: noise patches + brightness match + mirrored ground tiles → lawns and roads no longer checker. Training Ground dirt still repeats (one dirt tile in the pack).
- GV6 houses: 5×5 footprints; door now in proportion to the Novice. GV7 bridge: front parapet masked from the bridge sprite, covers the character on the deck (seen in desktop and browser).
- Not fixable without new art: GV1 tile ratio, GV5 building resolution, GV9 dedicated buildings, GV10 non-diamond tiles, NPC figures.

**G03 (06 prompt):**
- 11 NPCs on the role markers (Old Bram, Sister Maren, Garrick blacksmith, Odda general goods, Lysa potions, warehouse keeper, class trainer, innkeeper, guard, Seren teleport master, guild officer). Figures are labelled **NPC (PH)** placeholders.
- **Working:** dialogue (EN/TH), heal, 4 shops (buy/sell, Rare+ confirmation), teleport to the Outskirts (20 G). **Disabled with reason:** Mystic Forest teleport (Lv 10, map not built), refine/repair/storage (Phase 05), class change/rest (Phase 04), quests (Phase 06), guild (Phase 07).
- 6 Training Ground slimes at the 3 layout spawns; territory-locked (never in town, never across the bridge, no damage in the safe zone); full loop tested: target → attack → counter-attack → kill → EXP/Gold/loot → respawn inside the ground.
- Both layout portals stay **closed** (06: only real tested scenes) with an on-map label and reason; the South Entrance prototype link to the Outskirts is kept.
- Minimap: markers for player, shops, services, NPCs, monsters, portals (open/closed), Training Ground, plus legend.

**Results (this container, 2026-12-12):** importer/builder/validator 0 errors (walkable 1501, reachable 1501, targets 32/32); unit suite **102 tests, 1949 checks, 0 failed**; strict lint passed; secret scan passed; real-scene capture: 0 frames inside blocked cells, shop buy 2 potions 300 → 190 G, Training Ground kill +14 EXP; web export + Chromium smoke **6/6 PASS, 0 console errors** (water and bridge parapet render in WebGL). Perf (Xvfb llvmpipe, not representative): scene ready 938 ms, walk avg 19.6 FPS, draw calls ≤ 146, **texture memory 183 MB** (was 85.9: the 288 slime frames now load in the village) — see KNOWN_ISSUES GV13. `index.pck` 25.8 MB.
- Screenshots: `docs/screenshots/greenwood_g03_*.jpg`.

## Phase 02 test results (all run for real, 2026-12-12, this container)
| Check | Result |
|---|---|
| Unit + integration tests (`tests/run_tests.tscn`) | **65 tests, 456 checks, 0 failed** after the action pack (Phase 02 alone: 56 / 379; Phase 01's 27 tests still pass → no regression) |
| New suites | content validation 8, WorldSim 11 (movement/path/collision, combat, AI leash, loot rights/expiry/no double pickup, level-up, death, inventory rules, save round trip, determinism), game scene 7 (real clicks → move/talk/attack/loot/UI/save/continue), LocalSave 3 |
| Leak probe (5 game-scene reloads) | +0 nodes, +0 objects |
| Strict GDScript lint (warnings = errors) | passed |
| Secret scan | passed |
| Desktop capture (Xvfb, llvmpipe) Phase 02 | 10 screenshots, no errors (docs/screenshots/game_*.jpg) |
| Desktop capture Phase 01 (regression) | 57 screenshots, no errors |
| Action capture in the real game (Xvfb) | run / attack / hit / death / respawn sequence, no errors; damage numbers on attack frame 6 |
| Corrupted Slime (2026-12-12) | full suite **79 tests, 681 checks, 0 failed**; strict lint + secret scan passed; real-scene capture: player attacks → slime `detect` ("!") → attacks back → hit reactions → killed → death held → **+14 EXP + Gold**, loot picked up when it dropped (drops are random: 1 of 3 runs dropped), respawned → idle; slime states recorded idle/attack/hit/death (move is covered by the ring capture and unit tests); 8-direction ring: every slime faces and lunges at the Novice in the centre (direction mapping correct); web export `index.pck` 19.2 MB (+4.3 MB), smoke test all PASS (twice), 0 console errors, slime art visible in Chromium |
| Web export (single-thread) + Chromium smoke test | **all checks PASS, 0 console errors** (re-run twice with the action pack, `index.pck` 14.9 MB; now also requires EXP from combat): boots, walks through the portal, fights (level 2 reached), saves on return to menu, **reload → save restored**, Continue, Phase 01 test scene, Studio, Thai menu |

Performance: in this container there is no GPU (software rendering: llvmpipe ≈28 FPS, SwiftShader browser ≈10 FPS) — **not representative**. Please measure on your PC as you did for Phase 01.

### Bugs found and fixed during Phase 02 testing
| ID | Bug | Fix |
|---|---|---|
| B1 | **Browser save lost if the page was reloaded/closed right after saving** (reproduced: reload 100 ms after save → old save loaded). Godot writes IndexedDB asynchronously. | Every save is also written to localStorage (synchronous); load takes the newest copy. Re-tested at 0 ms and 100 ms: saved values restored. Unit test added. |
| B2 | Returning to the menu saved twice | single save |
| B3 | Phase 01 capture tool failed to write the route frames when the folder did not exist yet | creates its folder |
| B4 | HUD panels placed off-screen, loot hidden behind props, drag preview error in tests, double-pickup risk, leash test geometry | fixed during development (see CHANGELOG) |

## Phase 02 scope vs roadmap
| Roadmap item | Status |
|---|---|
| 8-direction movement when art exists | ✅ movement is 8-direction; **art only SE** → other directions show idle/walk SE with the MISSING ASSET banner (never mirrored) |
| Pathfinding, collision, map portal | ✅ |
| 1 town + 1 levelling map | ✅ Greenwood Village + Greenwood Outskirts |
| Monster AI (1 monster) | ✅ Corrupted Slime — **official 8-direction art** (pack v01, prototype quality: SL1–SL6) |
| Normal attack, HP/MP, damage, EXP, level up | ✅ (MP exists; no MP skills until Phase 04) |
| Item drop, inventory, basic equipment | ✅ (equipment changes stats, **not visuals** — needs layer art) |
| Basic NPC | ✅ dialogue + healer (placeholder art) |
| Local save/load | ✅ browser/computer only; moves to the server + Supabase in Phase 03 |
| Attack / hit / death / run animation | ✅ SE frames from the action pack (prototype quality, AP1–AP8); other directions show SE + MISSING ASSET |

## Completed
- Phase 02 (this milestone, awaiting review): see above.
- Phase 01: asset intake, manifest v1, renderer, state machine, movement, iso test scene, Character Preview Studio, asset audit, docs.
- W0: Web export (single-thread), web fixes, CI (secret scan, unit tests, strict lint, export, Pages deploy), browser smoke test, WEB_PLATFORM_PLAN.md.
- Verification pass (this update): integration/leak/performance probes, strict lint, 5 bug fixes.

## In progress
None — Greenwood G01/G02 delivered, waiting for owner review.

## Pending (needs approval)
Greenwood **G03** (10 NPCs, Training Ground slimes, portals to real scenes, safe-zone checks, minimap markers), G04 (lighting/effects), G05 (World Builder Studio) — see docs/greenwood/.
Phase 03 = W1 accounts & characters, W2 multiplayer, W3 server-side gameplay (WEB_PLATFORM_PLAN.md §5) and the owner decisions in §6 (GitHub repo, Supabase project, server hosting, slots/name rules).

## Missing assets (summary — full list in ASSET_REQUIREMENTS.md)
46 of 368 core frames delivered (SE: idle, walk, run, attack, hit, death). Corrections needed for the delivered idle/walk (A1–A5). Corrupted Slime delivered (288 frames, 8 directions; portrait still missing). Phase 02 still needs: 2 NPCs, 7 item icons, village/field ground + props, portal, hit/slash effects, portrait, UI frames, audio — all currently labelled placeholders.

## How to check it yourself (owner)
**Browser build (Option B, same as Phase 01):**
1. Unzip `EternalRealmOnline_web_build.zip` (version 0.3.0-greenwood-g02).
2. Double-click `START_WINDOWS.bat` (Windows) / `START_MAC.command` (macOS: right-click → Open) / `./START_LINUX.sh`. It opens http://localhost:8060 (needs Python 3).
3. Menu → **Start — Greenwood**.

**Godot editor (Option A):** open `project.godot` in Godot 4.3-stable, F5.

**Controls:** left click = move / attack monster / pick up / talk (hold = keep walking) · WASD move · Shift run · Tab nearest monster · 1–4 hotbar · I inventory · E equipment · G debug · mouse wheel zoom · Esc menu.

Phase 02 checklist: TEST_PLAN.md → "Manual checklist — Phase 02". Please send back FPS in the field with several slimes, your CPU/GPU/browser, and anything that feels wrong (movement, combat feel, numbers).

## Next recommended step
0. Owner review of Greenwood G01/G02 (walk the town, cross the bridge, press G for metadata) and decisions on MISSING_ASSETS.md (water tiles, building resolution, house size), then approve G03.
1. Owner review of Phase 02 (play test + balance feedback: EXP curve, slime difficulty, drop rates — all editable in `data/content/`).
2. Answer WEB_PLATFORM_PLAN.md §6 (GitHub repo, Supabase project, server hosting, character slots/name rules) so Phase 03 (W1 accounts → W2 multiplayer, WorldSim moved to the server) can start.
3. Art: corrected idle/walk SE, then other directions + attack/hit/death for the Novice, and Corrupted Slime sprites (ASSET_REQUIREMENTS.md).

## Phase 01 + W0 record (approved 2026-12-12)
### Phase 01 verdict
Phase 01 software is complete and tested. 16 of 18 acceptance criteria pass fully. 2 pass partially (AC 9, AC 15) **because of problems in the delivered art**, not the code; they cannot be closed until corrected frames arrive (KNOWN_ISSUES A2–A5). The character is SE-only: **8-direction animation is not complete.**

#### Verification run (2026-12-11, this container)
Machine: 4-core Intel Xeon @ 2.10 GHz, no GPU → software rendering only (Mesa llvmpipe for desktop, SwiftShader for Chromium). Godot 4.3-stable official.

| Check | Command / tool | Result |
|---|---|---|
| Clean clone → import | `godot --headless --import` | ✅ 0 errors, 0 warnings |
| Strict GDScript lint (all default warnings as errors) | `tools/ci/strict_gdscript.sh` | ✅ passes (after fixing 12 warnings and 1 real bug, see below) |
| Unit + integration tests | `res://tests/run_tests.tscn` | ✅ **27 tests, 185 checks, 0 failed** |
| Memory leak probe (30 scene loads) | `test_scene_switch_no_leak` | ✅ nodes +0, objects +0, static memory +0.0 KB (baseline 1,510 objects, 109.9 MB) |
| Asset audit | `tools/asset_audit/audit_character.py` | ✅ 0 errors; 2 automated warnings (A1, A4) + manual findings A2, A3, A5 |
| Secret scan | `tools/ci/check_secrets.sh` | ✅ passes; verified it fails on a planted fake key |
| Desktop visual capture | `tests/capture/capture.tscn` under Xvfb | ✅ 9 screenshots + 48-frame SE route; log has only environment notices (no V-Sync control, no audio device in the container) |
| Web export (single-thread) | `tools/web/export_web.sh` | ✅ wasm 35.4 MB (8.0 MB gzip), pck 5.1 MB |
| Web smoke test in Chromium | `tools/web/smoke_test.js` | ✅ boot 657 ms (localhost), menu → scene → click-to-move → Studio → Thai menu, **0 console errors** |
| GitHub Actions / Pages | `.github/workflows/web.yml` | ⏳ not run — no GitHub repository connected yet |
| Human play test with real mouse/keyboard | — | ⏳ owner to do (input is simulated in automated tests) |

### Performance (software rendering — NOT representative of a real PC)
Probe: `tests/perf/perf_probe.tscn` (iso scene + N animated characters, 1600×900).

| Characters | FPS | Frame ms avg / p95 / max | Draw calls | Texture memory |
|---:|---:|---|---:|---:|
| 1 | 43.3 | 23.1 / 26.2 / 28.7 | 69 | 29.0 MB |
| 10 | 37.4 | 26.7 / 31.0 / 38.8 | 87 | 29.8 MB |
| 50 | 24.8 | 40.3 / 45.2 / 49.8 | 141 | 33.1 MB |

Browser (SwiftShader CPU WebGL): 13.7 FPS average in the test scene. The 60 FPS target **has not been verified**: it needs a run on real hardware (owner PC; TEST_PLAN P1). Texture memory is already 29 MB for 14 frames at 512 px, which confirms the need for 256 px atlases before the 8-direction set (KNOWN_ISSUES W1).

### Bugs found and fixed in this verification
| # | Bug | Fix |
|---|---|---|
| 1 | Studio validation compared texture size with the **window** size (`size` resolved to `Control.size`), so the frame-size check could report false errors or miss real ones | uses the manifest frame size; covered by the strict lint |
| 2 | Starting to move in a new direction redrew the previous state in the new facing for one frame (false `idle_N` missing-asset warning, idle restart) | state is updated before facing; integration test asserts the first warning is `walk_N` |
| 3 | Test runner could not run frame-waiting tests and printed the node name instead of the test name | `await` each test; prints the test method |
| 4 | 12 GDScript warnings (integer division, shadowed names, `log` built-in) | fixed; strict lint added to CI |
| 5 | Web build: UI symbols drawn as boxes, F-keys taken by browsers, file dialogs useless (found in W0) | ASCII glyphs, 1/2/3 aliases, file import disabled on web |

#### Phase 01 acceptance criteria (master prompt section 40) — evidence
| # | Criterion | Status | Evidence |
|---|---|---|---|
| 1 | Project opens and displays | ✅ | clean-clone import; desktop + web screenshots |
| 2 | Official Male Novice asset | ✅ | `test_novice_manifest_loads`; frames byte-identical to the pack |
| 3 | Transparent background correct | ✅ | audit: corner α=0 on all frames; magenta check screenshot. Idle edges are 1-bit (A1) |
| 4 | No stretching | ✅ | uniform positive scale asserted in scene, Studio and renderer tests |
| 5 | Idle 6 frames | ✅ | `test_idle_six_frames_loop`: all 6 shown in the real scene |
| 6 | Walk 8 frames | ✅ | `test_se_route_walk_and_return_to_idle`: all 8 shown while walking |
| 7 | Loops | ✅ | wrap-around observed for idle and walk |
| 8 | Idle ↔ Walk switching | ✅ | scene route (idle→walk→idle) + Studio transition test (`idle_SE, walk_SE, idle_SE`) |
| 9 | Pivot does not jitter | ⚠️ partial | pivot offset constant on every walk frame and the node origin never moves (tested). Visible pops come from the art: different proportions/pauldron side (A2, A3) and walk frame 3 lifted 21 px (A4) |
| 10 | FPS adjustable | ✅ | Studio FPS slider test (20 fps → 20.0) |
| 11 | Scale adjustable | ✅ | Studio scale slider test |
| 12 | Different backgrounds | ✅ | all 10 backgrounds selected in test, screenshots |
| 13 | Isometric camera | ✅ | 2:1 projection tests; camera follows/zooms |
| 14 | Walk SE in the test scene | ✅ | route reaches x=6.00, drift < 0.02 tile, facing SE, 135 px/s measured |
| 15 | Shadow & feet agree with ground | ⚠️ partial | shadow at the pivot; horizontal foot speed calibrated; the walk art travels horizontally, so feet slide ~6–7 px/frame vertically on the diagonal (A5) |
| 16 | Missing asset list | ✅ | ASSET_REQUIREMENTS.md, Studio matrix, HUD banner (tested) |
| 17 | No blocking errors | ✅ | 0 script errors in import, lint, tests, desktop and web runs |
| 18 | How to open/test documented | ✅ | README.md, TEST_PLAN.md, section below |

Also verified: collision with props and map edges (`test_collision_props_and_map_bounds`), Y-sort depth and occlusion fade (`test_depth_sort_and_occlusion`), missing directions never mirrored (`test_missing_direction_never_mirrored`).

