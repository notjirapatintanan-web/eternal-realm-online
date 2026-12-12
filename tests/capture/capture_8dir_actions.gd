extends Node
## Captures the Male Novice in the real game (Greenwood Village) for every
## screen direction: idle, two walk frames, run and the attack swing at its
## impact frame, plus one full screenshot with the G debug panel.
##   DISPLAY=:99 godot --path . --rendering-driver opengl3 --resolution 1600x900 res://tests/capture/capture_8dir_actions.tscn -- <out_dir>

var out_dir := "user://captures_8dir"
var g: GameScene


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	LocalSave.dir = "user://capture_saves"
	LocalSave.delete()
	GameScene.start_mode = "new"
	g = load("res://client/game/game_scene.tscn").instantiate()
	add_child(g)
	for i in 10:
		await get_tree().process_frame
	g._toggle_debug()
	g.player_view.renderer.show_pivot = false
	g.player_view.renderer.show_hitbox = false
	g.player_view.renderer.show_collision = false
	g.map_debug.visible = false
	var cases := {"N": Vector2(0, -1), "NE": Vector2(1, -1), "E": Vector2(1, 0), "SE": Vector2(1, 1),
		"S": Vector2(0, 1), "SW": Vector2(-1, 1), "W": Vector2(-1, 0), "NW": Vector2(-1, -1)}
	var spot := Vector2(24.5, 34.5)
	var slime: SimEntity = null
	for e: SimEntity in g.sim.entities.values():
		if e.kind == SimEntity.MONSTER and e.alive:
			slime = e
			break
	var anchor := slime.pos
	for d: String in cases:
		var w: Vector2 = g.iso.screen_to_world_vector(cases[d]).normalized()
		# walk: two different frames
		g.sim.cmd_set_input(w)
		await _hold(spot, 0.35)
		await _shot("%s_walk_a" % d)
		await _hold(spot, 0.33)
		await _shot("%s_walk_b" % d)
		if d == "W":
			var full := get_viewport().get_texture().get_image()
			full.save_png(out_dir.path_join("full_walk_W_debug.png"))
		# idle of the last direction
		g.sim.cmd_set_input(Vector2.ZERO)
		await _hold(spot, 0.4)
		await _shot("%s_idle" % d)
		# run
		Input.action_press("run_modifier")
		g.sim.cmd_set_input(w)
		await _hold(spot, 0.4)
		await _shot("%s_run" % d)
		g.sim.cmd_set_input(Vector2.ZERO)
		Input.action_release("run_modifier")
		await _hold(spot, 0.2)
		# attack: target placed in direction d, captured at the impact frame
		g.sim.player.pos = anchor
		g.sim.player.hp = g.sim.player.max_hp()
		slime.alive = true
		slime.hp = 999999
		slime.pos = anchor + Direction8.to_world_vector(d) * 1.0
		slime.home = slime.pos
		g.sim.cmd_attack(slime.id)
		var impact := g.player_view.renderer.manifest.event_frame("attack_normal", "attack_impact")
		var until := Time.get_ticks_msec() + 2000
		while Time.get_ticks_msec() < until:
			await get_tree().process_frame
			slime.pos = anchor + Direction8.to_world_vector(d) * 1.0
			var r := g.player_view.renderer
			if r.shown_anim == "attack_normal" and r.sprite.frame >= impact:
				break
		await _shot("%s_attack" % d)
		g.sim.cmd_stop()
		await _hold(anchor, 0.5)
	LocalSave.delete()
	get_tree().quit()


func _hold(pos: Vector2, seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
		g.sim.player.pos = pos


func _shot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var c := g.player_view.get_global_transform_with_canvas().origin
	var crop := img.get_region(Rect2i(int(c.x) - 160, int(c.y) - 300, 320, 340))
	crop.save_png(out_dir.path_join(tag + ".png"))
	print("[8dir] %s shown=%s frame=%d facing=%s state=%s" % [tag, g.player_view.renderer.current_key(), g.player_view.renderer.sprite.frame, g.sim.player.facing, g.player_view.fsm.current_state])
