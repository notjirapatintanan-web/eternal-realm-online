class_name SupabaseZoneBackend
extends ZoneBackend
## Zone-server persistence on Supabase without any secret / service-role key:
## the server signs in as its own Auth account whose app_metadata.role is
## "game_server" (granted by the project owner with
## private.make_game_server(email)); RLS lets only that role write saves and
## leases. Credentials come from the environment (GAME_SERVER_EMAIL /
## GAME_SERVER_PASSWORD), never from files in the repository.

var api: SupabaseClient
var _email := ""
var _password := ""


func _init(p_email: String, p_password: String, url_override: String = "", key_override: String = "") -> void:
	_email = p_email
	_password = p_password
	api = SupabaseClient.new()
	api.remember = false           # the server never writes a session file
	if not url_override.is_empty():
		api.url = url_override.trim_suffix("/")
	if not key_override.is_empty():
		api.key = key_override


func _ready() -> void:
	add_child(api)


func start() -> Dictionary:
	if not api.is_configured():
		return {"ok": false, "error": "not_configured"}
	if _email.is_empty() or _password.is_empty():
		return {"ok": false, "error": "missing_server_credentials"}
	var r: Dictionary = await api.sign_in(_email, _password)
	if not r.ok:
		return {"ok": false, "error": str(r.error)}
	var who: Dictionary = await api.get_user(api.access_token)
	var role := ""
	if who.ok and who.data is Dictionary:
		role = str((who.data as Dictionary).get("app_metadata", {}).get("role", ""))
	if role != "game_server":
		return {"ok": false, "error": "not_a_game_server_account"}
	return {"ok": true, "error": ""}


func authenticate(token: String, character_id: String) -> Dictionary:
	if token.length() < 20 or token.length() > 4096 or not _is_uuid(character_id):
		return {"ok": false, "error": "bad_token"}
	var who: Dictionary = await api.get_user(token)
	if not who.ok:
		return {"ok": false, "error": "network" if str(who.error) == "network" else "bad_token"}
	var account := str((who.data as Dictionary).get("id", "")) if who.data is Dictionary else ""
	if account.is_empty():
		return {"ok": false, "error": "bad_token"}
	var r: Dictionary = await api.call_api(HTTPClient.METHOD_GET, "/rest/v1/characters?id=eq.%s&select=id,account_id,name,class_id,gender,level,gold,map_id,save,version" % character_id)
	if not r.ok:
		return {"ok": false, "error": "network"}
	if not r.data is Array or (r.data as Array).is_empty():
		return {"ok": false, "error": "no_character"}
	var row: Dictionary = (r.data as Array)[0]
	if str(row.get("account_id", "")) != account:
		return {"ok": false, "error": "not_owner"}
	return {"ok": true, "error": "", "account_id": account, "character": row}


func claim(character_id: String, server_id: String, lease_seconds: float) -> Dictionary:
	var now := Time.get_unix_time_from_system()
	var filter := "id=eq.%s&or=(online_until.is.null,online_until.lt.%s,online_server.eq.%s)" % [character_id, iso_time(now), server_id]
	var body := {"online_until": iso_time(now + lease_seconds), "online_server": server_id, "last_login_at": iso_time(now)}
	var r: Dictionary = await api.call_api(HTTPClient.METHOD_PATCH, "/rest/v1/characters?" + filter, body, true, PackedStringArray(["Prefer: return=representation"]))
	if not r.ok:
		return {"ok": false, "error": "network"}
	if not r.data is Array or (r.data as Array).is_empty():
		return {"ok": false, "error": "already_online"}
	return {"ok": true, "error": ""}


func save(character_id: String, server_id: String, data: Dictionary, lease_seconds: float) -> Dictionary:
	var body := summary_columns(data)
	body["save"] = data
	body["online_until"] = iso_time(Time.get_unix_time_from_system() + lease_seconds)
	return await _write(character_id, server_id, body)


func release(character_id: String, server_id: String, data: Dictionary) -> Dictionary:
	var body := summary_columns(data)
	body["save"] = data
	body["online_until"] = null
	body["online_server"] = null
	return await _write(character_id, server_id, body)


## Writes only while this server holds the lease: a server that lost it (expired,
## taken over) can never overwrite a newer save.
func _write(character_id: String, server_id: String, body: Dictionary) -> Dictionary:
	var r: Dictionary = await api.call_api(HTTPClient.METHOD_PATCH, "/rest/v1/characters?id=eq.%s&online_server=eq.%s" % [character_id, server_id], body, true, PackedStringArray(["Prefer: return=representation"]))
	if not r.ok:
		return {"ok": false, "error": str(r.error), "message": str(r.get("message", ""))}
	if not r.data is Array or (r.data as Array).is_empty():
		return {"ok": false, "error": "lease_lost"}
	return {"ok": true, "error": "", "version": int(((r.data as Array)[0] as Dictionary).get("version", 0))}


func heartbeat(info: Dictionary) -> Dictionary:
	var body := info.duplicate()
	body["heartbeat_at"] = iso_time(Time.get_unix_time_from_system())
	var r: Dictionary = await api.call_api(HTTPClient.METHOD_POST, "/rest/v1/game_servers?on_conflict=id", body, true, PackedStringArray(["Prefer: resolution=merge-duplicates,return=minimal"]))
	return {"ok": bool(r.ok), "error": str(r.error)}


static func _is_uuid(s: String) -> bool:
	var re := RegEx.create_from_string("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$")
	return re.search(s) != null
