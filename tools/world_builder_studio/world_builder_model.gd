class_name WorldBuilderModel
extends RefCounted
## Data side of the World Builder Studio (Greenwood spec 06 §17). No UI, unit-tested.
##
## Edits one runtime map document (data/content/maps/<id>.json, the same file the
## game loads) as a JSON draft:
##   ground tiles, collision, objects (place/move/scale/flip/duplicate/delete),
##   NPC placements, monster spawns, portals, spawn points, zones (safe/PvP),
##   standalone lights, map resize/duplicate/new.
## Every edit is undoable (snapshot stack). Drafts are saved under
## maps/_world_builder/<id>/draft.json and never touch the live map until
## publish(): validate (MapDef + ContentDB rules + reachability) -> archive the
## live file in history/ -> write -> audit log. rollback() republishes an
## archived version (itself archived first, so nothing is ever lost).
## Owner tool only: gated by GmAccess and excluded from the Web export.

const UNDO_CAP := 50
const MIN_SIZE := 8
const MAX_SIZE := 256
const SCALE_MIN := 0.2
const SCALE_MAX := 8.0
const ASSET_MANIFEST := "res://assets/environments/greenwood_village/metadata/ASSET_MANIFEST.json"
## Runtime object kind per manifest category (matches build_greenwood.py output).
const KIND_BY_CATEGORY := {
	"buildings": "building", "structures": "landmark", "furniture": "decoration", "vegetation": "vegetation",
	"market": "market", "lighting": "decoration", "decorations": "decor", "rocks": "decoration", "derived": "decor",
}
const ROTATE_DISABLED_REASON := "Rotation is disabled: the hand-painted isometric art has one fixed view per asset (no rotated drawings exist)."
## Marker lists the builder edits: kind -> map key.
const MARKER_KEYS := {"npc": "npcs", "spawn": "monster_spawns", "portal": "portals", "zone": "zones", "light": "lights"}

var maps_dir := "res://data/content/maps"
var content_dir := ContentDB.DEFAULT_DIR
var wb_dir := "res://maps/_world_builder"
var audit_path := "res://data/gm_audit_log.jsonl"

var doc: Dictionary = {}
var map_id := ""
var last_errors: Array = []
var last_warnings: Array = []
var manifest: Dictionary = {}
var _published := ""          ## JSON of the live file when opened / last published
var _undo: Array[String] = []
var _redo: Array[String] = []
var _in_stroke := false
var _stroke_pushed := false
var _stroke_base := ""


func _init() -> void:
	manifest = JsonUtil.read_dict(ASSET_MANIFEST, [])


# ------------------------------------------------------------------ files

func list_maps() -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(maps_dir):
		if f.ends_with(".json"):
			out.append(f.get_basename())
	out.sort()
	return out


func map_path(id: String) -> String:
	return maps_dir.path_join(id + ".json")


func draft_path(id: String) -> String:
	return wb_dir.path_join(id).path_join("draft.json")


func history_dir(id: String) -> String:
	return wb_dir.path_join(id).path_join("history")


func has_draft(id: String) -> bool:
	return FileAccess.file_exists(draft_path(id))


## Opens the live map (or its saved draft when use_draft and one exists).
func open_map(id: String, use_draft: bool = false) -> bool:
	last_errors.clear()
	if not FileAccess.file_exists(map_path(id)):
		last_errors.append("map '%s' not found in %s" % [id, maps_dir])
		return false
	var live := JsonUtil.read_dict(map_path(id), last_errors)
	if not last_errors.is_empty():
		return false
	doc = live
	map_id = id
	_ensure_lists()
	_published = JSON.stringify(doc)
	if use_draft and has_draft(id):
		var d := JsonUtil.read_dict(draft_path(id), last_errors)
		if not last_errors.is_empty():
			return false
		doc = d
		_ensure_lists()
	_undo.clear()
	_redo.clear()
	return true


## New empty map that reuses a template map's ground atlas (the art stays the
## owner's tile sheet). Not written to disk until save_draft/publish.
func new_map(id: String, w: int, h: int, template_id: String = "map_greenwood_village") -> bool:
	last_errors.clear()
	if not _valid_id(id):
		last_errors.append("map id must look like map_<name> (lowercase letters, digits, _)")
		return false
	if FileAccess.file_exists(map_path(id)):
		last_errors.append("map '%s' already exists" % id)
		return false
	w = clampi(w, MIN_SIZE, MAX_SIZE)
	h = clampi(h, MIN_SIZE, MAX_SIZE)
	var tpl := JsonUtil.read_dict(map_path(template_id), last_errors)
	if not last_errors.is_empty():
		return false
	var gl: Dictionary = tpl.get("ground_layer", {})
	var base := maxi(0, _first_tile_of(gl, "grass"))
	doc = {
		"schema_version": tpl.get("schema_version", 1), "id": id, "revision": 1,
		"generated_by": "world_builder_studio", "edited_by_world_builder": true,
		"name": {"en": id, "th": id}, "notes": "Created in World Builder Studio.",
		"size": [w, h], "level_range": [1, 10], "safe_zone": false, "zones": [], "pvp": false,
		"ground": tpl.get("ground", {}), "music": "", "lighting": tpl.get("lighting", "day"), "weather": "clear",
		"spawns": {"default": [w / 2.0 + 0.5, h / 2.0 + 0.5]},
		"objects": [], "blocked": [], "portals": [], "portal_markers": [], "npcs": [], "monster_spawns": [], "lights": [],
		"effect_types": tpl.get("effect_types", {}), "ambient": tpl.get("ambient", {}),
	}
	if not gl.is_empty():
		var cells: Array = []
		for y in h:
			var row: Array = []
			row.resize(w)
			row.fill(base)
			cells.append(row)
		doc["ground_layer"] = {"atlas": gl.get("atlas", ""), "tiles": (gl.get("tiles", []) as Array).duplicate(true), "cells": cells}
	doc["terrain_rows"] = _rows(w, h, "g")
	doc["collision_rows"] = _rows(w, h, ".")
	map_id = id
	_published = ""
	_undo.clear()
	_redo.clear()
	return true


