# Development Roadmap

Each phase ends with an owner review; the next phase starts only after approval.

> **2026-12-11 — platform changed to a browser game** (W0 ✅). On approval of Phase 01 the owner asked to continue with the next roadmap phase, so Phase 02 was built as a local prototype whose rules (`shared/sim/WorldSim`) run unchanged on the server in Phase 03. Phase 03 = W1 accounts/characters + W2 multiplayer of WEB_PLATFORM_PLAN.md §5 (W3 "server-side core gameplay" becomes moving WorldSim to the server).

| Phase | Goal | Status |
|---|---|---|
| 01 | Character & visual vertical slice (Male Novice SE idle/walk, Preview Studio, iso test scene) | **Approved 2026-12-12** |
| 02 | Core gameplay: 8-dir movement (when art exists), pathfinding, collision, portals, starting town + 1 field map, 1 monster with AI, normal attack, HP/MP, damage, EXP/level, drops, inventory, basic equipment, NPC, local save/load | **Done (local prototype) — awaiting approval** |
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

## Phase 02 result
See PROJECT_STATUS.md "Phase 02 scope vs roadmap". All items built; art for the monster, NPCs, items and environment is placeholder; Novice has SE idle/walk only.
