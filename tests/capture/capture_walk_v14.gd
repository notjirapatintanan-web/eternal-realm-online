extends Node
## Records Walk V14 in the real game (Greenwood Village) frame by frame for
## review GIFs. Run with a fixed frame rate so game time is exact even when the
## machine renders slowly:
##   DISPLAY=:99 godot --path . --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 50 \
##       res://tests/capture/capture_walk_v14.tscn -- <out_dir>
## Every game frame is saved as a crop around the player + one log line
## (segment, animation key, frame, facing, screen speed, render scale) in log.txt.
## tools/assets/make_walk_v14_gifs.py turns them into GIFs (normal and 0.5x).

const FPS := 50.0
const CROP := Vector2i(240, 290)   ## at zoom 1; scaled by the camera zoom

var out_dir := "user://captures_walk_v14"
var g: GameScene
var _log: FileAccess
var _n := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_log = FileAccess.open(out_dir.path_join("log.txt"), FileAccess.WRITE)
	LocalSave.dir = "user://capture_saves"
	LocalSave.delete()
	GameScene.start_mode = "new"
	g = load("res://client/game/game_scene.tscn").instantiate()
	add_child(g)
	for i in 10:
		await get_tree().process_frame
	g.player_view.renderer.show_pivot = false
	g.player_view.renderer.show_hitbox = false
	g.player_view.renderer.show_collision = false
	g.map_debug.visible = false
	await _zoom(1.3)   # the game's default zoom
	var spot := _open_spot()
	_log.store_line("# spot %s  fixed fps %d  walk_speed %.1f" % [str(spot), int(FPS), g.sim.player.mover.walk_speed])
	g.sim.player.pos = spot
	for i in 40:
		await _frame("settle")

	# 1) Eight directions, really moving (pairs return to the start).
	for d: String in ["N", "S", "NE", "SW", "E", "W", "SE", "NW"]:
		await _walk(d, 1.12 * 1.5, "dir_" + d)
	await _stop(0.5, "dir_stop")

	# 2) Slow review (0.5x in the GIF): N, SE, SW, two full cycles each, really moving, close camera.
	await _zoom(2.0)
	for d: String in ["N", "SE", "SW"]:
		# start behind the open spot so 2 cycles (2.24 s) stay on open ground
		var wv := g.iso.screen_to_world_vector(_screen_vec(d)).normalized()
		g.sim.player.pos = spot - wv * 2.2
		await _stop(0.3, "slow_lead_" + d)
		await _walk(d, 2.24, "slow_" + d)
		await _stop(0.4, "slow_stop_" + d)

	await _zoom(1.3)
	# 3) Continuous turning: a full turn through all 8 directions, 0.28 s each, twice.
	g.sim.player.pos = spot
	for k in 2:
		for d: String in ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]:
			await _walk(d, 0.28, "turn")
	await _stop(0.6, "turn_stop")

	# 4) Walk -> stop -> idle -> walk again, in SW and N.
	for d: String in ["SW", "N"]:
		g.sim.player.pos = spot
		await _walk(d, 0.9, "stopgo_walk_" + d)
		await _stop(0.8, "stopgo_idle_" + d)
		await _walk(_opposite(d), 0.9, "stopgo_walk2_" + d)
		await _stop(0.5, "stopgo_end_" + d)

	# 5) Walk <-> run <-> walk, and walk -> attack -> walk (slime in the training ground).
	g.sim.player.pos = spot
	await _walk("E", 0.8, "mix_walk")
	Input.action_press("run_modifier")
	await _walk("E", 0.8, "mix_run")
	Input.action_release("run_modifier")
	await _walk("W", 1.6, "mix_walk_back")
	await _stop(0.4, "mix_stop")
	var slime: SimEntity = null
	for e: SimEntity in g.sim.entities.values():
		if e.kind == SimEntity.MONSTER and e.alive:
			slime = e
			break
	if slime != null:
		var anchor := slime.pos + Vector2(-1.6, 0.0)
		g.sim.player.pos = anchor
		g.sim.player.hp = g.sim.player.max_hp()
		slime.hp = 999999
		slime.home = slime.pos
		await _stop(0.3, "atk_idle")
		await _walk("SE", 0.5, "atk_walk_in")
		g.sim.cmd_attack(slime.id)
		for i in int(1.3 * FPS):
			await _frame("atk_swing")
		g.sim.cmd_stop()
		await _walk("NW", 1.0, "atk_walk_out")
		await _stop(0.5, "atk_end")
	_log.close()
	LocalSave.delete()
	get_tree().quit()


func _zoom(z: float) -> void:
	g.set_zoom(z)
	for i in 60:
		await get_tree().process_frame
	g.camera.zoom = Vector2(z, z)
	_log.store_line("# zoom %.2f" % z)


func _open_spot() -> Vector2:
	# A cell with ~3.5 tiles of open ground in every direction (real walking, no wall).
	var nav := g.sim.map.nav
	var best := g.sim.player.pos
	for y in range(28, 44):
		for x in range(14, 34):
			var p := Vector2(x + 0.5, y + 0.5)
			var ok := true
			for a in 16:
				var v := Vector2.RIGHT.rotated(TAU * a / 16.0)
				for r in [1.0, 2.0, 3.0, 3.6]:
					if not nav.is_walkable_circle(p + v * r, g.sim.player.radius):
						ok = false
						break
				if not ok:
					break
			if ok:
				return p
	return best


func _opposite(d: String) -> String:
	return Direction8.ALL[(Direction8.ALL.find(d) + 4) % 8]


func _screen_vec(d: String) -> Vector2:
	var v := {"N": Vector2(0, -1), "NE": Vector2(1, -1), "E": Vector2(1, 0), "SE": Vector2(1, 1),
		"S": Vector2(0, 1), "SW": Vector2(-1, 1), "W": Vector2(-1, 0), "NW": Vector2(-1, -1)}
	return v[d]


func _walk(d: String, seconds: float, seg: String) -> void:
	g.sim.cmd_set_input(g.iso.screen_to_world_vector(_screen_vec(d)).normalized())
	for i in int(round(seconds * FPS)):
		await _frame(seg)


func _stop(seconds: float, seg: String) -> void:
	g.sim.cmd_set_input(Vector2.ZERO)
	for i in int(round(seconds * FPS)):
		await _frame(seg)


func _frame(seg: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var r := g.player_view.renderer
	var c := g.player_view.get_global_transform_with_canvas().origin
	var img := get_viewport().get_texture().get_image()
	var z := g.camera.zoom.x
	var cs := Vector2i(int(CROP.x * z), int(CROP.y * z))
	var rect := Rect2i(int(c.x) - floori(cs.x * 0.5), int(c.y) - cs.y + int(40 * z), cs.x, cs.y)
	rect = rect.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	img.get_region(rect).save_png(out_dir.path_join("f%05d.png" % _n))
	# screen speed of the character (world -> screen, camera zoom 1) and on-screen art scale
	var sv := g.iso.world_to_screen_vector(g.sim.player.velocity).length()
	var art_scale := r.sprite.scale.x / r.tex_ratio * g.camera.zoom.x
	_log.store_line("%d\t%s\t%s\t%d\t%s\t%s\t%.2f\t%.4f\t%.3f\t%s" % [_n, seg, r.current_key(), r.sprite.frame,
		g.sim.player.facing, g.player_view.fsm.current_state, sv, art_scale, r.effective_fps(),
		str(Vector2i(roundi(c.x) - rect.position.x, roundi(c.y) - rect.position.y))])
	_n += 1
