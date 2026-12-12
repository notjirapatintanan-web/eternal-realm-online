ETERNAL REALM ONLINE | Male Novice SE Action Pack v0.1

Prototype art, not engine-validated production assets.
32 individual transparent PNG frames (512 x 512), 4 PNG sprite sheets, 4 GIF previews, manifest.json.
Run: 8 frames, 90 ms, looping. Attack: 10 frames, 90 ms, one-shot. Hit: 4 frames, 100 ms, one-shot. Death: 10 frames, 120 ms, one-shot and hold final pose. GIFs loop for review only.

Integrate: merge animations from manifest.json into the existing SE Idle/Walk manifest and keep both directories. Load individual PNG frames or slice sheets row-major using 512 x 512 cells. Suggested shared pivot (256,490), top-left origin. Keep scale constant; tune per-animation and per-frame pivot if needed. Use server-authoritative hit resolution; suggested attack visual event is zero-based frame 5 (frame 06). Test timing in engine. Return to idle/walk after attack/hit; death holds final frame until respawn.

Known issues: generated art differs slightly from concept and earlier assets; pauldron side, sword grip and scale may vary. Sword is absent in Hit frames 2–3; Death weapon appears/disappears between poses. Hit and Death are lower-resolution source crops upscaled to 512 pixels, not native 512-pixel artwork. Run stride may not alternate naturally; attack swing is a draft. Pivot alignment is approximate; no actual game engine integration or frame-motion QA performed. Review GIFs, redraw inconsistent frames and validate foot contact, hitbox, silhouette and animation transition before shipping. No other directions are included.
