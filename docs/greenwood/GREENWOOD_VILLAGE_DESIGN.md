# Greenwood Village — Design (G01 + G02)

Source of truth: the owner's `Greenwood_Village_Complete_Pack_V1.0.zip` (files 01–07, stored unchanged in
`assets/environments/greenwood_village/source/`). The duplicate pack `Eternal_Realm_Greenwood_Village_Asset_Pack.zip`
contains the same three images (identical sha256), so only one copy is kept.

| Field | Value |
|---|---|
| Layout id | `greenwood_village_001` (05_Map_Layout.json, copied verbatim to `maps/greenwood_village/greenwood_village_001.layout.json`) |
| Runtime map id | `map_greenwood_village` (kept so existing saves, portals and tests still work), revision 3 (G03: bigger houses, water layer) |
| Role | Starting town, recommended Lv 1–10, PvP disabled |
| Grid | 48 × 48 logical cells, x = east, y = south, origin top-left, half-open rectangles, cell centre (x+0.5, y+0.5) |
| Player spawn | [24, 27] (south side of the square) |

## What the village contains (from the layout, built from official art only)
- **Town square + village well** in the centre (cobblestone plaza, well sprite scaled 1.45).
- **North of the square:** Blacksmith (forge art), Potion Shop (potion-shop art).
- **West / east:** Market (produce stall) and Merchant (ivy cottage, visual reuse).
- **South:** Warehouse (stone cottage, visual reuse) and Tavern.
- **North:** Class Trainer (thatch cottage, visual reuse) and the Ancient Shrine; North Gate (stone archway).
- **Edge:** four houses (cottage art), red/autumn trees, lantern posts.
- **River** across the south with the **stone bridge** in the middle; the **Training Ground** (dirt) south of the river, outside the safe zone; South Gate archway.

Visual reuse (06 §05 allows it for prototypes): Merchant, Warehouse and Class Trainer use cottages because the pack has no
dedicated art for them. This is listed in MISSING_ASSETS.md.

## Deviations from the owner's layout (all recorded with a reason in `maps/greenwood_village/layout_overrides.json`)
1. **Bridge width:** bridge columns x 22 and x 25 (rows 35–39) changed to water/blocked. At a scale consistent with the
   character the bridge deck is about 2 cells wide; leaving the outer columns walkable let the player walk on water beside the deck.
2. **Prototype link at the South Entrance** (rect [22,47,4,1]) to the existing Greenwood Outskirts map, so the Phase 02
   combat loop (Corrupted Slimes) stays reachable until G03 spawns slimes in this map's Training Ground. It is **not** one
   of the two layout portals — both layout portals (Mystic Forest, Forgotten Mine) stay **disabled** as the 06 prompt requires.
3. **Functional NPCs:** the two existing Phase 02 NPCs stand on layout markers: Old Bram on `village_elder` [21.5,19.5],
   Sister Maren on `potion_merchant` [31.5,17.5]. They still use the PLACEHOLDER NPC drawing. The other 8 markers are metadata only (G03).

## What is deliberately NOT done (G03–G05)
NPC art/shops, slimes in the Training Ground, the two layout portals, minimap markers for shops, lighting/smoke/water
animation, the World Builder Studio. See WORLD_BUILDER_PLAN.md and the project roadmap.

## G03 — town services (built 2026-12-12)
| Marker role | NPC | Works now | Later |
|---|---|---|---|
| Elder | Old Bram (`npc_village_guide`) | dialogue | quests (Phase 06) |
| Healer (centre) | Sister Maren | heal to full | — |
| Blacksmith | Garrick | shop (weapons/armor) | refine, repair (Phase 05) |
| Merchant | Odda | shop (general goods) | — |
| Potion | Lysa | shop (potions) | — |
| Warehouse | keeper | dialogue | storage (Phase 05) |
| Class Trainer | trainer | dialogue | class change (Phase 04) |
| Inn | innkeeper | shop (bread) | rest (Phase 04) |
| Guard | guard | dialogue | — |
| Teleport | Seren | teleport → Outskirts (20 G) | Mystic Forest (Lv 10, map not built) |
| Guild | officer | dialogue | quests (06), guild (07) |
Training Ground: 6 Corrupted Slimes (3 spawns × 2), territory-locked; both layout portals closed with a reason; South Entrance prototype link kept. Map revision 3.

## G04 — atmosphere (built 2026-12-12)
Lantern/window/forge light, chimney smoke, falling leaves (cut from the tree sprites), dust, ground mist, wind sway, contact shadows; Day/Dusk/Night presets; Effects Off/Low/High. Data: `maps/greenwood_village/effects.json`, `data/config/lighting.json`, `data/config/camera.json`. G05 World Builder Studio built (2026-12-12): see WORLD_BUILDER_PLAN.md.
