class_name CharacterManifest
extends RefCounted
## Data model for a character's animation manifest (schema v1).
##
## Also converts the owner's original pack format ("v0": one direction at the
## top level, animations.<name>.frames[]) so packs can be previewed as-is.
## Holds no textures: rendering lives in client/rendering.

const SCHEMA_VERSION := 1

var data: Dictionary = {}
var base_dir: String = ""          ## directory the frame paths are relative to
var source_path: String = ""
var converted_from_legacy := false
var errors: Array = []
var warnings: Array = []


static func load_from_file(path: String) -> CharacterManifest:
	var m := CharacterManifest.new()
	m.source_path = path
	m.base_dir = path.get_base_dir()
	var raw := JsonUtil.read_dict(path, m.errors)
	if raw.is_empty():
		return m
	m.set_data(raw)
	return m


static func from_dict(raw: Dictionary, p_base_dir: String) -> CharacterManifest:
	var m := CharacterManifest.new()
	m.base_dir = p_base_dir
	m.set_data(raw)
	return m


func set_data(raw: Dictionary) -> void:
	if int(raw.get("schema_version", 0)) >= SCHEMA_VERSION:
		data = raw
	elif raw.has("animations") and raw.has("direction"):
		data = convert_legacy(raw)
		converted_from_legacy = true
		warnings.append("Converted legacy pack manifest (v0) to schema v1 in memory.")
	else:
		errors.append("Unknown manifest schema (no schema_version, no legacy 'direction' field).")
		data = {"schema_version": SCHEMA_VERSION, "animations": {}}
	_validate_structure()


## Owner pack format -> v1. Keeps per-animation sheet info and timing.
static func convert_legacy(raw: Dictionary) -> Dictionary:
	var dir := str(raw.get("direction", "SE")).to_upper()
	var size: Array = raw.get("frame_size", [512, 512])
	var legacy_pivot: Array = raw.get("pivot_suggested", [float(size[0]) * 0.5, size[1]])
	var out := {
		"schema_version": SCHEMA_VERSION,
		"character_id": raw.get("character", "unknown"),
		"display_name": str(raw.get("character", "unknown")).capitalize(),
		"status": raw.get("status", "prototype"),
		"frame_width": int(size[0]),
		"frame_height": int(size[1]),
		"default_pivot": legacy_pivot,
		"render": {"default_scale": 0.36},
		"animations": {},
	}
	for anim_name in raw.get("animations", {}).keys():
		var a: Dictionary = raw["animations"][anim_name]
		var anim_fps := float(a.get("fps", 0.0))
		if anim_fps <= 0.0 and float(a.get("frame_duration_ms", 0)) > 0:
			anim_fps = 1000.0 / float(a["frame_duration_ms"])
		var d := {"status": raw.get("status", "prototype"), "pivot": legacy_pivot, "frames": a.get("frames", [])}
		if a.has("sheet"):
			d["sheet"] = {"path": a["sheet"], "columns": int(a.get("columns", 1)), "rows": int(a.get("rows", 1))}
		out["animations"][anim_name] = {
			"fps": anim_fps if anim_fps > 0.0 else 8.0,
			"loop": bool(a.get("loop", true)),
			"directions": {dir: d},
			"events": [],
		}
	return out


func _validate_structure() -> void:
	if not data.has("character_id"):
		errors.append("Missing character_id")
	if int(data.get("frame_width", 0)) <= 0 or int(data.get("frame_height", 0)) <= 0:
		errors.append("frame_width/frame_height must be > 0")
	for anim_name in animations():
		var a: Dictionary = data["animations"][anim_name]
		if float(a.get("fps", 0)) <= 0.0:
			errors.append("%s: fps must be > 0" % anim_name)
		for d in a.get("directions", {}).keys():
			if not Direction8.is_valid(str(d)):
				errors.append("%s: unknown direction '%s'" % [anim_name, d])
			elif (a["directions"][d].get("frames", []) as Array).is_empty() and not (a["directions"][d] as Dictionary).has("sheet"):
				errors.append("%s/%s: no frames" % [anim_name, d])


func is_valid() -> bool:
	return errors.is_empty()


func character_id() -> String:
	return str(data.get("character_id", "unknown"))


func display_name() -> String:
	return str(data.get("display_name", character_id()))


func frame_size() -> Vector2i:
	return Vector2i(int(data.get("frame_width", 0)), int(data.get("frame_height", 0)))


## Cell size of one direction (e.g. Walk V14 sheets: 384x512); defaults to the
## character's frame size. Pivots and frame_offsets are in these pixels.
func frame_size_for(anim: String, dir: String) -> Vector2i:
	var fs: Array = direction_data(anim, dir).get("frame_size", [])
	if fs.size() == 2:
		return Vector2i(int(fs[0]), int(fs[1]))
	return frame_size()


func default_scale() -> float:
	return float(data.get("render", {}).get("default_scale", 0.36))


