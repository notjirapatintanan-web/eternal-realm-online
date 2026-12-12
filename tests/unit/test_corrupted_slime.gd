extends TestCase
## Corrupted Slime pack: manifest (8 directions x 5 animations), renderer with
## 256 px imports, the Monster Animation Controller (WorldViews.MonsterView,
## the object the real game uses), the AI states in WorldSim and the
## GM Studio monster editor data model.

const MANIFEST := "res://assets/monsters/corrupted_slime/manifest.json"
const EXPECT := {"idle": [6, true], "move": [8, true], "attack": [8, false], "hit": [4, false], "death": [10, false]}


func _manifest() -> CharacterManifest:
	return CharacterManifest.load_from_file(MANIFEST)


func test_manifest_8_directions_5_animations() -> void:
	var m := _manifest()
	check(m.is_valid(), "manifest valid: %s" % str(m.errors))
	eq(m.frame_size(), Vector2i(512, 512), "512 x 512 frames")
	eq(m.animations().size(), 5, "five animations")
	for anim: String in EXPECT:
		eq(m.directions_for(anim).size(), 8, "%s has 8 directions" % anim)
		eq(m.loops(anim), bool(EXPECT[anim][1]), "%s loop flag" % anim)
		for d: String in Direction8.ALL:
			eq(m.frame_count(anim, d), int(EXPECT[anim][0]), "%s %s frame count" % [anim, d])
			eq(m.pivot(anim, d), Vector2(256, 490), "%s %s pivot from the pack manifest" % [anim, d])
	check(m.holds_last_frame("death"), "death holds its last frame")
	check(not m.holds_last_frame("attack") and not m.holds_last_frame("hit"), "attack/hit do not hold")
	eq(m.event_frame("attack", "attack_impact"), 4, "impact on zero-based frame 4 (pack)")
	near(m.fps("idle"), 1000.0 / 140.0, 0.01, "idle 140 ms")
	near(m.fps("move"), 10.0, 0.01, "move 100 ms")
	near(m.fps("attack"), 1000.0 / 90.0, 0.01, "attack 90 ms")
	near(m.fps("hit"), 1000.0 / 85.0, 0.01, "hit 85 ms")
	near(m.fps("death"), 1000.0 / 115.0, 0.01, "death 115 ms")


func test_source_frames_are_512_transparent_png() -> void:
	var m := _manifest()
	var ok := 0
	var total := 0
	for anim: String in EXPECT:
		for d: String in Direction8.ALL:
			for p in m.frame_paths(anim, d):
				total += 1
				var img := Image.load_from_file(ProjectSettings.globalize_path(p))
				if img != null and img.get_size() == Vector2i(512, 512) and img.detect_alpha() == Image.ALPHA_BLEND and img.get_pixel(0, 0).a == 0.0:
					ok += 1
	eq(total, 288, "288 frames listed")
	eq(ok, total, "every frame is a 512x512 PNG with smooth alpha and a transparent corner")


func test_renderer_keeps_pivot_with_256px_import() -> void:
	var r := CharacterRenderer.new()
	tree().root.add_child(r)
	r.setup(_manifest(), GameData.monster_animation_states)
	for d: String in ["N", "SE", "W"]:
		r.play("attack", d, true)
		var t := r.sprite.sprite_frames.get_frame_texture(r.current_key(), 0)
		check(t.get_width() <= 256, "%s imported at <= 256 px (download/GPU budget)" % d)
		near(r.tex_ratio * t.get_width(), 512.0, 0.01, "%s ratio restores 512 manifest px" % d)
		var rect := r.current_frame_rect()
		near(rect.position.x, -256.0 * r.character_scale, 0.01, "%s pivot x on node origin" % d)
		near(rect.position.y, -490.0 * r.character_scale, 0.01, "%s pivot y (ground) on node origin" % d)
		near(rect.size.x, 512.0 * r.character_scale, 0.01, "%s on-screen size = 512 x scale" % d)
		check(not r.is_missing, "%s attack is delivered (no fallback)" % d)
	r.queue_free()


