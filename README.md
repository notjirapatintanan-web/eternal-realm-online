# Eternal Realm Online

Browser-based classic fantasy 2.5D isometric MMORPG (hand-drawn dark fantasy, 8-direction sprites, real-time combat, Thai/English). Plays in a web browser (Godot Web export, WebGL 2) — architecture: [docs/WEB_PLATFORM_PLAN.md](docs/WEB_PLATFORM_PLAN.md).
**Current state (v0.6.0, see [docs/PROJECT_STATUS.md](docs/PROJECT_STATUS.md)):** Phase 02 local prototype + **Greenwood Village G01–G05** (G05 = World Builder Studio, a local owner map editor) — the 48×48 starting town built from the owner's hand-painted pack (NPCs with shops/heal/teleport, Training Ground with Corrupted Slimes, river and bridge, lantern/window light, smoke, leaves, mist, Day/Dusk/Night preview). Real-time combat, EXP/levels, loot, inventory/equipment, local save. Single-player; accounts and multiplayer start in Phase 03. NPC figures and the Outskirts field are still labelled placeholders.

**Repository:** https://github.com/notjirapatintanan-web/eternal-realm-online (private, branch `main`).

![Greenwood Village at night](docs/screenshots/greenwood_g04_night.jpg)

## Requirements

- **Godot 4.3** (standard build, not .NET) — https://godotengine.org/download/archive/4.3-stable/
- Optional for asset audits: Python 3.10+ with `Pillow` and `numpy`

## Open & run / วิธีเปิดโปรเจกต์

1. Open Godot 4.3 → **Import** → select `project.godot` in this folder → **Import & Edit**
   (first open imports textures and translations, takes ~10–30 s).
2. Press **F5** (Run Project). The main menu offers:
   - **Start / Continue — Greenwood** — play the Phase 02 prototype (local save)
   - **New character** — deletes the local save (asks first)
   - **Character Preview Studio** — inspect Male Novice animations
   - **Isometric Test Scene** — walk the Novice on a test map
   - **GM Studio — Monster Editor (local)** and **World Builder Studio (local)** — owner tools, shown only when running from the source in the Godot editor on a desktop; not part of the web build
   - **Language** — English / ไทย

Command line (no editor):

```bash
godot --path . --import
```

```bash
godot --path .
```

## Controls / การควบคุม

| Game (Phase 02) | |
|---|---|
| Left click | Move / attack monster / pick up loot / talk to NPC (hold = keep walking) |
| WASD | Move · Shift run |
| Tab | Target the nearest monster |
| 1–4 | Hotbar (drag items onto it) |
| I / E | Inventory / Equipment + status |
| Right click on an item | Use / equip / split / drop |
| Wheel | Zoom · G debug overlay · Esc menu (save, language, return) |

| Isometric Test Scene | |
|---|---|
| Left click | Move (click-to-move) |
| WASD / arrows | Move (screen directions) |
| Shift | Run (run SE frames; other directions flagged missing) |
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

## Web build / เวอร์ชันเว็บ

Needs the Godot 4.3 export templates (Editor → Manage Export Templates → Download). The "Web" preset is single-thread, so no special server headers are needed.

```bash
GODOT=/path/to/godot tools/web/export_web.sh
```

```bash
python3 tools/web/serve.py
```

Open http://localhost:8060. The exported folder (and `build/EternalRealmOnline_web_build.zip`) also contains double-click launchers for testers: `START_WINDOWS.bat`, `START_MAC.command`, `START_LINUX.sh` (need Python 3; see `README_TH.txt`).

Browser smoke test (needs Node + Playwright with Chromium):

```bash
node tools/web/smoke_test.js /tmp/er_web http://127.0.0.1:8060/index.html
```

### Deploy to GitHub Pages
1. Push this repository to GitHub (`main` branch) — done: `notjirapatintanan-web/eternal-realm-online`.
2. Repository **Settings → Pages → Source: GitHub Actions**. **Note:** the repository is **private**; GitHub Pages for private repositories needs a paid plan (GitHub Pro/Team). On the free plan either make the repository public (the owner's art then becomes publicly visible) or keep testing with the downloadable web build (`START_WINDOWS.bat`). Until Pages is enabled the workflow's build/test steps still run and only the deploy step fails.
3. Every push to `main` runs `.github/workflows/web.yml`: secret check → import → unit tests → Web export → deploy. The URL appears in the workflow summary (`https://<user>.github.io/<repo>/`).

Supabase and the game server are not connected yet (milestones W1/W2). Server settings template: `.env.example` — never commit a real `.env` or any secret key.

## Git / GitHub notes
- `git clone https://github.com/notjirapatintanan-web/eternal-realm-online.git`, then open `project.godot` in Godot 4.3 (first import ~1 min).
- **Commit `*.import` files** (Godot 4 needs them); `.godot/`, builds and zips are ignored (`.gitignore`).
- **Secrets never go in git:** `.env*` (except `.env.example`), keys, certificates and credential files are ignored, and `tools/ci/check_secrets.sh` (run in CI and before every commit) fails on Supabase secret/service-role keys, private keys, GitHub/AWS/Google tokens and database URLs with passwords. The client may only contain the Supabase URL + publishable key.
- **Git LFS: not used (checked 2026-12-12).** Largest file 10.7 MB (owner's animation pack zip), repository ≈ 150 MB, far below GitHub's 100 MB per-file limit; plain git keeps clones and the CI simple. Switch to LFS before adding files over ~50 MB or when the repository passes ~1 GB (e.g. many 8-direction 512 px frame sets).
- Never force-push `main`.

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
