# Known Issues

Last verified: 2026-12-12 (Phase 03 multiplayer foundation).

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

## Greenwood Village G01/G02 (received 2026-12-12) — art issues, owner action needed
| ID | Issue | Effect in game | Needed |
|---|---|---|---|
| GV1 | Ground tiles are 1.5–1.8:1 diamonds, not 2:1 | scaled uniformly (never squashed) → tiles overlap slightly, faint seams | 2:1 tiles (256×128 master) |
| GV2 | No seamless open-water tile, no south bank / corners | **mitigated (G03):** flowing water layer derived from the pack's river pixels; south bank uses pack decor | real water + bank set for final art |
| GV3 | Only one plain dirt tile | **partly mitigated:** tint noise + mirroring; Training Ground still shows a grid | 3+ dirt variants |
| GV4 | Grass variants differ in brightness | **fixed in engine (G03):** noise patches + brightness match | matched grass set (optional) |
| GV5 | Building art is ~1/3 of the resolution needed next to the 512 px Novice | buildings upscaled ×2.1–3.5 look soft | higher-resolution buildings |
| GV6 | Layout's 3×3 house footprints force small cottages (doors ~92 px vs 170 px character) | **fixed (G03):** houses on 5×5 footprints (layout override, documented); softness from upscaling remains (GV5) | — |
| GV7 | Bridge is one sprite, drawn under entities | **fixed (G03):** front parapet masked from the same sprite, sorted separately | separate railing layer (optional, cleaner edge) |
| GV8 | Bridge in the sheet runs along the other axis | mirrored horizontally (environment only, symmetric art; characters are never mirrored) | bridge drawn for this orientation (optional) |
| GV9 | Merchant, Warehouse, Class Trainer, Inn have no own art | visual reuse of cottages (06 §05 allows for prototypes) | dedicated buildings |
| GV10 | 8 tiles are not diamond-shaped (cliffs, cobble T, …) | Needs Alignment, not used | re-cut / redraw |
| GV11 | Residual red/yellow edge pixels (1848 px, mostly real red leaves) | barely visible on some trees | cleaner source sheet with real alpha |
| GV12 | NPCs have no art | labelled "NPC (PH)" figures on the role markers | 11 NPC sprites (idle, 8 dir or at least S/SE) + portraits |
| GV13 | 288 slime frames (256 px) load in the village | **fixed in G04:** trimmed runtime frames, texture memory 183 → 113 MB; the 512 px Novice frames (63 % used) remain the largest share | atlas/compression for the Novice when more directions arrive |
| GV14 | Effects use engine gradients (glow, smoke, mist, dust) | readable, subtle; leaves use owner pixels | painted VFX sheets (smoke, fire, embers, glow) for final art |
| GV15 | Effects cost FPS on weak GPUs (llvmpipe 19.6 → 17.5 FPS) | Effects Low/Off setting | owner FPS measurement on real hardware |

## Greenwood G05 — World Builder Studio (engineering notes)
- WB1: terrain-type rows (grass/road/water metadata) and the river surface are not editable in the studio yet (kept; cropped on resize).
- WB2: object footprint/pivot come from ASSET_MANIFEST; the studio does not edit them.
- WB3: local single-user tool; server-side roles (RBAC) and multi-editor locking come with Phase 03.
- WB4: the studio has been exercised by automated tests and a scripted real-window capture, not yet by a person.
- WB5: once a map is published from the studio, `build_greenwood.py` refuses to regenerate it without `--force` (by design, protects edits).

## Greenwood Village G01/G02 — engineering notes
- G03 fixed: mirrored ground tiles were culled (black holes) → mirrored transform; item stack counts drawn outside the slot → fixed.
- Training Ground slimes are passive (Phase 02 balance); aggro never crosses into the safe zone.
- GV-E1: the layout's 2 portals are disabled (06 §16); a **prototype link** at the South Entrance leads to the old Greenwood Outskirts until G03. NPC markers beyond Old Bram / Sister Maren are metadata only (G key).
- GV-E2: saves from the old 24×24 village keep level/items but the position is reset to the spawn (map revision check).
- GV-E3: web data grew to 25.5 MB `index.pck` (+6.3 MB). Texture atlases/streaming are needed before more maps.
- GV-E4: performance measured only with software rendering here (avg 23 FPS llvmpipe) — needs a real-PC measurement.

