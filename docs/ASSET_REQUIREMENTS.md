# Asset Requirements & Missing Asset List

Status re-checked 2026-12-12 (Phase 02). Delivered: **14 / 368** core frames (idle SE 6, walk SE 8). Nothing new received since the first pack.

Specs for every request: see ASSET_SPECIFICATION.md (512×512 master, transparent 8-bit-alpha PNG, pivot = ground centre between feet at the same pixel in every frame of an animation, same scale/lighting as the reference sheet, sword in RIGHT hand, pauldron on LEFT shoulder).
Directions are screen directions; **each must be drawn** — no mirroring (asymmetric outfit).

## A. Corrections to delivered frames (priority 1)
| Item | Why | Frames |
|---|---|---|
| Idle SE, redrawn | Pauldron shoulder wrong (A2), proportions differ from walk (A3), 1-bit alpha (A1) | 6 |
| Walk SE, fixes | Frame 3 support foot (A4); cycle travelling along the 2:1 diagonal (A5) | 8 (or frame 3 only + diagonal decision) |

## B. Male Novice — core animation set (master spec section 08)
Delivered: ✅ idle SE (6), ✅ walk SE (8) → **14 / 368**

| Animation | Frames/dir | N | NE | E | SE | S | SW | W | NW | Missing frames |
|---|---:|---|---|---|---|---|---|---|---|---:|
| idle | 6 | ✗ | ✗ | ✗ | ✅ | ✗ | ✗ | ✗ | ✗ | 42 |
| walk | 8 | ✗ | ✗ | ✗ | ✅ | ✗ | ✗ | ✗ | ✗ | 56 |
| run | 8 | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | 64 |
| attack (normal) | 10 | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | 80 |
| hit | 4 | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | 32 |
| death | 10 | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | ✗ | 80 |
| **Total** | | | | | | | | | | **354** |

Suggested order (most visible first): idle+walk **S, E, SW** → **N, NE, NW, W** → run → attack → hit → death.
For each attack also state the **impact frame** (for the hit event) and for walk/run the **foot-contact frames**.

**Stride per direction (so feet do not slide).** The character moves at the same ground speed in every direction, which on the 2:1 iso screen is: SE/NW/NE/SW **135 px/s**, E/W **170 px/s**, N/S **85 px/s** (at render scale 0.36, walk at 9.09 fps). In 512 px master pixels per frame, the planted foot should travel about: diagonals **41 px along the 2:1 diagonal** (≈37 px across, 18 px up/down), E/W **52 px horizontally**, N/S **26 px vertically**. Run: double these. The current walk SE travels 37 px across but 0 px vertically (A5).

**Delivery format (browser build).** Keep delivering 512×512 masters; the project will generate 256 px trimmed atlases for the game (browser memory budget, WEB_PLATFORM_PLAN §2). No special export needed from the artist.

## C. Male Novice — later states (Phase 04+, frame counts are targets in data/animation/animation_states.json)
attack_heavy 12, attack_skill 12, casting 6, dodge 6, respawn 8, sit 4, emote 8 — × 8 directions.

## D. Modular equipment layers (Phase 05; needed for weapon/armor swapping)
Per direction & frame, aligned to the same canvas/pivot: base_body, head, hair, eyes, chest, shoulder, upper_arm, lower_arm, hand, pants, boots, cape, main_hand_weapon, off_hand_weapon. Layer order per direction: `data/animation/layer_order.json`. Until then the Studio shows equipment swapping as unavailable.

## E. Other character art
- Portrait / face crop (HUD, 256×256 and 128×128), facial expressions set (from reference sheet, clean background).
- Female Novice (full set as above) — character creation, Phase 03.

## F. Environment (Phase 01 uses labelled placeholders)
- Hand-painted isometric ground tiles 128×64 (grass, dirt path, stone road, mud) with transitions.
- Props: stone pillar, low stone wall segment (1 tile), wooden crates, tree, rock, fence; transparent PNG, footprint-centre pivot.
- Greenwood Village building set (Phase 02).

## G. UI (Phase 02)
Dark leather panel 9-slice, antique-gold frame/border 9-slice, buttons (normal/hover/pressed/disabled), slider, checkbox, scroll bar, window title bar, hand-drawn icons for menu entries.

## H. Audio (Phase 02)
Footsteps (dirt, stone; 4 variations each), UI click/hover, ambient village loop, test-area music. Licensed or original only.

## J. Phase 02 gameplay — monster (now placeholder)
**Corrupted Slime** (`mon_corrupted_slime`, `assets/monsters/corrupted_slime/` + manifest v1, same spec as the Novice; slime is roughly symmetric but please still draw 8 directions or state which may be shared): idle 6, move 8, attack 8 (mark the impact frame), hit 4, death 8. Portrait for the target frame (128×128). Size on screen ≈ 0.45× the Novice's height.

## K. Phase 02 — NPCs (now placeholder)
- **Old Bram** — village guide (`npc_village_guide`): idle 6 frames, facing SE and SW at least; 256×256 portrait for the dialogue window.
- **Sister Maren** — healer (`npc_healer`): idle 6 frames (SE, SW); portrait; a short heal effect (6–8 frames).

## L. Phase 02 — item icons (now "PH" boxes)
64×64 hand-painted, transparent, readable at 48 px: red potion, tainted slime gel, novice iron sword, worn leather coat, sturdy iron sword, padded leather gloves, traveler boots. Rarity is shown by the frame colour, so icons must not include a frame.

## M. Phase 02 — world, effects, UI, audio
- Greenwood Village: ground tiles (grass, dirt path, cobble square), 3 houses + chapel + warehouse, well, fences (tile-sized pieces), trees, crates; Greenwood Outskirts: grass/mud tiles, rocks, ruined wall pieces, trees, fences.
- Portal effect (looping, ≈1×4 tiles), slash effect (normal / critical), hit spark, level-up effect, loot sparkle per rarity, click-to-move marker.
- HUD/UI art (see G) + 128×128 Novice portrait (see E).
- Audio (see H) + sword swing/impact, slime hit/death, pickup, level-up, potion.

## I. Licensing
Confirm in writing that all delivered art (and the AI/tool pipeline used, if any) can be used commercially in the game. Record in ASSET_SPECIFICATION.md → Asset registry.
