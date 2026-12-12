class_name SupabaseClient
extends Node
## Minimal Supabase client for the game (Auth + PostgREST) over HTTPRequest, so
## it runs in the single-thread Web export. Uses only the project URL and the
## publishable key (data/config/online.json); every data call carries the
## player's own JWT, and Row Level Security decides what it may touch.
## Results: {ok: bool, status: int, data: Variant, error: String (code), message: String}

const CONFIG_PATH := "res://data/config/online.json"
const SESSION_PATH := "user://online_session.cfg"

var url := ""
var key := ""
var timeout := 15.0
var remember := true

var access_token := ""
var refresh_token := ""
var expires_at := 0.0          ## unix seconds
var user_id := ""
var email := ""


func _init() -> void:
	var cfg := JsonUtil.read_dict(CONFIG_PATH, [])
	url = str(cfg.get("supabase_url", "")).trim_suffix("/")
	key = str(cfg.get("publishable_key", ""))
	timeout = float(cfg.get("request_timeout", 15.0))
	remember = bool(cfg.get("remember_session", true))


func is_configured() -> bool:
	return url.begins_with("https://") and not key.is_empty()


func signed_in() -> bool:
	return not access_token.is_empty()


# ------------------------------------------------------------------ HTTP

func call_api(method: int, path: String, body: Variant = null, use_session: bool = true, extra_headers: PackedStringArray = PackedStringArray()) -> Dictionary:
	if not is_configured():
		return {"ok": false, "status": 0, "data": null, "error": "not_configured", "message": "online.json has no Supabase URL / publishable key"}
	if use_session and signed_in() and Time.get_unix_time_from_system() > expires_at - 60.0 and not refresh_token.is_empty():
		await refresh()
	var req := HTTPRequest.new()
	req.timeout = timeout
	# Web: the browser already decompresses responses; letting Godot gunzip the
	# (already plain) body again fails with a stream_peer_gzip error.
	req.accept_gzip = not OS.has_feature("web")
	_apply_network_env(req)
	add_child(req)
	var headers := PackedStringArray(["apikey: " + key, "Content-Type: application/json", "Accept: application/json"])
	if use_session and signed_in():
		headers.append("Authorization: Bearer " + access_token)
	headers.append_array(extra_headers)
	var payload := "" if body == null else JSON.stringify(body)
	var err := req.request(url + path, headers, method, payload)
	if err != OK:
		req.queue_free()
		return {"ok": false, "status": 0, "data": null, "error": "network", "message": error_string(err)}
	var res: Array = await req.request_completed
	req.queue_free()
	var result := int(res[0])
	var status := int(res[1])
	var text := (res[3] as PackedByteArray).get_string_from_utf8()
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else null
	if result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "status": status, "data": null, "error": "network", "message": "HTTP request failed (%d)" % result}
	var ok := status >= 200 and status < 300
	var out := {"ok": ok, "status": status, "data": data, "error": "", "message": ""}
	if not ok:
		out.error = _error_code(status, data)
		out.message = _error_message(data)
	return out


## Desktop / server only: honour HTTPS_PROXY and a custom CA bundle
## (ER_CA_BUNDLE, else SSL_CERT_FILE) for hosts behind a corporate proxy.
## Browsers handle proxies and certificates themselves.
static var _tls: TLSOptions
static var _tls_checked := false

static func _apply_network_env(req: HTTPRequest) -> void:
	if OS.has_feature("web"):
		return
	var proxy := OS.get_environment("HTTPS_PROXY")
	if proxy.is_empty():
		proxy = OS.get_environment("https_proxy")
	if not proxy.is_empty():
		var hp := proxy.trim_prefix("http://").trim_suffix("/")
		if hp.contains("@"):
			hp = hp.get_slice("@", 1)   # credentials in proxy URLs are not supported by HTTPRequest
		var host := hp.get_slice(":", 0)
		var port := int(hp.get_slice(":", 1)) if hp.contains(":") else 80
		req.set_https_proxy(host, port)
	if not _tls_checked:
		_tls_checked = true
		var ca := OS.get_environment("ER_CA_BUNDLE")
		if ca.is_empty():
			ca = OS.get_environment("SSL_CERT_FILE")
		if not ca.is_empty() and FileAccess.file_exists(ca):
			var cert := X509Certificate.new()
			if cert.load(ca) == OK:
				_tls = TLSOptions.client(cert)
	if _tls != null:
		req.set_tls_options(_tls)


static func _error_code(status: int, data: Variant) -> String:
	if data is Dictionary:
		var d := data as Dictionary
		var msg := str(d.get("message", d.get("msg", "")))
		# database rule codes raised by the characters trigger
		if msg in ["name_length", "name_characters", "name_not_allowed", "slot_limit", "not_signed_in"]:
			return msg
		if str(d.get("code", "")) == "23505":
			return "slot_taken" if msg.contains("account_slot") else "name_taken"
		if d.has("error_code"):
			return str(d.error_code)
		if d.has("error"):
			return str(d.error)
	return "http_%d" % status


