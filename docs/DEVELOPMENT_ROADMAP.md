# Development Roadmap

Each phase ends with an owner review; the next phase starts only after approval.

> **2026-12-11 — platform changed to a browser game.** The proposed online-first order (W0 ✅ → W1 accounts/characters → W2 multiplayer → W3 server-side core gameplay) in WEB_PLATFORM_PLAN.md §5 replaces Phases 02–03 below once the owner approves it. Phases 04+ keep their content.

| Phase | Goal | Status |
|---|---|---|
| 01 | Character & visual vertical slice (Male Novice SE idle/walk, Preview Studio, iso test scene) | **Done — awaiting approval** |
| 02 | Core gameplay: 8-dir movement (when art exists), pathfinding, collision, portals, starting town + 1 field map, 1 monster with AI, normal attack, HP/MP, damage, EXP/level, drops, inventory, basic equipment, NPC, local save/load | Not started |
| 03 | Multiplayer foundation: dedicated server, PostgreSQL, accounts, character create/select, sync, server-authoritative combat, persistence, reconnect, chat, 2-player test | Not started |
| 04 | RPG & classes: stats, base/job level, points, class change, Swordsman/Mage/Archer, skill tree, elements, status effects | Not started |
| 05 | Equipment & economy: equipment visuals, refine, cards, sockets, random options, crafting, NPC shop, trading, marketplace, vending, warehouse | Not started |
| 06 | World expansion: towns, maps, monsters, NPCs, quests, story, dungeons, mini bosses, world events | Not started |
| 07 | Social: friends, party, guild, ranks, storage, party dungeon, alliances | Not started |
| 08 | Endgame: world boss, MVP, PvP, ranked arena, guild war, siege, legendary/mythic gear, achievements | Not started |
| 09 | Life skills & cosmetics: fishing, mining, cooking, alchemy, pets, mounts, costumes, emotes, collection | Not started |
| 10 | Full Game Master Studio | Not started (Preview Studio is its first tool) |
| 11 | Alpha testing | — |
| 12 | Beta & production preparation | — |

## Phase 02 proposal (for approval)
1. Keep SE-only art; add the other directions as they arrive (renderer already handles it).
2. Grid navigation (AStarGrid2D on the iso tile grid) + click-to-move paths.
3. Data files for monsters/items/EXP + schema tests.
4. Corrupted Slime as the single vertical-slice monster (needs art).
5. Normal attack with server-style resolution in `shared/` (deterministic, testable), damage numbers, HP bars.
6. Inventory grid + drops + local save (JSON in user://).
