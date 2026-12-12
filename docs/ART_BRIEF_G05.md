# Art Brief — Greenwood NPCs, dirt tiles, painted VFX (2026-12-12)

Claude does not paint final art (CLAUDE.md rule 3/5: no low-quality substitutes passed off as final).
This brief tells an artist, or an image tool the owner uses, exactly what to deliver so the files drop straight into the game.
The look of each NPC below is a **suggestion for the owner to approve or change**: none of these characters has official art yet.

## 0. House style (applies to everything)
- High-quality **hand-drawn, hand-painted isometric 2.5D medieval dark fantasy**. Ink outline, semi-realistic proportions **matching the Male Novice reference sheet** (not chibi), weathered leather, cloth and metal, warm dramatic light from the upper left, muted earth palette (dark brown, charcoal, muted green, burgundy, antique gold, steel, dark blue, warm beige).
- Camera: the same isometric view as the Novice and the Greenwood buildings (2:1 ground diamond, about 30° down).
- **Forbidden:** pixel art, vector/flat characters, chibi, background in the sprite, cast shadows painted on the ground (the engine draws the contact shadow), text or watermarks.
- PNG, **transparent background with full 8-bit alpha** (soft anti-aliased edges, not 1-bit like the old Idle GIF frames).

Prompt template (for an image tool; adapt the bracket):
> hand-painted isometric 2.5D dark fantasy RPG character sprite, [DESCRIPTION], semi-realistic proportions, ink outline, weathered leather and cloth, muted earth tones, warm light from upper left, facing [south-east / south-west], full body standing idle, feet on the ground, isolated on transparent background, no shadow, no text, consistent with the Eternal Realm Male Novice reference

## 1. NPC sprites + portraits (priority 1 — 11 NPCs now shown as "NPC (PH)")
**Per NPC deliver:**
- `idle` animation, **6 frames**, at least **SE and SW**; all 8 directions later. Subtle breathing, no foot movement.
- **512×512** master per frame, character about **330–360 px** tall (same scale as the Novice), **pivot = ground centre between the feet**, the feet on the same pixel row in every frame.
- **Portrait 256×256** (head and shoulders, same lighting; a transparent or plain dark background is fine).

**Drop-in folder (the game uses it automatically, no code change, see `client/rendering/npc_art.gd`):**
```
assets/npcs/<npc_id>/idle/<npc_id>_idle_se_001.png … _006.png   (and _sw_, later the other directions)
assets/npcs/<npc_id>/manifest.json    character manifest v1 (copy assets/characters/novice_male/manifest.json and change id, frames, pivot)
assets/npcs/<npc_id>/portrait.png
```
A loose PNG set is also fine: Claude writes the manifest and checks pivot/feet/alpha on import (the same checks the Novice packs went through).

| NPC id | Name / role | Suggested look (owner to approve) |
|---|---|---|
| `npc_village_guide` | Old Bram, Village Elder | old man, grey beard, hooded brown wool cloak over a cream tunic, carved wooden staff, leather satchel |
| `npc_healer` | Sister Maren, Healer | woman in her 40s, cream and dark-green robes, burgundy sash, herb pouches, small brass censer; plus a short **heal effect** (6–8 frames) |
| `npc_blacksmith` | Garrick the Blacksmith | broad man, soot-stained leather apron, rolled sleeves, heavy gloves, hammer on the belt |
| `npc_general_merchant` | Odda, General Merchant | woman with headscarf, layered warm-beige and brown clothes, coin purse, ledger |
| `npc_potion_merchant` | Lysa, Potion Seller | young woman, dark-blue apron with glass vials, copper hair tied back |
| `npc_warehouse_keeper` | Tobin, Warehouse Keeper | stout man, flat cap, key ring, canvas sleeves, clipboard |
| `npc_class_trainer` | Master Aldric, Class Trainer | veteran swordsman, scarred, worn steel breastplate over leather, longsword at the hip, burgundy cape |
| `npc_innkeeper` | Hilde, Innkeeper | cheerful woman, rolled sleeves, apron, tankard |
| `npc_village_guard` | Corwin, Village Guard | guard in a padded gambeson, kettle helm, spear and round wooden shield with an antique-gold emblem |
| `npc_teleport_master` | Seren, Teleport Master | slender mage in a dark-blue robe with antique-gold trim, glowing rune stone |
| `npc_guild_officer` | Brenna, Adventurer Guild Officer | leather armour, guild badge, map case, short sword |

## 2. Ground: dirt tiles (priority 2 — Training Ground shows a visible grid with one dirt tile)
- **At least 3 full dirt variants** (plain packed earth, earth with pebbles, earth with a few grass tufts) + **dirt-to-grass edges** (4 straight sides + 4 outer corners + 4 inner corners).
- **2:1 isometric diamond, 128×64 top face** (deliver at 2× = 256×128 if possible), seamless when repeated, same light and palette as `03_Ground_Tileset.png`.
- Deliver as separate PNGs `gv_tile_dirt_full_01.png …` or one sheet with a grid.
- Import: tiles go into the ground atlas through `tools/asset_importer/greenwood_slice.py` (one small extension when the files arrive), then they appear in the World Builder tile palette automatically.

## 3. Painted VFX sprite sheets (priority 3 — G04 uses soft engine gradients until these exist)
Transparent PNG strips (frames left to right, equal cells), painted in the house style:
| Effect | Frames | Cell |
|---|---|---|
| Chimney smoke puff | 8–12 | 128×128 |
| Forge fire + embers loop | 8 | 128×128 |
| Lantern / window glow halo | 1 (soft) | 128×128 |
| Falling leaves, red + orange | 6–8 single leaves | 32×32 |
| Ground mist | 1, tileable | 512×256 |
| Water sparkle | 6 | 64×64 |
| Heal effect (Sister Maren) | 6–8 | 256×256 |
Folder: `assets/environments/greenwood_village/effects/` named `gv_fx_<effect>.png`. The effect definitions in `maps/greenwood_village/effects.json` then point at them.

## 4. Acceptance checks (done on import, reported honestly)
Same scale as the Novice · pivot/feet steady across frames · 8-bit alpha, no halo · no mirrored directions (asymmetric props) · consistent light · frame counts as listed. Problems are listed in KNOWN_ISSUES and nothing is passed off as final when it is not.
