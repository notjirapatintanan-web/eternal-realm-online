# Changelog

## [0.7.4] - 2026-12-13
### Changed — Walk V14 installed (owner approved)
- **Walk V14** (`Eternal_Realm_Walk_V14.zip`, pack folder copied unchanged to `res://NoviceWalkV14/`, all 8 sheet and 224 cell hashes verified against its manifest) replaces the walk in **all 8 directions, SE included**: 28 frames per direction (00–27), 25 fps (40 ms), loop 1.12 s, cell 384×512, pivot (192, 472) from the pack, scale 1.0. The game uses the pack's PNG sheets through the existing manifest renderer (sheet slicing); the pack's demo `project.godot` was not used and `walk_v14.tres` / `walk_v14.gd` / `walk_only.tscn` are kept unmodified but are not used at runtime.
- Only `animations.walk` in `assets/characters/novice_male/manifest.json` changed (checked key by key); idle / run / attack / hit / death, speeds, collision, shadow, combat and network are untouched. `data/animation/animation_states.json`: walk `target_frames` 8 → 28 (one number).
- **Rollback kept:** the previous walk (SE prototype + Walk V2) is saved in `assets/characters/novice_male/walk_sets/pre_v14.json`; its frame files are still on disk. `tools/assets/switch_walk_set.py pre_v14|v14|--list` switches sets.
- **Turning keeps the walk cycle:** a change of direction inside the same looping animation keeps the frame and its progress (`set_frame_and_progress`), instead of restarting at frame 0. A new walk after idle starts at frame 0.
- Runtime copies: each sheet is scaled once, uniformly, to 0.75 (2016×1536, cells 288×384; no per-frame crop, no flip) by `tools/assets/trim_runtime_frames.py`, which now also removes stale runtime files. The 512/384 px masters stay out of the web export (`NoviceWalkV14/*` excluded).
- Manifest support for sheet-only directions with their own cell size (`frame_size_for`, `sheet_path`, `frame_count` from the sheet); Character Preview Studio validates the delivered sheet size per direction.
### Added
- `tests/unit/test_walk_v14.gd` (9 tests): every frame equals the pack pixels (rgba sha256), 28 distinct frames, timing / loop / pivot, runtime copy keeps each silhouette (≤ 3 px), pivot and scale restored on every animation switch, turning keeps frame + progress, keyboard (move actions) in 8 directions at 25 fps then idle of that direction, continuous turning without restarts, click-to-move ends on the idle of the last direction, other animations untouched.
- In-game recorder `tests/capture/capture_walk_v14.tscn` (`--fixed-fps 50`, real Greenwood map) and `tools/assets/make_walk_v14_gifs.py` (MP4 + GIF, normal speed and 0.5× for N / SE / SW).
### Measured
- `index.pck` 47.2 → 58.3 MB. Greenwood texture memory (llvmpipe) 155 → **251 MB** (8 sheets × 28 frames). Web smoke test 6/6, 0 console errors.

