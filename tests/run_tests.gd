extends Node
## Headless test runner:
##   godot --headless --path . res://tests/run_tests.tscn
##   ER_TEST_FILTER=content godot ... (only files whose name contains it)
## Runs every test_* method of every tests/unit/test_*.gd. Exit code 1 on failure.

const DIR := "res://tests/unit"


func _ready() -> void:
	await get_tree().process_frame
	var total := 0
	var failed := 0
	var checks := 0
	var files := DirAccess.get_files_at(DIR)
	files.sort()
	# Optional: ER_TEST_FILTER=content runs only files whose name contains "content".
	var filter := OS.get_environment("ER_TEST_FILTER")
	for f in files:
		if not (f.begins_with("test_") and f.ends_with(".gd")):
			continue
		if filter != "" and not f.contains(filter):
			continue
		var script: GDScript = load(DIR.path_join(f))
		for m in script.get_script_method_list():
			var method_name: String = m.name
			if not method_name.begins_with("test_"):
				continue
			var inst: TestCase = script.new()
			inst.set_meta("tree", get_tree())
			# await works for both plain and coroutine (frame-waiting) tests.
			await inst.call(method_name)
			total += 1
			checks += inst.checks
			if inst.failures.is_empty():
				print("  PASS  %s::%s (%d checks)" % [f, method_name, inst.checks])
			else:
				failed += 1
				print("  FAIL  %s::%s" % [f, method_name])
				for msg in inst.failures:
					print("        - " + msg)
	print("\n%d tests, %d checks, %d failed" % [total, checks, failed])
	get_tree().quit(1 if failed > 0 else 0)
