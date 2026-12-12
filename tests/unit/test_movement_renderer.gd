extends TestCase


func test_click_to_move_arrives() -> void:
	var iso := GameData.iso
	var m := MovementModel.from_config(GameData.movement, iso)
	var pos := Vector2(1, 1)
	m.move_to(Vector2(4, 1))
	var t := 0.0
	while t < 10.0 and (m.has_target or m.is_moving()):
		pos += m.step(pos, 1.0 / 60.0) / 60.0
		t += 1.0 / 60.0
	near(pos.x, 4.0, 0.1, "arrived x")
	near(pos.y, 1.0, 0.01, "stayed on line")
	check(t < 5.0, "arrived in reasonable time (%.2fs)" % t)
	eq(Direction8.from_world_vector(Vector2(3, 0)), "SE", "path is SE")


func test_walk_speed_matches_config() -> void:
	var iso := GameData.iso
	var m := MovementModel.from_config(GameData.movement, iso)
	m.set_input(Vector2(1, 0))
	var v := Vector2.ZERO
	for i in 120:
		v = m.step(Vector2.ZERO, 1.0 / 60.0)
	near(iso.world_to_screen_vector(v).length(), float(GameData.movement.walk_speed), 0.5, "SE screen speed px/s")


func test_renderer_resolves_missing_without_mirroring() -> void:
	var r := CharacterRenderer.new()
	r.setup(CharacterManifest.load_from_file("res://assets/characters/novice_male/manifest.json"), GameData.animation_states)
	var a := r.resolve("walk", "SE")
	check(not a.missing, "walk SE delivered")
	var b := r.resolve("walk", "NW")
	check(b.missing, "walk NW flagged missing")
	eq(b.dir, "NW", "shows the NW placeholder still (owner-approved), not SE")
	check(b.anim == "still" and b.placeholder, "placeholder still flagged")
	var c := r.resolve("run", "SE")
	check(not c.missing and c.anim == "run", "run SE delivered (action pack)")
	var c2 := r.resolve("run", "NW")
	check(c2.missing and c2.anim == "still" and c2.dir == "NW", "run NW flagged missing, NW still shown")
	var c3 := r.resolve("death", "NW")
	check(c3.missing and c3.anim == "death" and c3.dir == "SE" and not c3.placeholder, "death NW -> real death SE (a standing still is never used for death)")
	var d := r.resolve("attack_heavy", "N")
	check(d.missing and d.anim == "still" and d.dir == "N", "attack_heavy N -> N still (flagged): %s" % str(d))
	var d2 := r.resolve("attack_heavy", "SE")
	check(d2.missing and d2.anim == "attack_normal" and d2.dir == "SE", "attack_heavy SE -> attack_normal SE frames: %s" % str(d2))
	var e := r.resolve("respawn", "SE")
	check(e.missing and e.anim == "idle", "respawn has no frames -> idle (flagged)")
	r.free()


func test_pivot_applied_per_animation() -> void:
	var r := CharacterRenderer.new()
	r.setup(CharacterManifest.load_from_file("res://assets/characters/novice_male/manifest.json"), GameData.animation_states)
	r.play("idle", "SE")
	eq(r.sprite.offset, -Vector2(256, 490), "idle offset")
	eq(r.sprite.sprite_frames.get_frame_count("idle_SE"), 6, "idle frames in SpriteFrames")
	r.play("walk", "SE")
	eq(r.sprite.offset, -Vector2(266, 488), "walk offset")
	eq(r.frame_count(), 8, "walk frames")
	eq(r.position, Vector2.ZERO, "node origin unchanged by animation switch")
	r.set_fps_override(20.0)
	near(r.effective_fps(), 20.0, 0.01, "fps override")
	r.set_fps_override(0.0)
	near(r.effective_fps(), 9.0909, 0.01, "manifest fps")
	r.character_scale = 0.5
	eq(r.sprite.scale, Vector2(0.5, 0.5), "uniform scale, no stretching")
	r.free()
