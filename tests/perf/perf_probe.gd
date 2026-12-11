extends Node
## Performance probe: iso test scene with 1, 10 and 50 animated characters.
##   godot --path . res://tests/perf/perf_probe.tscn            (real GPU)
##   xvfb-run ... godot --path . --rendering-driver opengl3 res://tests/perf/perf_probe.tscn
## Prints one line per crowd size: FPS, frame time avg/p95/max, CPU process time,
## draw calls, video memory. Results depend on hardware: always report the machine.

const SAMPLE_SECONDS := 6.0


func _ready() -> void:
	print("[perf] renderer: %s | %s | %s" % [RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name(), OS.get_name()])
	print("[perf] window: %s, vsync %s" % [get_viewport().get_visible_rect().size, DisplayServer.window_get_vsync_mode()])
	var scene: Node = load("res://client/scenes/iso_test_scene.tscn").instantiate()
	add_child(scene)
	await get_tree().create_timer(1.0).timeout
	var crowd: Array[Node2D] = []
	var m := CharacterManifest.load_from_file("res://assets/characters/novice_male/manifest.json")
	for target in [1, 10, 50]:
		while crowd.size() + 1 < target:
			var r := CharacterRenderer.new()
			scene.world.add_child(r)
			r.setup(m, GameData.animation_states)
			var i := crowd.size()
			r.position = GameData.iso.world_to_screen(Vector2(2.0 + (i % 7) * 1.4, 2.0 + int(i / 7.0) * 1.4))
			r.play("walk" if i % 2 == 0 else "idle", "SE")
			crowd.append(r)
		await get_tree().create_timer(0.5).timeout
		var times: Array[float] = []
		var cpu: Array[float] = []
		var t := 0.0
		var last := Time.get_ticks_usec()
		while t < SAMPLE_SECONDS:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			var dt := (now - last) / 1000.0
			last = now
			times.append(dt)
			cpu.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
			t += dt / 1000.0
		times.sort()
		var avg := 0.0
		for x in times:
			avg += x
		avg /= times.size()
		var cpu_avg := 0.0
		for x in cpu:
			cpu_avg += x
		cpu_avg /= cpu.size()
		print("[perf] characters=%d fps=%.1f frame_ms avg=%.2f p95=%.2f max=%.2f cpu_process_ms=%.2f draw_calls=%d video_mem=%.1fMB tex_mem=%.1fMB static_mem=%.1fMB" % [
			target, 1000.0 / avg, avg, times[int(times.size() * 0.95)], times.back(), cpu_avg,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])
	get_tree().quit()
