extends TestCase
## Phase 01 acceptance criteria exercised in the real isometric test scene
## (real frames, real physics, real time). Criteria numbers refer to the master
## prompt section 40.

const SCENE := "res://client/scenes/iso_test_scene.tscn"


func _scene() -> Node:
	var s: Node = load(SCENE).instantiate()
	tree().root.add_child(s)
	return s


func _world(s: Node) -> Vector2:
	return GameData.iso.screen_to_world(s.player.global_position)


## AC 5, 7: idle plays all 6 frames and loops.
func test_idle_six_frames_loop() -> void:
	var s := _scene()
	await wait_frames(3)
	var r: CharacterRenderer = s.player.renderer
	eq(r.current_key(), "idle_SE", "starts in idle SE")
	eq(r.frame_count(), 6, "6 idle frames")
	var seen := {}
	var wraps := 0
	var last := r.sprite.frame
	var t := 0.0
	while t < 2.0:
		await tree().process_frame
		t += tree().root.get_process_delta_time()
		var f := r.sprite.frame
		seen[f] = true
		if f < last:
			wraps += 1
		last = f
	eq(seen.size(), 6, "every idle frame shown")
	check(wraps >= 1, "idle wrapped around (loop), wraps=%d" % wraps)
	check(r.sprite.scale.x == r.sprite.scale.y and r.sprite.scale.x > 0.0, "uniform positive scale (AC 4, no mirroring)")
	s.queue_free()


## AC 6, 7, 8, 14, 15: SE route — walk 8 frames looping, speed, direction, back to idle.
func test_se_route_walk_and_return_to_idle() -> void:
	var s := _scene()
	await wait_frames(3)
	var r: CharacterRenderer = s.player.renderer
	var states := []
	s.player.fsm.state_changed.connect(func(_o, n): states.append(n))
	var steps := [0]
	r.animation_event.connect(func(ty, _d, _f): if ty == "footstep": steps[0] += 1)
	s._start_route()
	var start := _world(s)
	var seen := {}
	var wraps := 0
	var last := -1
	var speeds: Array[float] = []
	var max_dev := 0.0
	var offsets_ok := true
	var t := 0.0
	while t < 6.0:
		await tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if s.player.fsm.current_state == "walk":
			if r.current_key() != "walk_SE":
				failures.append("walking but showing %s" % r.current_key())
			var f := r.sprite.frame
			seen[f] = true
			if last >= 0 and f < last:
				wraps += 1
			last = f
			offsets_ok = offsets_ok and (r.sprite.offset * r.tex_ratio).is_equal_approx(-r.manifest.pivot("walk", "SE"))
			if s.player.mover.velocity.length() > s.player.mover.walk_speed * 0.98:
				speeds.append(s.player.velocity.length())
		max_dev = maxf(max_dev, absf(_world(s).y - start.y))
		if t > 1.0 and s.player.fsm.current_state == "idle" and not s.player.mover.has_target:
			break
	var end := _world(s)
	check(states.has("walk") and states.back() == "idle", "idle -> walk -> idle transitions: %s" % str(states))
	eq(seen.size(), r.manifest.frame_count("walk", "SE"), "every walk frame shown (%d)" % r.manifest.frame_count("walk", "SE"))
	check(wraps >= 1, "walk loop wrapped (wraps=%d)" % wraps)
	check(offsets_ok, "walk pivot offset constant on every frame")
	eq(s.player.fsm.facing, "SE", "facing SE")
	near(end.x, 6.0, 0.1, "arrived at route end x")
	check(max_dev < 0.02, "stayed on the SE line (max world-y drift %.4f)" % max_dev)
	var avg := 0.0
	for v in speeds:
		avg += v
	avg /= maxf(1, speeds.size())
	near(avg, float(GameData.movement.walk_speed), 2.0, "cruise screen speed px/s")
	check(steps[0] >= 2, "footstep events fired (%d)" % steps[0])
	eq(r.current_key(), "idle_SE", "idle SE after arrival")
	eq(r.sprite.offset * r.tex_ratio, -Vector2(256, 490), "idle pivot restored")
	s.queue_free()


