# Asset Requirements & Missing Asset List

Status re-checked 2026-12-12 (Phase 02). Delivered: **46 / 368** core frames — SE only: idle 6, walk 8 (pack 1), run 8, attack 10, hit 4, death 10 (action pack v0.1, 2026-12-12).

Specs for every request: see ASSET_SPECIFICATION.md (512×512 master, transparent 8-bit-alpha PNG, pivot = ground centre between feet at the same pixel in every frame of an animation, same scale/lighting as the reference sheet, sword in RIGHT hand, pauldron on LEFT shoulder).
Directions are screen directions; **each must be drawn** — no mirroring (asymmetric outfit).

## A. Corrections to delivered frames (priority 1)
| Item | Why | Frames |
|---|---|---|
| Idle SE, redrawn | Pauldron shoulder wrong (A2), proportions differ from walk (A3), 1-bit alpha (A1) | 6 |
| Walk SE, fixes | Frame 3 support foot (A4); cycle travelling along the 2:1 diagonal (A5) | 8 (or frame 3 only + diagonal decision) |
| **Decide the pauldron side** | Walk + reference sheet: LEFT shoulder; idle, run, attack, hit, death: RIGHT shoulder (AP2). Everything on the losing side must be redrawn | — |
| Run SE, redraw | No ground contact in frames 2–8, character floats (AP1) | 8 |
| Attack SE, redraw | 12 % smaller, drifts 48 px, boots lift mid-swing (AP3) — usable now thanks to manifest corrections | 10 |
| Hit SE, redraw | Upscaled/blurry, light halo, sword missing in frames 2–3 (AP4) | 4 |
| Death SE, redraw | Upscaled/blurry, ~8 % larger, pose jump 5→6, sword continuity (AP5) | 10 |

## B. Male Novice — core animation set (master spec section 08)
Updated 2026-12-13: **walk = Walk V14, owner approved, all 8 directions × 28 frames** (replaces the SE prototype walk and Walk V2; rollback in `walk_sets/pre_v14.json`). Idle/run/attack/hit = SE + **7-direction draft pack** (2026-12-12). In the game every direction now plays its own frames; **draft** = owner pack marked "review required" (upscaled ~130–150 px sources, KNOWN_ISSUES D8–D11) — usable for development, **not final art**.

| Animation | Target/dir | N | NE | E | SE | S | SW | W | NW | Frames in game | Still missing for target |
|---|---:|---|---|---|---|---|---|---|---|---:|---:|
| idle | 6 | d6 | d6 | d6 | ✅6 | d6 | d6 | d6 | d6 | 48 | 0 |
| walk (V14) | 28 | ✔28 | ✔28 | ✔28 | ✔28 | ✔28 | ✔28 | ✔28 | ✔28 | 224 | 0 |
| run | 8 | d6 | d6 | d6 | ✅8 | d6 | d6 | d6 | d6 | 50 | 14 (2 × 7) |
| attack (normal) | 10 | d9 | d9 | d9 | ✅10 | d9 | d9 | d9 | d9 | 73 | 7 (1 × 7) |
| hit | 4 | d4 | d4 | d4 | ✅4 | d4 | d4 | d4 | d4 | 32 | 0 |
| death | 10 | ✗ | ✗ | ✗ | ✅10 | ✗ | ✗ | ✗ | ✗ | 10 | **70** |
| **Total** | 66 | | | | | | | | | **437 / 528** | **91** |

`✔` owner-approved final (Walk V14) · `✅` prototype set (SE, section A issues apply) · `dN` draft with N real frames (never padded) · `✗` missing.

