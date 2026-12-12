extends Node
## Entry scene of the headless zone server:
##   godot --headless --path . res://server/zone_server.tscn
## or server/run_server.sh (loads .env first). Settings: data/config/server.json,
## overridden by environment variables (secrets ONLY from the environment):
##   GAME_SERVER_EMAIL, GAME_SERVER_PASSWORD   the server's own Auth account (required)
##   SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY    default: data/config/online.json
##   ER_PORT, ER_BIND, ER_SERVER_ID, ER_SERVER_NAME, ER_PUBLIC_URL, ER_MAX_PLAYERS

var server: ZoneServer


func _ready() -> void:
	var over := {}
	var env_map := {"ER_PORT": "port", "ER_BIND": "bind", "ER_SERVER_ID": "server_id", "ER_SERVER_NAME": "server_name",
		"ER_PUBLIC_URL": "public_url", "ER_MAX_PLAYERS": "max_players"}
	for k: String in env_map:
		var v := OS.get_environment(k)
		if not v.is_empty():
			if k in ["ER_PORT", "ER_MAX_PLAYERS"]:
				over[env_map[k]] = int(v)
			else:
				over[env_map[k]] = v
	var backend := SupabaseZoneBackend.new(OS.get_environment("GAME_SERVER_EMAIL"), OS.get_environment("GAME_SERVER_PASSWORD"),
		OS.get_environment("SUPABASE_URL"), OS.get_environment("SUPABASE_PUBLISHABLE_KEY"))
	server = ZoneServer.new(backend, over)
	add_child(server)
	Engine.max_fps = int(server.cfg.get("max_fps", 60))
	var err: String = await server.start()
	if not err.is_empty():
		printerr("[server] could not start: %s" % err)
		if err.contains("missing_server_credentials"):
			printerr("[server] set GAME_SERVER_EMAIL and GAME_SERVER_PASSWORD (see .env.example / README -> Online).")
		get_tree().quit(1)
		return
	get_tree().auto_accept_quit = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and server != null:
		await server.stop()
		get_tree().quit(0)