## World & Equipment pack v0.1 (received 2026-12-12)
| ID | Severity | Issue | Request |
|---|---|---|---|
| WE1 | Low | Icons are opaque RGB with a painted frame baked in; fine for inventory cells, but cannot be used on the ground, in tooltips on other backgrounds, or with rarity frames without double borders | Transparent (RGBA) icon versions without frame |
| WE2 | Low | No icon for Worn Leather Coat (chest) or Padded Leather Gloves; Sturdy and Novice iron swords share one icon | 3 icons |
| WE3 | Info | 9 of 10 monsters are concept art only (opaque background, single pose) — not usable in game | Sprite packs like the slime's |
| WE4 | Info | Weapon/armor sheets are concepts, not aligned layers — equipment visuals stay off | Direction-specific layer frames + attachment points |
| WE5 | Info | 18 new items are not obtainable yet (no shop/drop uses them) | Owner/GM decides drops & prices (GM Studio item editor is Phase 10) |

## Corrupted Slime pack v01 (received 2026-12-12)
Checked with frame measurements over all 288 frames and in the game (8-direction ring capture + real combat capture, `docs/screenshots/slime_8dir_ring.gif`, `game_slime_combat.gif`).

| ID | Severity | Issue | Handled in engine? | Request |
|---|---|---|---|---|
| SL1 | Medium | The pack's own notes say all motion frames are **derived by squash/stretch, shear, lunge, hop and collapse** of one illustration per direction — no hand-drawn animation poses. Reads well at game size, but is not the hand-drawn animation standard of ART_DIRECTION.md | No (art) | Hand-drawn key poses for attack and death at least (later revision) |
| SL2 | Low | **Size differs by direction:** body height N ≈ 270 px vs W/E ≈ 225 px (≈ 20 %); turning N↔W visibly changes the blob's height | Not corrected (scaling one direction would distort its drawing) | Same silhouette height for all 8 directions in the next revision |
| SL3 | Info | Move frames hop up to 34 px above the ground (intended, as README says); attack lunge frames for S/SE/SW reach 10–13 px below the ground line | Kept as drawn (visual lunge) | — |
| SL4 | Low | No portrait for the target frame; no hit/impact effect art (flash only) | Target frame shows name/HP only | Portrait 128×128, small gel-splash effect |
| SL5 | Info | Web cost: +4.3 MB download (frames imported at 256 px, lossy WebP 0.9); all 288 textures stay loaded (≈ 100 MB GPU memory incl. mipmaps) once the first slime appears | Import capped at 256 px (on-screen size ≈ 200 px for the full 512 frame) | Atlas packing / per-direction streaming when more monsters arrive (W1 plan) |
| SL6 | Info | The dead slime stays on the ground (last death frame) until it respawns (12 s) as requested; its puddle can partly cover a dropped loot bag | Loot label stays readable and clickable | — |
| SL7 | Info | Pack README: directions were mapped by eye. **Verified in the game camera:** with 8 slimes around the Novice, every one faces and lunges at him (N, NE, E, SE, S, SW, W, NW correct) | — | — |
Edge halos: none visible at game scale or in the 2× GM Studio preview (visual check only, no automated halo metric).

## Action pack v0.1 (run / attack / hit / death SE, received 2026-12-12)
Measured with `tools/asset_audit` and frame analysis; seen in the game captures (`docs/screenshots/game_novice_actions_se.gif`). Corrections that could be made without touching pixels are in the manifest (pivot, `frame_offsets`, `scale_correction`); the rest needs redrawn art.

