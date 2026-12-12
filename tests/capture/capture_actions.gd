extends Node
## Action-animation capture in the REAL game scene: run, attack (with the
## simulation's hits), hit reaction, death hold, respawn. Saves a full
## screenshot per action and a cropped frame sequence around the player
## (tools/content can turn them into GIFs). Needs a display:
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --resolution 1600x900 --fixed-fps 30 res://tests/capture/capture_actions.tscn -- <out_dir>

var out_dir := "user://captures_actions"
var game: GameScene
var _seq := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("seq"))
	LocalSave.dir = "user://capture_saves"
	LocalSave.delete()
	await _run()
	LocalSave.delete()
	get_tree().quit()


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _until(pred: Callable, max_frames: int) -> void:
	for i in max_frames:
		if pred.call():
			return
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(shot_name + ".png"))
	print("saved ", shot_name)


## Records `frames` frames (every `step`) cropped around the player's feet.
func _record(tag: String, frames: int, step: int = 2) -> void:
	for i in range(0, frames, step):
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var p := game.player_view.get_global_transform_with_canvas().origin
		var r := Rect2i(int(p.x) - 170, int(p.y) - 250, 340, 300)
		r = r.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		var crop := img.get_region(r)
		var label := "%s %s f%d" % [tag, game.player_view.renderer.current_key(), game.player_view.renderer.sprite.frame + 1]
		crop.save_png(out_dir.path_join("seq/%03d_%s.png" % [_seq, tag]))
		print("frame ", _seq, " ", label)
		_seq += 1
		await _wait(step - 1)


func _run() -> void:
	GameScene.start_mode = "new"
	game = load("res://client/game/game_scene.tscn").instantiate()
	add_child(game)
	await _wait(30)
	var sim := game.sim
	sim.cmd_move(Vector2(23.6, 12.0))
	await _until(func() -> bool: return sim.map.id == "map_greenwood_outskirts", 900)
	await _wait(30)
	# 1) RUN toward SE (world +X) with Shift held, as a player would.
	Input.action_press("run_modifier")
	sim.cmd_move(sim.player.pos + Vector2(6, 0))
	await _wait(8)
	await _record("run", 40, 2)
	await _shot("a01_run")
	await _until(func() -> bool: return sim.player.velocity.length() < 0.05, 300)
	Input.action_release("run_modifier")
	await _record("stop", 12, 2)
	# 2) ATTACK the nearest slime (simulation decides hits).
	var target: SimEntity = null
	for e: SimEntity in sim.entities.values():
		if e.kind == SimEntity.MONSTER and e.alive and (target == null or e.pos.distance_to(sim.player.pos) < target.pos.distance_to(sim.player.pos)):
			target = e
	game._send("attack", [target.id])
	await _until(func() -> bool: return game.player_view.renderer.shown_anim == "attack_normal", 900)
	await _record("attack", 30, 1)
	await _shot("a02_attack_after")
	await _record("attack2", 40, 2)
	# 3) HIT reaction while standing.
	game._send("stop", [])
	await _until(func() -> bool: return game.player_view.fsm.current_state == "idle", 120)
	await _wait(5)
	game.player_view.play_hit(0.25)
	await _record("hit", 16, 1)
	await _wait(10)
	# 4) DEATH, hold, RESPAWN.
	sim._kill(sim.player, sim.player)
	await _record("death", 50, 2)
	await _wait(60)
	await _shot("a03_death_hold")
	await _record("death_hold", 6, 10)
	sim.cmd_respawn()
	await _wait(20)
	await _record("respawn", 10, 2)
	await _shot("a04_respawn")
