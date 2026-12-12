extends TestCase
## G05 World Builder Studio: model edits, undo/redo, validation (content rules +
## reachability), draft/publish/history/rollback/audit, new/duplicate/resize,
## standalone lights + playtest in the real game scene, and the studio UI.
## Every file write goes to a user:// sandbox, never to the real data/.

const SANDBOX := "user://wb_test"
const MAP := "map_greenwood_village"


func _model() -> WorldBuilderModel:
	WorldBuilderModel._clear_dir(SANDBOX)
	WorldBuilderModel._copy_dir(ContentDB.DEFAULT_DIR, SANDBOX.path_join("content"))
	var m := WorldBuilderModel.new()
	m.content_dir = SANDBOX.path_join("content")
	m.maps_dir = m.content_dir.path_join("maps")
	m.wb_dir = SANDBOX.path_join("wb")
	m.audit_path = SANDBOX.path_join("audit.jsonl")
	check(m.open_map(MAP), "opens the village: %s" % str(m.last_errors))
	return m


func test_tiles_collision_undo_redo() -> void:
	var m := _model()
	eq(m.size(), Vector2i(48, 48), "village size")
	check(not m.is_dirty(), "clean after open")
	var before := m.tile_at(Vector2i(2, 2))
	var idx := 0 if before != 0 else 1
	check(m.paint_tiles(Rect2i(1, 1, 3, 3), idx) > 0, "paint changes cells")
	eq(m.paint_tiles(Rect2i(1, 1, 3, 3), idx), 0, "repaint is a no-op")
	eq(m.tile_at(Vector2i(2, 2)), idx, "tile painted")
	check(m.is_dirty() and m.can_undo(), "dirty + undoable")
	check(m.undo(), "undo")
	eq(m.tile_at(Vector2i(2, 2)), before, "undo restores the tile")
	check(m.redo(), "redo")
	eq(m.tile_at(Vector2i(2, 2)), idx, "redo re-applies")
	eq(m.paint_tiles(Rect2i(0, 0, 1, 1), 999), 0, "bad tile index refused")
	# a stroke (drag) is one undo step
	var undo_n := m._undo.size()
	m.begin_stroke()
	for x in 5:
		m.paint_collision(Rect2i(30 + x, 40, 1, 1), true)
	m.end_stroke()
	eq(m._undo.size(), undo_n + 1, "drag = one undo step")
	check(m.is_cell_blocked(Vector2i(32, 40)), "collision painted")
	var md := MapDef.from_dict(m.doc)
	check(md.nav.is_blocked_cell(Vector2i(32, 40)), "MapDef nav sees the painted collision")
	m.undo()
	check(not m.is_cell_blocked(Vector2i(32, 40)), "stroke undone in one step")
	# empty stroke leaves no undo entry
	var n2 := m._undo.size()
	m.begin_stroke()
	m.end_stroke()
	eq(m._undo.size(), n2, "empty stroke adds nothing")
	for i in WorldBuilderModel.UNDO_CAP + 10:
		m.paint_collision(Rect2i(0, 0, 1, 1), i % 2 == 0)
	check(m._undo.size() <= WorldBuilderModel.UNDO_CAP, "undo stack capped")


