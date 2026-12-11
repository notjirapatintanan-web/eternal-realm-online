# Game Balance

Phase 01 has no combat or progression. The only tuned numbers are presentation values:

| Value | Where | Current | Reason |
|---|---|---|---|
| Character render scale | manifest `render.default_scale` | 0.36 | ~170 px tall on a 128×64 tile, readable at 1080p |
| Walk speed | `data/config/movement.json` | 135 px/s (≈1.89 tiles/s along SE) | matches the walk cycle's foot travel |
| Run speed | same | 270 px/s | placeholder until run art exists |
| Accel / decel | same | 1400 / 1800 px/s² | responsive start/stop without snapping |
| Idle fps / walk fps | manifest | 7.14 / 9.09 | as delivered |

Planned balance module (Phase 02/04): all formulas (damage, hit/flee, crit, ASPD, HP/MP, EXP curve, drop rarity) in `data/` with min/max clamps (no negatives, no division by zero) and unit tests. Starting rarity split for tests: Common 65 / Uncommon 24 / Rare 8 / Epic 2.5 / Legendary 0.49 / Mythic 0.01 % — separate from the chance that a monster drops equipment at all.
