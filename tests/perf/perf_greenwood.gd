extends Node
## Greenwood Village performance probe: opens the real game scene, walks the
## player across the town (square -> bridge) and samples frame times, draw
## calls, texture/video memory and static memory.
##   godot --path . res://tests/perf/perf_greenwood.tscn                 (real GPU)
##   xvfb-run ... godot --path . --rendering-driver opengl3 res://tests/perf/perf_greenwood.tscn
## Results depend on hardware: always report the machine.

const SAMPLE_SECONDS := 8.0


func _ready() -> void:
	print("[perf] renderer: %s | %s | %s" % [RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name(), OS.get_name()])
	LocalSave.dir = "user://perf_saves"
	LocalSave.delete()
	GameScene.start_mode = "new"
	var t0 := Time.get_ticks_msec()
	var game: GameScene = load("res://client/game/game_scene.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame
	print("[perf] greenwood scene ready in %d ms (%d env props, %d ground tile types)" % [Time.get_ticks_msec() - t0, game.env_props.size(), game.ground_tiles.tile_count()])
	await get_tree().create_timer(1.0).timeout
	game._send("move", [Vector2(24.0, 38.0)])
	var times: Array[float] = []
	var draws: Array[float] = []
	var t := 0.0
	var last := Time.get_ticks_usec()
	while t < SAMPLE_SECONDS:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000.0
		last = now
		times.append(dt)
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		t += dt / 1000.0
	times.sort()
	var avg := 0.0
	for x in times:
		avg += x
	avg /= times.size()
	var dmax := 0.0
	for d in draws:
		dmax = maxf(dmax, d)
	print("[perf] greenwood walk: %d frames, avg %.1f fps (%.2f ms), p95 %.2f ms, max %.2f ms, draw calls max %d" % [times.size(), 1000.0 / avg, avg, times[int(times.size() * 0.95)], times[times.size() - 1], int(dmax)])
	print("[perf] memory: static %.1f MB, texture %.1f MB, video %.1f MB" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	# Draw-call breakdown (one frame each).
	for step in [["all", true, true], ["no ground tiles", false, true], ["no env props", true, false]]:
		game.ground_tiles.visible = step[1]
		for p in game.env_props:
			p.visible = step[2]
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		print("[perf] draw calls with %s: %d" % [step[0], int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
	game.queue_free()
	LocalSave.delete()
	get_tree().quit()
