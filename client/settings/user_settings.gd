class_name UserSettings
extends RefCounted
## Player-side display settings (not game state): environment effect quality
## and the lighting preview preset. Stored in user://settings.cfg (IndexedDB in
## the browser). Never sent to the server, never affects gameplay.

const PATH := "user://settings.cfg"
const QUALITIES: Array[String] = ["off", "low", "high"]
const LIGHTING_PATH := "res://data/config/lighting.json"

static var effects_quality := "high"
static var lighting := ""            ## "" = the map's own preset
static var _loaded := false
static var path := PATH              ## tests point this elsewhere


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return
	var q := str(cf.get_value("graphics", "effects_quality", effects_quality))
	effects_quality = q if q in QUALITIES else "high"
	var l := str(cf.get_value("graphics", "lighting", ""))
	lighting = l if l == "" or lighting_presets().has(l) else ""


static func save() -> void:
	var cf := ConfigFile.new()
	cf.load(path)
	cf.set_value("graphics", "effects_quality", effects_quality)
	cf.set_value("graphics", "lighting", lighting)
	cf.save(path)


static func reset_for_tests(p: String) -> void:
	path = p
	_loaded = false
	effects_quality = "high"
	lighting = ""


## Off < low < high. An effect runs when the player's quality reaches its min_quality.
static func quality_allows(min_quality: String) -> bool:
	return QUALITIES.find(effects_quality) >= maxi(0, QUALITIES.find(min_quality))


static func cycle_quality() -> String:
	effects_quality = QUALITIES[(QUALITIES.find(effects_quality) + 1) % QUALITIES.size()]
	save()
	return effects_quality


static var _lighting_cfg: Dictionary = {}


static func lighting_config() -> Dictionary:
	if _lighting_cfg.is_empty():
		_lighting_cfg = JsonUtil.read_dict(LIGHTING_PATH, [])
	return _lighting_cfg


static func lighting_presets() -> Dictionary:
	return lighting_config().get("presets", {})


## The preset in effect: the player's preview choice, else the map's, else the default.
static func lighting_for_map(map_preset: String) -> String:
	var presets := lighting_presets()
	if lighting != "" and presets.has(lighting):
		return lighting
	if presets.has(map_preset):
		return map_preset
	return str(lighting_config().get("default", "day"))


## Cycles day -> dusk -> night -> back to the map's own preset ("").
static func cycle_lighting(map_preset: String) -> String:
	var order: Array = lighting_config().get("order", [])
	var cur := lighting_for_map(map_preset)
	var i := order.find(cur)
	var nxt := str(order[(i + 1) % order.size()]) if not order.is_empty() else ""
	lighting = "" if nxt == map_preset else nxt
	save()
	return lighting_for_map(map_preset)
