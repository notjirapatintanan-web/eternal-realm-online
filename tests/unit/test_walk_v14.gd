extends TestCase
## Walk V14 (owner approved 2026-12-13): 8 directions x 28 frames from
## res://NoviceWalkV14/ sheets, 25 fps, 1.12 s loop, pivot (192,472).
## Only the walk changed: idle/run/attack/hit/death keep their own data.

const PACK := "res://NoviceWalkV14/manifest.json"


func _pack() -> Dictionary:
	return JsonUtil.read_dict(PACK, [])


func _open() -> GameScene:
	LocalSave.dir = "user://test_saves"
	LocalSave.delete()
	GameScene.start_mode = "new"
	var g: GameScene = load("res://client/game/game_scene.tscn").instantiate()
	tree().root.add_child(g)
	await wait_frames(3)
	return g


func _close(g: GameScene) -> void:
	for a in ["move_up", "move_down", "move_left", "move_right", "run_modifier"]:
		Input.action_release(a)
	g.queue_free()
	await wait_frames(2)
	LocalSave.delete()


static func _sha(img: Image) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(img.get_data())
	return h.finish().hex_encode()


## Every one of the 224 frames is the pack's pixels (no redraw, no flip, no padding).
func test_every_frame_is_the_delivered_pixels() -> void:
	var m := CharacterManifest.load_from_file(NOVICE_MANIFEST)
	var pack := _pack()
	for d: String in Direction8.ALL:
		var want: Array = pack.animations.walk[d].frames
		var imgs := master_frames(m, "walk", d)
		eq(imgs.size(), 28, "walk %s: 28 frames" % d)
		var bad := 0
		var seen := {}
		for i in imgs.size():
			var img: Image = imgs[i]
			img.convert(Image.FORMAT_RGBA8)
			var sha := _sha(img)
			if sha != str(want[i].rgba_sha256):
				bad += 1
			seen[sha] = true
		eq(bad, 0, "walk %s: every cell matches the pack rgba_sha256" % d)
		eq(seen.size(), 28, "walk %s: 28 different frames (none duplicated to reach a count)" % d)
		eq(imgs[0].detect_alpha(), Image.ALPHA_BLEND, "walk %s: 8-bit alpha" % d)


func test_timing_loop_and_pivot_from_the_pack() -> void:
	var m := CharacterManifest.load_from_file(NOVICE_MANIFEST)
	var pack := _pack()
	near(m.fps("walk"), 25.0, 0.001, "25 fps (40 ms per frame)")
	check(m.loops("walk"), "walk loops")
	near(m.frame_count("walk", "SE") / m.fps("walk"), 1.12, 0.0001, "1.12 s per cycle")
	for d: String in Direction8.ALL:
		eq(m.frame_count("walk", d), int(pack.animations.walk[d].frame_count), "walk %s frame count = pack" % d)
		eq(m.pivot("walk", d), Vector2(192, 472), "walk %s pivot (192,472)" % d)
		eq(m.frame_size_for("walk", d), Vector2i(384, 512), "walk %s cell 384x512" % d)
		eq(m.scale_correction("walk", d), 1.0, "walk %s drawn at idle scale (no correction)" % d)


## The game draws a uniformly scaled copy (0.75) of each sheet for memory: same
## frame order, no flip, no warp, no per-frame crop. Compare each cell's
## silhouette (bbox and centre) against the delivered cell.
func test_runtime_sheet_is_a_uniform_copy() -> void:
	var m := CharacterManifest.load_from_file(NOVICE_MANIFEST)
	var r := CharacterRenderer.new()
	r.setup(m, GameData.animation_states)
	for d: String in Direction8.ALL:
		var masters := master_frames(m, "walk", d)
		r.play("walk", d)
		var sf := r.sprite.sprite_frames
		eq(sf.get_frame_count("walk_" + d), 28, "walk_%s has 28 frames in SpriteFrames" % d)
		var worst := 0.0
		for i in [0, 7, 14, 21]:   # contact, passing, contact, passing
			var img := sf.get_frame_texture("walk_" + d, i).get_image()
			img.convert(Image.FORMAT_RGBA8)
			var k := 384.0 / float(img.get_width())
			var a := _solid_rect(masters[i])
			var b := _solid_rect(img)
			worst = maxf(worst, absf(a.position.x - b.position.x * k))
			worst = maxf(worst, absf(a.end.x - b.end.x * k))
			worst = maxf(worst, absf(a.position.y - b.position.y * k))
			worst = maxf(worst, absf(a.end.y - b.end.y * k))
		check(worst <= 3.0, "walk %s: runtime cells keep the delivered silhouette (worst %.2f px)" % [d, worst])
	r.free()