| ID | Severity | Asset | Issue | Handled in engine? | Request |
|---|---|---|---|---|---|
| AP1 | High | run SE | Only frame 1 touches the ground. Frames 2–8 are drawn with the head at a fixed height and both feet raised 20–75 px (7–27 px on screen) → the Novice looks like he floats/hops over his shadow while running. No foot-contact frames, so stride vs run speed (270 px/s) cannot be matched → feet slide | No (planting each frame would make the head bob up to 75 px) | Redraw run with 2 contact frames per cycle and body bob instead of lifted legs; planted foot travel ≈ 68 source px/frame along the 2:1 diagonal (270 px/s on screen at 11.1 fps, scale 0.36) |
| AP2 | High | idle + run + attack + hit + death | **Pauldron on the character's RIGHT shoulder** (viewer's left). Walk SE and the reference sheet have it on the LEFT shoulder → the armour jumps sides on every walk↔other transition | No | Owner decides the canonical side; then redraw walk or the other five |
| AP3 | Medium | attack SE | Drawn ≈12 % smaller than idle (standing height 422 vs 476 px); body drifts 48 px left from frame 1 to frame 10; boots rise 16–27 px in frames 5–7 | Yes: `scale_correction` 1.12, x ramp, per-frame ground offsets | Redraw at the reference scale with the start and end pose on the same spot |
| AP4 | Medium | hit SE | Upscaled from a small crop → blurrier than other frames and a **light halo** around the outline (audit: 4/4 frames); sword missing in frames 2–3; feet rise 13–29 px | Feet planted per frame; halo/blur/sword: no | Native 512 px redraw, clean alpha, keep the sword |
| AP5 | Medium | death SE | Upscaled crop, blurrier; drawn ≈8 % larger (estimated by eye); body jumps between frames 5 and 6 (lowest point 499 → 460 px); sword appears/disappears between poses | Scale ×0.92 and per-frame ground offsets; pose jump/sword: no | Native 512 px redraw, continuous fall, sword consistent |
| AP6 | Medium | all transitions | Idle is chibi-proportioned (A3) while walk/run/attack/hit/death are semi-realistic → visible pop on every return to idle | No | Redraw idle in the semi-realistic proportions (also fixes A1/A2) |
| AP7 | Info | all actions | SE only. Attacking a monster in another direction shows the SE swing (MISSING ASSET banner) – the sword points the wrong way | Shown honestly, never mirrored | Other 7 directions |
| AP8 | Info | attack timing | Pack suggests impact on frame 6 (0-based 5); the simulation now resolves damage at 0.45 s of a 0.9 s swing to match. Verified in game: damage numbers appear on frame 6 (±1) | Yes | Confirm the impact frame when the attack is redrawn |

| ID | Issue | Plan |
|---|---|---|
| V1 | Performance only measured with software rendering (llvmpipe 43 FPS with 1 character, 25 FPS with 50; SwiftShader browser 13.7 FPS). 60 FPS target unverified | owner PC run (TEST_PLAN P1) |
| V2 | Ground speed is uniform in world space, so screen speed depends on direction (SE/NW 135 px/s, E/W 170 px/s, N/S 85 px/s). Walk art for each direction must match its screen speed or feet will slide | documented in ASSET_REQUIREMENTS B; playback speed already scales with real speed |
| V3 | ~~Running uses the walk frames~~ — run frames delivered 2026-12-12; feet still slide/float because the run art has no ground contact (AP1) | run redraw |
| W1 | Full 8-direction set at 512 px would use ~368 MB of GPU memory per character type, too much for a browser | 256 px trimmed atlases (WEB_PLATFORM_PLAN §2) |
| W2 | Web download is ~35 MB wasm (~9 MB gzip) + game data `index.pck` **14.9 MB** (was 5.3 MB before the action pack: 32 frames × 512 px PNG) | trimmed 256 px atlases before more directions arrive (W1); custom export template later |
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