func test_objects_and_asset_library() -> void:
	var m := _model()
	var lib := m.asset_library()
	check(lib.size() >= 40, "asset library lists the owner's objects + decor (%d)" % lib.size())
	var cott := m.asset_library("cottage")
	check(not cott.is_empty(), "search finds cottages")
	for a in cott:
		check(str(a.asset_id).contains("cottage") or str(a.name).to_lower().contains("cottage"), "search result matches: %s" % a.asset_id)
	eq(m.asset_library("", "vegetation").size() > 0, true, "category filter")
	var n := (m.doc.objects as Array).size()
	var i := m.add_object("gv_bld_cottage_stone_a", Vector2i(36, 2))
	check(i == n, "object appended")
	var o := m._obj(i)
	eq(str(o.kind), "building", "kind from category")
	eq(o.footprint, [36, 2, 7, 5], "manifest footprint")
	check(bool(o.blocks), "buildings block")
	check(ResourceLoader.exists(str(o.texture)), "texture path valid")
	eq(m.add_object("gv_bld_cottage_stone_a", Vector2i(45, 45)), -1, "footprint outside the map refused")
	eq(m.add_object("nope", Vector2i(1, 1)), -1, "unknown asset refused")
	check(m.move_object(i, Vector2i(30, 3)), "move")
	eq(m._obj(i).footprint, [30, 3, 7, 5], "moved")
	check(not m.move_object(i, Vector2i(44, 3)), "move off-map refused")
	near(m.scale_object(i, 100.0), WorldBuilderModel.SCALE_MAX, 0.001, "scale clamped high")
	near(m.scale_object(i, 0.0001), WorldBuilderModel.SCALE_MIN, 0.001, "scale clamped low")
	check(m.flip_object(i) and bool(m._obj(i).flip_h), "flip")
	check(m.rotate_object(i).begins_with("Rotation is disabled"), "rotation disabled with a reason")
	var j := m.duplicate_object(i)
	check(j > i and str(m._obj(j).id) != str(m._obj(i).id), "duplicate has a unique id")
	eq(m.object_at(Vector2i(32, 5)), j, "hit-test returns the topmost object")
	var lamp := m.add_object("gv_lgt_lantern_post_a", Vector2i(40, 30))
	check(m._obj(lamp).has("at") and str(m._obj(lamp).sort) == "point", "1x1 asset is a point object")
	check(m.move_object(lamp, Vector2i(41, 31)), "move point object")
	eq(m._obj(lamp).at, [41.5, 31.5], "point moves with footprint")
	check(m.delete_object(j), "delete")
	eq((m.doc.objects as Array).size(), n + 2, "count after add/dup/delete")
	check(m.object_layers().has("building"), "layer list")
	eq(m.validate(), [], "draft with new objects validates")


func test_markers_and_validation() -> void:
	var m := _model()
	var npc := str(GameData.content.npcs.keys()[0])
	var ni := m.add_npc(npc, Vector2i(40, 30))
	check(ni >= 0, "npc placed")
	var si := m.add_monster_spawn("mon_corrupted_slime", Rect2i(38, 38, 3, 3), 2, 10.0)
	check(si >= 0 and str(m.markers("spawn")[si].id).begins_with("spawn_corrupted_slime"), "spawn placed with id")
	check(m.set_marker_field("spawn", si, "count", 99) and int(m.markers("spawn")[si].count) == 50, "count clamped")
	check(not m.set_marker_field("spawn", si, "nope", 1), "unknown field refused")
	var pi := m.add_portal(Rect2i(40, 20, 2, 1), "map_greenwood_outskirts", "from_village")
	check(pi >= 0, "portal placed")
	var zi := m.add_zone(Rect2i(36, 36, 8, 8), false, true)
	check(zi >= 0 and bool(m.markers("zone")[zi].pvp), "pvp zone")
	var lt := m.light_types()
	check(lt.has("lantern_glow"), "light types from the map's effects")
	var li := m.add_light("lantern_glow", Vector2(40.5, 25.5), 1.5)
	check(li >= 0, "light placed")
	eq(m.add_light("chimney_smoke", Vector2(3, 3)), -1, "non-light effect refused")
	check(m.move_marker("light", li, Vector2i(41, 26)), "move light")
	eq(m.marker_at(Vector2i(40, 30)), ["npc", ni], "marker hit-test")
	check(m.set_spawn_point("test_point", Vector2(40.5, 33.5)), "spawn point")
	eq(m.validate(), [], "valid: %s" % str(m.last_errors))
	check(str(m.last_warnings[-1]).begins_with("reachable cells"), "reachability reported")
	# unknown monster -> ContentDB rule
	m.set_marker_field("spawn", si, "monster", "mon_does_not_exist")
	var errs := m.validate()
	check(errs.any(func(e: Variant) -> bool: return str(e).contains("mon_does_not_exist")), "content rule catches unknown monster")
	m.undo()
	# wall the NPC in -> unreachable
	m.paint_collision(Rect2i(39, 29, 3, 3), true)
	m.paint_collision(Rect2i(40, 30, 1, 1), false)
	errs = m.validate()
	check(errs.any(func(e: Variant) -> bool: return str(e).contains("cannot be reached")), "walled-in NPC is reported: %s" % str(errs))
	# blocked default spawn
	m.undo()
	m.undo()
	var sp := Vector2i(MapDef._v2(m.doc.spawns.default).floor())
	m.paint_collision(Rect2i(sp, Vector2i.ONE), true)
	errs = m.validate()
	check(errs.any(func(e: Variant) -> bool: return str(e).contains("default spawn")), "blocked default spawn is an error")
	m.undo()
	check(m.remove_marker("npc", ni), "remove marker")
	# duplicated object id
	(m.doc.objects as Array).append(m._obj(0).duplicate(true))
	check(m.validate().any(func(e: Variant) -> bool: return str(e).contains("duplicated")), "duplicate object id is an error")


