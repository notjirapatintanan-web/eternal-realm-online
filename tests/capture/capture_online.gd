extends Node
## Phase 03 visual capture of the REAL online client: opens the lobby scene,
## signs in through the lobby UI fields, enters the world on a running zone
## server, and screenshots the game. Run one process per player:
##   ER_CAP_EMAIL=.. ER_CAP_PASSWORD=.. ER_CAP_ROLE=a|b godot --path . --rendering-driver opengl3 \
##     --resolution 1600x900 res://tests/capture/capture_online.tscn -- <out_dir>
## Role "a" walks and chats; role "b" stays and watches.

var out_dir := "user://captures_online"
var role := "a"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	role = OS.get_environment("ER_CAP_ROLE")
	DirAccess.make_dir_recursive_absolute(out_dir)
	Online.api.remember = false
	await _run()
	get_tree().quit()


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _until(pred: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if pred.call():
			return true
		await get_tree().process_frame
	return false


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s_%s.png" % [role, shot_name]))
	print("[cap] saved ", shot_name)


func _run() -> void:
	await get_tree().process_frame
	var lobby: Control = load("res://client/scenes/online_lobby.tscn").instantiate()
	get_tree().root.add_child(lobby)
	get_tree().current_scene = lobby
	await _wait(30)
	await _shot("o01_login")
	lobby._email.text = OS.get_environment("ER_CAP_EMAIL")
	lobby._password.text = OS.get_environment("ER_CAP_PASSWORD")
	lobby._sign_in()
	var ok := await _until(func() -> bool: return lobby._chars.visible and not lobby._busy, 900)
	print("[cap] signed in and listed characters: ", ok, " status=", lobby._status.text)
	await _wait(10)
	await _shot("o02_characters")
	lobby._select(0)
	lobby._play()
	ok = await _until(func() -> bool: return get_tree().current_scene is GameScene or (get_tree().root.get_children().any(func(n: Node) -> bool: return n is GameScene)), 1200)
	print("[cap] entered world: ", ok)
	if not ok:
		return
	var game: GameScene = get_tree().current_scene as GameScene
	await _wait(120)
	if role == "a":
		await _wait(60)   # let B arrive
		game._send("move", [game.sim.player.pos + Vector2(1.5, 2.0)])
		await _wait(150)
		(game.sim as NetSim).send_chat("Hello from %s! สวัสดีครับ" % game.sim.character.name)
		await _wait(90)
	else:
		await _wait(280)
	var others := game.sim.entities.values().filter(func(e: SimEntity) -> bool: return e.kind == SimEntity.PLAYER and e.id != game.sim.player.id)
	print("[cap] %s sees %d other player(s): %s" % [game.sim.character.name, others.size(), str(others.map(func(e: SimEntity) -> String: return e.display_name))])
	await _shot("o03_world")
	game._back_to_menu()
	await _wait(60)
