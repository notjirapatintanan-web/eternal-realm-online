extends TestCase
## Phase 02 integration: the real game scene driven like a player (clicks,
## keys, HUD), checking views/HUD follow the simulation and saves persist.


func _open(mode: String) -> GameScene:
	LocalSave.dir = "user://test_saves"
	if mode == "new":
		LocalSave.delete()
	GameScene.start_mode = mode
	var g: GameScene = load("res://client/game/game_scene.tscn").instantiate()
	tree().root.add_child(g)
	await wait_frames(3)
	return g


func _close(g: GameScene) -> void:
	g.queue_free()
	await wait_frames(2)


func _until(pred: Callable, max_seconds: float) -> bool:
	var t := 0.0
	while t < max_seconds:
		if pred.call():
			return true
		await tree().process_frame
		t += tree().root.get_process_delta_time() if tree().root.get_process_delta_time() > 0.0 else 1.0 / 60.0
	return pred.call()


func _screen_of(g: GameScene, world: Vector2) -> Vector2:
	return g.iso.world_to_screen(world)


func test_scene_starts_with_hud_on_screen() -> void:
	var g := await _open("new")
	check(g._ready_ok, "scene ready")
	eq(g.sim.map.id, "map_greenwood_village", "starts in the village")
	var vp := g.get_viewport().get_visible_rect()
	var off := 0
	for c in g.hud.get_children():
		if c is PanelContainer and (c as Control).visible:
			var r := (c as Control).get_global_rect()
			if not vp.encloses(r):
				off += 1
	eq(off, 0, "every visible HUD panel is inside the viewport")
	eq(g.views.size(), 17, "11 NPC + 6 slime views in the village")
	check(g.player_view.renderer.current_key() == "idle_SE", "official novice idle shown")
	await _close(g)
	LocalSave.delete()


func test_click_to_move_and_npc_dialogue() -> void:
	var g := await _open("new")
	var goal := Vector2(20.5, 23.5)
	g._click(_screen_of(g, goal))
	g._mouse_held = false
	var arrived := await _until(func() -> bool: return g.sim.player.pos.distance_to(goal) < 0.2 and g.sim.player.intent == "", 12.0)
	check(arrived, "walked to the click: %s" % str(g.sim.player.pos))
	near(g.player_view.position.distance_to(g.iso.world_to_screen(g.sim.player.pos)), 0.0, 3.0, "view follows sim position")
	var guide: WorldViews.EntityView = null
	for v: WorldViews.EntityView in g.views.values():
		if v is WorldViews.NpcView:
			guide = v
	g._click(guide.position + Vector2(0, -60))
	var talked := await _until(func() -> bool: return g.hud._dlg_window.visible, 12.0)
	check(talked, "clicking an NPC walks there and opens the dialogue")
	await _close(g)
	LocalSave.delete()


func test_safe_zone_and_field_combat_through_clicks() -> void:
	var g := await _open("new")
	g.sim.cmd_move(Vector2(23.5, 47.7))
	var moved := await _until(func() -> bool: return g.sim.map.id == "map_greenwood_outskirts", 45.0)
	check(moved, "portal reached")
	await wait_frames(2)
	eq(g.views.size(), 10, "monster views rebuilt for the new map")
	var target: SimEntity = null
	for e: SimEntity in g.sim.entities.values():
		if e.kind == SimEntity.MONSTER and (target == null or e.pos.distance_to(g.sim.player.pos) < target.pos.distance_to(g.sim.player.pos)):
			target = e
	var mv: WorldViews.MonsterView = g.views[target.id]
	g._click(mv.global_position + Vector2(0, -15))
	eq(g.sim.player.intent, "attack", "click on a monster = attack intent")
	eq(g._selected, target.id, "monster selected")
	var killed := await _until(func() -> bool: return not target.alive, 40.0)
	check(killed, "monster killed through the scene")
	check(not mv.alive, "view shows death")
	check(int(g.sim.character.exp) > 0 or g.sim.player.level > 1, "EXP gained")
	var log_text := g.hud._log.get_parsed_text()
	check(log_text.contains("EXP"), "EXP message in the log")
	await _close(g)
	LocalSave.delete()


func test_hotbar_inventory_and_equipment_ui() -> void:
	var g := await _open("new")
	g.sim.player.hp = 20
	g.hud.use_hotbar(0)
	eq(g.sim.player.hp, 65, "hotbar 1 drinks a red potion")
	eq(g.sim.inventory.count("itm_red_potion"), 4, "potion consumed")
	g.sim.inventory.add("itm_padded_leather_gloves", 1, "uncommon")
	var slot := -1
	for i in g.sim.inventory.capacity():
		if g.sim.inventory.get_slot(i).get("id", "") == "itm_padded_leather_gloves":
			slot = i
	g.hud.refresh_inventory()
	var src: ItemSlot = g.hud._inv_slots[slot]
	var data: Dictionary = src.drag_payload()
	g.hud._on_drop(g.hud._eq_slots["boots"], data)
	check(not g.sim.inventory.equipment.has("boots"), "gloves rejected by the boots slot")
	g.hud._on_drop(g.hud._eq_slots["gloves"], data)
	await wait_frames(2)
	eq(str(g.sim.inventory.equipment.gloves.id), "itm_padded_leather_gloves", "drag to gloves slot equips")
	eq(g.sim.player.stats.get_int("hit"), 10 + roundi(3 * 1.15), "HIT bonus applied with rarity")
	check(g.hud._stats_label.get_parsed_text().contains("(+3)"), "status window shows the bonus")
	var tip := g.hud._tooltip(g.sim.inventory.equipment.gloves)
	check(tip.contains("Padded Leather Gloves"), "tooltip names the item")
	await _close(g)
	LocalSave.delete()


