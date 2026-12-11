# CLAUDE.md — rules for anyone (human or AI) working on Eternal Realm Online

Read `docs/PROJECT_STATUS.md` first. It says which phase is active and what is approved.

## Non-negotiables
1. **Phase gate.** Work only inside the approved milestone (see docs/PROJECT_STATUS.md). Do not start the next one without the owner's approval.
2. **Stack is fixed (owner directive, docs/WEB_PLATFORM_PLAN.md):** browser game — Godot 4.3 stable, GDScript, Compatibility renderer, **Web export single-thread** (WebGL 2), GitHub Pages hosting, Supabase PostgreSQL + Supabase Auth, WebSocket (wss) to an authoritative Godot headless game server. Changing engine/architecture needs owner approval.
2a. **Web first.** Every feature must run in the single-thread Web export: no `Thread` in client code, no ENet/UDP, no local file system, no system fonts (bundle every glyph you show), no browser-reserved shortcuts without an alternative. Re-export and run `tools/web/smoke_test.js` after every major system.
2b. **Keys.** The client may contain only the Supabase URL + publishable key. Secret/service-role keys live only in the game server's environment. RLS on every table. Never write per-frame state (positions) to the database.
3. **Art direction is fixed:** high-quality hand-drawn isometric 2.5D medieval dark fantasy (docs/ART_DIRECTION.md). Forbidden as final art: pixel art, stickmen, emoji, geometric/vector/SVG characters, concept art with background used as a sprite.
4. **Official character only.** Never redesign the Male Novice. Never mirror/rotate frames to fake a missing direction (outfit is asymmetric: sword in RIGHT hand, pauldron on LEFT shoulder per reference sheet). Show missing assets explicitly instead.
5. **Placeholders must say so.** Anything not final carries "PLACEHOLDER"/"(PH)" on screen and is listed in docs/ASSET_REQUIREMENTS.md.
6. **No fake UI.** Every button works or is disabled with a visible reason.
7. **Never claim a test passed without running it.** Record real results in docs/PROJECT_STATUS.md and docs/TEST_PLAN.md. No performance or player-count claims without measurements.
8. **Data-driven.** Monsters, items, skills, classes, EXP, drop rates, animation timing, pivots, speeds live in `data/` or manifests — not in code. Every record has a unique id.
9. **Separation.** `shared/` holds logic with no rendering (future server reuse). Rendering (`client/rendering`) knows nothing about movement/combat/network. Server will be authoritative from Phase 03: client animation events are for audio/visual sync only, never to approve damage.
10. **Never edit the owner's source art.** `assets/**/_source/` is read-only. Corrections go in manifests (`pivot`, `frame_offsets`).
11. Secrets never in code or git. No paid services/assets without approval.

## Conventions
- Frames: `assets/characters/<id>/<anim>/<id>_<anim>_<dir>_<NNN>.png`, e.g. `novice_male_walk_se_003.png`; 512×512 master, transparent PNG, pivot = ground centre between the feet.
- Directions are SCREEN directions (N = up on the monitor). SE = world +X (docs/CHARACTER_ANIMATION_SYSTEM.md).
- Manifest schema v1: docs/DATA_SCHEMA.md. Legacy pack manifests are converted in memory by `CharacterManifest`.
- GDScript: static typing, `class_name` for reusable types, tabs. Warnings about Variant inference are errors in this project — type explicitly.
- Tests: `godot --headless --path . res://tests/run_tests.tscn` and `tools/ci/check_secrets.sh` must pass before committing; add tests for new logic. CI (`.github/workflows/web.yml`) runs both, exports Web and deploys to Pages from `main`.
- After significant changes update: docs/PROJECT_STATUS.md, CHANGELOG.md, docs/KNOWN_ISSUES.md (and ASSET_REQUIREMENTS.md if art needs change).
- End each work session with: what was built, files changed, real test results, what is not done, problems, assets needed, how to run, how to test, recommended next step.
