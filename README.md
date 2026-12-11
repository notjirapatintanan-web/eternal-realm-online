# Eternal Realm Online

Classic fantasy 2.5D isometric MMORPG (hand-drawn dark fantasy, 8-direction sprites, real-time combat, Thai/English).
**Current milestone: Phase 01 — Character & Visual Vertical Slice** (prototype art, single-player, no networking yet).

![SE route](docs/screenshots/scene_se_route.gif)

## Requirements

- **Godot 4.3** (standard build, not .NET) — https://godotengine.org/download/archive/4.3-stable/
- Optional for asset audits: Python 3.10+ with `Pillow` and `numpy`

## Open & run / วิธีเปิดโปรเจกต์

1. Open Godot 4.3 → **Import** → select `project.godot` in this folder → **Import & Edit**
   (first open imports textures and translations, takes ~10–30 s).
2. Press **F5** (Run Project). The main menu offers:
   - **Character Preview Studio** — inspect Male Novice animations
   - **Isometric Test Scene** — walk the Novice on a test map
   - **Language** — English / ไทย

Command line (no editor):

```bash
godot --path . --import
```

```bash
godot --path .
```

## Controls / การควบคุม

| Isometric Test Scene | |
|---|---|
| Left click | Move (click-to-move) |
| WASD / arrows | Move (screen directions) |
| Shift | Run (no run frames yet → shows walk, flagged missing) |
| Wheel, + / - | Zoom |
| F1 | Pivot / hitbox / collision overlays |
| F2 | Ground shadow on/off |
| F3 | SE route test (acceptance test 14) |
| R / Esc | Reset position / back to menu |

| Character Preview Studio | |
|---|---|
| Space | Play / pause |
| ← / → | Step one frame |
| Wheel | Zoom; right/middle drag pans |

## Tests

```bash
godot --headless --path . res://tests/run_tests.tscn
```

```bash
python3 -I tools/asset_audit/audit_character.py assets/characters/novice_male/manifest.json --md docs/reports/asset_audit_novice_male.md
```

Visual capture (Linux, needs Xvfb): see `docs/TEST_PLAN.md`.

## Where things are

| Path | What |
|---|---|
| `assets/characters/novice_male/` | Official Male Novice art + `manifest.json` (`_source/` = owner's original pack, untouched) |
| `data/` | Editable configuration: animation states, layer order, movement, iso projection |
| `shared/` | Engine-light game logic (directions, iso math, manifest model, state machine, movement) |
| `client/` | Rendering, player controller, scenes, UI theme |
| `tools/` | Character Preview Studio, Python asset audit |
| `tests/` | Headless unit tests, visual capture script |
| `docs/` | Design, architecture, asset specs, status, reports, screenshots |
| `server/`, `database/`, `admin/` | Reserved for Phase 03+ (empty by design) |

Status and next steps: **[docs/PROJECT_STATUS.md](docs/PROJECT_STATUS.md)** · Missing art: **[docs/ASSET_REQUIREMENTS.md](docs/ASSET_REQUIREMENTS.md)**
