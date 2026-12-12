class_name ZoneBackend
extends Node
## Persistence + identity for the zone server. Real implementation:
## SupabaseZoneBackend. Tests use an in-memory one (tests/support/).
## Every method is a coroutine returning {ok: bool, error: String, ...}.
##
## Contract (docs/SERVER_ARCHITECTURE.md):
## * authenticate(token, character_id): who owns the token, and their character row
##   ({account_id, character: {id, name, class_id, gender, level, gold, map_id, save, version}}).
##   error: bad_token | no_character | not_owner | network
## * claim(character_id, server_id, lease_seconds): atomically take the online lease
##   (free, expired, or already ours). error: already_online
## * save(character_id, server_id, data, lease_seconds): write the authoritative save
##   (only while we hold the lease) and extend it.
## * release(character_id, server_id, data): final save + drop the lease (logout).
## * heartbeat(info): register / refresh this server in game_servers.

func start() -> Dictionary:
	await _tick()
	return {"ok": true, "error": ""}


func authenticate(_token: String, _character_id: String) -> Dictionary:
	await _tick()
	return {"ok": false, "error": "not_implemented"}


func claim(_character_id: String, _server_id: String, _lease_seconds: float) -> Dictionary:
	await _tick()
	return {"ok": false, "error": "not_implemented"}


func save(_character_id: String, _server_id: String, _data: Dictionary, _lease_seconds: float) -> Dictionary:
	await _tick()
	return {"ok": false, "error": "not_implemented"}


func release(_character_id: String, _server_id: String, _data: Dictionary) -> Dictionary:
	await _tick()
	return {"ok": false, "error": "not_implemented"}


func heartbeat(_info: Dictionary) -> Dictionary:
	await _tick()
	return {"ok": true, "error": ""}


## Every backend call is a coroutine (callers always await), even when local.
func _tick() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame


## Columns mirrored from the save (so lists / admin tools need not parse jsonb).
static func summary_columns(data: Dictionary) -> Dictionary:
	var c: Dictionary = data.get("character", {})
	return {"level": clampi(int(c.get("level", 1)), 1, 99), "gold": clampi(int(c.get("gold", 0)), 0, 2000000000),
		"map_id": str(c.get("map", "")), "class_id": str(c.get("class_id", "cls_novice"))}


static func iso_time(unix: float) -> String:
	return Time.get_datetime_string_from_unix_time(int(unix), false) + "Z"
