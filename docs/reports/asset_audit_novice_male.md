# Asset audit — `novice_male`

Manifest: `assets/characters/novice_male/manifest.json`  
Frame canvas: 512×512

## Animations present

| Anim/Dir | Frames | Target | Ground y (median, spread) | Foot x mean | Head x spread | Height (median, spread) | 1-bit alpha | Suggested pivot | Manifest pivot |
|---|---:|---:|---|---:|---:|---|---:|---|---|
| idle/SE | 6 | 6 | 489.0 (±2) | 231.2 | 13.2 | 478.0 (±16) | 6 | [231, 489] | [256, 490] |
| walk/SE | 8 | 8 | 488.0 (±22) | 294.5 | 1.8 | 473.0 (±23) | 0 | [295, 488] | [266, 488] |

## Per-frame measurements

### idle/SE

| # | bbox | ground y | foot x | head x | height | alpha levels |
|---:|---|---:|---:|---:|---:|---:|
| 1 | [146, 13, 354, 489] | 489 | 231.6 | 265.3 | 476 | 2 |
| 2 | [140, 8, 364, 489] | 488 | 231.5 | 259.6 | 480 | 2 |
| 3 | [149, 1, 366, 489] | 489 | 231.6 | 252.1 | 488 | 2 |
| 4 | [151, 6, 364, 490] | 490 | 231.1 | 264.2 | 484 | 2 |
| 5 | [149, 16, 367, 490] | 490 | 231.4 | 263.5 | 474 | 2 |
| 6 | [151, 17, 363, 490] | 489 | 230.0 | 261.7 | 472 | 2 |

### walk/SE

| # | bbox | ground y | foot x | head x | height | alpha levels |
|---:|---|---:|---:|---:|---:|---:|
| 1 | [109, 15, 377, 488] | 488 | 315.7 | 271.4 | 473 | 256 |
| 2 | [114, 15, 378, 489] | 489 | 286.8 | 270.3 | 474 | 255 |
| 3 | [111, 15, 377, 467] | 467 | 249.0 | 271.5 | 452 | 256 |
| 4 | [96, 15, 383, 486] | 484 | 317.0 | 272.0 | 469 | 256 |
| 5 | [95, 14, 375, 489] | 489 | 313.4 | 271.1 | 475 | 256 |
| 6 | [104, 15, 354, 488] | 488 | 283.1 | 270.6 | 473 | 256 |
| 7 | [114, 14, 334, 488] | 488 | 248.7 | 271.1 | 474 | 256 |
| 8 | [97, 14, 397, 484] | 484 | 342.5 | 272.1 | 470 | 256 |

## Cross-animation consistency

- **SE**: walk/idle height ratio 0.99, head-x delta 10.2px, foot-x delta 63.3px, ground delta -1.0px

## Automated issues

- **warning** `idle/SE` — 6/6 frames have 1-bit alpha (from indexed GIF) - jagged edges when scaled; request PNG with full 8-bit alpha
- **warning** `walk/SE#3` — lowest solid row y=467 is 21.0px above the animation's ground line (488.0): character floats or both feet are lifted

## Missing animation/direction combinations (46)

`attack_normal/N`, `attack_normal/NE`, `attack_normal/E`, `attack_normal/SE`, `attack_normal/S`, `attack_normal/SW`, `attack_normal/W`, `attack_normal/NW`, `death/N`, `death/NE`, `death/E`, `death/SE`, `death/S`, `death/SW`, `death/W`, `death/NW`, `hit/N`, `hit/NE`, `hit/E`, `hit/SE`, `hit/S`, `hit/SW`, `hit/W`, `hit/NW`, `idle/N`, `idle/NE`, `idle/E`, `idle/S`, `idle/SW`, `idle/W`, `idle/NW`, `run/N`, `run/NE`, `run/E`, `run/SE`, `run/S`, `run/SW`, `run/W`, `run/NW`, `walk/N`, `walk/NE`, `walk/E`, `walk/S`, `walk/SW`, `walk/W`, `walk/NW`
