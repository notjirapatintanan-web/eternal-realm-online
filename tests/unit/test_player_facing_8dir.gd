extends TestCase
## Regression: the Male Novice's facing follows the real movement on SCREEN
## (WASD + click-to-move + path corners), is kept when stopping, and turns to
## the target before attacking. Checks every layer: sim -> FSM -> renderer.


func _open() -> GameScene:
	LocalSave.dir = "user://test_saves"
	LocalSave.delete()
	GameScene.start_mode = "new"
	var g: GameScene = load("res://client/game/game_scene.tscn").instantiate()
	tree().root.add_child(g)
	await wait_frames(3)
	return g


func _close(g: GameScene) -> void:
	g.queue_free()
	await wait_frames(2)
	LocalSave.delete()


## Screen-space input vectors (as WASD gives them) and the facing expected.
const SCREEN_CASES := {
	"N": Vector2(0, -1), "NE": Vector2(1, -1), "E": Vector2(1, 0), "SE": Vector2(1, 1),
	"S": Vector2(0, 1), "SW": Vector2(-1, 1), "W": Vector2(-1, 0), "NW": Vector2(-1, -1),
}


func test_wasd_sets_all_eight_screen_facings_and_idle_keeps_last() -> void:
	var g := await _open()
	var start := Vector2(24.5, 34.5)   # open square south of the well
	for want: String in SCREEN_CASES:
		g.sim.player.pos = start
		var w := g.iso.screen_to_world_vector(SCREEN_CASES[want]).normalized()
		g.sim.cmd_set_input(w)
		await wait_seconds(0.25)
		var moved_screen := g.iso.world_to_screen_vector(g.sim.player.velocity)
		eq(g.sim.player.facing, want, "sim facing for screen %s (moving %s on screen)" % [want, str(moved_screen.normalized().snapped(Vector2(0.01, 0.01)))])
		eq(g.player_view.fsm.facing, want, "animation state machine facing %s" % want)
		eq(g.player_view.renderer.requested_dir, want, "renderer asked for walk_%s" % want)
		g.sim.cmd_set_input(Vector2.ZERO)
		await wait_seconds(0.25)
		eq(g.player_view.fsm.current_state, "idle", "stopped -> idle (%s)" % want)
		eq(g.player_view.renderer.requested_dir, want, "idle keeps last facing %s (no reset to SE)" % want)
	await _close(g)


func test_click_path_turns_at_each_corner() -> void:
	var g := await _open()
	var seen := {}
	var wrong := 0
	var samples := 0
	g.sim.player.pos = Vector2(24.5, 34.5)
	g.sim.cmd_move(Vector2(17.5, 30.5))
	var t := 0.0
	while t < 8.0 and g.sim.player.intent != "":
		await tree().process_frame
		t += 1.0 / 60.0
		if g.sim.player.velocity.length() > 0.1:
			var expect := Direction8.from_world_vector(g.sim.player.velocity)
			seen[g.player_view.renderer.requested_dir] = true
			samples += 1
			if g.player_view.renderer.requested_dir != expect:
				wrong += 1
	check(samples > 20, "walked the path (%d moving frames)" % samples)
	check(wrong <= 2, "renderer facing matched the current path segment (%d/%d frames off, 1-frame lag allowed)" % [wrong, samples])
	check(seen.size() >= 2, "turned along the path: %s" % str(seen.keys()))
	await _close(g)


func test_attack_turns_to_target_behind() -> void:
	var g := await _open()
	g.sim.cmd_move(Vector2(23.5, 47.7))   # through the south portal to the field
	var t := 0.0
	while t < 45.0 and g.sim.map.id != "map_greenwood_outskirts":
		await tree().process_frame
		t += 1.0 / 60.0
	await wait_frames(2)
	var slime: SimEntity = null
	for e: SimEntity in g.sim.entities.values():
		if e.kind == SimEntity.MONSTER and e.alive:
			slime = e
			break
	check(slime != null, "a slime exists")
	g.sim.player.facing = "SE"
	slime.pos = g.sim.player.pos + Direction8.to_world_vector("NW") * 1.0   # directly behind on screen
	slime.home = slime.pos
	g.sim.cmd_attack(slime.id)
	var attacked := false
	t = 0.0
	while t < 3.0 and not attacked:
		await tree().process_frame
		t += 1.0 / 60.0
		attacked = g.player_view.fsm.current_state == "attack_normal"
	check(attacked, "attack animation started")
	eq(g.sim.player.facing, "NW", "sim turns the Novice to the target behind (NW)")
	eq(g.player_view.renderer.requested_dir, "NW", "renderer asked for attack_normal_NW")
	await _close(g)


