extends TestCase
## Greenwood Village G04: environment effects (data, quality levels, lighting
## presets), display settings persistence, camera zoom/bounds, and the trimmed
## runtime slime frames (memory) that must look and sit exactly as before.

const MAP_JSON := "res://data/content/maps/map_greenwood_village.json"


func _open() -> GameScene:
	LocalSave.dir = "user://test_saves"
	LocalSave.delete()
	UserSettings.reset_for_tests("user://test_settings.cfg")
	GameScene.start_mode = "new"
	var g: GameScene = load("res://client/game/game_scene.tscn").instantiate()
	tree().root.add_child(g)
	await wait_frames(3)
	return g


func _close(g: GameScene) -> void:
	g.queue_free()
	await wait_frames(2)
	UserSettings.reset_for_tests("user://test_settings.cfg")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_settings.cfg"))


func test_effects_data_in_map() -> void:
	var m := JsonUtil.read_dict(MAP_JSON, [])
	var types: Dictionary = m.get("effect_types", {})
	for t in ["lantern_glow", "window_glow", "forge_fire", "chimney_smoke", "leaf_fall"]:
		check(types.has(t), "effect type %s defined" % t)
	var counts := {}
	for o: Dictionary in m.objects:
		for e: Dictionary in o.get("effects", []):
			counts[e.type] = int(counts.get(e.type, 0)) + 1
			if e.has("texture"):
				check(ResourceLoader.exists(str(e.texture)), "leaf texture exists: %s" % e.texture)
	eq(int(counts.get("chimney_smoke", 0)), 10, "every building has its chimney smoke")
	eq(int(counts.get("forge_fire", 0)), 1, "blacksmith forge")
	eq(int(counts.get("lantern_glow", 0)), 7, "6 lantern posts + tavern lamp")
	eq(int(counts.get("leaf_fall", 0)), 12, "12 trees drop leaves")
	var amb: Dictionary = m.get("ambient", {})
	for k in ["fog", "dust", "contact_shadow", "wind"]:
		check(amb.has(k), "ambient %s" % k)


func test_lighting_presets_and_settings() -> void:
	UserSettings.reset_for_tests("user://test_settings.cfg")
	var presets := UserSettings.lighting_presets()
	for p in ["day", "dusk", "night"]:
		check(presets.has(p), "preset %s" % p)
	eq(UserSettings.lighting_for_map("day"), "day", "map preset used by default")
	eq(UserSettings.cycle_lighting("day"), "dusk", "cycle day -> dusk")
	eq(UserSettings.cycle_lighting("day"), "night", "dusk -> night")
	eq(UserSettings.cycle_lighting("day"), "day", "night -> back to the map's preset")
	eq(UserSettings.lighting, "", "back to following the map")
	check(UserSettings.quality_allows("low"), "high allows low effects")
	eq(UserSettings.cycle_quality(), "off", "high -> off")
	check(not UserSettings.quality_allows("low"), "off blocks everything")
	eq(UserSettings.cycle_quality(), "low", "off -> low")
	check(not UserSettings.quality_allows("high"), "low blocks high-only effects")
	# persisted
	UserSettings._loaded = false
	UserSettings.effects_quality = "high"
	UserSettings.ensure_loaded()
	eq(UserSettings.effects_quality, "low", "quality reloaded from user://settings")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_settings.cfg"))
	UserSettings.reset_for_tests("user://test_settings.cfg")


