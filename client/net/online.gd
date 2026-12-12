extends Node
## Autoload "Online" (Phase 03): the account session (Supabase Auth), the
## selected character and the live zone-server connection. Survives scene
## changes so the lobby can connect and GameScene can use the same NetSim.

const CONFIG_PATH := "res://data/config/online.json"
const SERVER_STALE_SECONDS := 120.0

var api: SupabaseClient
var net_sim: NetSim
var net: NetClient
var character: Dictionary = {}      ## selected characters row
var server: Dictionary = {}         ## {id, name, url}
var _cfg: Dictionary = {}


func _ready() -> void:
	_cfg = JsonUtil.read_dict(CONFIG_PATH, [])
	api = SupabaseClient.new()
	api.name = "Supabase"
	add_child(api)


func configured() -> bool:
	return api.is_configured()


## Access token for the zone server's hello (refreshed when close to expiry).
func token() -> String:
	if api.signed_in() and Time.get_unix_time_from_system() > api.expires_at - 60.0:
		await api.refresh()
	return api.access_token


## Online servers from game_servers (fresh heartbeat) + the configured fallbacks.
func servers() -> Array:
	var out: Array = []
	var seen := {}
	var r: Dictionary = await api.list_servers()
	if r.ok and r.data is Array:
		for row: Variant in r.data:
			if not row is Dictionary:
				continue
			var d := row as Dictionary
			var beat := Time.get_unix_time_from_datetime_string(str(d.get("heartbeat_at", "")).substr(0, 19))
			if Time.get_unix_time_from_system() - float(beat) > SERVER_STALE_SECONDS:
				continue
			out.append({"id": str(d.id), "name": "%s (%d/%d)" % [str(d.name), int(d.get("players", 0)), int(d.get("max_players", 0))], "url": str(d.url)})
			seen[str(d.url)] = true
	for f: Variant in _cfg.get("fallback_servers", []):
		if f is Dictionary and not seen.has(str((f as Dictionary).get("url", ""))):
			out.append({"id": str(f.get("id", "")), "name": str(f.get("name", f.get("url", ""))), "url": str(f.get("url", ""))})
	return out


## Connects to a zone server with the selected character. Returns "" when the
## server welcomed us, otherwise an error code.
func enter_world(p_server: Dictionary, p_character: Dictionary) -> String:
	leave_world()
	server = p_server
	character = p_character
	net_sim = NetSim.new(GameData.content)
	net = NetClient.new(net_sim)
	net.name = "NetClient"
	add_child(net)
	var result := [""]
	var done := [false]
	net.welcomed.connect(func() -> void: done[0] = true, CONNECT_ONE_SHOT)
	net.failed.connect(func(code: String) -> void:
		result[0] = code
		done[0] = true, CONNECT_ONE_SHOT)
	net.connect_to(str(p_server.get("url", "")), str(p_character.get("id", "")), token)
	var waited := 0.0
	while not done[0] and waited < 20.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	if not done[0]:
		result[0] = "connect_timeout"
	if result[0] != "":
		leave_world()
	return result[0]


func leave_world() -> void:
	if net != null:
		net.disconnect_from_server()
		var old := net
		get_tree().create_timer(0.5).timeout.connect(func() -> void: old.queue_free())   # let "bye" go out
	net = null
	net_sim = null


func server_label() -> String:
	return str(server.get("name", server.get("url", "?")))


## Player-facing text for an error code (EN / TH via localization).
func error_text(code: String) -> String:
	var key := "ONL_ERR_" + code
	var t := tr(key)
	return t if t != key else tr("ONL_ERR_generic") % code


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		leave_world()