**Missing, to produce (priority order):**
1. **Death N, NE, E, S, SW, W, NW** — 10 frames each (70). The draft pack only has an unsliced source sheet (`_source/Eternal_Realm_Novice_7_Direction_Animation_Draft_V1/source/male_novice_death_fall_sprite_sheet.png`: overlapping rows, one direction missing) — it cannot be cut cleanly. Until then SE death is shown in every direction (HUD notice).
2. **Run** 2 more frames per direction (6 → 8) and **attack** 1 more (9 → 10) for the 7 non-SE directions, or confirm 6/9 as final (the engine plays any count).
3. **Final-quality pass of all 7 non-SE directions** at native 512 px with one model sheet: same face/hair as idle, pauldron on the LEFT shoulder in every direction (Walk V2 **E** shows it on the near/right shoulder), sword in the RIGHT hand, same scale as SE (the V1 drafts are 12–16 % smaller; corrected in the manifest for now).
4. The SE issues in section A (idle 1-bit alpha, proportions, run airborne frames).

**Delivery = drop-in:** frames at `assets/characters/novice_male/<anim>/novice_male_<anim>_<dir>_<NNN>.png` (or a pack with a manifest like the two received); `python3 -I tools/assets/import_novice_direction_pack.py <pack> --anims <list>` copies them, measures pivots/scale and updates `manifest.json`; then `python3 -I tools/assets/trim_runtime_frames.py`. The placeholder stills (`still/`, 0.7.2) stay only as a fallback for a direction removed from the manifest. Screen meaning: N = walking up the monitor = back to the camera; S = facing the camera; E/W = profile right/left.

Suggested order (most visible first): idle+walk **S, E, SW** → **N, NE, NW, W** → attack (every target direction) → run → hit → death. Please deliver every animation of a direction in **one consistent style and scale** (same proportions, pauldron side and sword hand as the chosen reference) and native 512 px (no upscaled crops).
For each attack also state the **impact frame** (for the hit event) and for walk/run the **foot-contact frames**.

**Stride per direction (so feet do not slide) — Walk V14 at 25 fps.** Measured in the game at normal walk speed and zoom 1 (art scale 0.36): screen speed N/S **85 px/s**, diagonals **108 px/s**, E/W **171 px/s**. For the planted foot to stay on the ground at 25 fps it must travel per frame, in 384×512 cell pixels: N/S **≈9.4 px**, diagonals **≈12 px**, E/W **≈19 px** (per 28-frame cycle ≈ 264 / 336 / 532 px). V14 travels about a third to a half of that (KNOWN_ISSUES W1) — the owner decides between longer strides in the art, a slower walk speed, or a faster playback.

**Delivery format (browser build).** Keep delivering 512×512 masters; the project generates trimmed 384 px runtime copies for the game (`tools/assets/trim_runtime_frames.py`, browser memory budget). No special export needed from the artist.

## C. Male Novice — later states (Phase 04+, frame counts are targets in data/animation/animation_states.json)
attack_heavy 12, attack_skill 12, casting 6, dodge 6, respawn 8, sit 4, emote 8 — × 8 directions.

## D. Modular equipment layers (Phase 05; needed for weapon/armor swapping)
Per direction & frame, aligned to the same canvas/pivot: base_body, head, hair, eyes, chest, shoulder, upper_arm, lower_arm, hand, pants, boots, cape, main_hand_weapon, off_hand_weapon. Layer order per direction: `data/animation/layer_order.json`. Until then the Studio shows equipment swapping as unavailable.

## E. Other character art
- Portrait / face crop (HUD, 256×256 and 128×128), facial expressions set (from reference sheet, clean background).
- Female Novice (full set as above) — character creation, Phase 03.

## F. Environment (Phase 01 uses labelled placeholders)
> **Greenwood Village art delivered 2026-12-12** (Complete Pack V1.0) and used in the game. Remaining gaps and fixes: **docs/greenwood/MISSING_ASSETS.md** (water tiles, 2:1 tiles, dirt/grass variants, transitions, higher-resolution buildings, dedicated shop buildings, bridge split, NPC sprites, effects).
- Hand-painted isometric ground tiles 128×64 (grass, dirt path, stone road, mud) with transitions.
- Props: stone pillar, low stone wall segment (1 tile), wooden crates, tree, rock, fence; transparent PNG, footprint-centre pivot.
- Greenwood Village building set (Phase 02).

