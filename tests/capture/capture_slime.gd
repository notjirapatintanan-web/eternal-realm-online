extends Node
## Corrupted Slime capture (needs a display):
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --resolution 1600x900 --fixed-fps 30 res://tests/capture/capture_slime.tscn -- <out_dir>
## Part A "ring": 8 slimes around the Male Novice, each facing the centre
## (if the direction mapping is right every slime looks/lunges at the Novice),
## with pivot, hitbox and collision overlays. Part B: real combat in the
## Greenwood Outskirts driven only by WorldSim (detect, chase, attack, hit,
## death hold, loot pickup, EXP, respawn), cropped around the slime.

var out_dir := "user://captures_slime"
var game: GameScene
var _seq := 0
var _states_seen := {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("seq"))
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("ring"))
	LocalSave.dir = "user://capture_saves"
	LocalSave.delete()
	await _ring()
	await _combat()
	LocalSave.delete()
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


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(path + ".png"))
	print("saved ", path)


func _ring() -> void:
	var root := Node2D.new()
	add_child(root)
	var bg := ColorRect.new()
	bg.color = Color("3b3a2c")
	bg.size = Vector2(1600, 900)
	root.add_child(bg)
	var iso := GameData.iso
	var centre := Vector2(800, 470)
	var nov := CharacterRenderer.new()
	root.add_child(nov)
	nov.setup(CharacterManifest.load_from_file("res://assets/characters/novice_male/manifest.json"), GameData.animation_states)
	nov.position = centre
	nov.play("idle", "SE")
	var m := CharacterManifest.load_from_file("res://assets/monsters/corrupted_slime/manifest.json")
	var slimes: Array[CharacterRenderer] = []
	var dirs: Array[String] = []
	for d: String in Direction8.ALL:
		var r := CharacterRenderer.new()
		root.add_child(r)
		r.setup(m, GameData.monster_animation_states)
		# Place at 3 world tiles in direction d from the centre; face back to the centre.
		var w := Direction8.to_world_vector(d) * 3.0
		r.position = centre + iso.world_to_screen_vector(w)
		var face := Direction8.from_world_vector(-w, "SE")
		r.play("idle", face)
		r.show_pivot = true
		r.show_hitbox = true
		r.show_collision = true
		var lab := Label.new()
		lab.text = "%s (faces %s)" % [d, face]
		lab.position = r.position + Vector2(-50, 14)
		root.add_child(lab)
		slimes.append(r)
		dirs.append(face)
	root.move_child(nov, root.get_child_count() - 1)
	await _wait(10)
	await _shot("ring/ring_idle")
	for anim: String in ["move", "attack", "hit", "death"]:
		for i in slimes.size():
			slimes[i].play(anim, dirs[i], true)
		var n := m.frame_count(anim, "SE")
		for f in n:
			for r in slimes:
				r.sprite.pause()
				r.sprite.frame = f
			await _wait(2)
			await _shot("ring/ring_%s_%02d" % [anim, f + 1])
	root.queue_free()
	await _wait(2)


func _record_slime(mv: WorldViews.MonsterView, tag: String, frames: int, step: int = 2) -> void:
	for i in range(0, frames, step):
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var p := mv.get_global_transform_with_canvas().origin
		var q := game.player_view.get_global_transform_with_canvas().origin
		var c := (p + q) * 0.5
		var r := Rect2i(int(c.x) - 260, int(c.y) - 200, 520, 300).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		_states_seen[mv.current_state()] = true
		img.get_region(r).save_png(out_dir.path_join("seq/%03d_%s.png" % [_seq, tag]))
		print("frame %d %s slime=%s %s f%d hp=%d" % [_seq, tag, mv.current_state(), mv.renderer.current_key(), mv.renderer.sprite.frame + 1, mv.hp])
		_seq += 1
		await _wait(step - 1)


func _combat() -> void:
	GameScene.start_mode = "new"
	game = load("res://client/game/game_scene.tscn").instantiate()
	add_child(game)
	await _wait(30)
	var sim := game.sim
	sim.cmd_move(Vector2(23.6, 12.0))
	await _until(func() -> bool: return sim.map.id == "map_greenwood_outskirts", 900)
	await _wait(20)
	var target: SimEntity = null
	for e: SimEntity in sim.entities.values():
		if e.kind == SimEntity.MONSTER and e.alive and (target == null or e.pos.distance_to(sim.player.pos) < target.pos.distance_to(sim.player.pos)):
			target = e
	var mv := game.views[target.id] as WorldViews.MonsterView
	print("target slime ", target.id, " at ", target.pos, " player ", sim.player.pos)
	# The starter slime is passive: attack it; it detects the attacker ("!"), then fights back.
	var exp_before := int(sim.character.exp)
	game._send("attack", [target.id])
	await _until(func() -> bool: return target.ai_state in ["detect", "chase"], 900)
	print("ai_state ", target.ai_state)
	await _record_slime(mv, "detect", 24, 2)
	await _shot("s01_detect")
	await _until(func() -> bool: return mv.current_state() == "attack", 300)
	await _record_slime(mv, "slime_attack", 24, 1)
	await _shot("s02_slime_attacks")
	var hit_seen := false
	for i in 900:
		if mv.current_state() == "hit" and not hit_seen:
			hit_seen = true
			await _shot("s03_slime_hit")
		if not target.alive:
			break
		if i % 3 == 0:
			await _record_slime(mv, "fight", 1, 1)
		else:
			await get_tree().process_frame
	print("killed=", not target.alive, " hit_seen=", hit_seen)
	await _record_slime(mv, "death", 40, 2)
	await _shot("s04_death_hold")
	print("exp gained ", int(sim.character.exp) - exp_before, " loot on ground ", sim.loot.size())
	var inv_before := JSON.stringify(sim.inventory.slots)
	for lid in sim.loot.keys():
		game._send("pickup", [int(lid)])
		await _until(func() -> bool: return not sim.loot.has(lid), 300)
	print("loot left ", sim.loot.size(), " inventory changed ", inv_before != JSON.stringify(sim.inventory.slots))
	await _shot("s05_after_loot")
	await _until(func() -> bool: return target.alive, 30 * 20)
	await _record_slime(mv, "respawn", 20, 2)
	await _shot("s06_respawn")
	print("respawned alive=", target.alive, " state=", mv.current_state())
	print("slime states recorded: ", _states_seen.keys())
