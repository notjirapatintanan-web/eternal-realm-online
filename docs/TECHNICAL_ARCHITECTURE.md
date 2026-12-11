# Technical Architecture

## Stack
Browser game: Godot 4.3 stable · GDScript · Compatibility renderer → **Web export, single-thread, WebGL 2** · GitHub Pages · Supabase PostgreSQL + Auth · WebSocket (wss) to authoritative Godot headless zone servers. Full design: WEB_PLATFORM_PLAN.md.

### Web constraints for all code
No `Thread` in the client; no ENet/UDP; no local file system (FileDialog is desktop-only); only bundled fonts render (keep UI glyphs inside them); avoid browser-reserved keys or give alternatives; keep texture memory small (256 px game frames in atlases for the full 8-direction set); JSON data must match the export `include_filter`.

## Layers
```
data/ (JSON)          assets/ (PNG + manifest.json)
     │                         │
shared/  ── pure logic, no nodes that draw ─────────────────────────────
  core/json_util.gd         read JSON (res:// or OS path)
  core/direction8.gd        8 screen directions ↔ world vectors
  core/iso_projection.gd    2:1 world ↔ screen
  core/game_data.gd         autoload "GameData": loads data/ once
  animation/character_manifest.gd   manifest model, v0→v1 conversion, validation
  animation/animation_state_machine.gd  states, priority, interrupts, facing
  movement/movement_model.gd   intent → world velocity (server-reusable)
     │
client/  ── presentation ───────────────────────────────────────────────
  rendering/frame_loader.gd        textures (imported or runtime), sheet slicing, alpha check
  rendering/character_renderer.gd  AnimatedSprite2D + pivot + shadow + overlays + fallback
  character/player_character.gd    input → MovementModel → CharacterBody2D → FSM → renderer
  scenes/main_menu, iso_test_scene, placeholder_prop, placeholder_ground.gdshader
  ui/er_theme.gd
tools/   character_preview_studio/ (Godot), asset_audit/ (Python)
tests/   run_tests.tscn (unit), capture/ (Xvfb screenshots)
```

Rules: rendering never decides gameplay; `shared/` never touches rendering; all tunables in `data/` or manifests; every content record has a unique string id.

## Character pipeline
1. `CharacterManifest.load_from_file()` → data model (legacy pack manifests converted).
2. `CharacterRenderer.setup()` builds one SpriteFrames animation per `<anim>_<DIR>`.
3. Game code calls `renderer.play(state, facing)`; `resolve()` maps it to a real asset: requested → fallback chain (`animation_states.json`) → preferred direction SE. Missing results are flagged and emitted (`asset_missing`), never mirrored.
4. Pivot: node origin = feet; `sprite.offset = -pivot(anim, dir) + frame_offset`. Switching animations cannot move the character on the ground.
5. Playback speed = (fps override or manifest fps) × movement speed ratio, so feet track ground speed.
6. Frame events (`footstep`, later `hit`, `sound`, `effect`) come from the manifest and are emitted on frame change — for audio/VFX only.

## Animation state machine
Locomotion (idle/walk/run/sit, priority ≤1, looping) is a base layer. Actions play once and return via `next`. Accept rule: current is locomotion, or new priority higher, or current interruptible and new priority ≥ current. Death is terminal until `force("respawn")`. Data: `data/animation/animation_states.json`.

## Movement & camera
World space = tiles on the ground plane; screen = 2:1 projection (128×64 tiles). Speeds in `data/config/movement.json` are screen px/s along the SE diagonal and converted to world units. Facing = 45° sector of the world velocity (SE = +X). Camera2D follows the player with smoothing and zoom 0.5–3.5. Depth: a `y_sort_enabled` World node; every object's origin is its ground contact point. Collision: player ellipse vs prop footprint polygons; map edges are segment shapes.

## Rendering quality
Textures imported with mipmaps (`importer_defaults`), sprites use LINEAR_WITH_MIPMAPS — 512 px masters stay clean at 0.36 scale. Uniform scale only. Shadow: soft radial ellipse under the pivot, sized from the manifest.

## Toward multiplayer (Phase 03)
`MovementModel`, `AnimationStateMachine`, `Direction8`, `IsoProjection`, `CharacterManifest` (data only) are the parts a headless server will reuse. The client will send intents (move target, attack target) and render authoritative state with interpolation.