## Copies the open map under a new id (draft only until published).
func duplicate_map(new_id: String) -> bool:
	last_errors.clear()
	if not _valid_id(new_id) or FileAccess.file_exists(map_path(new_id)):
		last_errors.append("new id invalid or already used: %s" % new_id)
		return false
	doc = doc.duplicate(true)
	doc["id"] = new_id
	doc["revision"] = 1
	doc["edited_by_world_builder"] = true
	doc["name"] = {"en": new_id, "th": new_id}
	map_id = new_id
	_published = ""
	_undo.clear()
	_redo.clear()
	return true


func save_draft() -> bool:
	DirAccess.make_dir_recursive_absolute(draft_path(map_id).get_base_dir())
	return _write_json(draft_path(map_id), doc)


func discard_draft() -> void:
	if has_draft(map_id):
		DirAccess.remove_absolute(draft_path(map_id))


func export_json(path: String) -> bool:
	return _write_json(path, doc)


## Imports a map JSON file as the current draft (undoable). The id must match
## the open map unless allow_rename.
func import_json(path: String, allow_rename: bool = false) -> bool:
	last_errors.clear()
	var d := JsonUtil.read_dict(path, last_errors)
	if not last_errors.is_empty():
		return false
	if str(d.get("id", "")) != map_id and not allow_rename:
		last_errors.append("imported map id '%s' differs from open map '%s'" % [d.get("id", ""), map_id])
		return false
	_begin()
	doc = d
	doc["id"] = map_id
	_ensure_lists()
	return true


func is_dirty() -> bool:
	return JSON.stringify(doc) != _published


func size() -> Vector2i:
	var s: Array = doc.get("size", [0, 0])
	return Vector2i(int(s[0]), int(s[1]))


# ------------------------------------------------------------------ undo

## A drag (paint stroke) is one undo step: begin_stroke() .. end_stroke().
func begin_stroke() -> void:
	_stroke_base = JSON.stringify(doc)
	_in_stroke = true


func end_stroke() -> void:
	_in_stroke = false
	if not _stroke_pushed:
		return
	_stroke_pushed = false
	if JSON.stringify(doc) == _stroke_base:
		_undo.pop_back()


func _begin() -> void:
	if _in_stroke:
		if _stroke_pushed:
			return
		_stroke_pushed = true
	_undo.append(JSON.stringify(doc))
	if _undo.size() > UNDO_CAP:
		_undo.pop_front()
	_redo.clear()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> bool:
	if _undo.is_empty():
		return false
	_redo.append(JSON.stringify(doc))
	doc = JSON.parse_string(_undo.pop_back())
	return true


func redo() -> bool:
	if _redo.is_empty():
		return false
	_undo.append(JSON.stringify(doc))
	doc = JSON.parse_string(_redo.pop_back())
	return true


# ------------------------------------------------------------------ ground / collision

func tile_count() -> int:
	return (doc.get("ground_layer", {}).get("tiles", []) as Array).size()


func tile_id(index: int) -> String:
	var tiles: Array = doc.get("ground_layer", {}).get("tiles", [])
	return str(tiles[index].get("id", "")) if index >= 0 and index < tiles.size() else ""


