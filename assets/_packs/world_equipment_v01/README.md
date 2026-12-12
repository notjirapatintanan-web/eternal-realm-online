# Eternal Realm Online — World & Equipment Asset Pack v0.1

Prototype art and UI icon pack for Claude Code. All paths in manifest.json are relative to this folder.

## Contents
- monsters/concepts: 10 individual monster concept PNGs.
- maps/greenwood_village: map concept and environment reference sheet.
- equipment/concepts: weapon and armor reference sheets.
- equipment/icons: original sheet and 24 individually cropped 192×192 RGB UI icons, with decorative frames.

## Import rules
Use the individual icons for prototype inventory UI. Register stable monster/item IDs from manifest.json. Treat concept-only images as design references, not final render assets. Do not substitute concept images for transparent animated sprites. Do not imply equipment visuals work until direction-specific layers exist. Map collision, navigation, occlusion and modular props must be authored and tested separately.

## Next milestone
1. Produce one Corrupted Slime transparent sprite and idle/move/attack/hit/death animation; validate pivot and scale in engine.
2. Produce modular Greenwood Village ground tiles and isolated transparent props; implement collision, portals, navigation and depth sorting.
3. Import inventory icons; create item definitions and test inventory/equip logic. Build equipment layers after the base character pipeline is stable.

No engine test has been performed. Stats, drop rates and balance are not specified in this pack.