func test_draft_publish_history_rollback_audit() -> void:
	var m := _model()
	var orig := JsonUtil.read_dict(m.map_path(MAP), [])
	m.paint_collision(Rect2i(44, 44, 2, 2), true)
	check(m.save_draft() and m.has_draft(MAP), "draft saved")
	eq(JSON.stringify(JsonUtil.read_dict(m.map_path(MAP), [])), JSON.stringify(orig), "draft does not touch the live map")
	var m2 := WorldBuilderModel.new()
	m2.maps_dir = m.maps_dir
	m2.wb_dir = m.wb_dir
	check(m2.open_map(MAP, true) and m2.is_cell_blocked(Vector2i(45, 45)), "draft re-opens")
	eq(m.publish("tester", "first"), [], "publish")
	check(not m.has_draft(MAP), "draft removed after publish")
	check(not m.is_dirty(), "clean after publish")
	var live := JsonUtil.read_dict(m.map_path(MAP), [])
	check(bool(live.get("edited_by_world_builder", false)), "live file marked as edited (generator guard)")
	check(str(live.collision_rows[45]).substr(44, 2) == "##", "published change is live")
	var hist := m.history()
	eq(hist.size(), 1, "one archived version")
	var archived := JsonUtil.read_dict(str(hist[0].path), [])
	eq(JSON.stringify(archived), JSON.stringify(orig), "history keeps the previous live file")
	var lines := FileAccess.get_file_as_string(m.audit_path).strip_edges().split("\n")
	var a: Dictionary = JSON.parse_string(lines[-1])
	eq(str(a.editor), "tester", "audit editor")
	eq(str(a.tool), "world_builder", "audit tool")
	eq(int(a.summary.get("collision_cells_changed", 0)), 4, "audit summary counts the change")
	check(str(a.old_hash) != str(a.new_hash), "audit hashes")
	# second publish then roll back to the original
	m.paint_tiles(Rect2i(0, 0, 2, 2), 1)
	eq(m.publish("tester"), [], "second publish")
	eq(m.history().size(), 2, "two archived versions")
	var oldest := str(m.history()[-1].file)
	eq(m.rollback(oldest, "tester"), [], "rollback")
	var back := JsonUtil.read_dict(m.map_path(MAP), [])
	eq(str(back.collision_rows[45]).substr(44, 2), str(orig.collision_rows[45]).substr(44, 2), "rollback restored the original collision")
	eq(m.history().size(), 3, "rollback archived the version it replaced")
	# a publish with errors writes nothing
	var before_bad := FileAccess.get_file_as_string(m.map_path(MAP))
	m.doc.spawns.erase("default")
	check(not m.publish("tester").is_empty(), "invalid draft not published")
	eq(FileAccess.get_file_as_string(m.map_path(MAP)), before_bad, "live file untouched")
	# the game content loader accepts the published file
	var db := ContentDB.load_dir(m.content_dir)
	eq(db.errors, [], "ContentDB loads the published map")
	# export / import round trip
	m.undo()
	var ex := SANDBOX.path_join("export.json")
	check(m.export_json(ex), "export")
	m.paint_tiles(Rect2i(5, 5, 1, 1), 2)
	check(m.import_json(ex), "import")
	eq(JSON.stringify(m.doc), JSON.stringify(JsonUtil.read_dict(ex, [])), "import restores the exported map")
	var other := JsonUtil.read_dict(ex, [])
	other["id"] = "map_other"
	WorldBuilderModel._write_json(SANDBOX.path_join("other.json"), other)
	check(not m.import_json(SANDBOX.path_join("other.json")), "import of another map id refused by default")


