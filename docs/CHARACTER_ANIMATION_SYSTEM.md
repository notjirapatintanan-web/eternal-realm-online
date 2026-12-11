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
fps, loop, per-direction pivot, optional `frame_offsets`, events `[{frame, type, data}]`. Spec targets: Idle 6, Walk 8, Run 8, Attack 10, Hit 4, Death 10 = 46/direction, 368 total.

## Current asset status
Only **SE idle (6) and SE walk (8)** exist. Everything else renders the closest real asset with a visible warning. 8-direction animation is not complete.

## Speed sync
Walk authored at 9.09 fps matches 135 px/s screen speed at scale 0.36 (measured from planted-foot travel ~37 src px/frame). Playback scales with real speed (clamped 0.6–1.6×). Remaining vertical foot slide on the diagonal is an art issue (KNOWN_ISSUES A5).

## Transitions
No blending (frame-by-frame art). Idle↔Walk switches restart the new loop at frame 0; ground pivot constant. Attack damage timing will use the attack's `hit` event for visuals while the server decides the result.
