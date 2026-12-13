extends TestCase
## Preview Studio logic that the UI buttons call (import + validation).


func _studio() -> Node:
	var s = load("res://tools/character_preview_studio/preview_studio.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(s)
	return s


func test_validation_matrix() -> void:
	var s = _studio()
	var r: Dictionary = s.validate(s.manifest)
	# SE sets + 7-direction draft pack (idle/run/attack/hit) + Walk V14 (8 x 28, approved); death SE only.
	eq(r.delivered, 41, "5 animations x 8 directions + death SE")
	eq(r.frames, 437, "437 frames (idle 48, walk 224, run 50, attack 73, hit 32, death 10)")
	for d in Direction8.ALL:
		eq(r.cells["walk/" + d].n, 28, "walk %s: 28 of 28 frames" % d)
	for k in ["idle/SE", "walk/SE", "run/SE", "attack_normal/SE", "hit/SE", "death/SE", "walk/N", "idle/W", "hit/NE"]:
		eq(r.cells[k].state, "ok", k)
	eq(r.cells["run/N"].state, "count", "run N: 6 of 8 target frames (draft)")
	eq(r.cells["attack_normal/W"].state, "count", "attack W: 9 of 10 target frames (draft)")
	check(r.cells["idle/N"].draft and not r.cells["idle/SE"].draft and not r.cells["walk/N"].draft, "draft flag per cell (walk V14 approved)")
	eq(r.cells["death/N"].state, "missing")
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