func shadow_config() -> Dictionary:
	return data.get("render", {}).get("shadow", {"radius_x": 70, "radius_y": 22, "opacity": 0.45, "offset_y": 0})


func animations() -> Array[String]:
	var out: Array[String] = []
	for k in data.get("animations", {}).keys():
		out.append(str(k))
	return out


## Placeholder animations (e.g. the direction stills) are shown in game but
## never counted as delivered art.
func is_placeholder(anim: String) -> bool:
	return bool(data.get("animations", {}).get(anim, {}).get("placeholder", false))


func has_animation(anim: String) -> bool:
	return data.get("animations", {}).has(anim)


func directions_for(anim: String) -> Array[String]:
	var out: Array[String] = []
	if not has_animation(anim):
		return out
	for d in Direction8.ALL:
		if data["animations"][anim].get("directions", {}).has(d):
			out.append(d)
	return out


func has_direction(anim: String, dir: String) -> bool:
	return has_animation(anim) and data["animations"][anim].get("directions", {}).has(dir)


func direction_data(anim: String, dir: String) -> Dictionary:
	if not has_direction(anim, dir):
		return {}
	return data["animations"][anim]["directions"][dir]


func fps(anim: String) -> float:
	return float(data.get("animations", {}).get(anim, {}).get("fps", 8.0))


func loops(anim: String) -> bool:
	return bool(data.get("animations", {}).get(anim, {}).get("loop", true))


func events(anim: String) -> Array:
	return data.get("animations", {}).get(anim, {}).get("events", [])


func frame_count(anim: String, dir: String) -> int:
	var dd := direction_data(anim, dir)
	var n := (dd.get("frames", []) as Array).size()
	if n == 0 and dd.has("sheet"):
		var sh: Dictionary = dd["sheet"]
		n = int(sh.get("count", int(sh.get("columns", 0)) * int(sh.get("rows", 0))))
	return n


## Pivot in source-frame pixels (ground-level centre between the feet).
func pivot(anim: String, dir: String) -> Vector2:
	var p: Array = direction_data(anim, dir).get("pivot", data.get("default_pivot", [frame_size().x * 0.5, frame_size().y]))
	return Vector2(float(p[0]), float(p[1]))


## Size correction for art drawn at a different scale than the rest of the
## set (multiplies the render scale; 1.0 = as drawn). No art edits needed.
func scale_correction(anim: String, dir: String) -> float:
	return clampf(float(direction_data(anim, dir).get("scale_correction", 1.0)), 0.25, 4.0)


## One-shot animations stop on their last frame (death holds until respawn).
func holds_last_frame(anim: String) -> bool:
	var a: Dictionary = data.get("animations", {}).get(anim, {})
	return bool(a.get("hold_last_frame", not bool(a.get("loop", true))))


## Frame index of the first event of this type, or -1.
func event_frame(anim: String, event_type: String) -> int:
	for ev in events(anim):
		if str(ev.get("type", "")) == event_type:
			return int(ev.get("frame", -1))
	return -1


## Optional per-frame pixel corrections [[dx,dy], ...] (no art edits needed).
func frame_offsets(anim: String, dir: String) -> Array:
	return direction_data(anim, dir).get("frame_offsets", [])


func resolve_path(rel: String) -> String:
	if rel.begins_with("res://") or rel.begins_with("user://") or rel.is_absolute_path():
		return rel
	return base_dir.path_join(rel)


## Resolved sprite-sheet path of a sheet-only direction ("" when it lists frames).
func sheet_path(anim: String, dir: String) -> String:
	var dd := direction_data(anim, dir)
	if not (dd.get("frames", []) as Array).is_empty() or not dd.has("sheet"):
		return ""
	return resolve_path(str((dd["sheet"] as Dictionary).get("path", "")))


func frame_paths(anim: String, dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for rel in direction_data(anim, dir).get("frames", []):
		out.append(resolve_path(str(rel)))
	return out


func hitbox() -> Rect2:
	var h: Dictionary = data.get("hitbox", {"x": -60, "y": -400, "w": 120, "h": 400})
	return Rect2(float(h.x), float(h.y), float(h.w), float(h.h))


func collision_radii() -> Vector2:
	var c: Dictionary = data.get("collision", {"radius_x": 50, "radius_y": 25})
	return Vector2(float(c.radius_x), float(c.radius_y))


## Adds/replaces one animation direction at runtime (used by sprite-sheet import).
func put_direction(anim: String, dir: String, dir_data: Dictionary, p_fps: float, p_loop: bool) -> void:
	if not data.has("animations"):
		data["animations"] = {}
	if not data["animations"].has(anim):
		data["animations"][anim] = {"fps": p_fps, "loop": p_loop, "directions": {}, "events": []}
	data["animations"][anim]["fps"] = p_fps
	data["animations"][anim]["loop"] = p_loop
	data["animations"][anim]["directions"][dir] = dir_data
