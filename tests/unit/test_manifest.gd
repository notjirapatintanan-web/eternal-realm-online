extends TestCase

const NOVICE := "res://assets/characters/novice_male/manifest.json"
const LEGACY := "res://assets/characters/novice_male/_source/Eternal_Realm_Novice_SE_Animation_Pack/manifest.json"


func test_novice_manifest_loads() -> void:
	var m := CharacterManifest.load_from_file(NOVICE)
	check(m.is_valid(), "manifest valid: %s" % str(m.errors))
	eq(m.character_id(), "novice_male")
	eq(m.frame_size(), Vector2i(512, 512), "frame size")
	eq(m.frame_count("idle", "SE"), 6, "idle SE frames")
	eq(m.frame_count("walk", "SE"), 28, "walk SE frames (Walk V14)")
	check(m.loops("idle") and m.loops("walk"), "idle/walk loop")
	# 2026-12-12: 7-direction draft pack (idle/run/attack/hit) -> 8 directions; death SE only.
	# 2026-12-13: Walk V14 (owner approved) replaces every walk direction, SE included.
	for a in ["idle", "walk", "run", "attack_normal", "hit"]:
		eq(m.directions_for(a).size(), 8, a + " delivered in 8 directions")
	eq(m.directions_for("death"), ["SE"] as Array[String], "death: SE only (7 directions missing)")
	for d in Direction8.ALL:
		eq(m.frame_count("walk", d), 28, "walk %s: 28 frames (V14)" % d)
		eq(m.sheet_path("walk", d), "res://NoviceWalkV14/sheets/walk_%s.png" % d, "walk %s uses the V14 sheet" % d)
		check(FileAccess.file_exists(m.sheet_path("walk", d)), "V14 sheet exists " + d)
	for a in m.animations():
		for d in m.directions_for(a):
			for p in m.frame_paths(a, d):
				check(FileAccess.file_exists(p), "frame file exists " + p)


func test_frames_load_as_512_textures() -> void:
	# Masters are 512x512; the game loads trimmed 384 px runtime copies
	# (tools/assets/trim_runtime_frames.py) rebuilt to their full canvas.
	var m := CharacterManifest.load_from_file(NOVICE)
	for a in m.animations():
		for d in m.directions_for(a):
			for p in m.frame_paths(a, d):
				var t := FrameLoader.load_texture(p)
				check(t != null, "texture loads " + p)
				eq(FrameLoader.source_size(p), Vector2i(512, 512), "master size " + p.get_file())
				if t:
					eq(Vector2i(t.get_size()), Vector2i(384, 384), "runtime canvas " + p.get_file())


func test_alpha_quality_detected() -> void:
	var m := CharacterManifest.load_from_file(NOVICE)
	# Known asset issue: idle frames came from an indexed GIF (1-bit alpha).
	eq(FrameLoader.alpha_mode(m.frame_paths("idle", "SE")[0]), Image.ALPHA_BIT, "idle is 1-bit alpha")
	eq(FrameLoader.alpha_mode(m.sheet_path("walk", "SE")), Image.ALPHA_BLEND, "walk (V14 sheet) has 8-bit alpha")


func test_legacy_pack_manifest_converts() -> void:
	# The owner's original pack (git-tracked, ignored by the Godot importer).
	var m := CharacterManifest.load_from_file(ProjectSettings.globalize_path(LEGACY))
	check(m.is_valid(), "legacy valid: %s" % str(m.errors))
	check(m.converted_from_legacy, "flagged as converted")
	eq(m.frame_count("idle", "SE"), 6, "legacy idle")
	eq(m.frame_count("walk", "SE"), 8, "legacy walk")
	near(m.fps("walk"), 1000.0 / 110.0, 0.01, "legacy walk fps")
	eq(m.pivot("idle", "SE"), Vector2(256, 490), "legacy pivot")
	var t := FrameLoader.load_texture(m.frame_paths("walk", "SE")[0])
	check(t != null, "legacy frame loads from filesystem")


func test_sheet_slicing() -> void:
	var tex := FrameLoader.slice_sheet("res://assets/characters/novice_male/sprites/novice_male_walk_se_sheet.png", 4, 2)
	eq(tex.size(), 8, "8 cells")
	eq(Vector2i(tex[0].get_size()), Vector2i(512, 512), "cell size")


func test_bad_manifest_reports_errors() -> void:
	var m := CharacterManifest.from_dict({"schema_version": 1, "character_id": "x", "frame_width": 0, "frame_height": 64,
		"animations": {"idle": {"fps": 0, "directions": {"Q": {"frames": []}}}}}, "res://")
	check(not m.is_valid(), "invalid manifest detected")
	check(m.errors.size() >= 3, "size, fps and direction errors: %s" % str(m.errors))
