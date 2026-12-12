extends TestCase
## Preview Studio logic that the UI buttons call (import + validation).


func _studio() -> Node:
	var s = load("res://tools/character_preview_studio/preview_studio.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(s)
	return s


func test_validation_matrix() -> void:
	var s = _studio()
	var r: Dictionary = s.validate(s.manifest)
	eq(r.delivered, 6, "idle, walk, run, attack_normal, hit, death SE delivered")
	eq(r.frames, 46, "46 frames (6+8+8+10+4+10)")
	for k in ["idle/SE", "walk/SE", "run/SE", "attack_normal/SE", "hit/SE", "death/SE"]:
		eq(r.cells[k].state, "ok", k)
	eq(r.cells["run/N"].state, "missing")
	eq(r.cells["walk/N"].state, "missing")
	check(r.errors.is_empty(), "no errors: %s" % str(r.errors))
	check(str(r.warnings).contains("1-bit alpha"), "1-bit alpha warning surfaced")
	s.free()


func test_import_sheet_and_manifest() -> void:
	var s = _studio()
	s.ui.sheet_anim.text = "walk_sheet_test"
	s.ui.sheet_cols.value = 4
	s.ui.sheet_rows.value = 2
	s.import_sheet(ProjectSettings.globalize_path("res://assets/characters/novice_male/sprites/novice_male_walk_se_sheet.png"))
	eq(s.renderer.current_key(), "walk_sheet_test_SE", "imported anim shown")
	eq(s.renderer.frame_count(), 8, "8 frames sliced")
	var before: int = s.manifests.size()
	s.import_manifest(ProjectSettings.globalize_path("res://assets/characters/novice_male/_source/Eternal_Realm_Novice_SE_Animation_Pack/manifest.json"))
	eq(s.manifests.size(), before + 1, "legacy manifest added")
	check(s.manifest.converted_from_legacy, "selected and converted")
	eq(s.renderer.frame_count(), 6 if s.current_state == "idle" else 8, "frames present after import")
	s.free()