## When the artist delivers a direction, adding it to manifest.json is enough:
## the renderer maps state + direction from the manifest (no code change).
## Fixture: idle/walk NW removed from the manifest, then idle NW re-added
## pointing at SE file paths purely as test data.
func test_new_direction_in_manifest_is_used_without_code_change() -> void:
	var path := NOVICE_MANIFEST
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var idle: Dictionary = raw.animations.idle
	(raw.animations.walk.directions as Dictionary).erase("NW")
	idle.directions["NW"] = (idle.directions["SE"] as Dictionary).duplicate(true)
	var m := CharacterManifest.from_dict(raw, path.get_base_dir())
	var r := CharacterRenderer.new()
	tree().root.add_child(r)
	r.setup(m, GameData.animation_states)
	r.play("idle", "NW")
	eq(r.current_key(), "idle_NW", "idle_NW shown once the manifest has it")
	check(not r.is_missing, "not flagged missing")
	r.play("walk", "NW")
	eq(r.current_key(), "still_NW", "walk_NW not delivered -> PLACEHOLDER still of NW (never mirrored)")
	check(r.is_missing and r.is_placeholder and r.missing_reason.contains("NW"), "flagged missing + placeholder: %s" % r.missing_reason)
	r.play("death", "NW")
	eq(r.current_key(), "death_SE", "death never uses a standing still: SE death frames")
	check(r.is_missing and not r.is_placeholder, "death flagged missing, not placeholder")
	(raw.animations as Dictionary).erase("still")
	var r2 := CharacterRenderer.new()
	tree().root.add_child(r2)
	r2.setup(CharacterManifest.from_dict(raw, path.get_base_dir()), GameData.animation_states)
	r2.play("walk", "NW")
	eq(r2.current_key(), "walk_SE", "without stills in the manifest -> SE frames (never mirrored)")
	r2.queue_free()
	for d: String in Direction8.ALL:
		r.play("idle", d)
		eq(r.requested_dir, d, "requested %s" % d)
	r.queue_free()
	await wait_frames(1)


## What exists: idle/run/attack/hit = SE + 7-direction draft pack (2026-12-12),
## walk = Walk V14 in all 8 directions (28 frames, owner approved 2026-12-13),
## death = SE only. Real counts, no padding.
func test_delivered_directions_report() -> void:
	var m := CharacterManifest.load_from_file(NOVICE_MANIFEST)
	var expect := {"idle": [6, 6], "walk": [28, 28], "run": [8, 6], "attack_normal": [10, 9], "hit": [4, 4]}
	for a: String in expect:
		eq(m.directions_for(a).size(), 8, "%s: 8 directions" % a)
		for d: String in Direction8.ALL:
			var want: int = expect[a][0] if d == "SE" else expect[a][1]
			eq(m.frame_count(a, d), want, "%s %s frame count" % [a, d])
			if a == "walk":
				eq(str(m.direction_data(a, d).get("status", "")), "approved", "walk %s is the approved V14 set" % d)
			elif d != "SE":
				eq(str(m.direction_data(a, d).get("status", "")), "draft", "%s %s is marked draft" % [a, d])
			# no frame file listed twice (frames are never duplicated to reach a count)
			var seen := {}
			for p in m.frame_paths(a, d):
				check(not seen.has(p), "%s %s: %s listed once" % [a, d, p.get_file()])
				seen[p] = true
	eq(m.directions_for("death"), ["SE"] as Array[String], "death: SE only (7 directions missing)")
	# The old SE prototype walk is not part of the new set, but its files stay on disk for rollback.
	eq(m.sheet_path("walk", "SE"), "res://NoviceWalkV14/sheets/walk_SE.png", "walk SE is V14 (old SE walk not mixed in)")
	check(FileAccess.file_exists("res://assets/characters/novice_male/walk/novice_male_walk_se_001.png"), "old SE walk frames kept on disk")
	check(FileAccess.file_exists("res://assets/characters/novice_male/walk_sets/pre_v14.json"), "previous walk set saved for rollback")


