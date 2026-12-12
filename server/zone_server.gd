class_name ZoneServer
extends Node
## Authoritative zone server (Phase 03). Runs headless:
##   godot --headless --path . res://server/zone_server.tscn
## * WebSocket (TCPServer + WebSocketPeer): works with browsers (ws:// locally,
##   wss:// behind a TLS proxy in production). No ENet / UDP.
## * One WorldSim per map ("zone"); every rule runs here. Clients send intents,
##   receive snapshots (positions, 15 Hz) and events; never game state.
## * Characters are loaded from / saved to the database through a ZoneBackend
##   (Supabase in production) every save_interval seconds, on map change and on
##   logout — never per frame.
## Protocol: docs/SERVER_ARCHITECTURE.md (NetCodec.PROTOCOL).

signal log_line(text: String)

const CONFIG_PATH := "res://data/config/server.json"

var cfg: Dictionary = {}
var limits: Dictionary = {}
var backend: ZoneBackend
var db: ContentDB
var zones: Dictionary = {}          ## map id -> WorldSim
var sessions: Dictionary = {}       ## session id -> ZoneSession
var port := 0
var server_id := ""
var running := false
var quiet := false

var _tcp := TCPServer.new()
var _next_session := 1
var _now := 0.0
var _snap_t := 0.0
var _beat_t := 0.0
var _stats := {"accepted": 0, "rejected": 0, "commands": 0, "dropped": 0, "saves": 0, "save_errors": 0}


func _init(p_backend: ZoneBackend, p_cfg: Dictionary = {}) -> void:
	backend = p_backend
	cfg = JsonUtil.read_dict(CONFIG_PATH, [])
	cfg.merge(p_cfg, true)
	limits = cfg.get("limits", {})
	server_id = str(cfg.get("server_id", "local-dev"))


func _ready() -> void:
	if backend.get_parent() == null:
		add_child(backend)


## Starts listening. Returns "" or an error code.
func start() -> String:
	db = GameData.content
	if not db.is_valid():
		return "content_invalid"
	for map_id: String in db.maps:
		var z := WorldSim.new(db)
		z.open_zone(map_id)
		zones[map_id] = z
	var b: Dictionary = await backend.start()
	if not b.ok:
		return "backend: " + str(b.error)
	port = int(cfg.get("port", 8765))
	var err := _tcp.listen(port, str(cfg.get("bind", "*")))
	if err != OK:
		return "listen %d: %s" % [port, error_string(err)]
	running = true
	_log("[server] %s listening on %s:%d, zones: %s" % [server_id, str(cfg.get("bind", "*")), port, ", ".join(zones.keys())])
	_heartbeat("online")
	return ""


func stop() -> void:
	if not running:
		return
	running = false
	for s: ZoneSession in sessions.values():
		await _leave(s, "server_shutdown")
	await _heartbeat("offline")
	_tcp.stop()


func _log(text: String) -> void:
	if not quiet:
		print(text)
	log_line.emit(text)


func player_count() -> int:
	var n := 0
	for s: ZoneSession in sessions.values():
		if s.state == ZoneSession.State.PLAY:
			n += 1
	return n


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	if not running:
		return
	_now += delta
	_accept()
	for s: ZoneSession in sessions.values():
		_poll_session(s)
	for map_id: String in zones:
		var z: WorldSim = zones[map_id]
		if z.players.is_empty():
			z.advance(delta)   # monsters still respawn / return home
			z.take_events()
			continue
		z.advance(delta)
		_route_events(map_id, z)
		_handle_transfers(z)
	_flush_outboxes()
	_snap_t += delta
	if _snap_t >= 1.0 / float(cfg.get("snapshot_rate", 15)):
		_snap_t = 0.0
		_send_snapshots()
	for s: ZoneSession in sessions.values():
		if s.state == ZoneSession.State.PLAY and _now >= s.next_save_at and not s.saving:
			_periodic_save(s)
	_beat_t += delta
	if _beat_t >= float(cfg.get("heartbeat_interval", 30)):
		_beat_t = 0.0
		_heartbeat("online")
	for sid: int in sessions.keys():
		var s: ZoneSession = sessions[sid]
		if s.state == ZoneSession.State.CLOSED and s.ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			sessions.erase(sid)


func _accept() -> void:
	while _tcp.is_connection_available():
		var conn := _tcp.take_connection()
		if conn == null:
			break
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = 16384
		ws.outbound_buffer_size = 1 << 20
		ws.max_queued_packets = 4096
		if ws.accept_stream(conn) != OK:
			continue
		var s := ZoneSession.new(_next_session, ws, "%s:%d" % [conn.get_connected_host(), conn.get_connected_port()], _now, limits)
		_next_session += 1
		sessions[s.id] = s
		if sessions.size() > int(cfg.get("max_players", 50)) + 10:
			s.state = ZoneSession.State.HELLO
			s.close(1013, "server_full")


