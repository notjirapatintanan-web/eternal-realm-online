extends Node
## LIVE end-to-end check against the real Supabase project and a running zone
## server (not part of the unit suite: needs network + test accounts).
##   ER_LIVE_A_EMAIL / ER_LIVE_A_PASSWORD / ER_LIVE_B_EMAIL / ER_LIVE_B_PASSWORD
##   ER_LIVE_URL (default ws://127.0.0.1:8765)
##   godot --headless --path . res://tests/live/live_two_players.tscn
## Signs both players in through Supabase Auth, creates a character in slot 1
## when the account has none, joins the zone server, checks that each sees the
## other, walks, chats, logs out, and verifies the save landed in the database.

var _fails: Array = []


func _check(cond: bool, msg: String) -> void:
	print(("  PASS  " if cond else "  FAIL  ") + msg)
	if not cond:
		_fails.append(msg)


func _player(email: String, password: String, fallback_name: String) -> Dictionary:
	var api := SupabaseClient.new()
	api.remember = false
	add_child(api)
	var r: Dictionary = await api.sign_in(email, password)
	_check(r.ok, "%s signs in through Supabase Auth (%s)" % [email, str(r.get("error", ""))])
	var list: Dictionary = await api.list_characters()
	_check(list.ok, "%s lists own characters (RLS)" % email)
	var rows: Array = list.data if list.data is Array else []
	if rows.is_empty():
		var c: Dictionary = await api.create_character(1, fallback_name, "male")
		_check(c.ok, "%s creates character %s (%s)" % [email, fallback_name, str(c.get("error", ""))])
		list = await api.list_characters()
		rows = list.data if list.data is Array else []
	return {"api": api, "row": rows[0] if not rows.is_empty() else {}}


func _ready() -> void:
	var url := OS.get_environment("ER_LIVE_URL")
	if url.is_empty():
		url = "ws://127.0.0.1:8765"
	var pa: Dictionary = await _player(OS.get_environment("ER_LIVE_A_EMAIL"), OS.get_environment("ER_LIVE_A_PASSWORD"), "LiveAria")
	var pb: Dictionary = await _player(OS.get_environment("ER_LIVE_B_EMAIL"), OS.get_environment("ER_LIVE_B_PASSWORD"), "LiveBram")
	if (pa.row as Dictionary).is_empty() or (pb.row as Dictionary).is_empty():
		_finish()
		return
	var sa := NetSim.new(GameData.content)
	var sb := NetSim.new(GameData.content)
	var na := NetClient.new(sa)
	var nb := NetClient.new(sb)
	add_child(na)
	add_child(nb)
	var api_a: SupabaseClient = pa.api
	var api_b: SupabaseClient = pb.api
	na.connect_to(url, str(pa.row.id), func() -> String: return api_a.access_token)
	nb.connect_to(url, str(pb.row.id), func() -> String: return api_b.access_token)
	var fail := [""]
	na.failed.connect(func(c: String) -> void: fail[0] = "A: " + c)
	nb.failed.connect(func(c: String) -> void: fail[0] = "B: " + c)
	var ok := await _pump([sa, sb], 15.0, func() -> bool: return sa.connected and sb.connected and fail[0] == "")
	_check(ok, "both join the zone server with their Supabase JWT %s" % fail[0])
	if not ok:
		_finish()
		return
	print("  info  A=%s on %s, B=%s on %s" % [sa.character.name, sa.map.id, sb.character.name, sb.map.id])
	if sa.map.id == sb.map.id:
		ok = await _pump([sa, sb], 5.0, func() -> bool: return sa.entities.has(sb.my_pid) and sb.entities.has(sa.my_pid))
		_check(ok, "each player sees the other")
		var goal := sa.player.pos + Vector2(0, 2.0)
		sa.cmd_move(goal)
		ok = await _pump([sa, sb], 6.0, func() -> bool: return sb.entities.has(sa.my_pid) and (sb.entities[sa.my_pid] as SimEntity).pos.distance_to(goal) < 0.6)
		_check(ok, "B sees A walk (server-authoritative movement)")
		sa.send_chat("live hello")
		var got := [false]
		ok = await _pump([sa, sb], 4.0, func() -> bool:
			for e: Dictionary in sb.take_events():
				if e.type == "chat" and str(e.text) == "live hello":
					got[0] = true
			return got[0])
		_check(ok, "B receives A's chat")
	else:
		print("  info  A and B are on different maps; visibility check skipped")
	var pos_a := sa.player.pos
	na.disconnect_from_server()
	nb.disconnect_from_server()
	await _pump([sa, sb], 3.0)
	var after: Dictionary = await api_a.list_characters()
	var row: Dictionary = (after.data as Array)[0] if after.ok and after.data is Array and not (after.data as Array).is_empty() else {}
	_check(row.get("online_until", "x") == null, "logout released the lease in the database")
	var full: Dictionary = await api_a.call_api(HTTPClient.METHOD_GET, "/rest/v1/characters?id=eq.%s&select=save,version" % str(pa.row.id))
	var save: Dictionary = (full.data as Array)[0].save if full.ok and full.data is Array and not (full.data as Array).is_empty() else {}
	_check(save.has("character"), "the server wrote the save (jsonb) to Supabase")
	if save.has("character"):
		var p: Array = save.character.get("pos", [0, 0])
		_check(Vector2(float(p[0]), float(p[1])).distance_to(pos_a) < 1.0, "saved position matches where A stood")
	_finish()


func _pump(sims: Array, seconds: float, pred: Callable = Callable()) -> bool:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += maxf(dt, 0.001)
		for s: NetSim in sims:
			s.advance(dt)
		if pred.is_valid() and pred.call():
			return true
	return false


func _finish() -> void:
	print("\nLIVE: %s" % ("ALL PASSED" if _fails.is_empty() else "%d FAILED" % _fails.size()))
	get_tree().quit(0 if _fails.is_empty() else 1)
