class_name JsonUtil
extends RefCounted
## Small helpers for reading JSON data files from res:// or the OS filesystem.


static func to_fs_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


static func read_dict(path: String, errors: Array = []) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		f = FileAccess.open(to_fs_path(path), FileAccess.READ)
	if f == null:
		errors.append("Cannot open %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return {}
	var text := f.get_as_text()
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		errors.append("JSON parse error in %s line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}
	if typeof(json.data) != TYPE_DICTIONARY:
		errors.append("%s: top level must be an object" % path)
		return {}
	return json.data