func _poll_session(s: ZoneSession) -> void:
	s.ws.poll()
	var st := s.ws.get_ready_state()
	if st == WebSocketPeer.STATE_CLOSED:
		if s.state != ZoneSession.State.CLOSED:
			_on_disconnect(s, "disconnected")
		return
	if st != WebSocketPeer.STATE_OPEN:
		if _now - s.created_at > float(cfg.get("hello_timeout", 10)):
			s.ws.close()
			s.state = ZoneSession.State.CLOSED
		return
	if s.state == ZoneSession.State.CONNECTING:
		s.state = ZoneSession.State.HELLO
	while s.ws.get_available_packet_count() > 0 and s.state != ZoneSession.State.CLOSED:
		var pkt := s.ws.get_packet()
		if pkt.size() > NetCodec.MAX_CLIENT_MESSAGE or not s.ws.was_string_packet():
			_kick(s, 1009, "message_too_large" if pkt.size() > NetCodec.MAX_CLIENT_MESSAGE else "binary_not_allowed")
			return
		s.last_msg_at = _now
		var msg := NetCodec.unpack(pkt.get_string_from_utf8())
		if msg.is_empty():
			_kick(s, 1008, "bad_message")
			return
		_on_message(s, msg)
	if s.state == ZoneSession.State.HELLO and _now - s.created_at > float(cfg.get("hello_timeout", 10)):
		_kick(s, 1008, "hello_timeout")
	elif s.state == ZoneSession.State.PLAY and _now - s.last_msg_at > float(cfg.get("idle_timeout", 45)):
		_kick(s, 1001, "idle_timeout")


# ---------------------------------------------------------------- messages

func _on_message(s: ZoneSession, msg: Dictionary) -> void:
	var op := str(msg.get("op", ""))
	if s.state == ZoneSession.State.HELLO:
		if op != "hello":
			_kick(s, 1008, "hello_expected")
			return
		s.state = ZoneSession.State.AUTH
		_authenticate(s, msg)
		return
	if s.state != ZoneSession.State.PLAY:
		return   # AUTH in progress: ignore until welcomed
	match op:
		"cmd":
			if not s.allow("cmd", _now, limits):
				_stats.dropped += 1
				if s.dropped > int(limits.get("max_dropped_before_kick", 300)):
					_kick(s, 1008, "rate_limited")
				return
			_stats.commands += 1
			var z: WorldSim = zones[s.zone]
			var args: Variant = msg.get("args", [])
			var res: Dictionary = z.cmd(s.pid, str(msg.get("name", "")), args if args is Array else [])
			if not bool(res.get("ok", false)):
				s.send({"op": "res", "seq": int(msg.get("seq", 0)) if msg.get("seq", 0) is int else 0, "ok": false, "error": str(res.get("error", ""))})
			s.me_dirty = true
		"chat":
			var text := NetCodec.clean_chat(str(msg.get("text", "")))
			if text.is_empty():
				return
			if not s.allow("chat", _now, limits):
				s.send({"op": "res", "seq": 0, "ok": false, "error": "chat_too_fast"})
				return
			var out := {"op": "chat", "ch": "map", "from": s.char_name, "text": text}
			for o: ZoneSession in sessions.values():
				if o.state == ZoneSession.State.PLAY and o.zone == s.zone:
					o.send(out)
		"ping":
			s.send({"op": "pong", "c": msg.get("c", 0), "t": (zones[s.zone] as WorldSim).time})
		"bye":
			_leave(s, "logout")
		_:
			_kick(s, 1008, "unknown_op")