## Every direction walks with its own frames (Walk V14), stops on the idle of
## the last direction, and the animation is not restarted every frame.
func test_every_direction_walks_with_its_own_frames_in_game() -> void:
	var g := await _open()
	g._toggle_debug()
	for d: String in SCREEN_CASES:
		g.sim.player.pos = Vector2(24.5, 34.5)
		g.sim.cmd_set_input(g.iso.screen_to_world_vector(SCREEN_CASES[d]).normalized())
		await wait_seconds(0.2)
		eq(g.player_view.renderer.current_key(), "walk_%s" % d, "walking %s shows walk_%s" % [d, d])
		check(not g.player_view.renderer.is_missing, "walk %s not missing" % d)
		check(not g.player_view._still_shown, "no placeholder label walking %s" % d)
		eq(g.hud._missing_label.text, "", "no HUD warning walking %s" % d)
		var frames := {}
		var restarts := 0
		var last := -1
		var until := Time.get_ticks_msec() + 900   # ~22 frames at 25 fps
		var n: int = g.player_view.renderer.frame_count()
		while Time.get_ticks_msec() < until:
			await tree().process_frame
			g.sim.player.pos = Vector2(24.5, 34.5)   # keep walking in place, away from obstacles
			var f: int = g.player_view.renderer.sprite.frame
			# going backwards is a restart, unless it is the loop wrapping (27 -> 0/1)
			if f < last and not (last >= n - 3 and f <= 2):
				restarts += 1
			frames[f] = true
			last = f
		check(frames.size() >= 4, "walk %s cycles through its frames (%d seen)" % [d, frames.size()])
		eq(restarts, 0, "walk %s never restarts mid-cycle" % d)
		var dbg: String = g.hud.anim_debug_text()
		check(dbg.contains("walk_%s" % d) and dbg.contains("facing: %s" % d), "debug panel shows walk_%s: %s" % [d, dbg])
		g.sim.cmd_set_input(Vector2.ZERO)
		await wait_seconds(0.2)
		eq(g.player_view.renderer.current_key(), "idle_%s" % d, "stopping keeps %s: idle_%s" % [d, d])
		eq(g.sim.player.facing, d, "last facing remembered (%s)" % d)
	await _close(g)


func test_stills_are_clean_frames() -> void:
	var m := CharacterManifest.load_from_file("res://assets/characters/novice_male/manifest.json")
	check(m.is_placeholder("still"), "stills are marked placeholder")
	eq(m.directions_for("still").size(), 7, "7 stills (SE has real frames)")
	check(not m.has_direction("still", "SE"), "no SE still")
	for d: String in m.directions_for("still"):
		var img := Image.load_from_file(m.frame_paths("still", d)[0])
		eq(img.get_size(), Vector2i(512, 512), "%s still is 512x512" % d)
		eq(img.get_pixel(0, 0).a, 0.0, "%s still has a transparent background" % d)
		var lowest := -1
		for y in range(511, 300, -1):
			for x in range(150, 362, 2):
				if img.get_pixel(x, y).a > 0.5:
					lowest = y
					break
			if lowest >= 0:
				break
		near(float(lowest), 490.0, 3.0, "%s feet on the ground pivot line" % d)


func test_pressing_into_a_wall_still_turns() -> void:
	var g := await _open()
	g.sim.player.pos = Vector2(24.86506, 34.78406)   # lamp post right below on screen
	var w := g.iso.screen_to_world_vector(Vector2(0, 1)).normalized()
	g.sim.cmd_set_input(w)
	await wait_seconds(0.3)
	check(g.sim.player.velocity.length() < 0.1, "blocked by the post (vel %s)" % str(g.sim.player.velocity))
	eq(g.sim.player.facing, "S", "turns to face the pressed direction even when blocked")
	g.sim.cmd_set_input(Vector2.ZERO)
	await _close(g)


