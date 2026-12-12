class_name GmMonsterEditorModel
extends RefCounted
## Data side of the GM Studio Monster Editor (no UI, unit-tested).
## Edits data/content/monsters.json and drop_tables.json as JSON documents,
## validates a draft with the real ContentDB rules before saving, writes both
## files and appends one audit record per changed value (who, when, old, new).

const FIELDS := {
	# key: [path, type, min, max]
	"level": [["level"], "int", 1, 999],
	"max_hp": [["stats", "max_hp"], "int", 1, 10000000],
	"atk": [["stats", "atk"], "int", 0, 100000],
	"def": [["stats", "def"], "int", 0, 100000],
	"exp": [["exp"], "int", 0, 100000000],
	"job_exp": [["job_exp"], "int", 0, 100000000],
	"gold_min": [["gold", 0], "int", 0, 10000000],
	"gold_max": [["gold", 1], "int", 0, 10000000],
	"respawn_time": [["respawn_time"], "float", 0.5, 86400.0],
	"aggro_range": [["aggro_range"], "float", 0.0, 50.0],
	"chase_range": [["chase_range"], "float", 0.5, 100.0],
	"move_speed": [["move_speed"], "float", 0.0, 20.0],
}

var content_dir := ContentDB.DEFAULT_DIR
var audit_path := "res://data/gm_audit_log.jsonl"
var monsters_doc: Dictionary = {}
var drops_doc: Dictionary = {}
var _orig_monsters := ""
var _orig_drops := ""
var last_errors: Array = []


func load_docs() -> bool:
	last_errors.clear()
	monsters_doc = JsonUtil.read_dict(content_dir.path_join("monsters.json"), last_errors)
	drops_doc = JsonUtil.read_dict(content_dir.path_join("drop_tables.json"), last_errors)
	_orig_monsters = JSON.stringify(monsters_doc)
	_orig_drops = JSON.stringify(drops_doc)
	return last_errors.is_empty()


func monster_ids() -> Array[String]:
	var out: Array[String] = []
	for m in monsters_doc.get("monsters", []):
		out.append(str(m.get("id", "")))
	return out


func monster(id: String) -> Dictionary:
	for m in monsters_doc.get("monsters", []):
		if str(m.get("id", "")) == id:
			return m
	return {}


func drop_table(id: String) -> Dictionary:
	for t in drops_doc.get("drop_tables", []):
		if str(t.get("id", "")) == id:
			return t
	return {}


## Monsters that share a drop table (editing its rates changes all of them).
func drop_table_users(table_id: String) -> Array[String]:
	var out: Array[String] = []
	for m in monsters_doc.get("monsters", []):
		if str(m.get("drop_table", "")) == table_id:
			out.append(str(m.get("id", "")))
	return out


func get_field(id: String, key: String) -> Variant:
	var spec: Array = FIELDS[key]
	var node: Variant = monster(id)
	for k in spec[0]:
		if node is Dictionary:
			node = (node as Dictionary).get(k, null)
		elif node is Array and int(k) < (node as Array).size():
			node = (node as Array)[int(k)]
		else:
			return null
	return node


## Sets a field on the draft (clamped to the field's range). Returns the stored value.
func set_field(id: String, key: String, value: float) -> Variant:
	var spec: Array = FIELDS[key]
	var v: Variant
	if spec[1] == "int":
		v = clampi(roundi(value), int(spec[2]), int(spec[3]))
	else:
		v = clampf(value, float(spec[2]), float(spec[3]))
	var path: Array = spec[0]
	var node: Variant = monster(id)
	for i in path.size() - 1:
		var k: Variant = path[i]
		if (node as Dictionary).get(k, null) == null:
			if path[i + 1] is int:
				(node as Dictionary)[k] = [0, 0]
			else:
				(node as Dictionary)[k] = {}
		node = (node as Dictionary)[k]
	var last: Variant = path[path.size() - 1]
	if node is Array:
		(node as Array)[int(last)] = v
	else:
		(node as Dictionary)[last] = v
	return v


func get_ai(id: String) -> String:
	return str(monster(id).get("ai", "passive"))


func set_ai(id: String, ai: String) -> void:
	if ContentDB.AI_TYPES.has(ai):
		monster(id)["ai"] = ai