## Walk V14 (installed 2026-12-13, owner approved)
- **W1 Foot slide (art vs game speed).** The character moves faster on screen than the planted foot travels in the art. At normal walk speed and zoom 1 (art scale 0.36): screen speed N/S 85, diagonals 108, E/W 171 px/s; planted-foot speed measured in the frames ≈ 26–27 (N/S), 51–66 (diagonals), 60–90 (E/W) px/s → the body moves **≈1.6–2.1× (diagonals), 1.9–2.8× (E/W), 3.1–3.3× (N/S)** faster than the feet. Fix needs an owner decision: longer strides in the art, a slower walk speed (gameplay change), or a faster playback than the specified 25 fps. Nothing was changed.
- **W2 Idle ↔ walk size.** V14 walk is 3.5–7.8 % shorter on screen than the draft idle (most in N, E, S: ≈13 px at zoom 1); the ground line matches (no vertical jump), sideways torso shift ≤ 5 px (largest SE). Idle was not changed (owner rule). Possible fix without editing pixels: per-direction walk `scale_correction` (owner approval) or a new idle drawn at the V14 scale.
- **W3 Pauldron side.** V14 draws the pauldron on the character's **right** shoulder in all 8 directions — consistent with the idle / run / attack sets, but the reference sheet and CLAUDE.md say left. Owner to confirm which is canonical.
- **W4 Memory.** Greenwood texture memory 155 → 251 MB; `index.pck` +11 MB. Options: smaller runtime scale (0.6 → softer at high zoom), lossy VRAM compression, or loading a direction only when first shown.
- **W5 Footstep events** at frames 0 and 14 are approximate (half-cycle contacts read from the frames); no footstep sounds exist yet.

## Phase 02 (core gameplay prototype)
| ID | Issue | Plan |
|---|---|---|
| G1 | Monster, NPCs, item icons, ground, props, portal, slash/hit effects, portrait, UI frames are **placeholders** (labelled PLACEHOLDER/PH on screen) | ASSET_REQUIREMENTS J–M |
| G2 | ~~No attack/hit/death frames~~ — SE run/attack/hit/death delivered and used 2026-12-12 (quality issues AP1–AP6). Placeholder slash effect now only appears if attack frames are missing entirely | other directions |
| G3 | Moving in any direction except SE shows idle/walk SE + MISSING ASSET banner (never mirrored) | other directions (ASSET_REQUIREMENTS B) |
| G4 | Equipment changes stats only, not the character's look | modular layers (Phase 05, ASSET_REQUIREMENTS D) |
| G5 | Save is local to this browser/computer (IndexedDB + localStorage). Clearing site data deletes it; a player can edit it (single-player prototype only) | Phase 03: server + Supabase are authoritative |
| G6 | No job level, skills, MP use, shops, quests, chat, sound yet | Phases 03–06 per roadmap |
| G7 | Balance numbers (EXP curve, slime stats, drop rates) are first guesses, not playtested | owner feedback → edit `data/content/*.json` |
| G8 | Minimap is small and schematic (no map art) | polish with map art |
| G9 | Simulation RNG seed is random per session (deterministic for a given seed; tests fix the seed) | server owns the seed in Phase 03 |
| G10 | Performance only measured with software rendering in this container (llvmpipe ≈28 FPS game scene; SwiftShader ≈10 FPS) | owner PC measurement |

