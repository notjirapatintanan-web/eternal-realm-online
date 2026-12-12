extends TestCase
## LocalSave: newest readable copy wins (file, .tmp backup, browser mirror).


func _doc(gold: int) -> Dictionary:
	return {"format": LocalSave.FORMAT, "character": {"gold": gold}}


func _setup() -> void:
	LocalSave.dir = "user://test_local_save"
	LocalSave.use_memory_mirror = true
	LocalSave.delete()


func _teardown() -> void:
	LocalSave.delete()
	LocalSave.use_memory_mirror = false


func test_round_trip_and_delete() -> void:
	_setup()
	check(not LocalSave.exists(), "no save at start")
	eq(LocalSave.save(_doc(5)), OK, "save ok")
	check(LocalSave.exists(), "exists after save")
	eq(int(LocalSave.load_data().character.gold), 5, "loads what was saved")
	LocalSave.delete()
	check(not LocalSave.exists(), "delete removes files and mirror")
	check(LocalSave.load_data().is_empty(), "nothing to load after delete")
	_teardown()


func test_newer_mirror_beats_stale_file() -> void:
	# Simulates the browser case: the file write had not reached IndexedDB
	# when the page reloaded, but the synchronous mirror had the newer save.
	_setup()
	LocalSave.save(_doc(1))
	var stale := FileAccess.get_file_as_string(LocalSave.path_for(1))
	LocalSave.save(_doc(9))
	for p in [LocalSave.path_for(1), LocalSave.path_for(1) + ".tmp"]:
		var f := FileAccess.open(p, FileAccess.WRITE)
		f.store_string(stale)
		f.close()
	eq(int(LocalSave.load_data().character.gold), 9, "newest copy (mirror) is loaded")
	_teardown()


func test_corrupt_main_falls_back() -> void:
	_setup()
	LocalSave.use_memory_mirror = false
	LocalSave.save(_doc(3))
	var f := FileAccess.open(LocalSave.path_for(1), FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	eq(int(LocalSave.load_data().character.gold), 3, ".tmp backup used when main is corrupt")
	_teardown()