## Tile ids (index order), optionally filtered by text.
func tile_library(query: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tiles: Array = doc.get("ground_layer", {}).get("tiles", [])
	for i in tiles.size():
		var id := str(tiles[i].get("id", ""))
		if query.is_empty() or id.contains(query.to_lower()):
			out.append({"index": i, "id": id})
	return out


func tile_at(c: Vector2i) -> int:
	var cells: Array = doc.get("ground_layer", {}).get("cells", [])
	if c.y < 0 or c.y >= cells.size() or c.x < 0 or c.x >= (cells[c.y] as Array).size():
		return -1
	return int(cells[c.y][c.x])


## Paints tile `index` (-1 erases) on every cell of rect. Returns cells changed.
func paint_tiles(rect: Rect2i, index: int) -> int:
	if not doc.has("ground_layer"):
		last_errors = ["map has no ground_layer to paint"]
		return 0
	if index < -1 or index >= tile_count():
		last_errors = ["tile index %d out of range" % index]
		return 0
	var r := rect.intersection(Rect2i(Vector2i.ZERO, size()))
	var cells: Array = doc.ground_layer.cells
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if int(cells[y][x]) != index:
				n += 1
	if n == 0:
		return 0
	_begin()
	cells = doc.ground_layer.cells
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			cells[y][x] = index
	return n


func is_cell_blocked(c: Vector2i) -> bool:
	var rows: Array = doc.get("collision_rows", [])
	return c.y >= 0 and c.y < rows.size() and c.x >= 0 and c.x < str(rows[c.y]).length() and str(rows[c.y])[c.x] == "#"


## Paints authored collision ('#' blocked / '.' free). Object footprints and
## NPC cells block on their own (MapDef) and are not changed here.
func paint_collision(rect: Rect2i, blocked: bool) -> int:
	var r := rect.intersection(Rect2i(Vector2i.ZERO, size()))
	var ch := "#" if blocked else "."
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if is_cell_blocked(Vector2i(x, y)) != blocked:
				n += 1
	if n == 0:
		return 0
	_begin()
	var rows: Array = doc.collision_rows
	for y in range(r.position.y, r.end.y):
		var row := str(rows[y])
		for x in range(r.position.x, r.end.x):
			row = row.substr(0, x) + ch + row.substr(x + 1)
		rows[y] = row
	return n


## Resizes (crop/extend at the bottom-right). Objects and markers that no longer
## fit are removed (reported). Bumps `revision`: saved positions are dropped.
func resize(w: int, h: int) -> Array[String]:
	var removed: Array[String] = []
	w = clampi(w, MIN_SIZE, MAX_SIZE)
	h = clampi(h, MIN_SIZE, MAX_SIZE)
	if Vector2i(w, h) == size():
		return removed
	_begin()
	var fill := 0
	if doc.has("ground_layer"):
		fill = maxi(0, _first_tile_of(doc.ground_layer, "grass"))
		doc.ground_layer.cells = _resize_grid(doc.ground_layer.cells, w, h, fill)
	if doc.has("water_layer") and doc.water_layer.get("cells", []) is Array:
		var kept: Array = []
		for c: Array in doc.water_layer.cells:
			if int(c[0]) < w and int(c[1]) < h:
				kept.append(c)
		doc.water_layer.cells = kept
	doc["terrain_rows"] = _resize_rows(doc.get("terrain_rows", []), w, h, "g")
	doc["collision_rows"] = _resize_rows(doc.get("collision_rows", []), w, h, ".")
	var bounds := Rect2(0, 0, w, h)
	var objs: Array = []
	for o: Dictionary in doc.objects:
		var fp := MapDef._rect(o.get("footprint", [0, 0, 0, 0]))
		if bounds.encloses(fp):
			objs.append(o)
		else:
			removed.append("object " + str(o.get("id", "")))
	doc.objects = objs
	for kind in MARKER_KEYS:
		var key: String = MARKER_KEYS[kind]
		var kept: Array = []
		for m: Dictionary in doc.get(key, []):
			if bounds.encloses(marker_rect(kind, m)):
				kept.append(m)
			else:
				removed.append("%s %s" % [kind, marker_label(kind, m)])
		doc[key] = kept
	var sp: Dictionary = doc.get("spawns", {})
	for k in sp.keys():
		var p := MapDef._v2(sp[k])
		if p.x >= w or p.y >= h:
			sp[k] = [minf(p.x, w - 0.5), minf(p.y, h - 0.5)]
			removed.append("spawn point %s moved inside" % k)
	doc["size"] = [w, h]
	doc["revision"] = int(doc.get("revision", 1)) + 1
	return removed


# ------------------------------------------------------------------ asset library / objects

## Searchable placeable art: manifest objects + decor (render layer objects or ground decor).
func asset_library(query: String = "", category: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var q := query.to_lower()
	for section in ["objects", "decor"]:
		for a: Dictionary in manifest.get(section, []):
			var layer := str(a.get("render_layer", "objects"))
			if section == "objects" and layer != "objects":
				continue
			var cat := str(a.get("category", ""))
			if not category.is_empty() and cat != category:
				continue
			var id := str(a.get("asset_id", ""))
			var nm := str(a.get("asset_name", id))
			if not q.is_empty() and not id.contains(q) and not nm.to_lower().contains(q) and not cat.contains(q):
				continue
			out.append({"asset_id": id, "name": nm, "category": cat, "section": section,
				"texture": "res://" + str(a.get("file_path", "")), "status": str(a.get("asset_status", ""))})
	return out


func asset(asset_id: String) -> Dictionary:
	for section in ["objects", "decor"]:
		for a: Dictionary in manifest.get(section, []):
			if str(a.get("asset_id", "")) == asset_id:
				var r := a.duplicate(true)
				r["section"] = section
				return r
	return {}


## Places an asset with its footprint's top-left (footprint assets) or its
## ground point (point assets) at `cell`. Returns the new object index or -1.
func add_object(asset_id: String, cell: Vector2i) -> int:
	var a := asset(asset_id)
	if a.is_empty():
		last_errors = ["unknown asset '%s'" % asset_id]
		return -1
	var fpd: Dictionary = a.get("footprint", {}) if a.get("footprint") is Dictionary else {}
	var fw := maxi(1, int(fpd.get("width", 1)))
	var fh := maxi(1, int(fpd.get("height", 1)))
	var point := fw == 1 and fh == 1
	var walkable := bool(a.get("walkable", str(a.section) == "decor"))
	var pv: Dictionary = a.get("pivot", {}) if a.get("pivot") is Dictionary else {}
	var cat := str(a.get("category", ""))
	var rec := {
		"id": _unique_object_id(asset_id), "kind": str(KIND_BY_CATEGORY.get(cat, "decoration")), "asset": asset_id,
		"texture": "res://" + str(a.get("file_path", "")), "size": [int(a.get("width", 1)), int(a.get("height", 1))],
		"pivot": [int(pv.get("x", 0)), int(pv.get("y", 0))], "scale": float(a.get("default_scale", 1.0)),
		"flip_h": false, "footprint": [cell.x, cell.y, fw, fh], "blocks": not walkable,
		"sort": "point" if point else "footprint", "occlude": bool(a.get("occlusion_enabled", not walkable)),
		"offset": [0, 0], "status": str(a.get("asset_status", "Prototype")), "placed_by": "world_builder",
	}
	if str(a.section) == "decor":
		rec["sort"] = "ground"
		rec["occlude"] = false
	if point:
		rec["at"] = [cell.x + 0.5, cell.y + 0.5]
	if not Rect2i(Vector2i.ZERO, size()).encloses(Rect2i(cell, Vector2i(fw, fh))):
		last_errors = ["footprint %dx%d at %s is outside the map" % [fw, fh, cell]]
		return -1
	_begin()
	(doc.objects as Array).append(rec)
	return (doc.objects as Array).size() - 1


func object_index(id: String) -> int:
	var objs: Array = doc.get("objects", [])
	for i in objs.size():
		if str(objs[i].get("id", "")) == id:
			return i
	return -1


## Topmost object whose footprint contains `cell` (last drawn wins), or -1.
func object_at(cell: Vector2i) -> int:
	var objs: Array = doc.get("objects", [])
	for i in range(objs.size() - 1, -1, -1):
		var fp := MapDef._rect(objs[i].get("footprint", [0, 0, 0, 0]))
		if fp.has_point(Vector2(cell) + Vector2(0.5, 0.5)):
			return i
	return -1


func move_object(i: int, cell: Vector2i) -> bool:
	var o := _obj(i)
	if o.is_empty():
		return false
	var fp: Array = o.footprint
	var delta := cell - Vector2i(int(fp[0]), int(fp[1]))
	if delta == Vector2i.ZERO:
		return false
	if not Rect2i(Vector2i.ZERO, size()).encloses(Rect2i(cell, Vector2i(int(fp[2]), int(fp[3])))):
		last_errors = ["object would leave the map"]
		return false
	_begin()
	o = _obj(i)
	o.footprint = [cell.x, cell.y, int(fp[2]), int(fp[3])]
	if o.has("at"):
		var at := MapDef._v2(o.at)
		o.at = [at.x + delta.x, at.y + delta.y]
	return true


func scale_object(i: int, factor: float) -> float:
	var o := _obj(i)
	if o.is_empty():
		return 0.0
	var s := clampf(float(o.get("scale", 1.0)) * factor, SCALE_MIN, SCALE_MAX)
	_begin()
	_obj(i)["scale"] = snappedf(s, 0.0001)
	return s


func flip_object(i: int) -> bool:
	if _obj(i).is_empty():
		return false
	_begin()
	var o := _obj(i)
	o["flip_h"] = not bool(o.get("flip_h", false))
	return true


## Rotation is not possible with single-view painted art; returns the reason.
func rotate_object(_i: int) -> String:
	return ROTATE_DISABLED_REASON


func delete_object(i: int) -> bool:
	if _obj(i).is_empty():
		return false
	_begin()
	(doc.objects as Array).remove_at(i)
	return true


func duplicate_object(i: int) -> int:
	var o := _obj(i)
	if o.is_empty():
		return -1
	var c := o.duplicate(true)
	c["id"] = _unique_object_id(str(o.get("asset", "obj")))
	var fp: Array = c.footprint
	var to := Vector2i(int(fp[0]) + 1, int(fp[1]) + 1)
	if not Rect2i(Vector2i.ZERO, size()).encloses(Rect2i(to, Vector2i(int(fp[2]), int(fp[3])))):
		to = Vector2i(int(fp[0]), int(fp[1]))
	c.footprint = [to.x, to.y, int(fp[2]), int(fp[3])]
	if c.has("at"):
		c.at = [to.x + float(c.at[0]) - float(fp[0]), to.y + float(c.at[1]) - float(fp[1])]
	_begin()
	(doc.objects as Array).append(c)
	return (doc.objects as Array).size() - 1


## Object draw/layer group used by the layer panel.
static func object_layer(o: Dictionary) -> String:
	var s := str(o.get("sort", ""))
	if s == "ground":
		return "ground_decor"
	return str(o.get("kind", "decoration"))


func object_layers() -> Array[String]:
	var out: Array[String] = []
	for o: Dictionary in doc.get("objects", []):
		var l := object_layer(o)
		if not out.has(l):
			out.append(l)
	out.sort()
	return out


# ------------------------------------------------------------------ markers

func markers(kind: String) -> Array:
	return doc.get(MARKER_KEYS.get(kind, ""), [])


func add_npc(npc_id: String, cell: Vector2i, facing: String = "SE") -> int:
	if not _in_map(cell):
		last_errors = ["cell outside the map"]
		return -1
	_begin()
	(doc.npcs as Array).append({"npc": npc_id, "pos": [cell.x + 0.5, cell.y + 0.5], "facing": facing})
	return (doc.npcs as Array).size() - 1


func add_monster_spawn(monster_id: String, area: Rect2i, count: int, respawn: float, territory: Rect2i = Rect2i()) -> int:
	area = area.intersection(Rect2i(Vector2i.ZERO, size()))
	if area.size.x <= 0 or area.size.y <= 0:
		last_errors = ["spawn area outside the map"]
		return -1
	if territory.size == Vector2i.ZERO:
		territory = area.grow(2).intersection(Rect2i(Vector2i.ZERO, size()))
	_begin()
	var id := _unique_marker_id("spawn", "spawn_" + monster_id.trim_prefix("mon_"))
	(doc.monster_spawns as Array).append({"id": id, "monster": monster_id, "count": clampi(count, 1, 50),
		"area": [area.position.x, area.position.y, area.size.x, area.size.y],
		"territory": [territory.position.x, territory.position.y, territory.size.x, territory.size.y],
		"respawn": maxf(0.5, respawn)})
	return (doc.monster_spawns as Array).size() - 1


func add_portal(rect: Rect2i, to_map: String, to_spawn: String, label_en: String = "", label_th: String = "") -> int:
	rect = rect.intersection(Rect2i(Vector2i.ZERO, size()))
	if rect.size.x <= 0 or rect.size.y <= 0:
		last_errors = ["portal outside the map"]
		return -1
	_begin()
	var id := _unique_marker_id("portal", "portal_to_" + to_map.trim_prefix("map_"))
	(doc.portals as Array).append({"id": id, "rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y],
		"to_map": to_map, "to_spawn": to_spawn,
		"label": {"en": label_en if not label_en.is_empty() else to_map, "th": label_th if not label_th.is_empty() else to_map}})
	return (doc.portals as Array).size() - 1


func add_zone(rect: Rect2i, safe: bool, pvp: bool, zone_id: String = "") -> int:
	rect = rect.intersection(Rect2i(Vector2i.ZERO, size()))
	if rect.size.x <= 0 or rect.size.y <= 0:
		last_errors = ["zone outside the map"]
		return -1
	_begin()
	var id := _unique_marker_id("zone", zone_id if not zone_id.is_empty() else ("safe_zone" if safe else "zone"))
	(doc.zones as Array).append({"id": id, "rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y], "safe": safe, "pvp": pvp})
	return (doc.zones as Array).size() - 1


## Standalone light (no prop needed). type = an effect type with layer "light".
func add_light(type: String, pos: Vector2, scale: float = 1.0) -> int:
	var td: Dictionary = doc.get("effect_types", {}).get(type, {})
	if str(td.get("layer", "")) != "light":
		last_errors = ["'%s' is not a light effect type of this map" % type]
		return -1
	if not _in_map(Vector2i(pos.floor())):
		last_errors = ["light outside the map"]
		return -1
	_begin()
	var id := _unique_marker_id("light", "light_" + type)
	(doc.lights as Array).append({"id": id, "type": type, "pos": [snappedf(pos.x, 0.25), snappedf(pos.y, 0.25)], "scale": clampf(scale, 0.25, 4.0)})
	return (doc.lights as Array).size() - 1


func light_types() -> Array[String]:
	var out: Array[String] = []
	var types: Dictionary = doc.get("effect_types", {})
	for k in types:
		if str(types[k].get("layer", "")) == "light":
			out.append(str(k))
	out.sort()
	return out


func set_spawn_point(spawn_name: String, pos: Vector2) -> bool:
	if not _in_map(Vector2i(pos.floor())):
		last_errors = ["spawn point outside the map"]
		return false
	_begin()
	(doc.spawns as Dictionary)[spawn_name] = [snappedf(pos.x, 0.5), snappedf(pos.y, 0.5)]
	return true


func remove_marker(kind: String, i: int) -> bool:
	var arr := markers(kind)
	if i < 0 or i >= arr.size():
		return false
	_begin()
	(doc[MARKER_KEYS[kind]] as Array).remove_at(i)
	return true


## Edits one field of a marker (count, respawn, facing, to_map, to_spawn, safe, pvp, scale, type, npc, monster).
const MARKER_FIELDS := {
	"npc": ["npc", "facing"], "spawn": ["monster", "count", "respawn"], "portal": ["to_map", "to_spawn"],
	"zone": ["safe", "pvp"], "light": ["type", "scale"],
}


func set_marker_field(kind: String, i: int, key: String, value: Variant) -> bool:
	var arr := markers(kind)
	if i < 0 or i >= arr.size() or not (MARKER_FIELDS.get(kind, []) as Array).has(key):
		last_errors = ["%s has no editable field '%s'" % [kind, key]]
		return false
	var v: Variant = value
	match key:
		"count":
			v = clampi(int(value), 1, 50)
		"respawn":
			v = maxf(0.5, float(value))
		"scale":
			v = clampf(float(value), 0.25, 4.0)
		"safe", "pvp":
			v = bool(value)
		"facing":
			v = str(value) if ["N", "NE", "E", "SE", "S", "SW", "W", "NW"].has(str(value)) else "SE"
		"type":
			if not light_types().has(str(value)):
				last_errors = ["unknown light type %s" % value]
				return false
		_:
			v = str(value)
	if JSON.stringify(arr[i].get(key)) == JSON.stringify(v):
		return false
	_begin()
	(doc[MARKER_KEYS[kind]][i] as Dictionary)[key] = v
	return true


## Moves a marker so its rect/point starts at `cell`.
func move_marker(kind: String, i: int, cell: Vector2i) -> bool:
	var arr := markers(kind)
	if i < 0 or i >= arr.size():
		return false
	var r := marker_rect(kind, arr[i])
	var to := Rect2(Vector2(cell), r.size)
	if not Rect2(Vector2.ZERO, Vector2(size())).encloses(to):
		last_errors = ["marker would leave the map"]
		return false
	_begin()
	var m: Dictionary = doc[MARKER_KEYS[kind]][i]
	var d := Vector2(cell) - r.position
	match kind:
		"npc":
			m.pos = [cell.x + 0.5, cell.y + 0.5]
		"light":
			m.pos = [float(m.pos[0]) + d.x, float(m.pos[1]) + d.y]
		"spawn":
			m.area = [cell.x, cell.y, int(r.size.x), int(r.size.y)]
			var t := MapDef._rect(m.get("territory", [0, 0, 0, 0]))
			m.territory = [int(t.position.x + d.x), int(t.position.y + d.y), int(t.size.x), int(t.size.y)]
		_:
			m.rect = [cell.x, cell.y, int(r.size.x), int(r.size.y)]
	return true


## Marker hit-test: [kind, index] of the topmost marker at cell, or [].
func marker_at(cell: Vector2i, kinds: Array = ["npc", "light", "portal", "spawn", "zone"]) -> Array:
	var p := Vector2(cell) + Vector2(0.5, 0.5)
	for kind: String in kinds:
		var arr := markers(kind)
		for i in range(arr.size() - 1, -1, -1):
			if marker_rect(kind, arr[i]).has_point(p):
				return [kind, i]
	return []


static func marker_rect(kind: String, m: Dictionary) -> Rect2:
	match kind:
		"npc":
			return Rect2(MapDef._v2(m.get("pos", [0, 0])).floor(), Vector2.ONE)
		"light":
			return Rect2(MapDef._v2(m.get("pos", [0, 0])).floor(), Vector2.ONE)
		"spawn":
			return MapDef._rect(m.get("area", [0, 0, 1, 1]))
		_:
			return MapDef._rect(m.get("rect", [0, 0, 1, 1]))


static func marker_label(kind: String, m: Dictionary) -> String:
	match kind:
		"npc":
			return str(m.get("npc", "?"))
		"spawn":
			return "%s x%d" % [m.get("monster", "?"), int(m.get("count", 0))]
		"portal":
			return "%s -> %s" % [m.get("id", "?"), m.get("to_map", "?")]
		"zone":
			return "%s%s%s" % [m.get("id", "?"), " SAFE" if bool(m.get("safe", false)) else "", " PVP" if bool(m.get("pvp", false)) else ""]
		_:
			return "%s %s" % [m.get("id", "?"), m.get("type", "")]


# ------------------------------------------------------------------ validation / publish

## Full check of the draft. Errors block publishing; warnings do not.
func validate() -> Array:
	last_errors = []
	last_warnings = []
	var sz := size()
	if sz.x < MIN_SIZE or sz.y < MIN_SIZE:
		last_errors.append("map size must be at least %dx%d" % [MIN_SIZE, MIN_SIZE])
		return last_errors
	# grids
	if doc.has("ground_layer"):
		var cells: Array = doc.ground_layer.get("cells", [])
		if cells.size() != sz.y:
			last_errors.append("ground cells: %d rows, map height %d" % [cells.size(), sz.y])
		var n := tile_count()
		for y in cells.size():
			if (cells[y] as Array).size() != sz.x:
				last_errors.append("ground row %d has %d cells (width %d)" % [y, (cells[y] as Array).size(), sz.x])
				break
			for v in cells[y]:
				if int(v) < -1 or int(v) >= n:
					last_errors.append("ground row %d uses tile index %d (atlas has %d)" % [y, int(v), n])
					break
	for key in ["collision_rows", "terrain_rows"]:
		var rows: Array = doc.get(key, [])
		if not rows.is_empty() and (rows.size() != sz.y or str(rows[0]).length() != sz.x):
			last_errors.append("%s is not %dx%d" % [key, sz.x, sz.y])
	# ids
	var seen := {}
	for o: Dictionary in doc.get("objects", []):
		var id := str(o.get("id", ""))
		if id.is_empty() or seen.has(id):
			last_errors.append("object id '%s' is empty or duplicated" % id)
		seen[id] = true
		if not ResourceLoader.exists(str(o.get("texture", ""))):
			last_errors.append("object %s: texture missing %s" % [id, o.get("texture", "")])
		var fp := MapDef._rect(o.get("footprint", [0, 0, 0, 0]))
		if not Rect2(Vector2.ZERO, Vector2(sz)).encloses(fp):
			last_errors.append("object %s footprint outside the map" % id)
	for kind in ["spawn", "portal", "zone", "light"]:
		var ids := {}
		for m: Dictionary in markers(kind):
			var id := str(m.get("id", ""))
			if id.is_empty() or ids.has(id):
				last_errors.append("%s id '%s' is empty or duplicated" % [kind, id])
			ids[id] = true
	for l: Dictionary in markers("light"):
		if not light_types().has(str(l.get("type", ""))):
			last_errors.append("light %s: unknown type %s" % [l.get("id", "?"), l.get("type", "")])
	# MapDef parse + ContentDB rules on a temp copy of the content folder
	var tmp := "user://world_builder_validate"
	_clear_dir(tmp)
	_copy_dir(content_dir, tmp)
	_write_json(tmp.path_join("maps").path_join(map_id + ".json"), doc)
	var db := ContentDB.load_dir(tmp)
	for e in db.errors:
		last_errors.append("content: " + str(e))
	if not last_errors.is_empty():
		return last_errors
	_check_reachability(MapDef.from_dict(doc))
	return last_errors


func _check_reachability(m: MapDef) -> void:
	var start := Vector2i(m.spawn_point("default").floor())
	if m.nav.is_blocked_cell(start):
		last_errors.append("default spawn %s is on a blocked cell" % start)
		return
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + d
			if n.x >= 0 and n.y >= 0 and n.x < m.width and n.y < m.height and not seen.has(n) and not m.nav.is_blocked_cell(n):
				seen[n] = true
				q.append(n)
	var reach := func(r: Rect2, grow: int) -> bool:
		var ri := Rect2i(Vector2i(r.position.floor()), Vector2i(r.size.ceil())).grow(grow)
		for y in range(ri.position.y, ri.end.y):
			for x in range(ri.position.x, ri.end.x):
				if seen.has(Vector2i(x, y)):
					return true
		return false
	for sp in m.spawns:
		if not seen.has(Vector2i((m.spawns[sp] as Vector2).floor())):
			last_errors.append("spawn point '%s' cannot be reached from the default spawn" % sp)
	for p in m.portals:
		if not reach.call(p.rect, 0):
			last_errors.append("portal %s cannot be reached" % p.id)
	for n in m.npc_placements:
		if not reach.call(Rect2((n.pos as Vector2).floor(), Vector2.ONE), 1):
			last_errors.append("npc %s cannot be reached (no free cell next to it)" % n.npc)
	for s in m.monster_spawns:
		if not reach.call(s.area, 0):
			last_warnings.append("monster spawn %s area is not reachable by the player" % s.id)
	last_warnings.append("reachable cells: %d" % seen.size())


## Validate -> archive the live file -> write -> audit. Returns errors (empty = published).
func publish(editor_name: String, note: String = "") -> Array:
	var errs := validate()
	if not errs.is_empty():
		return errs
	doc["edited_by_world_builder"] = true
	var live := map_path(map_id)
	var before: Dictionary = {}
	if FileAccess.file_exists(live):
		before = JsonUtil.read_dict(live, [])
		DirAccess.make_dir_recursive_absolute(history_dir(map_id))
		var stamp := Time.get_datetime_string_from_system(true).replace(":", "").replace("-", "")
		var hist := history_dir(map_id).path_join("%04d_%s_r%d.json" % [history().size() + 1, stamp, int(before.get("revision", 1))])
		if DirAccess.copy_absolute(live, hist) != OK:
			return ["cannot archive the live map to %s" % hist]
	if not _write_json(live, doc):
		return ["cannot write %s (read-only build?)" % live]
	_audit(editor_name, "publish", before, note)
	_published = JSON.stringify(doc)
	discard_draft()
	return []


## Archived versions, newest first: [{file, path, seq, revision, time}]
func history() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(history_dir(map_id)):
		return out
	for f in DirAccess.get_files_at(history_dir(map_id)):
		if f.ends_with(".json"):
			# <seq>_<UTC stamp>_r<revision>.json, seq increases with every publish
			var parts := f.get_basename().split("_")
			out.append({"file": f, "path": history_dir(map_id).path_join(f), "seq": int(parts[0]),
				"time": parts[1] if parts.size() > 1 else "", "revision": int(parts[2].trim_prefix("r")) if parts.size() > 2 else 0})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.seq) > int(b.seq))
	return out


## Republishes an archived version (the current live file is archived first).
func rollback(history_file: String, editor_name: String) -> Array:
	var path := history_dir(map_id).path_join(history_file)
	var errs: Array = []
	var d := JsonUtil.read_dict(path, errs)
	if not errs.is_empty():
		return errs
	_begin()
	doc = d
	_ensure_lists()
	var res := publish(editor_name, "rollback to " + history_file)
	if not res.is_empty():
		undo()
	return res


func _audit(editor_name: String, action: String, before: Dictionary, note: String) -> void:
	var f := FileAccess.open(audit_path, FileAccess.READ_WRITE if FileAccess.file_exists(audit_path) else FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line(JSON.stringify({
		"time": Time.get_datetime_string_from_system(true) + "Z", "editor": editor_name, "tool": "world_builder",
		"action": action, "file": "maps/%s.json" % map_id, "note": note, "summary": change_summary(before, doc),
		"old_hash": JSON.stringify(before).sha256_text().substr(0, 16) if not before.is_empty() else "",
		"new_hash": JSON.stringify(doc).sha256_text().substr(0, 16),
		"old_revision": int(before.get("revision", 0)), "new_revision": int(doc.get("revision", 1)),
	}))
	f.close()


## Human-readable differences between two map documents (for audit + UI).
static func change_summary(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := {}
	if JSON.stringify(a.get("size", [])) != JSON.stringify(b.get("size", [])):
		out["size"] = [a.get("size", []), b.get("size", [])]
	var ga: Array = a.get("ground_layer", {}).get("cells", [])
	var gb: Array = b.get("ground_layer", {}).get("cells", [])
	var tiles := 0
	for y in mini(ga.size(), gb.size()):
		for x in mini((ga[y] as Array).size(), (gb[y] as Array).size()):
			if int(ga[y][x]) != int(gb[y][x]):
				tiles += 1
	if tiles > 0:
		out["ground_cells_changed"] = tiles
	var ca: Array = a.get("collision_rows", [])
	var cb: Array = b.get("collision_rows", [])
	var col := 0
	for y in mini(ca.size(), cb.size()):
		var ra := str(ca[y])
		var rb := str(cb[y])
		for x in mini(ra.length(), rb.length()):
			if ra[x] != rb[x]:
				col += 1
	if col > 0:
		out["collision_cells_changed"] = col
	for key in ["objects", "npcs", "monster_spawns", "portals", "zones", "lights", "spawns"]:
		var va: Variant = a.get(key, [])
		var vb: Variant = b.get(key, [])
		if JSON.stringify(va) != JSON.stringify(vb):
			out[key] = "%d -> %d" % [(va as Array).size() if va is Array else (va as Dictionary).size(), (vb as Array).size() if vb is Array else (vb as Dictionary).size()]
	return out


# ------------------------------------------------------------------ helpers

func _obj(i: int) -> Dictionary:
	var objs: Array = doc.get("objects", [])
	return objs[i] if i >= 0 and i < objs.size() else {}


func _in_map(c: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, size()).has_point(c)


func _ensure_lists() -> void:
	for k in ["objects", "npcs", "monster_spawns", "portals", "zones", "lights", "blocked", "portal_markers"]:
		if not doc.get(k) is Array:
			doc[k] = []
	if not doc.get("spawns") is Dictionary:
		doc["spawns"] = {}
	var sz := size()
	if not doc.get("collision_rows") is Array or (doc.collision_rows as Array).is_empty():
		doc["collision_rows"] = _rows(sz.x, sz.y, ".")


func _unique_object_id(base: String) -> String:
	var used := {}
	for o: Dictionary in doc.get("objects", []):
		used[str(o.get("id", ""))] = true
	var stem := base.trim_prefix("gv_")
	var n := 1
	while used.has("%s_%02d" % [stem, n]):
		n += 1
	return "%s_%02d" % [stem, n]


func _unique_marker_id(kind: String, base: String) -> String:
	var used := {}
	for m: Dictionary in markers(kind):
		used[str(m.get("id", ""))] = true
	var n := 1
	while used.has("%s_%02d" % [base, n]):
		n += 1
	return "%s_%02d" % [base, n]


static func _valid_id(id: String) -> bool:
	var re := RegEx.create_from_string("^map_[a-z0-9_]{2,40}$")
	return re.search(id) != null


static func _first_tile_of(gl: Dictionary, word: String) -> int:
	var tiles: Array = gl.get("tiles", [])
	for i in tiles.size():
		if str(tiles[i].get("id", "")).contains(word):
			return i
	return 0 if not tiles.is_empty() else -1


static func _rows(w: int, h: int, ch: String) -> Array:
	var out: Array = []
	for y in h:
		out.append(ch.repeat(w))
	return out


static func _resize_grid(cells: Array, w: int, h: int, fill: int) -> Array:
	var out: Array = []
	for y in h:
		var row: Array = []
		for x in w:
			row.append(int(cells[y][x]) if y < cells.size() and x < (cells[y] as Array).size() else fill)
		out.append(row)
	return out


static func _resize_rows(rows: Array, w: int, h: int, ch: String) -> Array:
	var out: Array = []
	for y in h:
		var r := str(rows[y]) if y < rows.size() else ""
		r = r.substr(0, w)
		out.append(r + ch.repeat(w - r.length()))
	return out


static func _write_json(path: String, d: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d, " ", false) + "\n")
	f.close()
	return true


static func _copy_dir(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	for f in DirAccess.get_files_at(src):
		if f.ends_with(".json"):
			DirAccess.copy_absolute(src.path_join(f), dst.path_join(f))
	for d in DirAccess.get_directories_at(src):
		_copy_dir(src.path_join(d), dst.path_join(d))


static func _clear_dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for d in DirAccess.get_directories_at(path):
		_clear_dir(path.path_join(d))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)
