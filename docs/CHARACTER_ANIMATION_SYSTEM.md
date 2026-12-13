# Character Animation System

## Directions
`N, NE, E, SE, S, SW, W, NW` — screen directions. World +X = SE, +Y = SW. Keyboard: W=N, D=E, S+D=SE, etc. Click-to-move facing = sector of the world movement vector.

## States (data/animation/animation_states.json)
| State | Priority | Loop | Interruptible | Target frames | Fallback | Next |
|---|---:|---|---|---:|---|---|
| idle | 0 | ✓ | ✓ | 6 | — | — |
| walk | 1 | ✓ | ✓ | 8 | idle | — |
| run | 1 | ✓ | ✓ | 8 | walk | — |
| sit | 1 | ✓ | ✓ | 4 | idle | — |
| emote | 2 | | ✓ | 8 | idle | idle |
| casting | 4 | ✓ | ✓ | 6 | idle | — |
| attack_normal | 5 | | ✗ | 10 | idle | idle |
| attack_heavy | 5 | | ✗ | 12 | attack_normal | idle |
| attack_skill | 6 | | ✗ | 12 | attack_normal | idle |
| dodge | 7 | | ✗ | 6 | walk | idle |
| hit | 8 | | ✓ | 4 | idle | idle |
| death | 100 | | ✗ | 10 | idle | (terminal) |
| respawn | 90 | | ✗ | 8 | idle | idle |

"Fallback" is only what is *drawn* when frames are missing — the state itself is still the requested one, and the HUD/Studio show "MISSING ASSET".

## Manifest-driven parameters
fps, loop, `hold_last_frame`, per-direction pivot, optional `frame_offsets` (per-frame px), optional `scale_correction` (for art drawn at another size), events `[{frame, type, data}]` (`footstep`, `attack_impact`). Spec targets: Idle 6, Walk 8, Run 8, Attack 10, Hit 4, Death 10 = 46/direction, 368 total.

## Current asset status (2026-12-12, version 0.7.3)
**8 directions for idle / walk / run / attack_normal / hit; death SE only.** SE = prototype set (46 frames, table below). N, NE, E, S, SW, W, NW = owner **draft** packs (status `draft` in the manifest): idle 6, walk 8 (Walk V2), run 6, attack 9, hit 4 per direction — real delivered counts, never padded. Total 277 / 368 frames. Death in the 7 other directions is missing (SE death shown, HUD notice). Details and quality notes: ASSET_REQUIREMENTS B, KNOWN_ISSUES D7–D12. **Not production art.**

Draft directions: pivot = median torso axis + ground line (Walk V2: the pack's 256,490, measured within 6 px); `scale_correction` per direction (V1 drafts ≈1.07–1.20, Walk V2 0.97–1.00) so every direction matches the SE height. fps and loop are the SE values (the packs use the same). The `attack_impact` event is frame 5 (0-based) in every direction: frame 6 of 10 (SE) / of 9 (drafts) — the sword-forward frame in both.

Runtime copies: the game loads 384 px trimmed copies of the 512 px masters (`data/animation/frame_trim.json`, `FrameLoader`); `sprite.offset × tex_ratio` = manifest pivot. Audits use `FrameLoader.master_image()`.

| Anim | fps (ms/frame) | Loop | End | Pivot (SE) | Corrections in manifest |
|---|---|---|---|---|---|
| idle | 7.14 (140) | ✓ | — | 256,490 | — |
| walk (V14) | 25 (40) | ✓ | — | 192,472 (cell 384×512) | footstep 0, 14 |
| run | 11.11 (90) | ✓ | — | 265,489 | x aligned to idle body centre |
| attack_normal | 11.11 (90) | ✗ | → locomotion | 277,479 | scale ×1.12; x ramp 0→48 px (art drifts left); feet planted per frame; `attack_impact` on frame 5 (0-based) |
| hit | 10 (100) | ✗ | → locomotion | 263,487 | feet planted per frame (knock-back drift kept) |
| death | 8.33 (120) | ✗ | holds frame 10 until respawn | 259,487 | scale ×0.92; body planted per frame |

## Runtime rules (game scene, `WorldViews.PlayerView`)
- **Facing (8 directions, screen space):** the simulation sets facing from the real movement on the ground (`Direction8.from_world_vector`, 45° sectors on the ground plane, which map to N = up the monitor, SE = bottom-right…), for WASD, click-to-move and every path segment; pressing into a wall still turns toward the key; stopping keeps the last facing (idle never resets to SE); attacking faces the target (`from_world_vector(target - self)`), also behind. Online the server sends facing in every snapshot.
- **Facing lock:** states with `lock_facing` (attack_normal/heavy/skill, dodge; monster attack) keep their direction for the whole swing; a facing asked for meanwhile is applied when the state ends. A new action aims at its own target (`set_facing(dir, true)`).
- **Per-direction frames:** the state + direction key (`walk_NW`, `attack_normal_S` …) comes from the manifest; the renderer only restarts an animation when the key changes (state or direction), never every frame. One-shot actions are timed with the frame count of the direction shown (`PlayerView.action_length(state, dir)`), so a 9-frame draft swing and the 10-frame SE swing both fit the simulation's attack time.
- **Debug panel (G key):** state, locomotion, facing (+ lock), requested and shown key, frame n/N, playback speed, art status, pivot, scale, missing asset.
- **Missing directions:** `CharacterRenderer.resolve()` maps (state, direction) from the manifest. A direction that is not delivered shows the **placeholder still of that direction** (manifest animation `still`, from the owner's 8-direction draft) for states with `use_direction_still`; others (death) show the SE frames. Never mirrored. "PLACEHOLDER (still)" is drawn under the feet and the HUD names the missing animation. Without a still, a gold ground arrow shows the real facing.
- **Run** loops while moving with Shift held; playback speed follows real ground speed (as walk).
- **Attack** plays once, then returns to idle/walk. The simulation sends the swing length (`motion`, ≤ attack interval) and the frames are played at the speed that fits it, so the `attack_impact` frame lands on the moment the simulation resolves damage (`balance.combat.attack_hit_delay` 0.45 s of `attack_motion_time` 0.9 s, both compressed together when attack speed is faster). Damage is never decided by the animation.
- **Hit** plays once when standing, or during the recovery of an attack (after the impact frame). Before the impact frame, and while walking/running, only the red flash is shown (no frozen swing, no sliding feet).
- **Death** cannot be interrupted, holds its last frame; the respawn panel appears 1.5 s later below the character so the animation is visible. Respawn → idle.
- A state whose frames are missing entirely is ended by time; real one-shot frames end on the last frame.

## Speed sync
**Walk V14 (0.7.4):** 8 directions × 28 frames from the pack sheets (`res://NoviceWalkV14/sheets/walk_<DIR>.png`, 7×4 cells of 384×512, row-major), manifest `sheet {path, columns, rows, count}` + `frame_size` per direction. Plays at 25 fps (1.12 s) at normal walk speed in every direction; playback still follows real ground speed (clamped 0.6–1.6×) while accelerating. Turning inside the same looping animation keeps frame and progress (`CharacterRenderer.play`). Switch / roll back: `tools/assets/switch_walk_set.py`. Foot slide vs game speed: KNOWN_ISSUES W1.

## Transitions
No blending (frame-by-frame art). Every switch restarts the new animation at frame 0 with a constant ground pivot. Continuity between animations depends on the art: the corrections above remove ground/scale jumps, but pose and proportion differences between packs (idle is drawn in a different style) still pop — see KNOWN_ISSUES AP-series.