func test_save_and_continue() -> void:
	var g := await _open("new")
	g.sim.character.gold = 77
	g.sim.inventory.add("itm_slime_gel", 9)
	g.sim.player.pos = Vector2(20.5, 23.5)
	g.hud.hotbar_items[2] = "itm_slime_gel"
	g.save_game(true)
	check(LocalSave.exists(), "save written")
	await _close(g)
	var g2 := await _open("continue")
	eq(int(g2.sim.character.gold), 77, "gold restored")
	eq(g2.sim.inventory.count("itm_slime_gel"), 9, "items restored")
	near(g2.sim.player.pos.distance_to(Vector2(20.5, 23.5)), 0.0, 0.05, "position restored")
	eq(g2.hud.hotbar_items[2], "itm_slime_gel", "hotbar restored")
	await _close(g2)
	LocalSave.delete()


func test_thai_ui_text() -> void:
	var before := TranslationServer.get_locale()
	TranslationServer.set_locale("th")
	var g := await _open("new")
	check(g.hud._inv_window._title.text == "กระเป๋า", "inventory title in Thai")
	check(ContentDB.text(g.db.item("itm_red_potion").name) == "ยาแดง", "item names localised")
	await _close(g)
	TranslationServer.set_locale(before)
	LocalSave.delete()


func test_game_scene_no_leak() -> void:
	var g0 := await _open("new")
	await _close(g0)
	await wait_frames(3)
	var objs := Performance.get_monitor(Performance.OBJECT_COUNT)
	var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	for i in 5:
		var g := await _open("new")
		await wait_frames(5)
		await _close(g)
	await wait_frames(5)
	var d_objs := Performance.get_monitor(Performance.OBJECT_COUNT) - objs
	var d_nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT) - nodes
	print("        leak probe: nodes %+d, objects %+d after 5 game scene loads" % [d_nodes, d_objs])
	check(d_nodes <= 0, "no node leak")
	check(d_objs <= 10, "no object leak (%+d)" % d_objs)
	LocalSave.delete()


func test_action_animations_in_scene() -> void:
	# Real scene: attack frames play and the simulation's damage lands on the
	# impact frame; death holds its last frame until respawn.
	var g := await _open("new")
	g.sim.cmd_move(Vector2(23.5, 47.7))
	check(await _until(func() -> bool: return g.sim.map.id == "map_greenwood_outskirts", 45.0), "in the field")
	await wait_frames(2)
	var target: SimEntity = null
	for e: SimEntity in g.sim.entities.values():
		if e.kind == SimEntity.MONSTER and (target == null or e.pos.distance_to(g.sim.player.pos) < target.pos.distance_to(g.sim.player.pos)):
			target = e
	# Target to the SE: the only direction with real attack frames (others show the placeholder still).
	target.pos = g.sim.player.pos + Direction8.to_world_vector("SE") * 1.2
	target.home = target.pos
	g._send("attack", [target.id])
	var r := g.player_view.renderer
	var saw_attack := await _until(func() -> bool: return r.shown_anim == "attack_normal", 15.0)
	check(saw_attack, "attack frames shown in the game")
	# Frame shown when each resolved hit reaches the monster.
	var impact_frames: Array = []
	var last_hp := target.hp
	var end := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < end and target.alive:
		await tree().process_frame
		if target.hp < last_hp and r.shown_anim == "attack_normal":
			impact_frames.append(r.sprite.frame)
		last_hp = target.hp
	check(not impact_frames.is_empty(), "at least one hit landed during the swing")
	var off := 0
	for f: int in impact_frames:
		if absi(f - 5) > 1:
			off += 1
	eq(off, 0, "damage lands on impact frame 6 (+-1): %s" % str(impact_frames))
	# Death and respawn.
	g.sim._kill(g.sim.player, g.sim.player)
	await wait_frames(3)
	eq(r.shown_anim, "death", "death animation in the scene")
	await wait_seconds(1.6)
	eq(r.sprite.frame, r.frame_count() - 1, "holds the last death frame")
	check(not r.sprite.is_playing(), "death does not loop")
	check(g.hud._death_panel.visible, "death panel shown")
	g.sim.cmd_respawn()
	await wait_frames(3)
	eq(r.requested_state, "idle", "respawn returns to idle")
	check(r.shown_anim == "idle" or r.is_placeholder, "idle frames (SE) or the facing's placeholder still: %s" % r.current_key())
	await _close(g)
	LocalSave.delete()