## Drop rates of the monster's table: [{label, path:[...], value}] chances 0..1.
func drop_rates(id: String) -> Array:
	var out: Array = []
	var t := drop_table(str(monster(id).get("drop_table", "")))
	var items: Array = t.get("items", [])
	for i in items.size():
		out.append({"label": str(items[i].get("item", "?")), "kind": "item", "index": i, "value": float(items[i].get("chance", 0.0))})
	if t.has("equipment"):
		out.append({"label": "equipment (any)", "kind": "equipment", "index": -1, "value": float(t.equipment.get("chance", 0.0))})
	return out


func set_drop_rate(id: String, kind: String, index: int, chance: float) -> float:
	var t := drop_table(str(monster(id).get("drop_table", "")))
	var c := clampf(chance, 0.0, 1.0)
	if kind == "equipment":
		t.equipment["chance"] = c
	else:
		(t.items[index] as Dictionary)["chance"] = c
	return c


func is_dirty() -> bool:
	return JSON.stringify(monsters_doc) != _orig_monsters or JSON.stringify(drops_doc) != _orig_drops


## Validates the draft with the real ContentDB rules on a temporary copy of the
## whole content folder. Returns the error list (empty = OK).
func validate_draft() -> Array:
	var tmp := "user://gm_validate"
	_copy_dir(content_dir, tmp)
	_write_json(tmp.path_join("monsters.json"), monsters_doc)
	_write_json(tmp.path_join("drop_tables.json"), drops_doc)
	var db := ContentDB.load_dir(tmp)
	last_errors = db.errors.duplicate()
	return last_errors


## Publishes the draft (validate -> write -> audit). Returns errors (empty = saved).
func save(editor_name: String) -> Array:
	var errs := validate_draft()
	if not errs.is_empty():
		return errs
	var before_m: Dictionary = JSON.parse_string(_orig_monsters)
	var before_d: Dictionary = JSON.parse_string(_orig_drops)
	var changes := _diff("monsters.json", before_m, monsters_doc, "") + _diff("drop_tables.json", before_d, drops_doc, "")
	if not _write_json(content_dir.path_join("monsters.json"), monsters_doc) or not _write_json(content_dir.path_join("drop_tables.json"), drops_doc):
		return ["cannot write %s (read-only build?)" % content_dir]
	var f := FileAccess.open(audit_path, FileAccess.READ_WRITE if FileAccess.file_exists(audit_path) else FileAccess.WRITE)
	if f != null:
		f.seek_end()
		var when := Time.get_datetime_string_from_system(true) + "Z"
		for c: Dictionary in changes:
			c["time"] = when
			c["editor"] = editor_name
			f.store_line(JSON.stringify(c))
		f.close()
	_orig_monsters = JSON.stringify(monsters_doc)
	_orig_drops = JSON.stringify(drops_doc)
	return []


## Drops the draft and reloads the files.
func revert() -> void:
	load_docs()


func _diff(file: String, a: Variant, b: Variant, path: String) -> Array:
	var out: Array = []
	if a is Dictionary and b is Dictionary:
		for k in (b as Dictionary).keys():
			out += _diff(file, (a as Dictionary).get(k, null), (b as Dictionary)[k], path + "/" + str(k))
	elif a is Array and b is Array and (a as Array).size() == (b as Array).size():
		for i in (b as Array).size():
			var key := str(i)
			var bi: Variant = (b as Array)[i]
			if bi is Dictionary and (bi as Dictionary).has("id"):
				key = str(bi["id"])
			elif bi is Dictionary and (bi as Dictionary).has("item"):
				key = str(bi["item"])
			out += _diff(file, (a as Array)[i], bi, path + "/" + key)
	elif JSON.stringify(a) != JSON.stringify(b):
		out.append({"file": file, "path": path, "old": a, "new": b})
	return out


static func _write_json(path: String, doc: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(doc, "  ", false) + "\n")
	f.close()
	return true


static func _copy_dir(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	for f in DirAccess.get_files_at(src):
		if f.ends_with(".json"):
			DirAccess.copy_absolute(src.path_join(f), dst.path_join(f))
	for d in DirAccess.get_directories_at(src):
		_copy_dir(src.path_join(d), dst.path_join(d))
