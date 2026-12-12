extends Node
## Captures the Male Novice walking in all 8 screen directions in the real game
## (crops around the player) to check facing, the ground arrow and the HUD notice.
##   DISPLAY=:99 godot --path . --rendering-driver opengl3 --resolution 1600x900 res://tests/capture/capture_facing.tscn -- <out_dir>

var out_dir := "user://captures_facing"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	LocalSave.dir = "user://capture_saves"
	LocalSave.delete()
	GameScene.start_mode = "new"
	var g: GameScene = load("res://client/game/game_scene.tscn").instantiate()
	add_child(g)
	for i in 10:
		await get_tree().process_frame
	var cases := {"N": Vector2(0, -1), "NE": Vector2(1, -1), "E": Vector2(1, 0), "SE": Vector2(1, 1),
		"S": Vector2(0, 1), "SW": Vector2(-1, 1), "W": Vector2(-1, 0), "NW": Vector2(-1, -1)}
	var i := 0
	for d: String in cases:
		g.sim.player.pos = Vector2(24.5, 34.5)
		g.sim.cmd_set_input(g.iso.screen_to_world_vector(cases[d]).normalized())
		for f in 14:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var c := g.player_view.get_global_transform_with_canvas().origin
		var crop := img.get_region(Rect2i(int(c.x) - 150, int(c.y) - 260, 300, 320))
		crop.save_png(out_dir.path_join("facing_%d_%s.png" % [i, d]))
		if d == "N":
			img.save_png(out_dir.path_join("full_N.png"))
		print("[facing] %s vel=%s pos=%s sim=%s shown=%s hint=%s hud=%s" % [d, str(g.sim.player.velocity), str(g.sim.player.pos), g.sim.player.facing, g.player_view.renderer.current_key(), g.player_view.facing_hint, g.hud._missing_label.text])
		i += 1
	g.sim.cmd_set_input(Vector2.ZERO)
	LocalSave.delete()
	get_tree().quit()
