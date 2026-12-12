extends Node
## G05 World Builder Studio capture (needs a display; edits stay in memory,
## nothing is saved or published):
##   DISPLAY=:99 godot --path . --rendering-driver opengl3 --resolution 1600x900 res://tests/capture/capture_world_builder.tscn -- <out_dir>

var out_dir := "user://captures_world_builder"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_window().size = Vector2i(1600, 900)
	var ui: Control = load(GmAccess.WORLD_BUILDER_SCENE).instantiate()
	add_child(ui)
	await _frames(20)
	var model: WorldBuilderModel = ui.get("model")
	var cam: Camera2D = ui.get("_cam")
	cam.zoom = Vector2(0.28, 0.28)
	await _shot("wb01_overview")
	# zoom into the square, show collision + markers, select a building
	cam.zoom = Vector2(0.6, 0.6)
	cam.position = GameData.iso.world_to_screen(Vector2(22, 22))
	ui.call("set_tool", "select")
	ui.call("_press", Vector2i(16, 4), Vector2(16.5, 4.5))
	ui.call("_release", Vector2i(16, 4))
	await _shot("wb02_select_building")
	# place an object from the library, a light, a spawn and a safe zone
	var lib: Array = ui.get("_assets")
	var list: ItemList = ui.get("_asset_list")
	for i in lib.size():
		if str(lib[i].asset_id) == "gv_veg_tree_oak_a" or str(lib[i].asset_id).contains("tree"):
			list.select(i)
			break
	ui.call("set_tool", "object")
	ui.call("_press", Vector2i(30, 23), Vector2(30.5, 23.5))
	ui.call("set_tool", "light")
	ui.call("_press", Vector2i(28, 25), Vector2(28.5, 25.5))
	ui.call("set_tool", "zone_pvp")
	ui.call("_press", Vector2i(31, 26), Vector2(31.5, 26.5))
	ui.call("_release", Vector2i(34, 29))
	ui.call("set_tool", "block")
	ui.call("_press", Vector2i(26, 28), Vector2(26.5, 28.5))
	ui.call("_release", Vector2i(26, 28))
	cam.position = GameData.iso.world_to_screen(Vector2(29, 25))
	await _shot("wb03_placed")
	ui.call("_validate")
	await _shot("wb04_validate")
	print("[wb-capture] objects=%d lights=%d zones=%d undo=%d dirty=%s" % [(model.doc.objects as Array).size(), model.markers("light").size(), model.markers("zone").size(), model._undo.size(), model.is_dirty()])
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name_: String) -> void:
	await _frames(8)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name_ + ".png"))
	print("[wb-capture] saved ", name_)