func _authenticate(s: ZoneSession, msg: Dictionary) -> void:
	if int(msg.get("protocol", 0)) != NetCodec.PROTOCOL:
		_kick(s, 1008, "protocol_mismatch")
		return
	if player_count() >= int(cfg.get("max_players", 50)):
		_kick(s, 1013, "server_full")
		return
	var character_id := str(msg.get("character_id", ""))
	var a: Dictionary = await backend.authenticate(str(msg.get("token", "")), character_id)
	if s.state != ZoneSession.State.AUTH:
		return   # disconnected meanwhile
	if not a.ok:
		_stats.rejected += 1
		_kick(s, 1008, str(a.error))
		return
	# Duplicate login on this server: the new connection replaces the old one
	# (reconnect after a dropped connection). Another server holding the lease
	# makes claim() fail below.
	for o: ZoneSession in sessions.values():
		if o != s and o.character_id == character_id and o.state in [ZoneSession.State.PLAY, ZoneSession.State.AUTH]:
			await _leave(o, "logged_in_elsewhere")
	var c: Dictionary = await backend.claim(character_id, server_id, float(cfg.get("lease_seconds", 90)))
	if s.state != ZoneSession.State.AUTH:
		return
	if not c.ok:
		_stats.rejected += 1
		_kick(s, 1008, str(c.error))
		return
	var row: Dictionary = a.character
	var data: Dictionary = row.get("save", {}) if row.get("save", {}) is Dictionary else {}
	if data.is_empty() or not data.has("character"):
		data = WorldSim.new_character_data(db, str(row.name), str(row.get("class_id", "cls_novice")))
	data.character["name"] = str(row.name)   # the database owns the name
	s.account_id = str(a.account_id)
	s.character_id = character_id
	s.char_name = str(row.name)
	_enter_zone(s, WorldSim.resolve_map(db, data), data)
	_stats.accepted += 1
	_log("[server] %s (%s) joined %s from %s" % [s.char_name, character_id.substr(0, 8), s.zone, s.address])


func _enter_zone(s: ZoneSession, map_id: String, data: Dictionary) -> void:
	var z: WorldSim = zones[map_id]
	var r: Dictionary = z.add_player(data)
	s.zone = map_id
	s.pid = int(r.pid)
	s.known.clear()
	s.state = ZoneSession.State.PLAY
	s.next_save_at = _now + float(cfg.get("save_interval", 30))
	z.take_events()   # the joining player's own map_changed (the welcome replaces it)
	var ents: Array = []
	for e: SimEntity in z.entities.values():
		ents.append(_entity_info(z, e))
		s.known[e.id] = true
	var loot: Array = []
	for l: Dictionary in z.loot.values():
		loot.append({"id": l.id, "item": l.item, "pos": l.pos, "owner": l.owner})
	s.send({"op": "welcome", "protocol": NetCodec.PROTOCOL, "server": server_id, "pid": s.pid, "map": map_id,
		"time": z.time, "tick_rate": int(db.balance.get("sim", {}).get("tick_rate", 30)),
		"snapshot_rate": int(cfg.get("snapshot_rate", 15)), "entities": ents, "loot": loot,
		"rows": _rows(z), "me": _me(z, s.pid), "notes": r.errors})
	s.me_dirty = false


## Static description of an entity (sent once per client).
func _entity_info(z: WorldSim, e: SimEntity) -> Dictionary:
	var info := {"id": e.id, "kind": e.kind, "def": e.def_id, "level": e.level, "max_hp": e.max_hp(),
		"facing": e.facing, "pos": e.pos, "hp": e.hp, "alive": e.alive}
	if e.kind == SimEntity.PLAYER and z.players.has(e.id):
		info["name"] = str((z.players[e.id] as WorldSim.PlayerCtx).character.get("name", ""))
	return info


## Moving state of every non-NPC entity: [id, x, y, vx, vy, facing, hp, max_hp, flags]
## flags: 1 alive, 2 running.
func _rows(z: WorldSim) -> Array:
	var rows: Array = []
	for e: SimEntity in z.entities.values():
		if e.kind == SimEntity.NPC:
			continue
		var flags := (1 if e.alive else 0) | (2 if e.mover != null and e.mover.running else 0)
		rows.append([e.id, snappedf(e.pos.x, 0.001), snappedf(e.pos.y, 0.001), snappedf(e.velocity.x, 0.01), snappedf(e.velocity.y, 0.01),
			NetCodec.dir_index(e.facing), e.hp, e.max_hp(), flags])
	return rows


## The player's private state (only they receive it).
func _me(z: WorldSim, pid: int) -> Dictionary:
	if not z.players.has(pid):
		return {}
	var ctx: WorldSim.PlayerCtx = z.players[pid]
	var p := ctx.player
	return {"character": ctx.character.duplicate(), "level": p.level, "hp": p.hp, "mp": p.mp, "max_hp": p.max_hp(), "max_mp": p.max_mp(),
		"alive": p.alive, "inventory": ctx.inventory.to_dict()}


func _route_events(map_id: String, z: WorldSim) -> void:
	var evs := z.take_events()
	if evs.is_empty():
		return
	var by_pid := {}
	for s: ZoneSession in sessions.values():
		if s.state == ZoneSession.State.PLAY and s.zone == map_id:
			by_pid[s.pid] = s
	for ev: Dictionary in evs:
		if ev.has("to"):
			var s: ZoneSession = by_pid.get(int(ev.to), null)
			if s != null:
				s.outbox.append(ev)
				s.me_dirty = true
		else:
			for s: ZoneSession in by_pid.values():
				s.outbox.append(ev)


