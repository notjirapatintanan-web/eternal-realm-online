extends Node
## Visual capture for QA (needs a display; in CI use xvfb-run):
##   xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 res://tests/capture/capture.tscn -- <out_dir>
## Saves screenshots of the Preview Studio and the iso test scene plus a frame
## sequence of the SE route walk.

var out_dir := "user://captures"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir + "/route")
	await _run()
	get_tree().quit()


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(shot_name + ".png"))
	print("saved ", shot_name)


func _run() -> void:
	# --- Preview Studio
	var studio = load("res://tools/character_preview_studio/preview_studio.tscn").instantiate()
	add_child(studio)
	await _wait(20)
	await _shot("studio_idle_se")
	studio.ui.hitbox.button_pressed = true
	studio.ui.collision.button_pressed = true
	studio.ui.background.select(1)
	studio.bg.set_mode("ground")
	studio._set_state("walk")
	await _wait(25)
	await _shot("studio_walk_se_ground_debug")
	studio._set_dir("NW")
	await _wait(5)
	await _shot("studio_missing_direction_nw")
	studio._set_dir("SE")
	studio.ui.background.select(7)
	studio.bg.set_mode(Color("ff00ff"))
	studio.ui.zoom.value = 4.0
	studio.renderer.set_paused(true)
	await _wait(5)
	await _shot("studio_magenta_zoom_edge_check")
	studio.queue_free()
	await _wait(2)
	# --- Iso test scene
	var scene = load("res://client/scenes/iso_test_scene.tscn").instantiate()
	add_child(scene)
	await _wait(30)
	await _shot("scene_idle")
	scene._start_route()
	for i in 48:
		await _wait(3)
		await _shot("route/route_%03d" % i)
	# Depth sorting: stand behind the low wall, then in front of it.
	scene.player.teleport(GameData.iso.world_to_screen(Vector2(3.5, 7.6)))
	await _wait(40)
	await _shot("scene_behind_wall")
	scene.player.teleport(GameData.iso.world_to_screen(Vector2(3.5, 9.5)))
	await _wait(40)
	await _shot("scene_in_front_of_wall")
	scene.player.teleport(GameData.iso.world_to_screen(Vector2(3.5, 3.5)))
	scene.player.move_to_screen(GameData.iso.world_to_screen(Vector2(1.0, 1.0)))
	await _wait(30)
	await _shot("scene_walk_nw_missing_banner")
	scene._toggle_debug()
	scene.player.teleport(GameData.iso.world_to_screen(Vector2(3.5, 3.5)))
	await _wait(30)
	await _shot("scene_debug_overlays")