## G. UI (Phase 02)
Dark leather panel 9-slice, antique-gold frame/border 9-slice, buttons (normal/hover/pressed/disabled), slider, checkbox, scroll bar, window title bar, hand-drawn icons for menu entries.

## H. Audio (Phase 02)
Footsteps (dirt, stone; 4 variations each), UI click/hover, ambient village loop, test-area music. Licensed or original only.

## J. Phase 02 gameplay — monster
**Corrupted Slime — DELIVERED 2026-12-12** (pack v01): 8 directions × idle 6, move 8, attack 8 (impact frame 4), hit 4, death 10 = 288 / 288 frames, in game. Still needed: portrait for the target frame (128×128), a gel-splash hit effect, and in a later revision hand-drawn attack/death key poses and equal height across directions (KNOWN_ISSUES SL1, SL2, SL4).

## K. NPCs (Greenwood G03: 11 NPCs in the game as labelled "NPC (PH)" figures — priority 1 for the town)
**Full brief with specs, suggested looks and prompts: docs/ART_BRIEF_G05.md. Drop-in folder `assets/npcs/<npc_id>/` (manifest.json + idle frames + portrait.png) is read automatically by the game since 0.6.0.**
All: idle 6 frames, at least SE + SW (8 directions later), 512×512 master, transparent, ground pivot; 256×256 dialogue portrait. Ids from `data/content/npcs.json`:
`npc_village_guide` (Old Bram, elder), `npc_healer` (Sister Maren), `npc_blacksmith` (Garrick), `npc_general_merchant` (Odda), `npc_potion_merchant` (Lysa), `npc_warehouse_keeper`, `npc_class_trainer`, `npc_innkeeper`, `npc_village_guard`, `npc_teleport_master` (Seren), `npc_guild_officer`.
Greenwood environment still wanted for final art (docs/greenwood/MISSING_ASSETS.md): open-water + bank tile set (engine water is derived from the river pixels), 3+ dirt tiles, 2:1 tiles, higher-resolution buildings, dedicated Merchant/Warehouse/Trainer/Inn buildings, separate bridge railing layer (optional).
- **Old Bram** — village guide (`npc_village_guide`): idle 6 frames, facing SE and SW at least; 256×256 portrait for the dialogue window.
- **Sister Maren** — healer (`npc_healer`): idle 6 frames (SE, SW); portrait; a short heal effect (6–8 frames).

## K2. Greenwood VFX (G04 runs on engine gradients until these exist)
Painted, transparent sprite sheets in the house style: chimney smoke puff (8–12 frames), forge fire + embers loop, lantern/window glow halo, falling leaf set (red + orange, 6–8 leaves; G04 cut them from the tree sprites), drifting mist texture (tileable), water sparkle. Listed in KNOWN_ISSUES GV14.

## L. Phase 02 — item icons (24 delivered 2026-12-12, World & Equipment pack; still missing: Worn Leather Coat, Padded Leather Gloves, a distinct Sturdy Iron Sword; transparent frameless versions wanted — KNOWN_ISSUES WE1/WE2)
64×64 hand-painted, transparent, readable at 48 px: red potion, tainted slime gel, novice iron sword, worn leather coat, sturdy iron sword, padded leather gloves, traveler boots. Rarity is shown by the frame colour, so icons must not include a frame.

## M. Phase 02 — world, effects, UI, audio
- Greenwood Village: delivered (see F and docs/greenwood/MISSING_ASSETS.md). Greenwood Outskirts (still placeholder): grass/mud tiles, rocks, ruined wall pieces, trees, fences.
- Portal effect (looping, ≈1×4 tiles), slash effect (normal / critical), hit spark, level-up effect, loot sparkle per rarity, click-to-move marker.
- HUD/UI art (see G) + 128×128 Novice portrait (see E).
- Audio (see H) + sword swing/impact, slime hit/death, pickup, level-up, potion.

## I. Licensing
Confirm in writing that all delivered art (and the AI/tool pipeline used, if any) can be used commercially in the game. Record in ASSET_SPECIFICATION.md → Asset registry.