## [0.7.3] - 2026-12-12
### Added — Male Novice in 8 directions (owner packs, draft status)
- **7-direction draft pack** (`Eternal_Realm_Novice_7_Direction_Animation_Draft_V1`): idle 6, run 6, attack 9, hit 4 frames for N, NE, E, S, SW, W, NW (real delivered counts, no frame duplicated). Imported byte-for-byte by `tools/assets/import_novice_direction_pack.py` as manifest status `draft`; per-direction pivot (median torso axis + ground line) and `scale_correction` (the drafts are drawn 12–16 % smaller than SE; matched to the tallest SE frame of the same animation, clamped ±6 % of the animation median). Death is **not** in the pack as frames (source sheet only) → SE death for every direction, still listed as missing.
- **Walk V2** (`Eternal_Realm_Male_Novice_Walk_7_Directions_V2`): 8 frames for each of the 7 directions (56 unique frames), replaces the 7-frame draft walk; pivot (256, 490) from the pack (measured within 6 px); scale 0.97–1.00 (already matches SE). Walk is now complete in 8 directions (64 frames, SE unchanged).
- Pack documents, source sheets and previews archived in `assets/characters/novice_male/_source/<pack>/` with the zip sha256 (zips not committed: GitHub file limit / duplicates).
- **Animation debug panel** (G key, left of the screen): state, locomotion, facing (+ lock), requested and shown animation key, frame n/N, playback speed, art status (draft / prototype), pivot, scale, missing asset.
- Character Preview Studio marks draft cells with `d`; size checks use the delivered master, not the runtime copy.
- Tests: `test_player_facing_8dir` (+3: every direction walks with its own frames, stops on the idle of that direction and never restarts mid-cycle; run + attack in 8 directions in the real game; per-direction size vs SE and feet on the pivot line), updated manifest / renderer / studio / scene tests. Capture `tests/capture/capture_8dir_actions.tscn`.
### Fixed
- **Attack / hit playback length used the first direction listed in the manifest** (was always SE; would have been N with the new packs) — it now uses the direction actually shown, so the 9-frame draft swings and the 10-frame SE swing both fit the simulation's attack time.
- Alpha-quality check (1-bit edges) and frame-size validation now read the delivered master, not the resampled runtime copy (`FrameLoader.master_image`, `source_size`, `source_alpha` in `data/animation/frame_trim.json`).
### Changed
- Male Novice frames use trimmed **384 px runtime copies** (`tools/assets/trim_runtime_frames.py`; masters untouched and excluded from the web export). Without this the 277 frames would need ≈390 MB of texture memory; measured in Greenwood (llvmpipe): **113 → 155 MB**. `index.pck` 25.8 → 47.2 MB (lossless, quality first).
- The direction stills (0.7.2) are no longer shown for idle/walk/run/attack/hit; they remain the fallback if a direction is removed.

## [0.7.2] - 2026-12-12
### Added (owner approval: use the 8-direction draft for now)
- **Placeholder stills for the 7 missing directions** of the Male Novice (N, NE, E, S, SW, W, NW), cut from the owner's `reference/novice_male_8dir_turnaround_draft.webp` (already transparent) by `tools/assets/make_direction_stills.py`: crop, scale to the idle SE height (474 px), ground pivot (256, 490); 512×512 PNG in `assets/characters/novice_male/still/`. The draft file is untouched. Manifest animation `still` with `"placeholder": true`.
- The renderer shows the still of the real facing when a state has no frames for it (data: `use_direction_still` per state, `direction_still_animation` in `animation_states.json`); **death** keeps the real SE death frames (a standing still is never used for death). SE keeps all real animations. Never mirrored.
- On screen: "PLACEHOLDER (still)" under the feet; HUD notice EN/TH (`GAME_STILL_DIR`). Character Preview Studio lists the stills as a PH row and does not count them as delivered.
### Changed
- Tests that expected the SE fallback now expect the still; the in-scene attack-timing test attacks a slime to the SE (the only direction with real attack frames).

## [0.7.1] - 2026-12-12
### Fixed / investigated (owner report: "the Novice always faces the same way")
- **Root cause:** not code — the 8-direction logic works in every layer (simulation → animation state machine → renderer, offline and online), but only **SE** frames exist for the Male Novice, so every direction is drawn with the SE frames (by rule: never mirror). Proven by the new test suite `test_player_facing_8dir` (WASD 8 directions, idle keeps last facing, click path turns per segment, attack turns to a target behind, new manifest directions are used without code change, delivered-directions report).
- **Facing lock during attacks** (data: `lock_facing` in `data/animation/animation_states.json` and the monster file): a target crossing a direction boundary mid-swing no longer restarts the swing in another direction; the new facing is applied after it.
- **Pressing a direction into a wall now turns the character** (was: kept the old facing when blocked).
- **Missing direction is visible:** gold ground arrow under the Novice shows the real facing whenever that direction has no art; HUD notice in EN/TH (`GAME_MISSING_DIR`).
- Capture `tests/capture/capture_facing.tscn`; two old strict-lint warnings in `test_corrupted_slime.gd`.

