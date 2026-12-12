extends Node
## Greenwood Village G02 visual capture: walks the official Male Novice
## through the town via sim intents and saves screenshots (needs a display):
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --resolution 1600x900 --fixed-fps 30 res://tests/capture/capture_greenwood.tscn -- <out_dir>
## Shots: overview (zoomed out), spawn, depth in front of / behind buildings,
## tree occlusion, well collision, bridge crossing, training ground, debug metadata.

var out_dir := "user://captures_greenwood"
var game: GameScene
var log_lines: Array[String] = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	LocalSave.dir = "user://capture_saves"
	UserSettings.reset_for_tests("user://capture_settings.cfg")
	LocalSave.delete()
	await _run()
	LocalSave.delete()
	var f := FileAccess.open(out_dir.path_join("capture_log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(log_lines) + "\n")
	f.close()
	get_tree().quit()


func _log(s: String) -> void:
	log_lines.append(s)
	print("[capture] ", s)


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(shot_name + ".png"))
	print("saved ", shot_name)


func _until(pred: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if pred.call():
			return true
		await get_tree().process_frame
	return pred.call()


func _walk(to: Vector2, max_frames: int = 900) -> bool:
	var sim := game.sim
	game._send("move", [to])
	var hits := {"blocked": 0, "frames": 0}   # dict: lambdas capture locals by value
	var ok := await _until(func() -> bool:
		hits.frames += 1
		if not sim.map.nav.is_walkable_circle(sim.player.pos, sim.player.radius - 0.01):
			hits.blocked += 1
		return sim.player.intent == "" and sim.player.path.is_empty(), max_frames)
	_log("walk to %s -> at %s (%s), %d frames, frames inside blocked cells: %d" % [to, sim.player.pos, "arrived" if sim.player.pos.distance_to(to) < 0.3 else "stopped short", int(hits.frames), int(hits.blocked)])
	return ok


func _prop(id: String) -> EnvProp:
	for p in game.env_props:
		if str(p.rec.get("id", "")) == id:
			return p
	return null


func _run() -> void:
	GameScene.start_mode = "new"
	game = load("res://client/game/game_scene.tscn").instantiate()
	add_child(game)
	await _wait(40)
	_log("map %s rev %d, %d env props, %d ground tiles types" % [game.sim.map.id, game.sim.map.revision, game.env_props.size(), game.ground_tiles.tile_count()])
	await _shot("gv01_spawn")
	# Overview: zoomed out on the town centre.
	game.set_zoom(0.32, true)
	await _wait(20)
	await _shot("gv00_overview_town")
	game.set_zoom(0.6, true)
	await _wait(10)
	await _shot("gv00_overview_square")
	# G04 lighting presets (preview of the prepared day/night) + quality levels.
	for preset: String in ["dusk", "night"]:
		UserSettings.lighting = preset
		game._apply_effects()
		await _wait(20)
		await _shot("gv14_lighting_" + preset)
	UserSettings.lighting = ""
	for q: String in ["off", "low"]:
		UserSettings.effects_quality = q
		game._apply_effects()
		await _wait(10)
		_log("effects quality %s: %s" % [q, str(game.effects.stats())])
	UserSettings.effects_quality = "high"
	game._apply_effects()
	await _wait(10)
	_log("effects quality high: %s" % str(game.effects.stats()))
	game.set_zoom(1.3, true)
	await _wait(10)
	# In front of the blacksmith (footprint 13..20 x 12..17): south side.
	await _walk(Vector2(16.5, 18.2))
	await _wait(15)
	var smith := _prop("blacksmith")
	_log("front of blacksmith: relation %d, prop alpha %.2f, player drawn after prop: %s" % [smith.relation_of(game.sim.player.pos), smith.modulate.a, str(game.player_view.global_position.y > smith.position.y)])
	await _shot("gv02_front_of_blacksmith")
	# Behind it (north side, y < 12).
	await _walk(Vector2(16.5, 10.5))
	await _wait(30)
	_log("behind blacksmith: relation %d, prop alpha %.2f (fades when hidden)" % [smith.relation_of(game.sim.player.pos), smith.modulate.a])
	await _shot("gv03_behind_blacksmith_fade")
	# Try to walk through the building: click on the roof -> nearest safe cell.
	await _walk(Vector2(16.5, 14.5))
	_log("click on blacksmith footprint: ended at %s, inside footprint: %s" % [game.sim.player.pos, str(Rect2(13, 12, 7, 5).has_point(game.sim.player.pos))])
	# Well collision (23..25 x 21..23).
	game.sim.player.pos = Vector2(23.5, 25.0)
	game.sim.cmd_set_input(Vector2(0, -1))
	await _wait(60)
	game.sim.cmd_set_input(Vector2.ZERO)
	_log("walk north into the well: y=%.2f (well edge 23.0 + radius)" % game.sim.player.pos.y)
	await _wait(10)
	await _shot("gv04_well_square")
	# Tree occlusion: tree_11 at (7,5).
	await _walk(Vector2(6.5, 4.6))
	await _wait(30)
	var tree := _prop("tree_11")
	_log("behind tree_11: alpha %.2f" % tree.modulate.a)
	await _shot("gv05_behind_tree")
	# Bridge crossing.
	await _walk(Vector2(24.0, 33.8))
	await _wait(10)
	await _shot("gv06_bridge_north_end")
	await _walk(Vector2(24.0, 37.5))
	await _wait(10)
	await _shot("gv07_on_bridge")
	game.sim.cmd_set_input(Vector2(1, 0))
	await _wait(45)
	game.sim.cmd_set_input(Vector2.ZERO)
	_log("push east off the bridge deck: x=%.2f (walkable deck ends at x=25.0)" % game.sim.player.pos.x)
	await _walk(Vector2(10.5, 43.5))
	await _wait(10)
	await _shot("gv08_training_ground")
	# Water click: must not enter the river.
	await _walk(Vector2(10.5, 37.5))
	_log("click in the river: ended at %s, blocked cell: %s" % [game.sim.player.pos, str(game.sim.map.nav.is_blocked_cell(NavGrid.cell_of(game.sim.player.pos)))])
	# Debug metadata overlay (G key).
	game._toggle_debug()
	game.set_zoom(0.45, true)
	await _walk(Vector2(24.5, 27.5), 1200)
	await _wait(20)
	await _shot("gv09_debug_metadata")
	game._toggle_debug()
	game.set_zoom(1.3, true)
	await _wait(5)
	await _g03_shots()


func _npc_entity(def_id: String) -> SimEntity:
	for e: SimEntity in game.sim.entities.values():
		if e.kind == SimEntity.NPC and e.def_id == def_id:
			return e
	return null


## G03: NPC dialogue + shop window, training-ground fight, teleport master.
func _g03_shots() -> void:
	var sim := game.sim
	sim.character.gold = 300
	var odda := _npc_entity("npc_general_merchant")
	game._send("interact", [odda.id])
	await _until(func() -> bool: return sim.player.intent == "" and sim.player.path.is_empty(), 900)
	await _wait(15)
	await _shot("gv10_merchant_dialogue")
	game.hud.open_shop(odda.id, odda.def_id)
	await _wait(10)
	_log("shop open: %s" % str(game.hud.is_shop_open()))
	await _shot("gv11_shop_window")
	var r: Dictionary = sim.cmd_shop_buy(odda.id, "itm_red_potion", 2)
	_log("buy 2 red potions: %s, gold now %d" % [str(r), int(sim.character.gold)])
	game.hud.close_shop()
	await _wait(5)
	# Teleport master dialogue (gate south of the river).
	var seren := _npc_entity("npc_teleport_master")
	game._send("interact", [seren.id])
	await _until(func() -> bool: return sim.player.intent == "" and sim.player.path.is_empty(), 1500)
	await _wait(15)
	await _shot("gv12_teleport_master")
	# Fight in the Training Ground.
	var target: SimEntity = null
	for e: SimEntity in sim.entities.values():
		if e.kind == SimEntity.MONSTER and e.alive:
			if target == null or e.pos.distance_to(sim.player.pos) < target.pos.distance_to(sim.player.pos):
				target = e
	var exp0 := int(sim.character.exp)
	game._send("attack", [target.id])
	var frames := {"n": 0, "shot": false}
	await _until(func() -> bool:
		frames.n += 1
		return not target.alive, 1800)
	_log("training ground fight: slime dead=%s after %d frames, player HP %d/%d, EXP %d -> %d" % [str(not target.alive), int(frames.n), sim.player.hp, sim.player.max_hp(), exp0, int(sim.character.exp)])
	await _wait(20)
	await _shot("gv13_training_ground_kill")
