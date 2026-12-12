extends Node
## Phase 02 visual capture: plays the prototype through intents and saves
## screenshots (needs a display; see docs/TEST_PLAN.md):
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --resolution 1600x900 --fixed-fps 30 res://tests/capture/capture_game.tscn -- <out_dir>

var out_dir := "user://captures_game"
var game: GameScene


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	LocalSave.dir = "user://capture_saves"
	LocalSave.delete()
	await _run()
	LocalSave.delete()
	get_tree().quit()


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(shot_name + ".png"))
	print("saved ", shot_name)


func _until(pred: Callable, max_frames: int) -> void:
	for i in max_frames:
		if pred.call():
			return
		await get_tree().process_frame


func _run() -> void:
	GameScene.start_mode = "new"
	game = load("res://client/game/game_scene.tscn").instantiate()
	add_child(game)
	await _wait(40)
	await _shot("g01_village_start")
	var sim := game.sim
	# Talk to the guide.
	var guide := -1
	for e: SimEntity in sim.entities.values():
		if e.kind == SimEntity.NPC and e.def_id == "npc_village_guide":
			guide = e.id
	game._send("interact", [guide])
	await _until(func() -> bool: return game.hud._dlg_window.visible, 300)
	await _wait(10)
	await _shot("g02_npc_dialogue")
	game.hud.close_dialogue()
	game.hud.toggle_inventory()
	game.hud.toggle_equipment()
	await _wait(10)
	await _shot("g03_inventory_equipment")
	game.hud.toggle_inventory()
	game.hud.toggle_equipment()
	# Walk to the east portal.
	game._send("move", [Vector2(23.6, 12.0)])
	await _until(func() -> bool: return sim.map.id == "map_greenwood_outskirts", 900)
	await _wait(30)
	await _shot("g04_outskirts_arrival")
	# Fight the nearest slime.
	var target: SimEntity = null
	for e: SimEntity in sim.entities.values():
		if e.kind == SimEntity.MONSTER and (target == null or e.pos.distance_to(sim.player.pos) < target.pos.distance_to(sim.player.pos)):
			target = e
	game._selected = target.id
	game._send("attack", [target.id])
	await _until(func() -> bool: return target.hp < target.max_hp(), 900)
	await _wait(6)
	await _shot("g05_combat")
	await _until(func() -> bool: return not target.alive, 1200)
	await _wait(8)
	await _shot("g06_kill_rewards")
	await _wait(30)
	# Force a visible drop next to the player so the loot view is captured even on unlucky rolls.
	sim._spawn_loot({"id": "itm_traveler_boots", "qty": 1, "rarity": "rare"}, sim.player.pos + Vector2(1.2, 0.4), sim.player.id)
	await _wait(10)
	await _shot("g07_loot_on_ground")
	for lid: int in sim.loot.keys():
		game._send("pickup", [lid])
		await _until(func() -> bool: return not sim.loot.has(lid), 300)
	game.hud.toggle_inventory()
	await _wait(10)
	await _shot("g08_inventory_after_loot")
	game.hud.toggle_inventory()
	# Death screen.
	sim.player.hp = 1
	for e: SimEntity in sim.entities.values():
		if e.kind == SimEntity.MONSTER and e.alive:
			e.target_id = sim.player.id
			e.ai_state = "chase"
			break
	await _until(func() -> bool: return not sim.player.alive, 1800)
	await _wait(60)
	await _shot("g09_death")
	game._send("respawn")
	await _wait(30)
	await _shot("g10_respawn_village")