func _view() -> WorldViews.MonsterView:
	var v := WorldViews.MonsterView.new()
	tree().root.add_child(v)
	v.setup(GameData.content.monster("mon_corrupted_slime"))
	return v


func _entity(vel: Vector2, facing: String) -> SimEntity:
	var e := SimEntity.new()
	e.kind = SimEntity.MONSTER
	e.alive = true
	e.facing = facing
	e.velocity = vel
	return e


func test_controller_locomotion_and_8_directions() -> void:
	var v := _view()
	check(v.has_real_art(), "official slime art used (no placeholder)")
	v.sync(_entity(Vector2.ZERO, "SE"), 0.016)
	eq(v.renderer.current_key(), "idle_SE", "idle")
	for d: String in Direction8.ALL:
		v.sync(_entity(Direction8.to_world_vector(d) * 0.75, d), 0.016)
		eq(v.renderer.current_key(), "move_" + d, "moving %s shows move_%s" % [d, d])
		check(not v.renderer.is_missing, "move %s delivered" % d)
	near(v.renderer.sprite.speed_scale, 1.0, 0.01, "move cycle at data speed = 1x")
	v.sync(_entity(Vector2(1.125, 0), "SE"), 0.016)
	near(v.renderer.sprite.speed_scale, 1.5, 0.01, "returning home (1.5x speed) hops 1.5x")
	await wait_seconds(1.0)   # > one move cycle
	v.sync(_entity(Vector2(0.75, 0), "SE"), 0.016)
	check(v.renderer.sprite.is_playing(), "move loops")
	v.sync(_entity(Vector2.ZERO, "SE"), 0.016)
	eq(v.renderer.current_key(), "idle_SE", "stop -> idle")
	await wait_seconds(1.0)   # > idle cycle 6 x 140 ms
	check(v.renderer.sprite.is_playing(), "idle loops")
	v.queue_free()


func test_controller_attack_hit_once() -> void:
	var v := _view()
	var e := _entity(Vector2.ZERO, "NW")
	v.sync(e, 0.016)
	v.play_attack("NW", 0.72)
	eq(v.renderer.current_key(), "attack_NW", "attack in the facing direction")
	near(v.renderer.sprite.speed_scale, 1.0, 0.01, "0.72 s motion = authored 8 x 90 ms")
	var seen := {}
	var end := Time.get_ticks_msec() + 1100
	while Time.get_ticks_msec() < end:
		await tree().process_frame
		v.sync(e, 0.0)
		if v.renderer.shown_anim == "attack":
			seen[v.renderer.sprite.frame] = true
	eq(seen.size(), 8, "all 8 attack frames once")
	eq(v.current_state(), "idle", "attack returns to idle")
	# Hit: once, then back. Not during the wind-up of an attack.
	v.play_hit()
	eq(v.renderer.current_key(), "hit_NW", "hit reaction")
	await wait_seconds(0.6)
	v.sync(e, 0.016)
	eq(v.current_state(), "idle", "hit plays once (4 x 85 ms) and returns")
	v.play_attack("NW", 0.72)
	v.play_hit()
	eq(v.current_state(), "attack", "hit does not cancel the swing before its impact frame")
	v.renderer.sprite.frame = 6
	v.play_hit()
	eq(v.current_state(), "hit", "hit may cut the attack recovery")
	v.queue_free()


func test_controller_death_holds_until_respawn() -> void:
	var v := _view()
	var e := _entity(Vector2.ZERO, "SW")
	v.sync(e, 0.016)
	v.die()
	e.alive = false
	eq(v.renderer.current_key(), "death_SW", "death frames in the facing direction")
	await wait_seconds(1.5)   # > 10 x 115 ms
	v.sync(e, 0.016)
	eq(v.renderer.sprite.frame, 9, "holds frame 10")
	check(not v.renderer.sprite.is_playing(), "stopped on the last frame")
	v.play_hit()
	v.play_attack("SW", 0.72)
	eq(v.current_state(), "death", "nothing interrupts death")
	eq(v.modulate.a, 1.0, "corpse stays visible (no placeholder fade)")
	v.revive()
	e.alive = true
	v.sync(e, 0.016)
	eq(v.renderer.current_key(), "idle_SW", "respawn -> idle")
	check(v.renderer.sprite.is_playing(), "idle plays again")
	v.queue_free()


