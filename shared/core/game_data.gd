extends Node
## Autoload "GameData": loads shared configuration once. Pure data, no rendering.

const STATES_PATH := "res://data/animation/animation_states.json"
const MONSTER_STATES_PATH := "res://data/animation/monster_animation_states.json"
const LAYER_ORDER_PATH := "res://data/animation/layer_order.json"
const MOVEMENT_PATH := "res://data/config/movement.json"
const ISO_PATH := "res://data/config/iso.json"
const CHARACTERS_DIR := "res://assets/characters"

var animation_states: Dictionary = {}
var monster_animation_states: Dictionary = {}
var layer_order: Dictionary = {}
var movement: Dictionary = {}
var iso: IsoProjection
var content: ContentDB          ## Phase 02 game content (data/content), validated
var load_errors: Array = []


func _init() -> void:
	reload()


func reload() -> void:
	load_errors.clear()
	animation_states = JsonUtil.read_dict(STATES_PATH, load_errors)
	monster_animation_states = JsonUtil.read_dict(MONSTER_STATES_PATH, load_errors)
	layer_order = JsonUtil.read_dict(LAYER_ORDER_PATH, load_errors)
	movement = JsonUtil.read_dict(MOVEMENT_PATH, load_errors)
	iso = IsoProjection.from_config(JsonUtil.read_dict(ISO_PATH, load_errors))
	content = ContentDB.load_dir()
	for e in content.errors:
		load_errors.append("content: " + e)
	for e in load_errors:
		push_error("GameData: " + str(e))


func state_names() -> Array[String]:
	var out: Array[String] = []
	for k in animation_states.get("states", {}).keys():
		out.append(str(k))
	return out


## Finds every res://assets/characters/<id>/manifest.json.
func list_character_manifests() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(CHARACTERS_DIR)
	if dir == null:
		return out
	for sub in dir.get_directories():
		var p := "%s/%s/manifest.json" % [CHARACTERS_DIR, sub]
		if FileAccess.file_exists(p):
			out.append(p)
	out.sort()
	return out


func toggle_language() -> void:
	TranslationServer.set_locale("th" if TranslationServer.get_locale().begins_with("en") else "en")
