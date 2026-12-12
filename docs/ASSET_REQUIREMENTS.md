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
Delivered: ✅ idle SE (6), ✅ walk SE (8), ✅ run SE (8), ✅ attack SE (10), ✅ hit SE (4), ✅ death SE (10) → **46 / 368** (all prototype quality, see section A)

| Animation | Frames/dir | N | NE | E | SE | S | SW | W | NW | Missing frames |
|---|---:|---|---|---|---|---|---|---|---|---:|
| idle | 6 | ✗ | ✗ | ✗ | ✅ | ✗ | ✗ | ✗ | ✗ | 42 |
| walk | 8 | ✗ | ✗ | ✗ | ✅ | ✗ | ✗ | ✗ | ✗ | 56 |
| run | 8 | ✗ | ✗ | ✗ | ✅ | ✗ | ✗ | ✗ | ✗ | 56 |
| attack (normal) | 10 | ✗ | ✗ | ✗ | ✅ | ✗ | ✗ | ✗ | ✗ | 70 |
| hit | 4 | ✗ | ✗ | ✗ | ✅ | ✗ | ✗ | ✗ | ✗ | 28 |
| death | 10 | ✗ | ✗ | ✗ | ✅ | ✗ | ✗ | ✗ | ✗ | 70 |
| **Total** | | | | | | | | | | **322** |

**This is why the Novice faces the same way in game (checked 2026-12-12, owner report).** The code already turns him in all 8 directions (tests `test_player_facing_8dir`); only SE frames exist, so every direction shows the SE frames with a gold ground arrow and a HUD notice (never mirrored). **Delivery = drop-in, no code change:** put frames at `assets/characters/novice_male/<anim>/novice_male_<anim>_<dir>_<NNN>.png` (dir lower-case: `n ne e s sw w nw`, anim folders `idle walk run attack hit death`; attack's manifest key is `attack_normal`), 512×512 transparent PNG, ground pivot between the feet, and add the direction under `animations.<anim>.directions.<DIR>` in `manifest.json` (same fields as SE: `pivot`, `frames`, optional `frame_offsets`/`scale`). I can do the manifest step when the files arrive. **Until then (owner approval 2026-12-12)** each missing direction shows a labelled still cut from the 8-direction draft (`assets/characters/novice_male/still/`, regenerate with `python3 -I tools/assets/make_direction_stills.py`): the character faces the right way but does not animate in those directions. Delivered animated frames replace the still automatically. Screen meaning: N = walking up the monitor = back to the camera; S = facing the camera; E/W = profile right/left.

Suggested order (most visible first): idle+walk **S, E, SW** → **N, NE, NW, W** → attack (every target direction) → run → hit → death. Please deliver every animation of a direction in **one consistent style and scale** (same proportions, pauldron side and sword hand as the chosen reference) and native 512 px (no upscaled crops).
For each attack also state the **impact frame** (for the hit event) and for walk/run the **foot-contact frames**.

**Stride per direction (so feet do not slide).** The character moves at the same ground speed in every direction, which on the 2:1 iso screen is: SE/NW/NE/SW **135 px/s**, E/W **170 px/s**, N/S **85 px/s** (at render scale 0.36, walk at 9.09 fps). In 512 px master pixels per frame, the planted foot should travel about: diagonals **41 px along the 2:1 diagonal** (≈37 px across, 18 px up/down), E/W **52 px horizontally**, N/S **26 px vertically**. Run (270 px/s at the delivered 11.1 fps): diagonals ≈ 68 px per frame, E/W ≈ 85 px, N/S ≈ 43 px. The current walk SE travels 37 px across but 0 px vertically (A5).

**Delivery format (browser build).** Keep delivering 512×512 masters; the project will generate 256 px trimmed atlases for the game (browser memory budget, WEB_PLATFORM_PLAN §2). No special export needed from the artist.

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