## [0.7.0-phase03] - 2026-12-12
### Added (Phase 03 — Multiplayer foundation)
- **Supabase backend** (new free project, Singapore): migrations `supabase/migrations/20261212100000_w1_accounts_characters.sql`, `…100100_w1_banned_words_seed.sql` — `characters` (3 slots, name rules + banned words, case-insensitive unique names, save jsonb, lease), `game_servers`, RLS on every table, server role via `app_metadata`. RLS test script `supabase/tests/w1_rls_test.sql`.
- **Online lobby** (main menu → *Play Online*): sign in / create account (Supabase Auth), list 3 character slots, create (live name check, Novice only, female disabled with reason: no art) and delete (type the name to confirm), pick a server, enter the world, sign out. EN/TH (~75 new strings).
- **Authoritative zone server** (`server/`, Godot headless, WebSocket JSON protocol v1): one `WorldSim` zone per map, JWT verification, character leases (duplicate-login protection), whitelisted intents, 15 Hz snapshots, chat, portal/teleport/respawn transfers between zones, saves every 30 s / on map change / on logout, `game_servers` heartbeat, rate limits and timeouts. Run with `server/run_server.sh` or `server/run_server_windows.bat` + `.env`.
- **Online client:** `Online` autoload, `NetClient` (auto-reconnect 1/2/4/8/15 s, fatal errors end the session), `NetSim` (interpolated mirror of the zone; same API as WorldSim so the game scene/HUD are reused), other players drawn with name tags, chat box (Enter), connection banner.
- `WorldSim` zone mode (many players per map) — single-player mode unchanged.
- Tests: `test_zone_multiplayer_p03` (5), `test_zone_server_net_p03` (3, real WebSockets), `test_online_accounts_p03` (3, name rules / codec / lobby); live test `tests/live/live_two_players.tscn`; browser two-tab test `tools/web/online_test.js`; capture `tests/capture/capture_online.tscn`.
### Changed
- `SupabaseClient` moved to `shared/net/` (server reuses it); honours HTTPS_PROXY / CA bundle on desktop; no gzip on web (fixed a `stream_peer_gzip` error in the browser).
- Main menu gained *Play Online*; web smoke test coordinates updated.
- Export excludes `server/*` and `data/config/server.json`.

