extends TestCase
## Male Novice SE action pack (run / attack / hit / death) merged with the
## original idle / walk: data, alignment, and the state flow of the game's
## PlayerView (the object the real game scene uses for the player).

const MANIFEST := "res://assets/characters/novice_male/manifest.json"


func _manifest() -> CharacterManifest:
	return CharacterManifest.load_from_file(MANIFEST)


func test_manifest_has_all_six_animations() -> void:
	var m := _manifest()
	check(m.is_valid(), "manifest valid: %s" % str(m.errors))
	var expect := {"idle": [6, true], "walk": [28, true], "run": [8, true], "attack_normal": [10, false], "hit": [4, false], "death": [10, false]}
	for anim: String in expect:
		eq(m.frame_count(anim, "SE"), int(expect[anim][0]), "%s SE frame count" % anim)
		eq(m.loops(anim), bool(expect[anim][1]), "%s loop flag" % anim)
	near(m.fps("run"), 1000.0 / 90.0, 0.01, "run 90 ms/frame")
	near(m.fps("attack_normal"), 1000.0 / 90.0, 0.01, "attack 90 ms/frame")
	near(m.fps("hit"), 10.0, 0.01, "hit 100 ms/frame")
	near(m.fps("death"), 1000.0 / 120.0, 0.01, "death 120 ms/frame")
	check(m.holds_last_frame("death"), "death holds its last frame")
	eq(m.event_frame("attack_normal", "attack_impact"), 5, "impact on zero-based frame 5 (pack suggestion)")
	# Idle was not touched by the merge; walk is the owner-approved V14 set (pivot from that pack).
	eq(m.pivot("idle", "SE"), Vector2(256, 490), "idle pivot unchanged")
	eq(m.pivot("walk", "SE"), Vector2(192, 472), "walk V14 pivot")
	eq(m.frame_paths("idle", "SE")[0], "res://assets/characters/novice_male/idle/novice_male_idle_se_001.png", "idle frames unchanged")


func test_every_new_frame_loads_at_512() -> void:
	var m := _manifest()
	for anim in ["run", "attack_normal", "hit", "death"]:
		var n := 0
		for p in m.frame_paths(anim, "SE"):
			var t := FrameLoader.load_texture(p)
			if t != null and FrameLoader.source_size(p) == Vector2i(512, 512):
				n += 1
		eq(n, m.frame_count(anim, "SE"), "%s: all frames load, 512x512 masters" % anim)
		eq((m.frame_offsets(anim, "SE") as Array).size() in [0, m.frame_count(anim, "SE")], true, "%s: offsets cover every frame or none" % anim)


## Lowest solid row (>= 20 opaque px, ignores thin sword tips) of a frame.
func _ground_row(img: Image) -> int:
	for y in range(img.get_height() - 1, -1, -1):
		var n := 0
		for x in range(0, img.get_width(), 2):
			if img.get_pixel(x, y).a > 0.5:
				n += 1
		if n >= 10:
			return y
	return -1


func test_feet_planted_after_corrections() -> void:
	# attack / hit / death: with pivot + frame_offsets every frame's lowest solid
	# row must sit on the ground line (pivot) within 3 source px.
	var m := _manifest()
	for anim in ["attack_normal", "hit", "death"]:
		var pv := m.pivot(anim, "SE")
		var fo := m.frame_offsets(anim, "SE")
		var worst := 0.0
		var paths := m.frame_paths(anim, "SE")
		for i in paths.size():
			var img := FrameLoader.master_image(paths[i])
			var ground_px := pv.y - (float(fo[i][1]) if i < fo.size() else 0.0)
			worst = maxf(worst, absf(_ground_row(img) - ground_px))
		check(worst <= 3.0, "%s: worst foot/ground gap %.0f px" % [anim, worst])


func test_scale_matches_idle_after_correction() -> void:
	# Standing frames (idle 1, attack 1, hit 1): on-screen height within 6 %.
	var m := _manifest()
	var h := {}
	for anim in ["idle", "attack_normal", "hit"]:
		var img := FrameLoader.master_image(m.frame_paths(anim, "SE")[0])
		var used := img.get_used_rect()
		h[anim] = used.size.y * m.scale_correction(anim, "SE")
	for anim in ["attack_normal", "hit"]:
		near(float(h[anim]) / float(h["idle"]), 1.0, 0.06, "%s first frame height vs idle" % anim)


# ------------------------------------------------------------------ PlayerView

func _view() -> WorldViews.PlayerView:
	var v := WorldViews.PlayerView.new()
	tree().root.add_child(v)
	v.setup(MANIFEST)
	return v


