class_name TestCase
extends RefCounted
## Minimal assertion base for the headless test runner (no external addons).

var failures: Array[String] = []
var checks := 0


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures.append(msg)


func eq(a, b, msg: String = "") -> void:
	checks += 1
	if not (typeof(a) == typeof(b) and a == b) and not (a is float or b is float) :
		failures.append("%s expected %s got %s" % [msg, str(b), str(a)])
	elif (a is float or b is float) and absf(float(a) - float(b)) > 1e-4:
		failures.append("%s expected %s got %s" % [msg, str(b), str(a)])


func near(a: float, b: float, tol: float, msg: String = "") -> void:
	checks += 1
	if absf(a - b) > tol:
		failures.append("%s expected %.4f±%.4f got %.4f" % [msg, b, tol, a])


func tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func wait_seconds(t: float) -> void:
	await tree().create_timer(t).timeout


func wait_frames(n: int) -> void:
	for i in n:
		await tree().process_frame


const NOVICE_MANIFEST := "res://assets/characters/novice_male/manifest.json"


## The Novice manifest with some directions removed, e.g. {"walk": ["NW"]} -
## for testing the missing-direction rules now that the real set is complete.
## An empty list removes every direction except SE.
static func novice_manifest_without(drop: Dictionary) -> CharacterManifest:
	var raw := JsonUtil.read_dict(NOVICE_MANIFEST, [])
	for a: String in drop:
		var dirs: Dictionary = raw["animations"][a]["directions"]
		var gone: Array = drop[a]
		if gone.is_empty():
			gone = dirs.keys().filter(func(k: String) -> bool: return k != "SE")
		for d: String in gone:
			dirs.erase(d)
	return CharacterManifest.from_dict(raw, NOVICE_MANIFEST.get_base_dir())


## The delivered master pixels of every frame of one direction, as Images:
## listed frame files, or the cells cut from a sheet-only direction (Walk V14).
static func master_frames(m: CharacterManifest, anim: String, dir: String) -> Array[Image]:
	var out: Array[Image] = []
	var sp := m.sheet_path(anim, dir)
	if sp.is_empty():
		for p in m.frame_paths(anim, dir):
			out.append(FrameLoader.master_image(p))
		return out
	var sheet := FrameLoader.master_image(sp)
	var fs := m.frame_size_for(anim, dir)
	var sh: Dictionary = m.direction_data(anim, dir)["sheet"]
	var cols := int(sh.columns)
	for i in m.frame_count(anim, dir):
		out.append(sheet.get_region(Rect2i((i % cols) * fs.x, floori(float(i) / cols) * fs.y, fs.x, fs.y)))
	return out