## [0.6.0-greenwood-g05] - 2026-12-12
### Added (Greenwood G05 — World Builder Studio, 06 prompt section 17)
- **World Builder Studio** (`tools/world_builder_studio/`, main menu → *World Builder Studio (local)*, desktop editor binary only, not in the web build): create/open/duplicate/resize maps; paint/erase ground tiles from the owner's atlas; paint collision; place/move/scale/flip/duplicate/delete objects from the searchable asset library; NPCs, monster spawns, portals, safe/PvP zones, standalone lights and spawn points; layer toggles; undo/redo (50 steps); import/export JSON; **Playtest** of the draft in the real game (nothing saved); **Validate** (content rules + reachability) → **Publish** with version history, **Rollback** and audit log. Rotation is disabled with the reason shown (single-view painted art). See docs/greenwood/WORLD_BUILDER_PLAN.md.
- Map field `lights` (standalone lights, rendered by `EnvEffects`) and `edited_by_world_builder`; the layout generator refuses to overwrite a studio-edited map without `--force`.
- **Art brief** `docs/ART_BRIEF_G05.md` (11 NPCs, dirt tiles, painted VFX: sizes, pivots, folders, suggested looks, prompt template) and **NPC art drop-in**: `assets/npcs/<npc_id>/manifest.json` + `portrait.png` are used automatically (`NpcArt`); the dialogue window now has a portrait frame ("PORTRAIT (PH)" until art exists).
- Tests: `test_world_builder_g05` (8 tests, 179 checks, all file writes in a user:// sandbox); capture `tests/capture/capture_world_builder.tscn`.

## [0.5.0-greenwood-g04] - 2026-12-12
### Added (Greenwood G04 — visual enhancement, 06 prompt section 14/15)
- **Environment effects** (`client/world/env_effects.gd`, data in `maps/greenwood_village/effects.json` → map `effect_types` / `objects[].effects` / `ambient`): warm lantern light (6 posts + tavern lamp), window light (25 windows), blacksmith forge fire with flicker and embers, potion-shop glow, chimney smoke on all 10 buildings, falling leaves from the 12 trees, floating dust motes, drifting ground mist (denser at the map edge), wind sway of trees/ferns/grass (shader, the ground pivot never moves), soft contact shadows. Emitters are authored in each sprite's own pixel space, so they follow scale/offset.
- **Falling-leaf textures cut from the owner's tree sprites** (the single leaves painted at each tree's foot; importer `fallen_leaves`), no new art; all other effects use soft engine gradients over the art.
- **Lighting presets** (`data/config/lighting.json`): Day / Dusk / Night tint + light strength, prepared for the future day/night cycle; previewable from the in-game menu. HUD is never tinted.
- **Display settings** (`client/settings/user_settings.gd`, `user://settings.cfg`): Effects Off / Low / High and the lighting preview, in the Esc menu, remembered between sessions.
- **Camera polish** (`data/config/camera.json`): smooth mouse-wheel zoom with limits (0.6–2.2), bounds = map + margin, follow smoothing from data.
- Tests: `test_greenwood_g04` (6 tests); capture adds dusk/night shots and the quality-level counts.
### Performance
- **Trimmed runtime frames for the Corrupted Slime** (`tools/assets/trim_runtime_frames.py`, `data/animation/frame_trim.json`): same 256 px runtime size as before, transparent border cut off (27 % of the area remains); `FrameLoader` restores the full canvas with an AtlasTexture margin, so pivot, size and depth sorting are unchanged. The untrimmed masters stay in the repo for the editor/GM Studio but are excluded from the web export. Desktop probe: texture memory **183 → 113 MB**; `index.pck` 25.8 → 24.9 MB.
### Fixed
- Web smoke test clicked "Lighting" instead of "Save and return to main menu" after the menu gained two buttons (test coordinates only).

## [0.4.0-greenwood-g03] - 2026-12-12
### Added
- **Greenwood G03 — town services:** 11 NPCs on the 10 layout role markers + Sister Maren (`data/content/npcs.json` schema 2: role, EN/TH dialogue, services, planned services, `art_status: missing`).
- **NPC shops** (`data/content/shops.json`, `ShopPanel`): Potions, General Goods, Blacksmith, Inn. Buy with quantity, sell 1 / sell all, Rare+ sale asks for confirmation; prices and stock validated by ContentDB (buy price > sell price); sell price = item sell × rarity multiplier (`balance.economy`). `WorldSim.cmd_shop_buy/cmd_shop_sell` decide everything (range, gold, stock, space, tradeable/bound/quest items).
- **Teleport Master** (`cmd_teleport`): Greenwood Outskirts for 20 Gold; Mystic Forest shown **disabled** (Lv 10, map not built).
- **Training Ground slimes:** 6 Corrupted Slimes at the 3 layout spawns (2 each), territory = the Training Ground: they never leave it, never enter the safe zone, never chase across the bridge, respawn 12 s inside it.
- **Closed portals:** both layout portals drawn as closed rings with a label; walking in shows the reason once (no scene change).
- **Minimap markers + legend:** player, shops (gold), services (blue), other NPCs, monsters, open/closed portals, Training Ground outline.
- Planned NPC services (refine, repair, storage, class change, rest, quests, guild) appear as **disabled buttons with the phase that brings them**.
- Tests: `test_greenwood_g03` (10 tests); capture adds merchant dialogue, shop, teleport master and a Training Ground kill.
### Changed (engine-side fixes for the pack's art problems — no new art, owner pixels only)
- **Water (GV2):** a seamless water texture is derived from the pack's own river pixels (image quilting, `greenwood_water_surface.png`) and drawn as a slowly flowing water layer under the bank tiles.
- **Ground variety (GV3/GV4):** grass/cobble/dirt chosen in noise patches, brightness-matched tint, hashed mirror of ground tiles (environment only) → no checkerboard on lawns/roads. The Training Ground dirt still repeats (only one dirt tile exists).
- **Bridge front parapet (GV7):** the front railing is cut from the same bridge sprite with a polygon mask and depth-sorted separately, so it covers a character on the deck.
- **House size (GV6):** the 4 cottages use 5×5 footprints (from 3×3), so doors fit the 170 px character; two trees moved one cell to make room (`layout_overrides.json`, reasons recorded). Map revision 3.
- Bank decor (grass/stones from the pack) along the south bank.
### Fixed
- Mirrored ground tiles were culled by the renderer (negative-size rect) → black holes in the ground; now drawn with a mirrored transform.
- Item stack count was drawn outside the slot (right-aligned text used the wrong origin) in inventory, hotbar and shop.