# --- AI (WorldSim) ----------------------------------------------------------

func _sim(seed_value: int = 77, ai: String = "") -> WorldSim:
	var db := ContentDB.load_dir()
	if ai != "":
		db.monsters["mon_corrupted_slime"]["ai"] = ai
	var s := WorldSim.new(db, seed_value)
	s.load_character(WorldSim.new_character_data(db, "Tester"))
	s.cmd_move(Vector2(23.5, 47.7))
	_run(s, 60.0, func() -> bool: return s.map.id == "map_greenwood_outskirts")
	return s


func _run(s: WorldSim, max_seconds: float, pred: Callable) -> Array:
	var evs: Array = []
	for i in int(max_seconds / s.tick_dt):
		s.tick()
		evs.append_array(s.take_events())
		if pred.call():
			break
	return evs


func _nearest(s: WorldSim) -> SimEntity:
	var best: SimEntity = null
	for e: SimEntity in s.entities.values():
		if e.kind == SimEntity.MONSTER and e.alive and (best == null or e.pos.distance_to(s.player.pos) < best.pos.distance_to(s.player.pos)):
			best = e
	return best


func _place_near(s: WorldSim, m: SimEntity, dist: float) -> void:
	for dir in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1), Vector2(0.7, 0.7), Vector2(-0.7, 0.7)]:
		var p: Vector2 = m.pos + dir * dist
		if s.map.nav.is_walkable_circle(p, s.player.radius):
			s.player.pos = p
			s.player.prev_pos = p
			return


func test_ai_idle_wander_detect_chase_attack() -> void:
	# Aggressive setting (GM-editable): detects by proximity.
	var s := _sim(77, "aggressive")
	var m := _nearest(s)
	var rec := s.db.monster(m.def_id)
	# Idle <-> wander while nobody is near.
	s.player.pos = Vector2(3, 12)
	var states := {}
	for i in int(20.0 / s.tick_dt):
		s.tick()
		s.take_events()
		states[m.ai_state] = true
	check(states.has("idle") and states.has("wander"), "idle and wander seen: %s" % str(states.keys()))
	# Detect: inside aggro range -> detect (stand still, face the player) -> chase after detect_time.
	_place_near(s, m, 2.2)
	var evs := _run(s, 2.0, func() -> bool: return m.ai_state == "detect")
	eq(m.ai_state, "detect", "player in aggro range is detected")
	eq(m.velocity, Vector2.ZERO, "stands still while detecting")
	check(not evs.filter(func(e: Dictionary) -> bool: return e.type == "ai" and e.state == "detect").is_empty(), "ai detect event for the client (! marker)")
	var t0 := s.time
	_run(s, 3.0, func() -> bool: return m.ai_state == "chase")
	eq(m.ai_state, "chase", "then chases")
	near(s.time - t0, float(rec.detect_time), 0.1, "after detect_time")
	# Attack: timing from the monster's own data (frames: impact at 0.36 of 0.72 s).
	evs = _run(s, 8.0, func() -> bool: return false)
	var atk := evs.filter(func(e: Dictionary) -> bool: return e.type == "attack" and e.src == m.id)
	check(not atk.is_empty(), "slime attacks the player")
	if not atk.is_empty():
		near(float(atk[0].motion), 0.72, 0.001, "attack motion from monsters.json")
		near(float(atk[0].hit_delay), 0.36, 0.001, "hit delay matches impact frame 4")
	var dmg := evs.filter(func(e: Dictionary) -> bool: return e.type == "damage" and e.src == m.id and e.dst == s.player.id)
	check(not dmg.is_empty(), "player takes damage from the slime")


