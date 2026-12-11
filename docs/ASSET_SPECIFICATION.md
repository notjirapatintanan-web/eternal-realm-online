# Asset Specification

## Character frames
| Property | Value |
|---|---|
| Master canvas | 512 × 512 px, every frame of every animation |
| Format | PNG, RGBA, **8-bit alpha** (no indexed/GIF-derived 1-bit alpha), no premultiplied fringe |
| Background | fully transparent (corner α = 0); no halo — check on magenta in the Preview Studio |
| Pivot | ground-level centre between the feet; same pixel for all frames of one animation. Current Novice: idle (256,490), walk (266,488) |
| Ground line | feet touch y≈488–490 in every frame that has a support foot |
| Scale | same character height in all animations (Novice ≈ 475 px head-to-sole at master size) and same proportions as the reference sheet |
| Lighting | key light from upper-left, matching the reference sheet; consistent across frames |
| Handedness | sword in RIGHT hand, pauldron on LEFT shoulder, sash on the front-left — in every direction |
| In-game size | rendered at 0.36 (≈170 px tall) on a 128×64 iso tile; configurable per manifest |
| Naming | `<character>_<anim>_<dir>_<NNN>.png` lower-case, 1-based, 3 digits, e.g. `novice_male_attack_ne_007.png` |
| Folder | `assets/characters/<character>/<anim>/` |
| Sprite sheets (optional) | row-major, equal cells, cell = master canvas; listed in manifest `sheet` |

## Directions
Screen directions as the artist sees the monitor: N up, E right, S down, W left, diagonals between. On the 2:1 iso ground, SE/NW/NE/SW are the tile diagonals (26.6° from horizontal); a walk drawn for SE should travel 2 px right for every 1 px down.

## Environment
Tiles 128×64 diamond (2:1), props pivot at the centre of their ground footprint, transparent PNG, hand-painted texture, same light direction.

## Asset registry
| Asset | Path | Version | Status | Source / licence |
|---|---|---|---|---|
| Male Novice idle SE (6) | `assets/characters/novice_male/idle/` | pack 2026-12 | prototype — issues A1–A3 | Owner (Eternal_Realm_Novice_SE_Animation_Pack.zip). Licence: owner to confirm |
| Male Novice walk SE (8) | `assets/characters/novice_male/walk/` | pack 2026-12 | prototype — issues A4, A5 | same |
| Idle/Walk SE sheets | `assets/characters/novice_male/sprites/` | pack 2026-12 | prototype | same |
| Original pack (zip + extracted) | `assets/characters/novice_male/_source/` | pack 2026-12 | read-only archive | same |
| Concept art | `assets/characters/novice_male/concept/novice_male_concept_art.webp` | — | reference only | Owner |
| Reference sheet | `assets/characters/novice_male/reference/novice_male_reference_sheet.webp` | — | reference only (canonical design) | Owner |
| 8-dir turnaround draft | `assets/characters/novice_male/reference/novice_male_8dir_turnaround_draft.webp` | — | reference only, not animation | Owner |
| Idle/walk preview GIFs, alt 8-frame idle | `assets/characters/novice_male/reference/` | — | reference only | Owner |
| Noto Sans Thai | `assets/fonts/NotoSansThai.ttf` | Google Fonts main | in use (UI) | SIL OFL 1.1 (`assets/fonts/OFL.txt`) |
| Placeholder ground shader / props | `client/scenes/placeholder_*` | — | **PLACEHOLDER** | project code |