## [0.3.0-greenwood-g02] - 2026-12-12
### Added
- Greenwood Village Complete Pack V1.0: sources archived unchanged; importer `tools/asset_importer/greenwood_slice.py` (40 objects, 14 decor, 62-tile atlas), world builder `tools/world_builder/build_greenwood.py`, validator `tools/asset_validator/validate_greenwood.py`; ASSET_MANIFEST, slice/validation reports, previews and 10×10 tile tests.
- 48×48 Greenwood Village from `05_Map_Layout.json` (map revision 2): `GroundLayer`, `EnvProp` (footprint depth sort + fade), `MapDebugOverlay` (G key: collision, zones, footprints, NPC/spawn/portal markers).
- `MapDef`: collision rows, blocking footprints, zones (`is_safe_at`), revision; saves store `map_rev`.
- Docs `docs/greenwood/*` (7 files); tests `test_greenwood_village` (9), capture `capture_greenwood`, perf `perf_greenwood`.
### Changed
- Old 24×24 placeholder village archived (`docs/archive/`); safe zone checked per position; NPCs moved to layout markers; South Entrance prototype link to the Outskirts; welcome/guide texts; minimap baked into one mesh (draw calls 813 → ~70); smoke test walks over the bridge.
### Fixed
- Strict-lint ternary type error in `monster_editor_model.gd` (already failing before); test lambdas that captured counters by value.


## [0.2.3-icons] - 2026-12-12
### Added
- World & Equipment pack v0.1: 24 item icons in `assets/icons/items/` + `icon_registry.json`; 18 icon-backed item records; `data/content/monster_registry.json` (10 IDs, 9 concept-only); monster concepts archived per monster; `data/animation/equipment_layers.json` (slot → layer → attachment point, no layer art yet); pack docs/concepts in `assets/_packs/world_equipment_v01/` (not imported/exported); test `test_world_equipment_pack`.
### Changed
- Existing items use the pack icons (both iron swords share one icon).

## [0.2.2-slime] - 2026-12-12
### Added
- Corrupted Slime asset pack v01: 288 frames (8 directions × idle 6, move 8, attack 8, hit 4, death 10) in `assets/monsters/corrupted_slime/`, project manifest (pivot 256,490, impact frame 4, death hold) generated by `tools/assets/convert_slime_pack.py`; frames imported at 256 px as lossy WebP 0.9 (renderer `tex_ratio` keeps pivots in 512 px units).
- Monster Animation Controller (`WorldViews.MonsterView`) driven by `data/animation/monster_animation_states.json`; "!" detect marker; G debug overlay now also shows monster pivot/hitbox/collision.
- Monster AI states Detect and Take damage (`detect_time`, `hit_stun`), per-monster attack timing (`attack_motion_time`, `attack_hit_delay`), no detection in safe zones; ContentDB validation for the new fields and level.
- Game Master Studio — Monster Editor (`tools/gm_studio/`), access gate `GmAccess`, audit log `data/gm_audit_log.jsonl`; excluded from the web export.
- Tests `test_corrupted_slime` (14); captures `capture_slime`, `capture_gm`; screenshots `slime_8dir_ring.gif`, `slime_8dir_attack_impact.jpg`, `game_slime_combat.gif`, `game_slime_attacks.jpg`, `game_slime_death_hold.jpg`, `gm_studio_monster_editor.jpg`.
### Changed
- Slime stays passive but now detects its attacker before fighting back (aggro_range 3 tiles applies when switched to aggressive); collision radius 0.4; welcome message no longer calls monster art a placeholder.
### Fixed
- B5: an aggressive-slime test build let two slimes kill a Lv 1 Novice (caught by the web smoke test); reverted to passive + Detect.
- CharacterRenderer supports frames imported smaller than the manifest frame size.

