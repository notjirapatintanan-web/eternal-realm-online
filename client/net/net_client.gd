class_name NetClient
extends Node
## WebSocket connection to a zone server (browser-safe: WebSocketPeer, no
## threads). Feeds every server message into a NetSim and sends its intents.
## Reconnects on its own after an unexpected drop (the server keeps the lease,
## so the same character comes back where the server last saved / held it).

signal welcomed()                       ## first welcome and every zone change
signal failed(code: String)             ## could not join (auth / full / protocol ...)
signal connection_lost()                ## dropped; reconnecting
signal reconnected()
signal gave_up(code: String)            ## reconnect attempts exhausted / fatal error

const PING_INTERVAL := 5.0
const CONNECT_TIMEOUT := 10.0
const RECONNECT_DELAYS := [1.0, 2.0, 4.0, 8.0, 15.0]
const FATAL := ["replaced", "bad_token", "not_owner", "no_character", "protocol_mismatch", "already_online", "logged_in_elsewhere", "server_full", "lease_lost"]

var sim: NetSim
var url := ""
var character_id := ""
var token_provider: Callable           ## () -> String (fresh access token; may await)
var ws: WebSocketPeer
var state := "idle"                     ## idle | connecting | hello | playing | waiting_retry | closed
var last_error := ""
var rtt_ms := -1.0

var _t := 0.0
var _ping_t := 0.0
var _connect_started := 0.0
var _retry := 0
var _retry_at := 0.0
var _ever_welcomed := false
var _want_close := false


func _init(p_sim: NetSim) -> void:
	sim = p_sim
	sim.outgoing.connect(_send)


func connect_to(p_url: String, p_character_id: String, p_token_provider: Callable) -> void:
	url = p_url
	character_id = p_character_id
	token_provider = p_token_provider
	_want_close = false
	_retry = 0
	_open()


func _open() -> void:
	ws = WebSocketPeer.new()
	ws.inbound_buffer_size = 1 << 20
	ws.max_queued_packets = 4096
	var err := ws.connect_to_url(url)
	_connect_started = _t
	if err != OK:
		_on_closed("connect_failed")
		return
	state = "connecting"


## Clean logout: the server saves and releases the character.
func disconnect_from_server() -> void:
	_want_close = true
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(NetCodec.pack({"op": "bye"}))
		ws.close(1000, "logout")
	state = "closed"
	sim.connected = false


func _send(msg: Dictionary) -> void:
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN and state == "playing":
		ws.send_text(NetCodec.pack(msg))


func _process(delta: float) -> void:
	_t += delta
	if state == "waiting_retry":
		if _t >= _retry_at:
			_open()
		return
	if ws == null or state in ["idle", "closed"]:
		if ws != null:
			ws.poll()
		return
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_CLOSED:
		_drain()   # the server's last words (e.g. an error code) arrive just before the close
		var reason := ws.get_close_reason()
		_on_closed(reason if not reason.is_empty() else "connection_closed")
		return
	if st == WebSocketPeer.STATE_CONNECTING:
		if _t - _connect_started > CONNECT_TIMEOUT:
			ws.close()
			_on_closed("connect_timeout")
		return
	if st != WebSocketPeer.STATE_OPEN:
		return
	if state == "connecting":
		state = "hello"
		_send_hello()
	_drain()
	if state == "playing":
		_ping_t += delta
		if _ping_t >= PING_INTERVAL:
			_ping_t = 0.0
			ws.send_text(NetCodec.pack({"op": "ping", "c": Time.get_ticks_msec()}))


func _drain() -> void:
	while ws != null and ws.get_available_packet_count() > 0:
		var msg := NetCodec.unpack(ws.get_packet().get_string_from_utf8())
		if not msg.is_empty():
			_on_message(msg)


func _send_hello() -> void:
	var token: String = await token_provider.call()
	if ws == null or ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	ws.send_text(NetCodec.pack({"op": "hello", "protocol": NetCodec.PROTOCOL, "token": token, "character_id": character_id}))


func _on_message(msg: Dictionary) -> void:
	var op := str(msg.get("op", ""))
	match op:
		"welcome":
			state = "playing"
			_ping_t = PING_INTERVAL   # measure latency right away
			var again := _ever_welcomed
			_ever_welcomed = true
			_retry = 0
			sim.apply(msg)
			welcomed.emit()
			if again and last_error != "":
				last_error = ""
				reconnected.emit()
		"pong":
			rtt_ms = float(Time.get_ticks_msec() - int(msg.get("c", 0)))
		"error":
			last_error = str(msg.get("code", "error"))
			sim.apply(msg)
		_:
			sim.apply(msg)


func _on_closed(reason: String) -> void:
	sim.connected = false
	if _want_close:
		state = "closed"
		return
	var code := last_error if not last_error.is_empty() else reason
	if code in FATAL or not _ever_welcomed:
		state = "closed"
		if _ever_welcomed:
			gave_up.emit(code)
		else:
			failed.emit(code)
		return
	if _retry >= RECONNECT_DELAYS.size():
		state = "closed"
		gave_up.emit(code)
		return
	if _retry == 0:
		connection_lost.emit()
	last_error = code
	_retry_at = _t + float(RECONNECT_DELAYS[_retry])
	_retry += 1
	state = "waiting_retry"