## AC 15 + collision: cannot walk through a pillar or off the map.
func test_collision_props_and_map_bounds() -> void:
	var s := _scene()
	await wait_frames(3)
	var iso := GameData.iso
	# Pillar at tile (7,1) -> footprint centre (7.5, 1.5). Walk straight through it.
	s.player.teleport(iso.world_to_screen(Vector2(5.5, 1.5)))
	s.player.move_to_screen(iso.world_to_screen(Vector2(9.5, 1.5)))
	var min_dist := 99.0
	for i in 240:
		await tree().physics_frame
		min_dist = minf(min_dist, (_world(s) - Vector2(7.5, 1.5)).length())
	check(min_dist > 0.5, "never entered the pillar footprint (closest %.2f tiles)" % min_dist)
	check(not s.player.mover.has_target, "blocked click-to-move gives up instead of pushing forever")
	# Off the map edge (x < 0).
	s.player.teleport(iso.world_to_screen(Vector2(1.0, 4.0)))
	s.player.move_to_screen(iso.world_to_screen(Vector2(-3.0, 4.0)))
	for i in 180:
		await tree().physics_frame
	check(_world(s).x > 0.0, "stays inside the map (x=%.2f)" % _world(s).x)
	s.queue_free()


## Depth sorting / occlusion: behind the wall the wall fades, in front it does not.
func test_depth_sort_and_occlusion() -> void:
	var s := _scene()
	await wait_frames(3)
	var iso := GameData.iso
	check(s.world.y_sort_enabled, "world is Y-sorted")
	check(s.player.get_parent() == s.world, "player sorted with props")
	var wall: PlaceholderProp = null
	for c in s.world.get_children():
		if c is PlaceholderProp and c.position == iso.world_to_screen(Vector2(3.5, 8.5)):
			wall = c
	check(wall != null, "wall segment found")
	s.player.teleport(iso.world_to_screen(Vector2(3.5, 7.6)))
	await wait_seconds(0.8)
	check(s.player.global_position.y < wall.global_position.y, "player is behind (smaller y)")
	check(wall.modulate.a < 0.6, "wall fades when it hides the player (a=%.2f)" % wall.modulate.a)
	s.player.teleport(iso.world_to_screen(Vector2(3.5, 9.6)))
	await wait_seconds(0.8)
	check(s.player.global_position.y > wall.global_position.y, "player is in front")
	near(wall.modulate.a, 1.0, 0.01, "wall opaque when player in front")
	s.queue_free()


## Missing directions are shown honestly: SE frames, flagged, never mirrored.
func test_missing_direction_never_mirrored() -> void:
	var s := _scene()
	await wait_frames(3)
	var iso := GameData.iso
	var missing := []
	s.player.asset_missing.connect(func(a, b, _c): missing.append([a, b]))
	s.player.teleport(iso.world_to_screen(Vector2(4.0, 4.0)))
	s.player.move_to_screen(iso.world_to_screen(Vector2(2.0, 2.0)))  # NW... world (-1,-1) = N
	await wait_seconds(0.4)
	var r: CharacterRenderer = s.player.renderer
	eq(s.player.fsm.facing, "N", "facing N")
	# Walk V2 delivered N: real frames, never mirrored, nothing missing.
	eq(r.current_key(), "walk_N", "walk N shows its own frames")
	check(not r.is_missing, "walk N not missing")
	check(not r.sprite.flip_h and not r.sprite.flip_v and r.sprite.scale.x > 0.0, "not mirrored")
	# The missing-direction path, on a manifest without walk N.
	r.setup(novice_manifest_without({"walk": ["N"]}), GameData.animation_states)
	s.player.move_to_screen(iso.world_to_screen(Vector2(0.5, 0.5)))
	await wait_seconds(0.4)
	check(r.is_missing, "flagged missing")
	eq(r.current_key(), "still_N", "shows the N placeholder still (owner-approved), never a mirrored frame")
	check(not r.sprite.flip_h and not r.sprite.flip_v and r.sprite.scale.x > 0.0, "not mirrored")
	check(missing.size() > 0 and missing[0][0] == "walk_N", "asset_missing signal: %s" % str(missing))
	check(s.hud_warn_panel.visible, "HUD warning banner visible")
	s.queue_free()
