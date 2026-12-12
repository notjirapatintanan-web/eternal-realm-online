class_name MemoryZoneBackend
extends ZoneBackend
## In-memory ZoneBackend for tests (no network). Same rules as the Supabase
## one: token -> account, ownership, atomic lease, writes only with the lease.

var accounts: Dictionary = {}      ## token -> account id
var characters: Dictionary = {}    ## character id -> row {id, account_id, name, class_id, gender, level, gold, map_id, save, version, online_until, online_server}
var now_offset := 0.0
var heartbeats: Array = []
var calls: Array = []


func _now() -> float:
	return Time.get_unix_time_from_system() + now_offset


func authenticate(token: String, character_id: String) -> Dictionary:
	calls.append("auth")
	await get_tree().process_frame   # behave like a network call
	if not accounts.has(token):
		return {"ok": false, "error": "bad_token"}
	if not characters.has(character_id):
		return {"ok": false, "error": "no_character"}
	var row: Dictionary = characters[character_id]
	if str(row.account_id) != str(accounts[token]):
		return {"ok": false, "error": "not_owner"}
	return {"ok": true, "error": "", "account_id": accounts[token], "character": row.duplicate(true)}


func claim(character_id: String, server_id: String, lease_seconds: float) -> Dictionary:
	calls.append("claim")
	await get_tree().process_frame
	var row: Dictionary = characters[character_id]
	var until: Variant = row.get("online_until", null)
	if until != null and float(until) > _now() and str(row.get("online_server", "")) != server_id:
		return {"ok": false, "error": "already_online"}
	row["online_until"] = _now() + lease_seconds
	row["online_server"] = server_id
	return {"ok": true, "error": ""}


func save(character_id: String, server_id: String, data: Dictionary, lease_seconds: float) -> Dictionary:
	calls.append("save")
	await get_tree().process_frame
	var row: Dictionary = characters[character_id]
	if str(row.get("online_server", "")) != server_id:
		return {"ok": false, "error": "lease_lost"}
	row.merge(summary_columns(data), true)
	row["save"] = data.duplicate(true)
	row["online_until"] = _now() + lease_seconds
	row["version"] = int(row.get("version", 1)) + 1
	return {"ok": true, "error": ""}


func release(character_id: String, server_id: String, data: Dictionary) -> Dictionary:
	calls.append("release")
	var row: Dictionary = characters[character_id]
	if str(row.get("online_server", "")) != server_id:
		return {"ok": false, "error": "lease_lost"}
	row.merge(summary_columns(data), true)
	row["save"] = data.duplicate(true)
	row["online_until"] = null
	row["online_server"] = null
	row["version"] = int(row.get("version", 1)) + 1
	return {"ok": true, "error": ""}


func heartbeat(info: Dictionary) -> Dictionary:
	heartbeats.append(info.duplicate())
	return {"ok": true, "error": ""}
