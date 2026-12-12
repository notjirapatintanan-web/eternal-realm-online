# Missing / not-ready assets — Greenwood Village

Status after G01/G02. Nothing below was redrawn by code; the map uses only the owner's art and reports these gaps.

## Ground tiles (priority 1)
1. **Seamless open-water tile(s)** — 2–3 variants, 2:1, tileable on all sides. The river is now built from riverbank tiles and does not read as water.
2. **South bank and bank corners** (N, S, E, W, inner/outer corners) for the river.
3. **Dirt variants** — at least 3 more plain dirt tiles (the Training Ground shows a repeating grid).
4. **Grass variants with matching brightness** (current ones produce a checker pattern).
5. **Full transitions** grass↔cobble, grass↔dirt in all 8 edge/corner directions (autotiling).
6. **All tiles at a true 2:1 ratio** (256 × 128 master); the current ones are 1.5–1.8 : 1.

## Buildings and objects (priority 2)
7. **Higher-resolution building art** (about 3× the sheet size) so buildings match the 512 px character after scaling.
8. **Dedicated buildings** for General Merchant/Store, Warehouse, Class Trainer, Inn (now visual reuse of cottages), Adventurer Guild, Teleport Master stand, Guard post.
9. **Houses sized for the character** (doors ~190 px at game scale) or bigger footprints in the layout.
10. **Bridge split into deck + front railing** so the railing can be drawn in front of the character.
11. **Separate roofs/canopies** for fade (the pack's roof parts do not match the full buildings).
12. **North/South gate with closed gate doors** (the archway is open).

## NPCs, effects, UI (G03/G04)
13. NPC sprites + portraits for all 10 village roles (now the 2 functional NPCs use the PLACEHOLDER drawing).
14. Effects: lantern glow, forge fire, chimney smoke, water flow, leaves (G04).
15. Minimap icon set (shop, blacksmith, warehouse, trainer, portal).