func test_new_duplicate_resize() -> void:
	var m := _model()
	check(not m.new_map("Bad Id", 20, 20), "invalid id refused")
	check(not m.new_map(MAP, 20, 20), "existing id refused")
	check(m.new_map("map_test_field", 20, 16), "new map")
	eq(m.size(), Vector2i(20, 16), "size")
	eq((m.doc.ground_layer.cells as Array).size(), 16, "ground rows")
	check(m.tile_id(m.tile_at(Vector2i(3, 3))).contains("grass"), "filled with the owner's grass tile")
	eq(m.validate(), [], "new map is valid: %s" % str(m.last_errors))
	eq(m.publish("tester"), [], "publish new map")
	check(FileAccess.file_exists(m.map_path("map_test_field")), "file written")
	eq(m.history().size(), 0, "no history for a brand-new map")
	var db := ContentDB.load_dir(m.content_dir)
	check(db.maps.has("map_test_field"), "content loads the new map")
	# portal from the new map to the village (valid target)
	m.add_portal(Rect2i(0, 0, 1, 1), MAP, "default")
	eq(m.validate(), [], "portal to an existing map/spawn is valid")
	m.set_marker_field("portal", 0, "to_spawn", "nowhere")
	check(not m.validate().is_empty(), "portal to a missing spawn is an error")
	m.undo()
	# resize: crop drops out-of-bounds content and bumps the revision
	check(m.open_map(MAP), "reopen village")
	var rev := int(m.doc.revision)
	var removed := m.resize(30, 30)
	check(not removed.is_empty(), "crop reports removed items (%d)" % removed.size())
	eq(m.size(), Vector2i(30, 30), "resized")
	eq(int(m.doc.revision), rev + 1, "revision bumped")
	for o: Dictionary in m.doc.objects:
		check(Rect2(0, 0, 30, 30).encloses(MapDef._rect(o.footprint)), "object inside after crop: %s" % o.id)
	eq((m.doc.ground_layer.cells[0] as Array).size(), 30, "ground width")
	eq(str(m.doc.collision_rows[0]).length(), 30, "collision width")
	m.undo()
	eq(m.size(), Vector2i(48, 48), "resize undone")
	m.resize(56, 50)
	eq(str(m.doc.terrain_rows[49]).length(), 56, "extend fills new rows")
	check(m.duplicate_map("map_village_copy") and str(m.doc.id) == "map_village_copy", "duplicate map")
	check(not m.duplicate_map(MAP), "duplicate onto an existing id refused")


func test_standalone_light_and_playtest() -> void:
	LocalSave.dir = "user://test_saves"
	LocalSave.delete()
	UserSettings.reset_for_tests("user://test_settings.cfg")
	UserSettings.effects_quality = "low"
	var m := _model()
	m.add_light("lantern_glow", Vector2(24.5, 26.5))
	m.add_light("window_glow", Vector2(26.5, 26.5), 2.0)
	GameData.content.maps[MAP] = m.doc.duplicate(true)
	GameScene.playtest_map = MAP
	GameScene.playtest_return = "res://client/scenes/main_menu.tscn"
	GameScene.start_mode = "continue"
	var g: GameScene = load("res://client/game/game_scene.tscn").instantiate()
	tree().root.add_child(g)
	await wait_frames(3)
	eq(g.sim.map.id, MAP, "playtest starts on the draft map")
	eq(int(g.effects.stats().lights), 35 + 2, "standalone lights rendered (35 prop lights + 2)")
	g.save_game(true)
	check(not LocalSave.exists(), "playtest never writes the save")
	g.queue_free()
	await wait_frames(2)
	GameScene.playtest_map = ""
	GameScene.playtest_return = ""
	GameData.reload()
	check(not (GameData.content.maps[MAP] as Dictionary).has("lights") or (GameData.content.maps[MAP].lights as Array).is_empty(), "reload drops the draft")
	UserSettings.reset_for_tests("user://test_settings.cfg")


