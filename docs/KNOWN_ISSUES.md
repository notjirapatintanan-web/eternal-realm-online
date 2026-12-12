# Known Issues

Last verified: 2026-12-12 (Phase 02 test pass).

## Fixed in the verification pass
| ID | Issue |
|---|---|
| F1 | Studio frame-size validation compared against the window size |
| F2 | One-frame redraw of the old state in a new facing (false `idle_N` warning) when starting to move |
| F3 | Test runner did not await async tests / printed wrong names |
| F4 | 12 GDScript warnings |

## Art assets (owner action needed)
| ID | Severity | Asset | Issue | Evidence | Request |
|---|---|---|---|---|---|
| A1 | Medium | idle SE (all 6) | 1-bit alpha (indexed GIF origin) → stair-stepped edges, worse on light backgrounds | audit: alpha levels = 2; Studio validation warning | Re-export from the source painting as 8-bit-alpha PNG |
| A2 | High | idle SE | Pauldron on the character's **right** shoulder; walk SE, reference sheet and 8-dir turnaround show it on the **left** | visual comparison; `docs/screenshots/studio_idle_se.jpg` vs walk | Redraw idle with the pauldron on the left shoulder |
| A3 | High | idle vs walk SE | Different proportions: idle is chibi (~4.5 heads), walk ~6 heads. Same silhouette height (ratio 0.99) so heads/limbs pop on transition | screenshots, route GIF | Pick one canonical proportion (recommend reference sheet/walk) and redo the other |
| A4 | Medium | walk SE #3 | No foot touches the ground: lowest solid pixel y=467 vs ground line 488 → 21 px hop (≈8 px on screen) | audit warning | Keep the support foot planted in the passing pose |
| A5 | Medium | walk SE (cycle) | Planted foot moves straight left in the frame (Δy≈0, ~37 px/frame); walking along the iso SE diagonal needs Δy = Δx/2, so feet slide ~6–7 px/frame vertically in game | `tools/asset_audit` foot tracking; README of movement.json | Animate the walk travelling along the 2:1 diagonal, or provide in-place walk aligned to iso ground |
| A6 | Low | idle SE | Body sways ~13 px horizontally at the head across the loop | audit head-x spread | Acceptable for breathing; confirm intent |
| A7 | Info | 2.gif (8-frame idle variant, 443 px) | Not in the pack; archived as `reference/novice_male_idle_se_alt_draft_8f.gif` and unused | — | Say if it should replace the 6-frame idle |
| A8 | Info | pack status | Pack README calls the art an "animation draft, not approved production asset" | README.txt | Treat everything as prototype until approved |

## Engineering
| ID | Issue | Plan |
|---|---|---|
| V1 | Performance only measured with software rendering (llvmpipe 43 FPS with 1 character, 25 FPS with 50; SwiftShader browser 13.7 FPS). 60 FPS target unverified | owner PC run (TEST_PLAN P1) |
| V2 | Ground speed is uniform in world space, so screen speed depends on direction (SE/NW 135 px/s, E/W 170 px/s, N/S 85 px/s). Walk art for each direction must match its screen speed or feet will slide | documented in ASSET_REQUIREMENTS B; playback speed already scales with real speed |
| V3 | Running uses the walk frames at up to 1.6× speed (run art missing) → feet slide when running | run animation (ASSET_REQUIREMENTS B) |
| W1 | Full 8-direction set at 512 px would use ~368 MB of GPU memory per character type, too much for a browser | 256 px trimmed atlases (WEB_PLATFORM_PLAN §2) |
| W2 | Web download is ~35 MB wasm (~9 MB gzip) | custom export template without unused modules (later) |
| W3 | Thai typing in LineEdit not yet tested in browsers | test in W1 (character names) |
| W4 | GitHub Actions workflow written but not yet run on GitHub | needs repository |
| E1 | Missing directions/animations fall back to SE / the fallback chain, with an on-screen warning. Intentional until art exists. | Remove when art is delivered |
| E2 | Y-sort uses footprint centre; long multi-tile props (fences, ruin walls, houses) can sort wrongly at their ends; the fade makes it readable but not correct | Real environment art will be cut into tile-sized pieces (ASSET_REQUIREMENTS F) |
| E3 | Occlusion = fade the prop; no character silhouette shader yet | Phase 02 polish |
| E4 | ~~Click-to-move is straight-line~~ — **fixed in Phase 02** for the game scene (A* NavGrid). The Phase 01 iso test scene keeps straight-line movement on purpose (unchanged test bed) | — |
| E5 | Performance not measured on real GPU | Measure on owner PC (TEST_PLAN P1) |
| E6 | Studio "Import Sprite Sheet" adds to memory only (preview), does not write a manifest | By design for Phase 01; write-back in Game Master Studio (Phase 10) |
| E7 | Shadow is a static soft ellipse; no dynamic light yet | Lighting in Phase 02/06 |
| E8 | UI uses flat styled boxes, not final leather/metal art | UI art request in ASSET_REQUIREMENTS.md |

## Phase 02 (core gameplay prototype)
| ID | Issue | Plan |
|---|---|---|
| G1 | Monster, NPCs, item icons, ground, props, portal, slash/hit effects, portrait, UI frames are **placeholders** (labelled PLACEHOLDER/PH on screen) | ASSET_REQUIREMENTS J–M |
| G2 | No attack/hit/death frames for the Novice: the character keeps idle SE during attacks (slash effect PH) and lies as idle when dead (greyed + death panel) | Novice attack/hit/death art (ASSET_REQUIREMENTS B) |
| G3 | Moving in any direction except SE shows idle/walk SE + MISSING ASSET banner (never mirrored) | other directions (ASSET_REQUIREMENTS B) |
| G4 | Equipment changes stats only, not the character's look | modular layers (Phase 05, ASSET_REQUIREMENTS D) |
| G5 | Save is local to this browser/computer (IndexedDB + localStorage). Clearing site data deletes it; a player can edit it (single-player prototype only) | Phase 03: server + Supabase are authoritative |
| G6 | No job level, skills, MP use, shops, quests, chat, sound yet | Phases 03–06 per roadmap |
| G7 | Balance numbers (EXP curve, slime stats, drop rates) are first guesses, not playtested | owner feedback → edit `data/content/*.json` |
| G8 | Minimap is small and schematic (no map art) | polish with map art |
| G9 | Simulation RNG seed is random per session (deterministic for a given seed; tests fix the seed) | server owns the seed in Phase 03 |
| G10 | Performance only measured with software rendering in this container (llvmpipe ≈28 FPS game scene; SwiftShader ≈10 FPS) | owner PC measurement |
