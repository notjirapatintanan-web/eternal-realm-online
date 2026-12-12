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

## Current asset status (2026-12-12)
**SE only, all six core animations:** idle 6, walk 8 (first pack) + run 8, attack_normal 10, hit 4, death 10 (action pack v0.1) = 46 / 368 frames. Other directions render the SE frames with a visible MISSING ASSET warning (never mirrored). 8-direction animation is not complete.

| Anim | fps (ms/frame) | Loop | End | Pivot (SE) | Corrections in manifest |
|---|---|---|---|---|---|
| idle | 7.14 (140) | ✓ | — | 256,490 | — |
| walk | 9.09 (110) | ✓ | — | 266,488 | — |
| run | 11.11 (90) | ✓ | — | 265,489 | x aligned to idle body centre |
| attack_normal | 11.11 (90) | ✗ | → locomotion | 277,479 | scale ×1.12; x ramp 0→48 px (art drifts left); feet planted per frame; `attack_impact` on frame 5 (0-based) |
| hit | 10 (100) | ✗ | → locomotion | 263,487 | feet planted per frame (knock-back drift kept) |
| death | 8.33 (120) | ✗ | holds frame 10 until respawn | 259,487 | scale ×0.92; body planted per frame |

## Runtime rules (game scene, `WorldViews.PlayerView`)
- **Facing (8 directions, screen space):** the simulation sets facing from the real movement on the ground (`Direction8.from_world_vector`, 45° sectors on the ground plane, which map to N = up the monitor, SE = bottom-right…), for WASD, click-to-move and every path segment; pressing into a wall still turns toward the key; stopping keeps the last facing (idle never resets to SE); attacking faces the target (`from_world_vector(target - self)`), also behind. Online the server sends facing in every snapshot.
- **Facing lock:** states with `lock_facing` (attack_normal/heavy/skill, dodge; monster attack) keep their direction for the whole swing; a facing asked for meanwhile is applied when the state ends. A new action aims at its own target (`set_facing(dir, true)`).
- **Missing directions:** `CharacterRenderer.resolve()` maps (state, direction) from the manifest. A direction that is not delivered shows the **placeholder still of that direction** (manifest animation `still`, from the owner's 8-direction draft) for states with `use_direction_still`; others (death) show the SE frames. Never mirrored. "PLACEHOLDER (still)" is drawn under the feet and the HUD names the missing animation. Without a still, a gold ground arrow shows the real facing.
- **Run** loops while moving with Shift held; playback speed follows real ground speed (as walk).
- **Attack** plays once, then returns to idle/walk. The simulation sends the swing length (`motion`, ≤ attack interval) and the frames are played at the speed that fits it, so the `attack_impact` frame lands on the moment the simulation resolves damage (`balance.combat.attack_hit_delay` 0.45 s of `attack_motion_time` 0.9 s, both compressed together when attack speed is faster). Damage is never decided by the animation.
- **Hit** plays once when standing, or during the recovery of an attack (after the impact frame). Before the impact frame, and while walking/running, only the red flash is shown (no frozen swing, no sliding feet).
- **Death** cannot be interrupted, holds its last frame; the respawn panel appears 1.5 s later below the character so the animation is visible. Respawn → idle.
- A state whose frames are missing entirely is ended by time; real one-shot frames end on the last frame.

## Speed sync
Walk authored at 9.09 fps matches 135 px/s screen speed at scale 0.36 (measured from planted-foot travel ~37 src px/frame). Playback scales with real speed (clamped 0.6–1.6×). Remaining vertical foot slide on the diagonal is an art issue (KNOWN_ISSUES A5).

## Transitions
No blending (frame-by-frame art). Every switch restarts the new animation at frame 0 with a constant ground pivot. Continuity between animations depends on the art: the corrections above remove ground/scale jumps, but pose and proportion differences between packs (idle is drawn in a different style) still pop — see KNOWN_ISSUES AP-series.