## Bounding box of pixels with alpha > 40 (ignores the faint resampling halo).
static func _solid_rect(img: Image) -> Rect2:
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()
	var x0 := w
	var y0 := h
	var x1 := -1
	var y1 := -1
	for y in h:
		var row := y * w * 4
		for x in w:
			if data[row + x * 4 + 3] > 40:
				x0 = mini(x0, x)
				x1 = maxi(x1, x)
				y0 = mini(y0, y)
				y1 = maxi(y1, y)
	return Rect2(x0, y0, x1 - x0 + 1, y1 - y0 + 1)


## Pivot / scale come from the animation being shown: walk -> attack -> walk ->
## idle -> run never leaves another animation's offset behind.
func test_switching_animations_restores_each_pivot_and_scale() -> void:
	var r := CharacterRenderer.new()
	r.setup(CharacterManifest.load_from_file(NOVICE_MANIFEST), GameData.animation_states)
	r.character_scale = 0.5
	for d: String in ["N", "SE", "SW", "E"]:
		for a: String in ["walk", "attack_normal", "walk", "idle", "walk", "run", "hit", "walk", "idle"]:
			r.play(a, d)
			eq(r.current_key(), "%s_%s" % [a, d], "showing %s_%s" % [a, d])
			eq(r.sprite.offset * r.tex_ratio, -r.manifest.pivot(a, d), "%s %s pivot" % [a, d])
			near(r.sprite.scale.x / r.tex_ratio, 0.5 * r.manifest.scale_correction(a, d), 0.0001, "%s %s scale" % [a, d])
			eq(r.position, Vector2.ZERO, "node origin unchanged")
	r.free()


## Turning while walking keeps the frame and its progress (no restart); a new
## walk after idle starts from frame 0.
func test_turning_keeps_frame_and_progress() -> void:
	var r := CharacterRenderer.new()
	r.setup(CharacterManifest.load_from_file(NOVICE_MANIFEST), GameData.animation_states)
	tree().root.add_child(r)
	r.play("walk", "N")
	r.sprite.set_frame_and_progress(13, 0.6)
	for d: String in ["NE", "E", "SE", "S", "SW", "W", "NW", "N"]:
		var f: int = r.sprite.frame
		var p: float = r.sprite.frame_progress
		r.play("walk", d)
		eq(r.current_key(), "walk_" + d, "turned to walk_" + d)
		eq(r.sprite.frame, f, "turn to %s keeps frame %d" % [d, f])
		near(r.sprite.frame_progress, p, 0.0001, "turn to %s keeps progress" % d)
	# the same request every tick does nothing
	r.sprite.set_frame_and_progress(20, 0.25)
	for i in 10:
		r.play("walk", "N")
	eq(r.sprite.frame, 20, "repeated play() of the same key does not restart")
	r.play("idle", "N")
	r.play("walk", "N")
	eq(r.sprite.frame, 0, "a new walk after idle starts from frame 0")
	r.queue_free()
	await wait_frames(1)


## Real keyboard input (move actions as WASD/arrows press them): every
## direction shows its own walk at 25 fps, release -> idle of that direction.
func test_keyboard_walk_every_direction_then_stop() -> void:
	var g := await _open()
	var keys := {
		"N": ["move_up"], "NE": ["move_up", "move_right"], "E": ["move_right"], "SE": ["move_down", "move_right"],
		"S": ["move_down"], "SW": ["move_down", "move_left"], "W": ["move_left"], "NW": ["move_up", "move_left"],
	}
	for d: String in keys:
		g.sim.player.pos = Vector2(24.5, 34.5)
		for k: String in keys[d]:
			Input.action_press(k)
		var until := Time.get_ticks_msec() + 300
		while Time.get_ticks_msec() < until:
			await tree().process_frame
			g.sim.player.pos = Vector2(24.5, 34.5)   # walk in place: no wall stops the walk
		var r := g.player_view.renderer
		eq(r.current_key(), "walk_" + d, "keys %s -> walk_%s" % [str(keys[d]), d])
		near(r.effective_fps(), 25.0, 0.6, "walk %s plays at 25 fps at normal walk speed (%.2f)" % [d, r.effective_fps()])
		for k: String in keys[d]:
			Input.action_release(k)
		await wait_seconds(0.25)
		eq(r.current_key(), "idle_" + d, "released -> idle_%s (last facing kept)" % d)
		eq(r.sprite.offset * r.tex_ratio, -r.manifest.pivot("idle", d), "idle %s pivot restored after walking" % d)
	await _close(g)


