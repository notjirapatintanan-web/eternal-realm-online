# Changelog

## [0.1.3-launchers] - 2026-12-12
### Added
- Double-click launchers in the web build (`START_WINDOWS.bat`, `START_MAC.command`, `START_LINUX.sh`, `README_TH.txt`) for testing Option B without typing commands.
### Fixed
- `export_web.sh` writes `build/.gdignore` so Godot no longer imports files inside `build/web`.

## 0.1.2-verify — 2026-12-11
Phase 01 + W0 verification pass (no new phase started)

### Fixed
- Studio validation compared frame textures with the window size instead of the manifest frame size.
- One-frame redraw of the previous state in a new facing when starting to move (false missing-asset warning).
- Test runner: frame-waiting (async) tests now awaited; test names printed correctly.
- 12 GDScript warnings (integer division, shadowed variables, built-in name `log`).

### Added
- Integration tests in the real scenes: idle/walk frame coverage and looping, SE route (speed, line, transitions, footsteps), collision with props and map edges, Y-sort/occlusion, missing directions never mirrored, Studio controls (FPS/scale/zoom/backgrounds/toggles/step), Idle→Walk→Idle transition, scene-switch leak probe. 27 tests / 185 checks.
- `tools/ci/strict_gdscript.sh` (warnings as errors) — also in CI.
- `tests/perf/perf_probe.tscn` (1/10/50 characters); test scene prints an FPS summary to the console on exit (works in web builds).
- Web smoke test also checks the Thai menu.

## 0.1.1-w0 — 2026-12-11
W0 Web foundation (platform changed to browser game by owner directive)

### Added
- Web export preset (single-thread, WebGL 2), `tools/web/` export, serve and Chromium smoke-test scripts.
- GitHub Actions: secret check, unit tests, Web export, GitHub Pages deploy.
- `tools/ci/check_secrets.sh`, `.env.example`, docs/WEB_PLATFORM_PLAN.md (compatibility audit, Supabase/RLS design, server design, revised roadmap).

### Changed
- UI glyphs the web build cannot draw replaced with ASCII; Studio file import disabled on web; 1/2/3 aliases for F1–F3.
- CLAUDE.md, architecture, security, test plan and status docs updated for the browser platform.

## 0.1.0-phase01 — 2026-12-11
Phase 01 — Character & Visual Vertical Slice (awaiting owner review)

### Added
- Godot 4.3 project (GL Compatibility), main menu with English/Thai toggle (Noto Sans Thai, OFL).
- Official Male Novice asset import: 6 idle + 8 walk SE frames renamed to the naming convention; original pack kept untouched in `_source/`; reference/concept images archived.
- Character manifest schema v1 + in-memory conversion of the owner's pack manifest.
- `CharacterRenderer`: per-animation ground pivot, uniform scale, mipmapped filtering, ground shadow, hitbox/collision/pivot/bounds overlays, onion skin, animation events, explicit missing-asset fallback (never mirrored).
- `AnimationStateMachine` (13 states, priorities/interrupts from `data/animation/animation_states.json`).
- `MovementModel` (world-space, click-to-move + WASD, accel/decel, arrival); walk speed calibrated to the delivered walk cycle (135 px/s).
- Isometric test scene: placeholder ground + props, Y-sort depth, occlusion fade, collision, camera follow/zoom, HUD with live asset status, SE route test.
- Character Preview Studio: character/animation/8-direction selection, play/pause/step, FPS, scale, zoom, 10 backgrounds, grid, pivot, hitbox, collision, bounds, shadow, onion skin, ground-motion foot-slide check, Idle→Walk→Idle transition test, manifest import, sprite-sheet import, validation matrix, layer-order panel, log.
- Python asset audit tool (`tools/asset_audit/audit_character.py`) and report.
- Headless test runner (19 tests) and Xvfb visual capture script.
- Project documentation set.
