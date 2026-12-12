# Eternal Realm Online — Corrupted Slime v0.1

Prototype game assets for Claude Code. Eight independent generated direction illustrations were cut from the atlas; the baked pale checkerboard was removed and PNG alpha verified. Motion is procedural deformation of the original art (not separately hand-drawn poses): squash/stretch, directional shear, hop/lunge and flattening. No mirroring is used. The directions are mapped by visual inspection; check N/NE/E and SW/W/NW in the actual camera. Some original artistic differences and edge halos may remain.

- 8 directions, 288 animation frames total (6 idle, 8 move, 8 attack, 4 hit, 10 death per direction).
- RGBA PNG 512×512, ground anchor (256,490) pixels from top-left; for centered sprites use offset (0,-234). Do not auto-trim frames.
- All 40 GIFs loop for visual inspection only. The game must not loop attack, hit or death; death holds the last frame. GIFs use binary transparency, PNGs use alpha.
- Move is in-place with visual hop; gameplay position and collision must be handled independently. Attack offsets are visual; no client damage authority.
- Each sheet uses equal cells of 512×512, row-major order. Use manifest paths relative to this folder.
- Actual game balance, depth sorting, shadow, edge polish and animation quality are not tested in Godot.
- Original source illustration is in reference/. The direction atlas source has a baked checkerboard; only sprites/ and animations/ are runtime assets.
- Open preview.html after extracting the ZIP to see the 40 animations.
