extends TestCase
## Regression: the Male Novice's facing follows the real movement on SCREEN
## (WASD + click-to-move + path corners), is kept when stopping, and turns to
## the target before attacking. Checks every layer: sim -> FSM -> renderer.


func _open() -> GameScene:
	LocalSave.dir = "user://test_saves"
	LocalSave.delete()
	GameScene.start_mode = "new"
	var g: GameScene = load("res://client/game/game_scene.tscn").instantiate()
	tree().root.add_child(g)
	await wait_frames(3)
	return g


func _close(g: GameScene) -> void:
	g.queue_free()
	await wait_frames(2)
	LocalSave.delete()


## Screen-space input vectors (as WASD gives them) and the facing expected.
const SCREEN_CASES := {
	"N": Vector2(0, -1), "NE": Vector2(1, -1), "E": Vector2(1, 0), "SE": Vector2(1, 1),
	"S": Vector2(0, 1), "SW": Vector2(-1, 1), "W": Vector2(-1, 0), "NW": Vector2(-1, -1),
}


func test_wasd_sets_all_eight_screen_facings_and_idle_keeps_last() -> void:
	var g := await _open()
	var start := Vector2(24.5, 34.5)   # open square south of the well
	for want: String in SCREEN_CASES:
		g.sim.player.pos = start
		var w := g.iso.screen_to_world_vector(SCREEN_CASES[want]).normalized()
		g.sim.cmd_set_input(w)
		await wait_seconds(0.25)
		var moved_screen := g.iso.world_to_screen_vector(g.sim.player.velocity)
		eq(g.sim.player.facing, want, "sim facing for screen %s (moving %s on screen)" % [want, str(moved_screen.normalized().snapped(Vector2(0.01, 0.01)))])
		eq(g.player_view.fsm.facing, want, "animation state machine facing %s" % want)
		eq(g.player_view.renderer.requested_dir, want, "renderer asked for walk_%s" % want)
		g.sim.cmd_set_input(Vector2.ZERO)
		await wait_seconds(0.25)
		eq(g.player_view.fsm.current_state, "idle", "stopped -> idle (%s)" % want)
		eq(g.player_view.renderer.requested_dir, want, "idle keeps last facing %s (no reset to SE)" % want)
	await _close(g)


func test_click_path_turns_at_each_corner() -> void:
	var g := await _open()
	var seen := {}
	var wrong := 0
	var samples := 0
	g.sim.player.pos = Vector2(24.5, 34.5)
	g.sim.cmd_move(Vector2(17.5, 30.5))
	var t := 0.0
	while t < 8.0 and g.sim.player.intent != "":
		await tree().process_frame
		t += 1.0 / 60.0
		if g.sim.player.velocity.length() > 0.1:
			var expect := Direction8.from_world_vector(g.sim.player.velocity)
			seen[g.player_view.renderer.requested_dir] = true
			samples += 1
			if g.player_view.renderer.requested_dir != expect:
				wrong += 1
	check(samples > 20, "walked the path (%d moving frames)" % samples)
	check(wrong <= 2, "renderer facing matched the current path segment (%d/%d frames off, 1-frame lag allowed)" % [wrong, samples])
	check(seen.size() >= 2, "turned along the path: %s" % str(seen.keys()))
	await _close(g)


func test_attack_turns_to_target_behind() -> void:
	var g := await _open()
	g.sim.cmd_move(Vector2(23.5, 47.7))   # through the south portal to the field
	var t := 0.0
	while t < 45.0 and g.sim.map.id != "map_greenwood_outskirts":
		await tree().process_frame
		t += 1.0 / 60.0
	await wait_frames(2)
	var slime: SimEntity = null
	for e: SimEntity in g.sim.entities.values():
		if e.kind == SimEntity.MONSTER and e.alive:
			slime = e
			break
	check(slime != null, "a slime exists")
	g.sim.player.facing = "SE"
	slime.pos = g.sim.player.pos + Direction8.to_world_vector("NW") * 1.0   # directly behind on screen
	slime.home = slime.pos
	g.sim.cmd_attack(slime.id)
	var attacked := false
	t = 0.0
	while t < 3.0 and not attacked:
		await tree().process_frame
		t += 1.0 / 60.0
		attacked = g.player_view.fsm.current_state == "attack_normal"
	check(attacked, "attack animation started")
	eq(g.sim.player.facing, "NW", "sim turns the Novice to the target behind (NW)")
	eq(g.player_view.renderer.requested_dir, "NW", "renderer asked for attack_normal_NW")
	await _close(g)


