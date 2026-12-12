# Project Status

**Platform:** browser-based MMORPG (owner directive 2026-12-11) — see WEB_PLATFORM_PLAN.md.
**Current milestone:** Phase 01 (character vertical slice) + W0 (Web foundation) — **verified 2026-12-11, waiting for owner sign-off.**
**Next (proposed, NOT started):** W1 Accounts & characters (Supabase) → W2 Multiplayer foundation → W3 server-side core gameplay. Nothing starts until the owner approves.
Last updated: 2026-12-11

## Verdict
Phase 01 software is complete and tested. 16 of 18 acceptance criteria pass fully. 2 pass partially (AC 9, AC 15) **because of problems in the delivered art**, not the code; they cannot be closed until corrected frames arrive (KNOWN_ISSUES A2–A5). The character is SE-only: **8-direction animation is not complete.**

## Verification run (2026-12-11, this container)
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

## Phase 01 acceptance criteria (master prompt section 40) — evidence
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

## Completed
- Phase 01: asset intake, manifest v1, renderer, state machine, movement, iso test scene, Character Preview Studio, asset audit, docs.
- W0: Web export (single-thread), web fixes, CI (secret scan, unit tests, strict lint, export, Pages deploy), browser smoke test, WEB_PLATFORM_PLAN.md.
- Verification pass (this update): integration/leak/performance probes, strict lint, 5 bug fixes.

## In progress
Nothing — stopped for owner review.

## Pending (needs approval)
W1 accounts & characters, W2 multiplayer, W3 server-side gameplay (WEB_PLATFORM_PLAN.md §5) and the owner decisions in §6 (GitHub repo, Supabase project, server hosting, slots/name rules).

## Missing assets (summary — full list in ASSET_REQUIREMENTS.md)
14 of 368 core frames delivered (idle + walk SE). Corrections needed for the delivered idle/walk (A1–A5). No portrait, environment, UI or audio art yet (labelled placeholders in use).

## How to check it yourself (owner)
**Option A — Godot editor (recommended, includes the desktop-only Studio import):**
1. Install Godot **4.3-stable** (standard, not .NET).
2. Unzip `EternalRealmOnline_phase01_verified.zip`, open Godot → Import → select `project.godot` → Import & Edit (first open imports assets, ~30 s).
3. Press **F5**. Menu → *Character Preview Studio* or *Isometric Test Scene*.

**Option B — browser build (what players will get):**
1. Unzip `EternalRealmOnline_web_build.zip`.
2. Double-click the launcher in that folder: `START_WINDOWS.bat` (Windows), `START_MAC.command` (macOS: right-click → Open the first time) or `./START_LINUX.sh`. It starts a local server and opens http://localhost:8060. Needs Python 3 (Windows: tick "Add python.exe to PATH"). Manual alternative: `python3 -m http.server 8060` in that folder. Opening `index.html` directly from disk does not work in browsers. Thai instructions: `README_TH.txt` in the zip.

Then follow the manual checklist in TEST_PLAN.md and please send back: FPS shown in the scene HUD, your CPU/GPU, and anything that looks wrong.

## Next recommended step
1. Owner play test (both options) and sign-off of Phase 01 + W0.
2. Art: decide the canonical look (recommend reference-sheet proportions, pauldron on the left shoulder) and commission corrected idle/walk SE, then the remaining directions.
3. Approve WEB_PLATFORM_PLAN.md and answer its §6 questions so W1 can start.