func _entity(moving: bool, running: bool) -> SimEntity:
	var e := SimEntity.new()
	e.alive = true
	e.facing = "SE"
	e.mover = MovementModel.new()
	e.mover.walk_speed = 1.5
	e.mover.run_speed = 3.0
	e.mover.running = running
	e.velocity = Vector2(e.mover.run_speed if running else e.mover.walk_speed, 0) if moving else Vector2.ZERO
	return e


func test_run_loops_while_running() -> void:
	var v := _view()
	var e := _entity(true, true)
	v.sync(e, 0.016)
	eq(v.renderer.current_key(), "run_SE", "running shows run SE")
	check(not v.renderer.is_missing, "run is a delivered asset")
	await wait_seconds(1.2)   # > one cycle (8 x 90 ms)
	v.sync(e, 0.016)
	eq(v.renderer.current_key(), "run_SE", "still running after a full cycle")
	check(v.renderer.sprite.is_playing(), "run keeps looping")
	v.sync(_entity(false, false), 0.016)
	eq(v.renderer.current_key(), "idle_SE", "stop -> idle")
	v.queue_free()


func test_attack_plays_once_and_returns() -> void:
	var v := _view()
	var e := _entity(false, false)
	v.sync(e, 0.016)
	v.play_action("attack_normal", "SE", 0.9)
	eq(v.renderer.current_key(), "attack_normal_SE", "attack shown")
	eq(v.renderer.sprite.frame, 0, "starts on frame 1")
	near(v.renderer.sprite.speed_scale, 1.0, 0.01, "0.9 s motion = authored speed")
	var frames_seen := {}
	var end := Time.get_ticks_msec() + 1300
	while Time.get_ticks_msec() < end:
		await tree().process_frame
		v.sync(e, 0.0)
		if v.renderer.shown_anim == "attack_normal":
			frames_seen[v.renderer.sprite.frame] = true
	eq(frames_seen.size(), 10, "all 10 attack frames shown once")
	eq(v.fsm.current_state, "idle", "back to idle after the swing")
	eq(v.renderer.current_key(), "idle_SE", "idle frames after attack")
	# Faster attack speed: frames compressed into the shorter motion.
	v.play_action("attack_normal", "SE", 0.6)
	near(v.renderer.sprite.speed_scale, 1.5, 0.01, "0.6 s motion plays 1.5x")
	v.queue_free()


func test_hit_rules() -> void:
	var v := _view()
	var idle := _entity(false, false)
	v.sync(idle, 0.016)
	v.play_hit(0.25)
	eq(v.renderer.current_key(), "hit_SE", "hit when standing")
	await wait_seconds(0.6)
	v.sync(idle, 0.016)
	eq(v.fsm.current_state, "idle", "hit plays once (4 x 100 ms) and returns")
	var walking := _entity(true, false)
	v.sync(walking, 0.016)
	v.play_hit(0.25)
	eq(v.fsm.current_state, "walk", "no hit pose while walking (feet would slide) - flash only")
	v.sync(idle, 0.016)
	v.play_action("attack_normal", "SE", 0.9)
	v.play_hit(0.25)
	eq(v.fsm.current_state, "attack_normal", "hit does not cut the swing before its impact frame")
	v.renderer.sprite.frame = 7
	v.play_hit(0.25)
	eq(v.fsm.current_state, "hit", "hit may cut the recovery after the impact")
	v.queue_free()


func test_death_holds_last_frame_until_respawn() -> void:
	var v := _view()
	var e := _entity(false, false)
	v.sync(e, 0.016)
	v.play_death()
	e.alive = false
	eq(v.renderer.current_key(), "death_SE", "death frames shown")
	eq(v.renderer.modulate, Color.WHITE, "real art, no grey placeholder tint")
	await wait_seconds(1.6)   # > 10 x 120 ms
	v.sync(e, 0.016)
	eq(v.renderer.sprite.frame, 9, "holds frame 10")
	check(not v.renderer.sprite.is_playing(), "stopped on the last frame")
	v.play_hit(0.25)
	v.play_action("attack_normal", "SE", 0.9)
	eq(v.fsm.current_state, "death", "nothing interrupts death")
	await wait_seconds(0.5)
	eq(v.renderer.sprite.frame, 9, "still holding")
	v.play_respawn()
	e.alive = true
	v.sync(e, 0.016)
	eq(v.renderer.current_key(), "idle_SE", "respawn -> idle")
	check(v.renderer.sprite.is_playing(), "idle plays again")
	v.queue_free()