func test_studio_ui_gated_and_working() -> void:
	check(GmAccess.allowed(), "editor binary may open the studio (headless test runs the editor build)")
	check(GmAccess.world_builder_available(), "world builder scene available")
	var ui: Control = load(GmAccess.WORLD_BUILDER_SCENE).instantiate()
	tree().root.add_child(ui)
	await wait_frames(3)
	var model: WorldBuilderModel = ui.get("model")
	eq(model.map_id, MAP, "studio opens the village")
	var canvas: WorldBuilderCanvas = ui.get("canvas")
	eq(canvas.props.size(), (model.doc.objects as Array).size(), "every object rendered with the game's EnvProp")
	check(canvas.ground.visible, "ground layer drawn")
	# use the tools through the UI handlers (no file writes)
	ui.call("set_tool", "block")
	ui.call("_press", Vector2i(44, 44), Vector2(44.5, 44.5))
	ui.call("_release", Vector2i(44, 44))
	check(model.is_cell_blocked(Vector2i(44, 44)), "collision tool paints")
	ui.call("set_tool", "zone_safe")
	ui.call("_press", Vector2i(40, 40), Vector2(40.5, 40.5))
	ui.call("_release", Vector2i(43, 42))
	var z: Dictionary = model.markers("zone")[-1]
	eq(z.rect, [40, 40, 4, 3], "drag tool makes a zone rect")
	ui.call("set_tool", "select")
	ui.call("_press", Vector2i(41, 41), Vector2(41.5, 41.5))
	eq(canvas.selection, ["zone", model.markers("zone").size() - 1], "select picks the marker")
	ui.call("_release", Vector2i(41, 41))
	ui.call("_delete_selected")
	check(model.markers("zone").size() == 3, "delete removes the new zone")
	check(model.undo() and model.undo() and model.undo(), "undo through the UI edits")
	check(not model.is_cell_blocked(Vector2i(44, 44)), "back to the published state")
	ui.queue_free()
	await wait_frames(2)


func test_npc_art_drop_in() -> void:
	# No owner NPC art yet: every village NPC uses the labelled placeholder.
	for id in GameData.content.npcs:
		check(NpcArt.load_manifest(str(id), GameData.content.npcs[id]) == null, "%s has no art yet (placeholder)" % id)
		check(NpcArt.load_portrait(str(id), GameData.content.npcs[id]) == null, "%s portrait placeholder" % id)
	eq(NpcArt.manifest_path("npc_healer"), "res://assets/npcs/npc_healer/manifest.json", "drop-in path convention")
	eq(NpcArt.portrait_path("npc_healer"), "res://assets/npcs/npc_healer/portrait.png", "portrait path convention")
	# A record pointing at a real manifest/portrait switches the view to real art
	# (uses existing project files only to exercise the code path).
	var rec := {"id": "npc_test", "name": {"en": "Test"}, "visual": "res://assets/characters/novice_male/manifest.json",
		"portrait": "res://assets/environments/greenwood_village/buildings/gv_bld_tavern.png"}
	var v := WorldViews.NpcView.new()
	tree().root.add_child(v)
	v.setup(rec, "SE")
	check(v.has_real_art(), "NpcView uses the manifest when it exists")
	check(v.hit_rect().size.y > 50.0, "hitbox from the manifest")
	v.queue_free()
	var v2 := WorldViews.NpcView.new()
	tree().root.add_child(v2)
	v2.setup(GameData.content.npcs["npc_healer"], "SE")
	check(not v2.has_real_art(), "missing art keeps the placeholder figure")
	v2.queue_free()
	check(NpcArt.load_portrait("npc_test", rec) != null, "portrait loads when present")
	await wait_frames(1)
