# Project Status

**Platform:** browser-based MMORPG (owner directive 2026-12-11) — see WEB_PLATFORM_PLAN.md.
**Current milestone:** Phase 01 (character vertical slice) + **W0 Web foundation** — *done, waiting for owner review/approval of the plan.*
**Next (proposed, not started):** W1 Accounts & characters (Supabase) → W2 Multiplayer foundation → W3 Core gameplay on the server.
Last updated: 2026-12-11

## Completed
- Development environment: Godot 4.3 stable, GL Compatibility renderer; verified headless and under Xvfb (Mesa llvmpipe software GL).
- Official asset intake: ZIP extracted, README + manifest read, all 14 frames + 2 sheets + GIFs inspected; reference sheet, concept art and 8-direction turnaround archived in `assets/characters/novice_male/{concept,reference}`.
- Asset structure + naming convention; manifest v1 with per-animation pivots.
- Character rendering system, animation state machine, movement model (see TECHNICAL_ARCHITECTURE.md).
- Character Preview Studio (all section-09 features; equipment swapping shown as unavailable — no layer assets).
- Isometric test scene with SE walking, depth sorting, occlusion, collision, shadow.
- Asset audit tool + report (`docs/reports/asset_audit_novice_male.md`).
- 19 automated tests; visual capture screenshots in `docs/screenshots/`.

## W0 Web foundation (2026-12-11)
- Web export preset "Web" (single-thread, WebGL 2) — exported and run in headless Chromium: boot ~0.7 s from localhost, menu / test scene / click-to-move / Studio work, **0 console errors**.
- Fixed for web: symbol glyphs (no system fonts in browsers), Studio file import disabled on web, 1/2/3 shortcut aliases for F1–F3.
- `.github/workflows/web.yml`: secret check → import → unit tests → export → GitHub Pages deploy. **Not run on GitHub yet** (no repository connected).
- `tools/ci/check_secrets.sh` (tested: passes on the repo, fails on a planted fake key), `.env.example`, `tools/web/{export_web.sh,serve.py,smoke_test.js}`.
- Plan, Supabase schema/RLS design, server design: WEB_PLATFORM_PLAN.md.

## In progress
- Nothing. Stopped at the milestone as required.

## Pending (Phase 02+, not started)
8-direction movement (blocked on art), pathfinding, portals, town/field maps, monster, combat, EXP/level, items/inventory, NPC, local save/load; then multiplayer (Phase 03).

## Missing assets (summary — full list in ASSET_REQUIREMENTS.md)
- Male Novice: idle + walk for N, NE, E, S, SW, W, NW (98 frames); run, attack, hit, death × 8 directions (256 frames). 14 of 368 core frames delivered.
- Corrections to delivered frames (see Known issues A1–A5).
- Portrait, environment tiles/props, UI art, audio: none delivered (placeholders in use, labelled).

## Known issues (top)
- A1 Idle frames have 1-bit alpha (jagged edges).
- A2 Idle wears the pauldron on the RIGHT shoulder; walk, reference sheet and turnaround have it on the LEFT.
- A3 Idle is drawn chibi (big head), walk is semi-realistic → visible proportion pop on Idle↔Walk.
- A4 Walk frame 3 has no foot on the ground (lifted ~21 px) → small hop.
- A5 Walk cycle is drawn moving horizontally; on the 2:1 SE diagonal the planted foot slides ~6–7 px/frame vertically.
Full list: KNOWN_ISSUES.md.

## Test results (2026-12-11, this container)
| Check | Result |
|---|---|
| `godot --headless … run_tests.tscn` | **19 tests / 138 checks, 0 failed** |
| All three scenes start headless for 120 frames | no script errors |
| Xvfb capture (`tests/capture`) | 9 screenshots + 48-frame SE route sequence, no script errors |
| Asset audit | 0 errors, 2 warning groups (A1, A4) + manual findings A2, A3, A5 |
| Performance | **Not measured.** Only software rendering (llvmpipe) was available: 11–26 FPS there is not representative. Needs a run on the owner's PC. |
| Manual mouse/keyboard play | Not done by a human yet. Movement was driven programmatically (`move_to_screen`) in captures; input mapping is covered by direction tests. |

## Phase 01 acceptance criteria (section 40)
| # | Criterion | Status |
|---|---|---|
| 1 | Project opens and displays | ✅ |
| 2 | Uses official Male Novice asset | ✅ |
| 3 | Transparent background correct | ✅ (corners α=0; idle edges 1-bit → A1) |
| 4 | No stretching | ✅ uniform scale (tested) |
| 5 | Idle 6 frames | ✅ |
| 6 | Walk 8 frames | ✅ |
| 7 | Loops | ✅ |
| 8 | Idle ↔ Walk switching | ✅ (Studio transition test + scene) |
| 9 | Pivot does not jitter | ⚠️ Ground pivot is constant (tested); visible pose/size pop comes from the art (A2, A3) and walk frame 3 hop (A4) |
| 10 | FPS adjustable | ✅ |
| 11 | Scale adjustable | ✅ |
| 12 | Different backgrounds | ✅ 10 options |
| 13 | Isometric camera | ✅ 2:1 |
| 14 | Walk SE in test scene | ✅ (F3 route, GIF in screenshots) |
| 15 | Shadow & feet agree with ground | ⚠️ Shadow on pivot ✅; horizontal foot speed calibrated; vertical slide from A5 |
| 16 | Missing asset list | ✅ ASSET_REQUIREMENTS.md + Studio matrix |
| 17 | No blocking errors | ✅ |
| 18 | How to open/test documented | ✅ README.md, TEST_PLAN.md |

8-direction animation is **not** complete — only SE exists.

## Web test results (2026-12-11)
| Check | Result |
|---|---|
| Web export (Godot 4.3, web_nothreads) | ✅ index.wasm 35.4 MB, index.pck 5.1 MB |
| Chromium smoke test (`tools/web/smoke_test.js`) | ✅ booted, 0 errors; screenshots of menu, scene, walking, Studio |
| GitHub Actions run / Pages URL | ⏳ not possible yet — needs the GitHub repo |
| Supabase, auth, server, multiplayer | ⏳ not started (W1/W2) |

## Next recommended step
1. Owner opens the project on their PC (README), plays both scenes, and reviews the findings.
2. Owner decides the canonical look (recommend: walk/reference-sheet proportions, pauldron on left shoulder) and commissions corrected idle SE + remaining directions per ASSET_REQUIREMENTS.md.
3. On approval, start Phase 02 with SE-only gameplay while art for other directions is produced.