## Run and attack use their own frames in every direction in the real game;
## the swing plays every frame of the direction shown, exactly once.
func test_run_and_attack_in_every_direction_in_game() -> void:
	var g := await _open()
	var slime: SimEntity = null
	for e: SimEntity in g.sim.entities.values():
		if e.kind == SimEntity.MONSTER and e.alive:
			slime = e
			break
	check(slime != null, "a training-ground slime exists in the village")
	Input.action_press("run_modifier")   # the scene polls Shift every frame
	for d: String in SCREEN_CASES:
		g.sim.player.pos = Vector2(24.5, 34.5)
		g.sim.cmd_set_input(g.iso.screen_to_world_vector(SCREEN_CASES[d]).normalized())
		var until_run := Time.get_ticks_msec() + 250
		while Time.get_ticks_msec() < until_run:
			await tree().process_frame
			g.sim.player.pos = Vector2(24.5, 34.5)   # run in place: no lamp post / wall slide changes the heading
		eq(g.player_view.renderer.current_key(), "run_%s" % d, "running %s shows run_%s" % [d, d])
		g.sim.cmd_set_input(Vector2.ZERO)
		await wait_seconds(0.15)
	Input.action_release("run_modifier")
	var anchor := slime.pos   # inside the training ground (outside the safe zone)
	for d: String in SCREEN_CASES:
		g.sim.player.hp = g.sim.player.max_hp()
		g.sim.player.pos = anchor
		slime.alive = true
		slime.hp = 999999
		slime.pos = anchor + Direction8.to_world_vector(d) * 1.0
		slime.home = slime.pos
		var res: Dictionary = g.sim.cmd_attack(slime.id)
		check(bool(res.get("ok", true)), "attack command accepted (%s): %s" % [d, str(res)])
		var frames := {}
		var seq: Array[String] = []
		var started := false
		var until := Time.get_ticks_msec() + 2500
		while Time.get_ticks_msec() < until:
			await tree().process_frame
			var r := g.player_view.renderer
			if r.shown_anim == "attack_normal":
				if not started:
					started = true
					eq(r.current_key(), "attack_normal_%s" % d, "target %s: swing shown as attack_normal_%s" % [d, d])
					eq(g.sim.player.facing, d, "turned to the target (%s) before the swing" % d)
				frames[r.sprite.frame] = true
				var tag := "%d@%.2f" % [r.sprite.frame, r.sprite.speed_scale]
				if seq.is_empty() or seq.back() != tag:
					seq.append(tag)
			elif started:
				seq.append("->" + r.current_key() + " " + g.player_view.fsm.current_state)
				break
		check(started, "attack %s started" % d)
		var total := g.player_view.renderer.manifest.frame_count("attack_normal", d)
		var impact := g.player_view.renderer.manifest.event_frame("attack_normal", "attack_impact")
		if not seq.is_empty() and seq.back().contains("hit"):
			# the slime struck back: a hit may cut the swing only after its impact frame (combat rule)
			check(frames.size() > impact, "attack %s: impact frame shown before the hit reaction %s" % [d, str(seq)])
		else:
			eq(frames.size(), total, "attack %s: every frame of that direction shown once %s" % [d, str(seq)])
		g.sim.cmd_stop()
		await wait_seconds(0.2)
	await _close(g)


## On-screen size per direction stays close to the SE set (scale_correction).
func test_every_direction_matches_se_size() -> void:
	var m := CharacterManifest.load_from_file(NOVICE_MANIFEST)
	for a: String in ["idle", "walk", "run", "attack_normal", "hit"]:
		var ref := _tallest(m, a, "SE")
		for d: String in Direction8.ALL:
			if d == "SE":
				continue
			var h := _tallest(m, a, d)
			near(h / ref, 1.0, 0.07, "%s %s tallest frame on screen vs SE" % [a, d])
			var img: Image = master_frames(m, a, d)[0]
			var bottom := img.get_used_rect().end.y
			# Walk V14 frame 0 is a contact pose: the near (front) foot is drawn up to ~18 px
			# below the pack pivot (iso depth); other sets put frame 0's feet on the line.
			var tol := 20.0 if a == "walk" else 6.0
			near(float(bottom), m.pivot(a, d).y, tol, "%s %s feet on the pivot line" % [a, d])


func _tallest(m: CharacterManifest, a: String, d: String) -> float:
	var best := 0.0
	for img in master_frames(m, a, d):
		best = maxf(best, float(img.get_used_rect().size.y))
	return best * m.scale_correction(a, d)
