extends Node
## GM Studio monster editor screenshot (desktop editor binary, needs a display):
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1600x900 res://tests/capture/capture_gm.tscn -- <out_dir>
## Works on a temporary copy of data/content, so nothing in the repo changes.

var out_dir := "user://captures_gm"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var ed: Control = load("res://tools/gm_studio/monster_editor.tscn").instantiate()
	var tmp := "user://gm_capture_content"
	GmMonsterEditorModel._copy_dir(ContentDB.DEFAULT_DIR, tmp)
	ed.model.content_dir = tmp
	ed.model.audit_path = "user://gm_capture_audit.jsonl"
	add_child(ed)
	await _wait(40)
	await _shot("gm01_editor")
	(ed._spins["max_hp"] as SpinBox).value = 80
	(ed._spins["aggro_range"] as SpinBox).value = 12   # > chase range: invalid on purpose
	ed._on_validate()
	await _wait(5)
	await _shot("gm02_invalid")
	(ed._spins["aggro_range"] as SpinBox).value = 3
	ed._anim_opt.select(2)
	ed._dir_opt.select(6)
	ed._play_preview()
	ed._on_save()
	await _wait(20)
	await _shot("gm03_published")
	print("status: ", ed._status.text)
	get_tree().quit()


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(n + ".png"))