## Continuous turning on the keyboard (N -> NE -> E -> ... -> N) with no stop in
## between: the walk never restarts, frames keep advancing.
func test_continuous_turning_in_game() -> void:
	var g := await _open()
	g.sim.player.pos = Vector2(24.5, 34.5)
	var order := ["N", "NE", "E", "SE", "S", "SW", "W", "NW", "N"]
	var r := g.player_view.renderer
	var restarts := 0
	var last := -1
	var shown := {}
	for d: String in order:
		g.sim.cmd_set_input(g.iso.screen_to_world_vector(_screen(d)).normalized())
		var until := Time.get_ticks_msec() + 180
		while Time.get_ticks_msec() < until:
			await tree().process_frame
			g.sim.player.pos = Vector2(24.5, 34.5)
			if r.shown_anim != "walk":
				continue
			shown[r.shown_dir] = true
			var f: int = r.sprite.frame
			if last >= 0 and f < last and not (last >= 25 and f <= 2):
				restarts += 1
			last = f
	eq(restarts, 0, "no restart while turning through 8 directions")
	eq(shown.size(), 8, "every direction shown while turning: %s" % str(shown.keys()))
	g.sim.cmd_set_input(Vector2.ZERO)
	await _close(g)


## Click-to-move (the mouse path): walk frames follow each path segment and the
## character ends on the idle of the last segment's direction.
func test_click_to_move_ends_on_idle_of_last_direction() -> void:
	var g := await _open()
	g.sim.player.pos = Vector2(24.5, 34.5)
	g.sim.cmd_move(Vector2(20.5, 34.5))
	var t := 0.0
	var walked := false
	while t < 6.0 and g.sim.player.intent != "":
		await tree().process_frame
		t += 1.0 / 60.0
		if g.player_view.renderer.shown_anim == "walk":
			walked = true
			eq(g.player_view.renderer.shown_dir, g.player_view.fsm.facing, "walk direction = facing")
	check(walked, "walked with the walk animation")
	await wait_seconds(0.2)
	eq(g.player_view.renderer.current_key(), "idle_" + g.sim.player.facing, "arrived -> idle of the last direction")
	await _close(g)


func _screen(d: String) -> Vector2:
	var v := {"N": Vector2(0, -1), "NE": Vector2(1, -1), "E": Vector2(1, 0), "SE": Vector2(1, 1),
		"S": Vector2(0, 1), "SW": Vector2(-1, 1), "W": Vector2(-1, 0), "NW": Vector2(-1, -1)}
	return v[d]


## Only the walk block changed: the other animations equal the saved pre-V14
## manifest data (rollback file) and point to their own frames.
func test_other_animations_untouched() -> void:
	var m := CharacterManifest.load_from_file(NOVICE_MANIFEST)
	var pre := JsonUtil.read_dict("res://assets/characters/novice_male/walk_sets/pre_v14.json", [])
	check(not pre.is_empty(), "previous walk saved (walk_sets/pre_v14.json)")
	eq(int((pre.directions.SE.frames as Array).size()), 8, "previous SE walk (8 frames) kept for rollback")
	for a: String in ["idle", "run", "attack_normal", "hit", "death"]:
		for d: String in m.directions_for(a):
			check(m.sheet_path(a, d).is_empty(), "%s %s still uses its own frame files" % [a, d])
			check(not m.frame_paths(a, d)[0].contains("walk"), "%s %s does not use walk frames" % [a, d])
	eq(m.frame_count("death", "SE"), 10, "death SE 10 frames")
	eq(m.frame_count("idle", "SE"), 6, "idle SE 6 frames")
