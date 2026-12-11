# Data Schema

## Character manifest v1 — `assets/characters/<id>/manifest.json`
```jsonc
{
  "schema_version": 1,
  "character_id": "novice_male",          // unique id
  "display_name": "Male Novice",
  "status": "prototype",                  // prototype | approved
  "frame_width": 512, "frame_height": 512,
  "default_pivot": [256, 490],
  "render": { "default_scale": 0.36, "shadow": { "radius_x": 70, "radius_y": 22, "opacity": 0.45, "offset_y": 0 } },
  "hitbox":   { "x": -70, "y": -470, "w": 140, "h": 470 },   // source px relative to pivot
  "collision": { "radius_x": 55, "radius_y": 28 },            // ground ellipse, source px
  "animations": {
    "<anim>": {
      "fps": 9.09, "loop": true,
      "events": [ { "frame": 0, "type": "footstep", "data": { "foot": "front" } } ],   // 0-based frame
      "directions": {
        "<DIR>": {
          "status": "prototype",
          "pivot": [266, 488],
          "frames": ["walk/novice_male_walk_se_001.png", "..."],   // relative to manifest folder
          "frame_offsets": [[0,0], "..."],                          // optional per-frame px correction
          "sheet": { "path": "sprites/...png", "columns": 4, "rows": 2, "count": 8 }  // optional
        }
      }
    }
  }
}
```
Legacy (owner pack, "v0"): top-level `character`, `direction`, `frame_size`, `pivot_suggested`, `animations.<name>.{frames, fps|frame_duration_ms, loop, sheet, columns, rows}` — converted by `CharacterManifest.convert_legacy()`.

## Config files — `data/`
| File | Content |
|---|---|
| `animation/animation_states.json` | state → priority, loop, interruptible, target_frames, fallback, next |
| `animation/layer_order.json` | modular layer list and back-to-front order per direction |
| `config/movement.json` | walk/run speed, reference speed for animation sync, accel/decel, arrival |
| `config/iso.json` | tile width/height of the projection |

Planned (Phase 02+): `data/monsters/*.json`, `data/items/*.json`, `data/skills/*.json`, `data/classes/*.json`, `data/exp_tables/*.json`, `data/maps/*.json`, `data/drops/*.json` — one record per unique id, validated by a schema test.

## Database (Phase 03, outline)
accounts, characters, character_stats, character_skills, items (unique instance id), inventory, equipment, monsters, drop_tables, maps, npcs, quests, character_quests, guilds, guild_members, friends, marketplace, transactions, mail, pets, achievements, game_logs, admin_logs — with FKs, migrations, audit log; passwords Argon2id. Detailed in SERVER_ARCHITECTURE.md when Phase 03 starts.