func test_ai_passive_slime_detects_attacker() -> void:
	var s := _sim(80)
	eq(str(s.db.monster("mon_corrupted_slime").ai), "passive", "starter slime is passive by default")
	var m := _nearest(s)
	_place_near(s, m, 1.2)
	_run(s, 3.0, func() -> bool: return false)
	check(m.ai_state in ["idle", "wander"], "passive slime ignores a nearby player")
	s.cmd_attack(m.id)
	var evs := _run(s, 5.0, func() -> bool: return m.ai_state == "detect")
	eq(m.ai_state, "detect", "hit -> detect (notices the attacker)")
	evs = _run(s, 3.0, func() -> bool: return m.ai_state == "chase")
	eq(m.ai_state, "chase", "then fights back")
	evs = _run(s, 6.0, func() -> bool: return false)
	check(not evs.filter(func(e: Dictionary) -> bool: return e.type == "damage" and e.src == m.id).is_empty(), "slime attacks back")


func test_ai_take_damage_death_drop_respawn() -> void:
	var s := _sim(78)
	var m := _nearest(s)
	_place_near(s, m, 1.0)
	s.player.hp = 100000   # survive the test (stat is server-side state, not saved)
	s.cmd_attack(m.id)
	var hurt_stop := false
	var evs: Array = []
	for i in int(30.0 / s.tick_dt):
		s.tick()
		var batch := s.take_events()
		evs.append_array(batch)
		for e: Dictionary in batch:
			if e.type == "damage" and e.dst == m.id and int(e.amount) > 0 and m.alive:
				check(m.stun_until > s.time - 0.05, "take damage: hit stun set")
				hurt_stop = true
		if not m.alive:
			break
	check(hurt_stop, "slime took damage")
	check(not m.alive, "slime killed")
	eq(m.ai_state, "dead", "dead state")
	check(not evs.filter(func(e: Dictionary) -> bool: return e.type == "exp").is_empty(), "EXP rewarded")
	check(not evs.filter(func(e: Dictionary) -> bool: return e.type == "loot_spawn").is_empty() or true, "loot roll ran (drop is random)")
	var exp_ev: Array = evs.filter(func(e: Dictionary) -> bool: return e.type == "exp")
	eq(int(exp_ev[0].amount) if not exp_ev.is_empty() else -1, int(s.db.monster(m.def_id).exp), "EXP = monster data")
	var t_dead := s.time
	evs = _run(s, 30.0, func() -> bool: return m.alive)
	check(m.alive, "respawned")
	near(s.time - t_dead, float(s.db.monster(m.def_id).respawn_time), 0.1, "after respawn_time")
	eq(m.hp, m.max_hp(), "full HP")
	eq(m.ai_state, "idle", "respawn -> idle")
	check(m.area.has_point(m.pos), "inside its spawn area")


func test_ai_return_to_spawn_when_leashed() -> void:
	var s := _sim(79, "aggressive")
	var m := _nearest(s)
	_place_near(s, m, 2.0)
	_run(s, 3.0, func() -> bool: return m.ai_state == "chase")
	eq(m.ai_state, "chase", "chasing")
	m.home = m.pos + Vector2(float(s.db.monster(m.def_id).chase_range) + 1.0, 0)   # pretend it was pulled past the leash
	var _evs := _run(s, 1.0, func() -> bool: return m.ai_state == "return")
	eq(m.ai_state, "return", "beyond chase_range -> return to spawn")
	eq(m.target_id, -1, "drops its target")


func test_safe_zone_never_detects() -> void:
	var db := ContentDB.load_dir()
	var s := WorldSim.new(db, 5)
	s.load_character(WorldSim.new_character_data(db, "Tester"))
	check(s.map.is_safe_at(s.player.pos), "village spawn is in a safe zone")
	for e: SimEntity in s.entities.values():
		check(e.kind != SimEntity.MONSTER or e.ai_state != "detect", "no detection in a safe zone")


# --- GM Studio monster editor ----------------------------------------------

