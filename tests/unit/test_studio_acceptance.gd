extends TestCase
## Preview Studio controls exercised the way the buttons call them (AC 8, 10, 11, 12).


func _studio() -> Node:
	var s: Node = load("res://tools/character_preview_studio/preview_studio.tscn").instantiate()
	tree().root.add_child(s)
	return s


func test_fps_scale_zoom_backgrounds_toggles() -> void:
	var s := _studio()
	await wait_frames(3)
	var r: CharacterRenderer = s.renderer
	s.ui.manifest_fps.button_pressed = false
	s.ui.fps.value = 20.0
	near(r.effective_fps(), 20.0, 0.01, "FPS slider drives playback")
	s.ui.manifest_fps.button_pressed = true
	near(r.effective_fps(), 7.1428, 0.01, "manifest FPS restored")
	s.ui.scale.value = 0.8
	near(r.character_scale, 0.8, 0.001, "scale slider")
	check(r.sprite.scale.x == r.sprite.scale.y, "uniform scale")
	s.ui.zoom.value = 3.0
	near(s.camera.zoom.x, 3.0, 0.001, "zoom slider")
	for i in s.BACKGROUNDS.size():
		s.ui.background.select(i)
		s.ui.background.item_selected.emit(i)
		await wait_frames(1)
	check(s.bg.ground.visible == false, "last background is a colour (ground hidden)")
	for k in ["grid", "pivot", "hitbox", "collision", "bounds", "shadow", "onion", "ground_motion"]:
		var cb: CheckBox = s.ui[k]
		cb.button_pressed = not cb.button_pressed
		await wait_frames(1)
		cb.button_pressed = not cb.button_pressed
	check(r.show_shadow, "shadow back on")
	s._set_state("walk")
	s.renderer.set_paused(true)
	var f0: int = r.sprite.frame
	s.renderer.step_frame(1)
	var wn: int = s.renderer.frame_count()
	eq(wn, 28, "walk has 28 frames (V14)")
	eq(r.sprite.frame, (f0 + 1) % wn, "step forward")
	s.renderer.step_frame(-2)
	eq(r.sprite.frame, posmod(f0 - 1, wn), "step back wraps")
	s.free()


func test_transition_idle_walk_idle() -> void:
	var s := _studio()
	await wait_frames(3)
	s._start_transition_test()
	var seq := []
	var t := 0.0
	while s._transition_running and t < 8.0:
		await tree().process_frame
		t += tree().root.get_process_delta_time()
		var k: String = s.renderer.current_key()
		if seq.is_empty() or seq.back() != k:
			seq.append(k)
	eq(seq, ["idle_SE", "walk_SE", "idle_SE"], "transition sequence")
	check(not s._transition_running, "test finished in %.1fs" % t)
	eq(s.renderer.position, Vector2.ZERO, "renderer origin never moved")
	s.free()


## No leaks when switching scenes repeatedly.
func test_scene_switch_no_leak() -> void:
	var scenes := ["res://client/scenes/iso_test_scene.tscn", "res://tools/character_preview_studio/preview_studio.tscn", "res://client/scenes/main_menu.tscn"]
	for p in scenes:  # warm-up (caches, theme, textures)
		var n: Node = load(p).instantiate()
		tree().root.add_child(n)
		await wait_frames(5)
		n.free()
	await wait_frames(5)
	var nodes0 := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var objs0 := Performance.get_monitor(Performance.OBJECT_COUNT)
	var mem0 := Performance.get_monitor(Performance.MEMORY_STATIC)
	for round in 10:
		for p in scenes:
			var n: Node = load(p).instantiate()
			tree().root.add_child(n)
			await wait_frames(5)
			n.free()
	await wait_frames(10)
	var dn := Performance.get_monitor(Performance.OBJECT_NODE_COUNT) - nodes0
	var dobj := Performance.get_monitor(Performance.OBJECT_COUNT) - objs0
	var dmem := Performance.get_monitor(Performance.MEMORY_STATIC) - mem0
	print("        leak probe: nodes %+d, objects %+d, static memory %+.1f KB after 30 scene loads (baseline %d nodes, %d objects, %.1f MB)" % [dn, dobj, dmem / 1024.0, nodes0, objs0, mem0 / 1048576.0])
	eq(int(dn), 0, "no orphan nodes")
	check(dobj < 50, "object count stable (delta %d)" % dobj)
	check(dmem < 2.0 * 1024 * 1024, "static memory stable (delta %.1f KB)" % (dmem / 1024.0))