## When the artist delivers a direction, adding it to manifest.json is enough:
## the renderer maps state + direction from the manifest (no code change).
## Fixture only: the NW entry reuses SE file paths purely as test data.
func test_new_direction_in_manifest_is_used_without_code_change() -> void:
	var path := "res://assets/characters/novice_male/manifest.json"
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var idle: Dictionary = raw.animations.idle
	idle.directions["NW"] = (idle.directions["SE"] as Dictionary).duplicate(true)
	var m := CharacterManifest.from_dict(raw, path.get_base_dir())
	var r := CharacterRenderer.new()
	tree().root.add_child(r)
	r.setup(m, GameData.animation_states)
	r.play("idle", "NW")
	eq(r.current_key(), "idle_NW", "idle_NW shown once the manifest has it")
	check(not r.is_missing, "not flagged missing")
	r.play("walk", "NW")
	eq(r.current_key(), "still_NW", "walk_NW not delivered -> PLACEHOLDER still of NW (never mirrored)")
	check(r.is_missing and r.is_placeholder and r.missing_reason.contains("NW"), "flagged missing + placeholder: %s" % r.missing_reason)
	r.play("death", "NW")
	eq(r.current_key(), "death_SE", "death never uses a standing still: SE death frames")
	check(r.is_missing and not r.is_placeholder, "death flagged missing, not placeholder")
	var raw2: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	(raw2.animations as Dictionary).erase("still")
	var r2 := CharacterRenderer.new()
	tree().root.add_child(r2)
	r2.setup(CharacterManifest.from_dict(raw2, path.get_base_dir()), GameData.animation_states)
	r2.play("walk", "NW")
	eq(r2.current_key(), "walk_SE", "without stills in the manifest -> SE frames (never mirrored)")
	r2.queue_free()
	for d: String in Direction8.ALL:
		r.play("idle", d)
		eq(r.requested_dir, d, "requested %s" % d)
	r.queue_free()
	await wait_frames(1)


## What exists today: only SE for every state (the reason the Novice looks the same way in game).
func test_delivered_directions_report() -> void:
	var m := CharacterManifest.load_from_file("res://assets/characters/novice_male/manifest.json")
	for a: String in ["idle", "walk", "run", "attack_normal", "hit", "death"]:
		var dirs := m.directions_for(a)
		eq(dirs, ["SE"] as Array[String], "%s directions delivered: %s" % [a, str(dirs)])


func test_missing_direction_is_visible_in_game() -> void:
	var g := await _open()
	var want := {"N": Vector2(0, -1), "NE": Vector2(1, -1), "E": Vector2(1, 0), "S": Vector2(0, 1),
		"SW": Vector2(-1, 1), "W": Vector2(-1, 0), "NW": Vector2(-1, -1)}
	for d: String in want:
		g.sim.player.pos = Vector2(24.5, 34.5)
		g.sim.cmd_set_input(g.iso.screen_to_world_vector(want[d]).normalized())
		await wait_seconds(0.25)
		eq(g.player_view.renderer.current_key(), "still_%s" % d, "walking %s shows the %s placeholder still" % [d, d])
		eq(g.player_view.facing_hint, "", "no arrow needed: the still faces %s" % d)
		check(g.player_view._still_shown, "PLACEHOLDER label on screen (%s)" % d)
		check(g.hud._missing_label.text.contains(d), "HUD says still for %s: %s" % [d, g.hud._missing_label.text])
	g.sim.cmd_set_input(g.iso.screen_to_world_vector(Vector2(1, 1)).normalized())
	await wait_seconds(0.25)
	eq(g.player_view.renderer.current_key(), "walk_SE", "SE uses the real walk frames")
	g.sim.cmd_set_input(Vector2.ZERO)
	await wait_seconds(0.25)
	eq(g.player_view.renderer.current_key(), "idle_SE", "SE idle real frames")
	check(not g.player_view._still_shown, "no placeholder label for SE")
	eq(g.hud._missing_label.text, "", "no HUD warning for SE")
	await _close(g)


func test_stills_are_clean_frames() -> void:
	var m := CharacterManifest.load_from_file("res://assets/characters/novice_male/manifest.json")
	check(m.is_placeholder("still"), "stills are marked placeholder")
	eq(m.directions_for("still").size(), 7, "7 stills (SE has real frames)")
	check(not m.has_direction("still", "SE"), "no SE still")
	for d: String in m.directions_for("still"):
		var img := Image.load_from_file(m.frame_paths("still", d)[0])
		eq(img.get_size(), Vector2i(512, 512), "%s still is 512x512" % d)
		eq(img.get_pixel(0, 0).a, 0.0, "%s still has a transparent background" % d)
		var lowest := -1
		for y in range(511, 300, -1):
			for x in range(150, 362, 2):
				if img.get_pixel(x, y).a > 0.5:
					lowest = y
					break
			if lowest >= 0:
				break
		near(float(lowest), 490.0, 3.0, "%s feet on the ground pivot line" % d)


func test_pressing_into_a_wall_still_turns() -> void:
	var g := await _open()
	g.sim.player.pos = Vector2(24.86506, 34.78406)   # lamp post right below on screen
	var w := g.iso.screen_to_world_vector(Vector2(0, 1)).normalized()
	g.sim.cmd_set_input(w)
	await wait_seconds(0.3)
	check(g.sim.player.velocity.length() < 0.1, "blocked by the post (vel %s)" % str(g.sim.player.velocity))
	eq(g.sim.player.facing, "S", "turns to face the pressed direction even when blocked")
	g.sim.cmd_set_input(Vector2.ZERO)
	await _close(g)