## [0.2.1-actions] - 2026-12-12
### Added
- Male Novice SE action pack v0.1: run (8), attack_normal (10), hit (4), death (10) imported into `assets/characters/novice_male/` (pack archived in `_source/`, idle/walk untouched) and merged into the manifest with pack FPS, loop/one-shot/hold, pivots, per-frame ground offsets and size corrections.
- Manifest fields `scale_correction` (per direction) and `hold_last_frame`; `attack_impact` event.
- Tests `test_action_animations` and `test_action_animations_in_scene`; capture `tests/capture/capture_actions.tscn`; in-game GIF `docs/screenshots/game_novice_actions_se.gif`.
### Changed
- Player animation flow: attack frames are timed to the simulation's swing (impact frame = damage moment, compressed with attack speed); hit reaction rules (no hit pose while moving or before the impact frame); death holds the last frame, no grey tint when real frames exist; the placeholder slash only appears when attack frames are missing.
- `balance.combat.attack_hit_delay` 0.30 → 0.45 s and `attack_motion_time` 0.55 → 0.90 s to match the delivered attack (10 × 90 ms, impact frame 6).
- Respawn panel waits 1.5 s and sits below the character so the death animation is visible.
- Tab with no monster within 10 tiles now says "No monster nearby" instead of "Invalid target"; the web smoke test walks into the field and requires EXP from combat (it could pass without fighting when spawns were far).
### Fixed
- `strict_gdscript.sh` failed when a tracked file was deleted in the working tree.

## [0.2.0-phase02] - 2026-12-12
Phase 02 — Core Gameplay (local prototype). Phase 01 + W0 approved by the owner.
### Added
- Data-driven content in `data/content/` with validation (`ContentDB`): balance, class Novice, EXP table 1–99 (`tools/content/gen_exp_table.py`), Corrupted Slime, 7 items, drop table, 2 NPCs, maps Greenwood Village + Greenwood Outskirts.
- `shared/` gameplay (no rendering, reusable by the Phase 03 server): `WorldSim` (fixed 30 Hz tick, deterministic seeded RNG, intent commands + events), `NavGrid` (A* + collision + sliding), `MapDef`, `StatBlock` (base/equipment/buff/final with limits), `CombatRules` (hit/miss/crit/damage), `Progression`, `Inventory`, `LootRoller` (drop chance separate from rarity).
- Monster AI idle/wander/chase/attack/return(leash)/dead/respawn; portals; NPC dialogue + healer; loot owner protection, expiry and atomic pickup; death penalty + respawn.
- Game scene + HUD: status, target frame, minimap, hotbar + EXP bar, system log, inventory (drag & drop, split, sort, tooltips with comparison, Rare+ drop confirmation), equipment/status, dialogue, death and menu windows. EN/TH strings (121).
- Local save (`LocalSave`): autosave + Continue / New character on the main menu.
- Tests: content rules, WorldSim, game-scene integration, LocalSave (56 tests / 379 checks total); `tests/capture/capture_game.tscn`; web smoke test now plays the game and checks save persistence across a page reload.
### Changed
- `MovementModel.move_to(point, brake)` for path waypoints; props fade for monsters/loot too; main menu gains Play/Continue, save info and New character.
### Fixed
- Browser save lost when the page was reloaded right after saving (IndexedDB is asynchronous) → saves are mirrored to localStorage and the newest copy is loaded.
- Phase 01 capture tool did not create its `route/` folder.