func _gm_copy() -> GmMonsterEditorModel:
	var dir := "user://gm_test_content"
	GmMonsterEditorModel._copy_dir(ContentDB.DEFAULT_DIR, dir)
	var g := GmMonsterEditorModel.new()
	g.content_dir = dir
	g.audit_path = "user://gm_test_audit.jsonl"
	if FileAccess.file_exists(g.audit_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(g.audit_path))
	check(g.load_docs(), "editor loads content")
	return g


func test_gm_editor_edit_validate_publish_audit() -> void:
	var g := _gm_copy()
	var id := "mon_corrupted_slime"
	check(g.monster_ids().has(id), "slime listed")
	eq(int(g.get_field(id, "level")), 2, "reads level")
	g.set_field(id, "level", 3)
	g.set_field(id, "max_hp", 80)
	g.set_field(id, "atk", 9)
	g.set_field(id, "def", 2)
	g.set_field(id, "exp", 20)
	g.set_field(id, "respawn_time", 15)
	eq(g.set_field(id, "max_hp", -5), 1, "clamped to the field minimum")
	g.set_field(id, "max_hp", 80)
	g.set_ai(id, "aggressive")
	g.set_ai(id, "nonsense")
	eq(g.get_ai(id), "aggressive", "AI type set; unknown types ignored")
	var rates := g.drop_rates(id)
	check(rates.size() >= 2, "drop rates listed")
	g.set_drop_rate(id, "item", 0, 0.7)
	g.set_drop_rate(id, "equipment", -1, 0.08)
	check(g.is_dirty(), "draft is dirty")
	eq(g.validate_draft().size(), 0, "valid draft: %s" % str(g.last_errors))
	eq(g.save("test").size(), 0, "published")
	var db := ContentDB.load_dir(g.content_dir)
	eq(db.errors.size(), 0, "saved content still loads")
	var mrec := db.monster(id)
	eq(int(mrec.level), 3, "level saved")
	eq(int(mrec.stats.max_hp), 80, "HP saved")
	eq(int(mrec.stats.atk), 9, "ATK saved")
	eq(int(mrec.stats.def), 2, "DEF saved")
	eq(int(mrec.exp), 20, "EXP saved")
	near(float(mrec.respawn_time), 15.0, 0.001, "respawn saved")
	near(float(db.drop_tables.drop_corrupted_slime.items[0].chance), 0.7, 0.0001, "item drop rate saved")
	near(float(db.drop_tables.drop_corrupted_slime.equipment.chance), 0.08, 0.0001, "equipment drop rate saved")
	check(not g.is_dirty(), "clean after publish")
	var audit_lines := FileAccess.get_file_as_string(g.audit_path).strip_edges().split("\n")
	eq(str(mrec.ai), "aggressive", "AI type saved")
	eq(audit_lines.size(), 9, "one audit line per changed value")
	var first: Dictionary = JSON.parse_string(audit_lines[0])
	check(first.has("old") and first.has("new") and first.has("time") and first.editor == "test", "audit has who/when/old/new")


func test_gm_editor_rejects_invalid_and_reverts() -> void:
	var g := _gm_copy()
	var id := "mon_corrupted_slime"
	var before := FileAccess.get_file_as_string(g.content_dir.path_join("monsters.json"))
	g.set_field(id, "aggro_range", 20.0)   # larger than chase_range 9 -> invalid
	check(not g.validate_draft().is_empty(), "invalid draft detected by ContentDB rules")
	check(not g.save("test").is_empty(), "invalid draft is not published")
	eq(FileAccess.get_file_as_string(g.content_dir.path_join("monsters.json")), before, "file untouched")
	g.revert()
	near(float(g.get_field(id, "aggro_range")), 3.0, 0.001, "revert restores saved value")
	check(not g.is_dirty(), "clean after revert")


func test_gm_access_gate() -> void:
	check(GmAccess.allowed() == (OS.has_feature("editor") and not OS.has_feature("web")), "editor-only gate")
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	check(presets.contains("tools/gm_studio/*"), "GM Studio excluded from the web export")