## Phase 03 — Multiplayer foundation (2026-12-12)
| ID | Severity | Issue | Plan |
|---|---|---|---|
| MP1 | Medium | No client-side prediction: your own character moves after ~100–200 ms (interpolation + round trip). Fine on LAN; noticeable on high ping | add prediction for own movement in a later network pass |
| MP2 | Medium | Server is reachable only on the same machine/LAN with `ws://`; browsers on an `https://` page need `wss://` (TLS) | TLS reverse proxy when hosting is approved |
| MP3 | Medium | A server crash loses up to 30 s of progress; the character stays locked for up to 90 s (lease) | shorter lease + item/currency transactions in Phase 05 |
| MP4 | Low | Chat is per map only (no world/party/whisper channels); no mute/report | Phase 07 social |
| MP5 | Low | Interest management = whole map (fine for the current small maps and few players); no load test yet — **no player-count claim** | spatial grid + load test (Phase 11/12) |
| MP6 | Owner | Supabase "leaked password protection" is off (Security Advisor WARN) | enable in Dashboard → Authentication if your plan allows |
| MP7 | Owner | Supabase default: new accounts must confirm their e-mail before the first sign-in (the lobby says so). The built-in mailer is limited to a few e-mails per hour and is for testing only; the test accounts were created confirmed via SQL | before opening to the public: set up your own SMTP (Dashboard → Authentication → SMTP) or turn confirmation off for closed testing |
| MP8 | Low | `run_server_windows.bat` reads `.env` line by line; passwords containing `"`, `^`, `&` or `%` may break it | use a password without those characters or set the variables in the system |
| MP9 | Low | `game_servers.players` updates only with the 30 s heartbeat; a server that stops without a clean shutdown is hidden by the client after 120 s | — |
| MP10 | Info | Female character creation disabled (no art) | needs the female Novice pack |
| MP11 | Info | Single-player (offline) mode still uses the local save; online characters and local saves are separate | by design for the prototype |

## 8-direction check (2026-12-12, owner report)
| ID | Severity | Issue | Status |
|---|---|---|---|
| D1 | Fixed 0.7.3 (draft art) | Male Novice faced SE in every direction on screen | Cause was missing art. Since 0.7.3 idle / walk / run / attack / hit play their own frames in all 8 directions (draft packs). **Death is still SE-only** (D9) |
| D2 | Fixed | Attack could restart in a new direction if the target crossed a sector boundary mid-swing | facing lock (`lock_facing`) |
| D3 | Fixed | Holding a direction into a wall kept the old facing | turns toward the input |
| D4 | Info | The 8-direction draft is used as labelled stills (owner approval 2026-12-12) | replaced automatically when animated frames arrive |
| D5 | Low (art) | Draft quirks visible in game: **SW** head turned toward the viewer's right while the body faces down-left; **NW** feet point NW but head and torso are turned toward NE; stills are a little slimmer / lighter than the SE frames (same mismatch as A3) | fix in the animated frames |
| D6 | Fixed 0.7.3 | In the 7 placeholder directions the character slid without leg motion | animated draft frames |
| D7 | Info | Texture memory / download grew with 224 + 56 new frames | 384 px trimmed runtime copies: Greenwood texture memory 113 → 155 MB (llvmpipe), `index.pck` 47 MB (lossless). Option: lossy WebP for runtime copies (~4× smaller download) — owner decision, quality trade-off |
| D8 | Medium (art) | **Draft frame counts below target:** run 6/8, attack 9/10 in the 7 non-SE directions (walk V2 is 8/8) | real counts kept, never padded; the swing is timed per direction so the impact still lines up. Needs final frames |
| D9 | Medium (art) | **Death has frames only for SE** (pack: one unsliced source sheet, overlapping rows, a direction missing) | SE death frames shown in every direction, HUD "missing" notice; 70 frames needed |
| D10 | Medium (art) | **Upscaled drafts:** every draft/V2 frame is a 3–3.5× upscale of a ~130–150 px source → softer than SE at max zoom; some halo pixels on attack edges | final 512 px art |
| D11 | Medium (art) | **Outfit consistency across sets:** Walk V2 **E** shows the pauldron on the near (right) shoulder — reference: LEFT shoulder; V2 faces/hair are cleaner and younger-looking than the V1 draft idle/run (visible when stopping); V1 draft quirks from D5 (SW head, NW torso) are in idle/hit too | artist pass on the final set (one model sheet for all directions) |
| D12 | Low (tuning) | Walk/run playback speed per direction uses the SE stride reference (screen speed N/S 85, diagonals 135, E/W 171 px/s): foot sliding per direction not measured yet | measure strides on the final art, then set per-direction reference speeds in data |