func _handle_transfers(z: WorldSim) -> void:
	for t: Dictionary in z.take_transfers():
		for s: ZoneSession in sessions.values():
			if s.state == ZoneSession.State.PLAY and s.zone == z.map.id and s.pid == int(t.pid):
				_flush(s)
				var dest := str(t.map)
				if not zones.has(dest):
					dest = WorldSim.resolve_map(db, {"character": {}})
				_enter_zone(s, dest, t.data)
				_periodic_save(s)   # map change: persist now
				break


func _flush_outboxes() -> void:
	for s: ZoneSession in sessions.values():
		_flush(s)


func _flush(s: ZoneSession) -> void:
	if s.state != ZoneSession.State.PLAY:
		s.outbox.clear()
		return
	if not s.outbox.is_empty():
		s.send({"op": "ev", "list": s.outbox})
		s.outbox = []
	if s.me_dirty:
		s.me_dirty = false
		s.send({"op": "me", "me": _me(zones[s.zone], s.pid)})


func _send_snapshots() -> void:
	for map_id: String in zones:
		var z: WorldSim = zones[map_id]
		if z.players.is_empty():
			continue
		var rows := _rows(z)
		for s: ZoneSession in sessions.values():
			if s.state != ZoneSession.State.PLAY or s.zone != map_id:
				continue
			var fresh: Array = []
			for e: SimEntity in z.entities.values():
				if not s.known.has(e.id):
					fresh.append(_entity_info(z, e))
					s.known[e.id] = true
			var gone: Array = []
			for id: int in s.known.keys():
				if not z.entities.has(id):
					gone.append(id)
					s.known.erase(id)
			var msg := {"op": "snap", "time": z.time, "rows": rows}
			if not fresh.is_empty():
				msg["new"] = fresh
			if not gone.is_empty():
				msg["gone"] = gone
			s.send(msg)


# ---------------------------------------------------------------- persistence

func _periodic_save(s: ZoneSession) -> void:
	if s.saving or s.state != ZoneSession.State.PLAY:
		return
	s.saving = true
	s.next_save_at = _now + float(cfg.get("save_interval", 30))
	var data := (zones[s.zone] as WorldSim).save_player(s.pid)
	var r: Dictionary = await backend.save(s.character_id, server_id, data, float(cfg.get("lease_seconds", 90)))
	s.saving = false
	if r.ok:
		_stats.saves += 1
	else:
		_stats.save_errors += 1
		_log("[server] save failed for %s: %s" % [s.char_name, str(r.error)])
		if str(r.error) == "lease_lost":
			_kick(s, 1008, "lease_lost")   # another server owns the character now


## Removes the player from its zone and writes the final save (logout,
## disconnect, replaced, shutdown).
func _leave(s: ZoneSession, reason: String) -> void:
	if s.state == ZoneSession.State.PLAY and zones.has(s.zone):
		var data := (zones[s.zone] as WorldSim).remove_player(s.pid)
		s.pid = -1
		s.close(1000, reason)
		if not data.is_empty():
			var r: Dictionary = await backend.release(s.character_id, server_id, data)
			_log("[server] %s left (%s), saved: %s" % [s.char_name, reason, "ok" if r.ok else str(r.error)])
			if r.ok:
				_stats.saves += 1
			else:
				_stats.save_errors += 1
	else:
		s.close(1000, reason)


func _on_disconnect(s: ZoneSession, reason: String) -> void:
	if s.state == ZoneSession.State.PLAY:
		_leave(s, reason)
	else:
		s.state = ZoneSession.State.CLOSED


func _kick(s: ZoneSession, code: int, reason: String) -> void:
	if s.state == ZoneSession.State.PLAY:
		_log("[server] kicking %s: %s" % [s.char_name, reason])
		_leave(s, reason)
	else:
		s.close(code, reason)


func _heartbeat(status: String) -> void:
	await backend.heartbeat({"id": server_id, "name": str(cfg.get("server_name", server_id)), "url": str(cfg.get("public_url", "")),
		"region": str(cfg.get("region", "local")), "maps": zones.keys(), "status": status, "players": player_count(),
		"max_players": int(cfg.get("max_players", 50))})


func stats() -> Dictionary:
	var out := _stats.duplicate()
	out["players"] = player_count()
	out["sessions"] = sessions.size()
	return out