static func _error_message(data: Variant) -> String:
	if data is Dictionary:
		var d := data as Dictionary
		return str(d.get("msg", d.get("message", d.get("error_description", ""))))
	return ""


# ------------------------------------------------------------------ auth

func sign_up(p_email: String, password: String) -> Dictionary:
	var r: Dictionary = await call_api(HTTPClient.METHOD_POST, "/auth/v1/signup", {"email": p_email.strip_edges(), "password": password}, false)
	if r.ok and r.data is Dictionary and (r.data as Dictionary).has("access_token"):
		_take_session(r.data)
		r["signed_in"] = true
	else:
		r["signed_in"] = false   # e-mail confirmation required (project setting)
	return r


func sign_in(p_email: String, password: String) -> Dictionary:
	var r: Dictionary = await call_api(HTTPClient.METHOD_POST, "/auth/v1/token?grant_type=password", {"email": p_email.strip_edges(), "password": password}, false)
	if r.ok:
		_take_session(r.data)
	return r


func refresh() -> Dictionary:
	if refresh_token.is_empty():
		return {"ok": false, "error": "no_session", "status": 0, "data": null, "message": ""}
	var rt := refresh_token
	refresh_token = ""   # one attempt at a time
	var r: Dictionary = await call_api(HTTPClient.METHOD_POST, "/auth/v1/token?grant_type=refresh_token", {"refresh_token": rt}, false)
	if r.ok:
		_take_session(r.data)
	else:
		_clear_session()
	return r


func sign_out() -> void:
	if signed_in():
		await call_api(HTTPClient.METHOD_POST, "/auth/v1/logout", {})
	_clear_session()


## Restores a remembered session (refresh token) if there is one.
func restore_session() -> bool:
	var c := ConfigFile.new()
	if not FileAccess.file_exists(SESSION_PATH) or c.load(SESSION_PATH) != OK:
		return false
	refresh_token = str(c.get_value("session", "refresh_token", ""))
	email = str(c.get_value("session", "email", ""))
	if refresh_token.is_empty():
		return false
	var r: Dictionary = await refresh()
	return bool(r.ok)


func _take_session(d: Dictionary) -> void:
	access_token = str(d.get("access_token", ""))
	refresh_token = str(d.get("refresh_token", ""))
	expires_at = float(d.get("expires_at", Time.get_unix_time_from_system() + float(d.get("expires_in", 3600))))
	var u: Dictionary = d.get("user", {})
	user_id = str(u.get("id", ""))
	email = str(u.get("email", email))
	if remember and not email.is_empty():
		var c := ConfigFile.new()
		c.set_value("session", "refresh_token", refresh_token)
		c.set_value("session", "email", email)
		c.save(SESSION_PATH)


func _clear_session() -> void:
	access_token = ""
	refresh_token = ""
	expires_at = 0.0
	user_id = ""
	if FileAccess.file_exists(SESSION_PATH):
		DirAccess.remove_absolute(SESSION_PATH)


# ------------------------------------------------------------------ characters / servers

func list_characters() -> Dictionary:
	return await call_api(HTTPClient.METHOD_GET, "/rest/v1/characters?select=id,slot,name,gender,class_id,level,map_id,online_until,created_at&order=slot.asc")


func create_character(slot: int, char_name: String, gender: String = "male") -> Dictionary:
	var local := NameRules.check(char_name)
	if not local.is_empty():
		return {"ok": false, "status": 0, "data": null, "error": local, "message": ""}
	var r: Dictionary = await call_api(HTTPClient.METHOD_POST, "/rest/v1/characters", {"slot": slot, "name": char_name.strip_edges(), "gender": gender}, true, PackedStringArray(["Prefer: return=representation"]))
	if r.ok and r.data is Array and not (r.data as Array).is_empty():
		r.data = (r.data as Array)[0]
	return r


## Deletes an offline character of this account. ok=false + "character_online" when
## a game server holds it (RLS filters the row, so nothing is deleted).
func delete_character(id: String) -> Dictionary:
	var r: Dictionary = await call_api(HTTPClient.METHOD_DELETE, "/rest/v1/characters?id=eq." + id.uri_encode(), null, true, PackedStringArray(["Prefer: return=representation"]))
	if r.ok and r.data is Array and (r.data as Array).is_empty():
		r.ok = false
		r.error = "character_online"
	return r


## Who owns this access token (the zone server checks every player JWT here).
func get_user(token: String) -> Dictionary:
	return await call_api(HTTPClient.METHOD_GET, "/auth/v1/user", null, false, PackedStringArray(["Authorization: Bearer " + token]))


func list_servers() -> Dictionary:
	return await call_api(HTTPClient.METHOD_GET, "/rest/v1/game_servers?select=id,name,url,region,status,players,max_players,heartbeat_at&status=eq.online&order=players.asc")