func test_effects_in_game_by_quality() -> void:
	var g := await _open()
	var st := g.effects.stats()
	eq(int(st.lights), 35, "lanterns + windows + forge + potion lights")
	eq(int(st.smoke), 10, "10 chimney smoke emitters")
	eq(int(st.leaves), 12, "12 leaf emitters on high")
	check(bool(st.fog) and bool(st.dust), "fog + dust on high")
	check(int(st.wind) >= 20, "wind sway on trees and plants")
	check(int(st.shadows) > 20, "contact shadows")
	UserSettings.effects_quality = "low"
	g._apply_effects()
	await wait_frames(2)
	st = g.effects.stats()
	eq(int(st.leaves), 0, "no leaves on low")
	check(not bool(st.dust), "no dust on low")
	eq(int(st.smoke), 10, "smoke kept on low")
	UserSettings.effects_quality = "off"
	g._apply_effects()
	await wait_frames(2)
	st = g.effects.stats()
	eq(int(st.lights) + int(st.smoke) + int(st.wind) + int(st.shadows), 0, "everything off")
	check(not bool(st.fog), "fog off")
	# wind shader removed when off
	var any_wind := false
	for p in g.env_props:
		if p.sprite.material != null:
			any_wind = true
	check(not any_wind, "no sprite keeps the wind shader when effects are off")
	# lighting presets: night tints the world but not the HUD layer
	UserSettings.effects_quality = "high"
	UserSettings.lighting = "night"
	g._apply_effects()
	await wait_frames(2)
	st = g.effects.stats()
	check(bool(st.tint), "night tint layer visible")
	eq(str(st.preset), "night", "night preset")
	check(g.hud.get_parent() is CanvasLayer and (g.hud.get_parent() as CanvasLayer).layer > 2, "HUD above tint and lights")
	UserSettings.lighting = ""
	await _close(g)


func test_emitters_follow_their_sprite() -> void:
	var g := await _open()
	var lantern: EnvProp = null
	for p in g.env_props:
		if str(p.rec.get("asset", "")) == "gv_lgt_lantern_post_a":
			lantern = p
			break
	check(lantern != null, "lantern post present")
	var flame := lantern.sprite_px_to_map(Vector2(70, 55))
	var top_left := lantern.sprite_px_to_map(Vector2.ZERO)
	check(lantern.screen_rect().has_point(flame), "flame point inside the lantern sprite on screen")
	near(top_left.x, lantern.screen_rect().position.x, 0.5, "pixel (0,0) = sprite top-left x")
	near(top_left.y, lantern.screen_rect().position.y, 0.5, "pixel (0,0) = sprite top-left y")
	await _close(g)


func test_camera_zoom_and_bounds() -> void:
	var g := await _open()
	var cfg := JsonUtil.read_dict("res://data/config/camera.json", [])
	g.set_zoom(100.0)
	near(g.zoom_target, float(cfg.zoom_max), 0.001, "zoom clamped to max")
	g.set_zoom(0.01)
	near(g.zoom_target, float(cfg.zoom_min), 0.001, "zoom clamped to min")
	for i in 40:
		await tree().process_frame
	check(g.camera.zoom.x < 1.2, "camera eases toward the target zoom")
	var e := g.iso.world_to_screen(Vector2(float(g.sim.map.width), 0))
	check(g.camera.limit_right >= int(e.x) and g.camera.limit_right <= int(e.x) + int(cfg.bounds_margin_px) + 1, "right limit = map edge + margin")
	check(g.camera.limit_left < 0 and g.camera.limit_top < 0, "left/top limits set")
	await _close(g)


func test_trimmed_slime_frames_keep_canvas_and_pivot() -> void:
	var reg := JsonUtil.read_dict("res://data/animation/frame_trim.json", [])
	var all_frames: Dictionary = reg.get("frames", {})
	var frames := {}
	for path: String in all_frames:
		if path.contains("/corrupted_slime/"):
			frames[path] = all_frames[path]
	eq(frames.size(), 288, "all 288 slime frames trimmed")
	# Slime-only area (the registry total also holds untrimmed whole sheets, e.g. Walk V14).
	var kept := 0
	var canvas := 0
	for path: String in frames:
		var e: Dictionary = frames[path]
		kept += int(e.size[0]) * int(e.size[1])
		canvas += int(e.canvas[0]) * int(e.canvas[1])
	check(kept < canvas / 2, "trimmed slime area below half of its canvases (memory)")
	var n := 0
	for path: String in frames:
		n += 1
		if n % 24 != 0:
			continue
		var e: Dictionary = frames[path]
		var t := FrameLoader.load_texture(path)
		check(t != null, "loads %s" % path)
		eq(t.get_size(), Vector2(256, 256), "full runtime canvas restored: %s" % path)
		var at := t as AtlasTexture
		check(at != null, "trimmed frame is an AtlasTexture")
		eq(at.margin.position, Vector2(float(e.offset[0]), float(e.offset[1])), "offset kept")
	# web build ships only the trimmed copies
	var ep := FileAccess.get_file_as_string("res://export_presets.cfg")
	check(ep.contains("assets/monsters/corrupted_slime/idle/*"), "untrimmed masters excluded from the web export")
