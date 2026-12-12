class_name LocalSave
extends RefCounted
## Local prototype persistence (user:// = IndexedDB in browsers). Replaced by the
## server + Supabase in Phase 03; the data format is the same WorldSim.to_save().
##
## Crash safety without rename (renames are not reliably synced to IndexedDB):
## the full document is written to <slot>.tmp first, then to <slot>.json. If the
## main file is unreadable on load, the .tmp copy is used.
##
## Browser write-behind: Godot copies user:// into IndexedDB asynchronously, so a
## page reload or tab close a fraction of a second after a save lost that save
## (reproduced in Chromium with a 100 ms reload). In the browser every save is
## therefore ALSO written to localStorage, which is synchronous. On load the
## newest readable copy (by saved_at) wins.

## Tests and captures point this elsewhere so they never touch a player save.
static var dir := "user://saves"
const FORMAT := "eternal_realm_character"
const MIRROR_PREFIX := "eternal_realm:"
## Outside the browser there is no localStorage; tests set this to true to use an
## in-memory stand-in so the newest-copy logic can be checked headless.
static var use_memory_mirror := false
static var _memory_mirror := {}


static func path_for(slot: int) -> String:
	return "%s/character_%d.json" % [dir, slot]


static func exists(slot: int = 1) -> bool:
	return FileAccess.file_exists(path_for(slot)) or FileAccess.file_exists(path_for(slot) + ".tmp") \
			or _mirror_get(path_for(slot)) != ""


static func save(data: Dictionary, slot: int = 1) -> Error:
	DirAccess.make_dir_recursive_absolute(dir)
	var doc := data.duplicate(true)
	doc["saved_at"] = Time.get_unix_time_from_system()
	var text := JSON.stringify(doc, "", false)
	_mirror_set(path_for(slot), text)
	var err := _write(path_for(slot) + ".tmp", text)
	if err != OK:
		return err
	return _write(path_for(slot), text)


static func _write(path: String, text: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.close()
	return OK


## Returns {} if there is no usable save. Picks the newest readable copy.
static func load_data(slot: int = 1) -> Dictionary:
	var best := {}
	for p in [path_for(slot), path_for(slot) + ".tmp"]:
		if not FileAccess.file_exists(p):
			continue
		var d := JsonUtil.read_dict(p)
		if _usable(d):
			best = _newer(best, d)
		else:
			push_warning("LocalSave: %s is unreadable, trying backup" % p)
	var m := _mirror_get(path_for(slot))
	if m != "":
		var parsed: Variant = JSON.parse_string(m)
		if parsed is Dictionary and _usable(parsed):
			best = _newer(best, parsed)
	return best


static func delete(slot: int = 1) -> void:
	for p in [path_for(slot), path_for(slot) + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	_mirror_remove(path_for(slot))


static func _usable(d: Dictionary) -> bool:
	return str(d.get("format", "")) == FORMAT and d.get("character", null) is Dictionary


static func _newer(a: Dictionary, b: Dictionary) -> Dictionary:
	if a.is_empty():
		return b
	return b if float(b.get("saved_at", 0.0)) > float(a.get("saved_at", 0.0)) else a


static func _storage() -> JavaScriptObject:
	if OS.has_feature("web"):
		return JavaScriptBridge.get_interface("localStorage")
	return null


static func _mirror_set(key: String, text: String) -> void:
	var ls := _storage()
	if ls != null:
		ls.setItem(MIRROR_PREFIX + key, text)
	elif use_memory_mirror:
		_memory_mirror[key] = text


static func _mirror_get(key: String) -> String:
	var ls := _storage()
	if ls != null:
		var v: Variant = ls.getItem(MIRROR_PREFIX + key)
		return str(v) if v is String else ""
	if use_memory_mirror:
		return str(_memory_mirror.get(key, ""))
	return ""


static func _mirror_remove(key: String) -> void:
	var ls := _storage()
	if ls != null:
		ls.removeItem(MIRROR_PREFIX + key)
	_memory_mirror.erase(key)