## [0.1.3-launchers] - 2026-12-12
### Added
- Double-click launchers in the web build (`START_WINDOWS.bat`, `START_MAC.command`, `START_LINUX.sh`, `README_TH.txt`) for testing Option B without typing commands.
### Fixed
- `export_web.sh` writes `build/.gdignore` so Godot no longer imports files inside `build/web`.

## 0.1.2-verify — 2026-12-11
Phase 01 + W0 verification pass (no new phase started)

### Fixed
- Studio validation compared frame textures with the window size instead of the manifest frame size.
- One-frame redraw of the previous state in a new facing when starting to move (false missing-asset warning).
- Test runner: frame-waiting (async) tests now awaited; test names printed correctly.
- 12 GDScript warnings (integer division, shadowed variables, built-in name `log`).

### Added
- Integration tests in the real scenes: idle/walk frame coverage and looping, SE route (speed, line, transitions, footsteps), collision with props and map edges, Y-sort/occlusion, missing directions never mirrored, Studio controls (FPS/scale/zoom/backgrounds/toggles/step), Idle→Walk→Idle transition, scene-switch leak probe. 27 tests / 185 checks.
- `tools/ci/strict_gdscript.sh` (warnings as errors) — also in CI.
- `tests/perf/perf_probe.tscn` (1/10/50 characters); test scene prints an FPS summary to the console on exit (works in web builds).
- Web smoke test also checks the Thai menu.

## 0.1.1-w0 — 2026-12-11
W0 Web foundation (platform changed to browser game by owner directive)

### Added
- Web export preset (single-thread, WebGL 2), `tools/web/` export, serve and Chromium smoke-test scripts.
- GitHub Actions: secret check, unit tests, Web export, GitHub Pages deploy.
- `tools/ci/check_secrets.sh`, `.env.example`, docs/WEB_PLATFORM_PLAN.md (compatibility audit, Supabase/RLS design, server design, revised roadmap).

### Changed
- UI glyphs the web build cannot draw replaced with ASCII; Studio file import disabled on web; 1/2/3 aliases for F1–F3.
- CLAUDE.md, architecture, security, test plan and status docs updated for the browser platform.

## 0.1.0-phase01 — 2026-12-11
Phase 01 — Character & Visual Vertical Slice (awaiting owner review)

### Added
- Godot 4.3 project (GL Compatibility), main menu with English/Thai toggle (Noto Sans Thai, OFL).
- Official Male Novice asset import: 6 idle + 8 walk SE frames renamed to the naming convention; original pack kept untouched in `_source/`; reference/concept images archived.
- Character manifest schema v1 + in-memory conversion of the owner's pack manifest.
- `CharacterRenderer`: per-animation ground pivot, uniform scale, mipmapped filtering, ground shadow, hitbox/collision/pivot/bounds overlays, onion skin, animation events, explicit missing-asset fallback (never mirrored).
- `AnimationStateMachine` (13 states, priorities/interrupts from `data/animation/animation_states.json`).
- `MovementModel` (world-space, click-to-move + WASD, accel/decel, arrival); walk speed calibrated to the delivered walk cycle (135 px/s).
- Isometric test scene: placeholder ground + props, Y-sort depth, occlusion fade, collision, camera follow/zoom, HUD with live asset status, SE route test.
- Character Preview Studio: character/animation/8-direction selection, play/pause/step, FPS, scale, zoom, 10 backgrounds, grid, pivot, hitbox, collision, bounds, shadow, onion skin, ground-motion foot-slide check, Idle→Walk→Idle transition test, manifest import, sprite-sheet import, validation matrix, layer-order panel, log.
- Python asset audit tool (`tools/asset_audit/audit_character.py`) and report.
- Headless test runner (19 tests) and Xvfb visual capture script.
- Project documentation set.
