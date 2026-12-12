class_name ZoneSession
extends RefCounted
## One connected client on the zone server (state + rate limits). No game rules.

enum State { CONNECTING, HELLO, AUTH, PLAY, CLOSED }

var id := 0
var ws: WebSocketPeer
var address := ""
var state := State.CONNECTING
var created_at := 0.0
var last_msg_at := 0.0

var account_id := ""
var character_id := ""
var char_name := ""
var zone := ""             ## map id of the zone the character is in
var pid := -1              ## player entity id inside that zone
var known: Dictionary = {} ## entity ids this client has been told about
var outbox: Array = []     ## events queued this frame
var me_dirty := true
var saving := false
var next_save_at := 0.0
var close_reason := ""

# token buckets
var _cmd_tokens := 0.0
var _chat_tokens := 0.0
var _last_refill := 0.0
var dropped := 0


func _init(p_id: int, p_ws: WebSocketPeer, p_address: String, now: float, limits: Dictionary) -> void:
	id = p_id
	ws = p_ws
	address = p_address
	created_at = now
	last_msg_at = now
	_last_refill = now
	_cmd_tokens = float(limits.get("cmd_burst", 60))
	_chat_tokens = float(limits.get("chat_burst", 3))


func send(msg: Dictionary) -> void:
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(NetCodec.pack(msg))


func close(code: int, reason: String) -> void:
	if state == State.CLOSED:
		return
	close_reason = reason
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		send({"op": "error", "code": reason})
		ws.close(code, reason)
	state = State.CLOSED


## Token bucket: false when the client is sending faster than allowed.
func allow(kind: String, now: float, limits: Dictionary) -> bool:
	var dt := now - _last_refill
	_last_refill = now
	_cmd_tokens = minf(float(limits.get("cmd_burst", 60)), _cmd_tokens + dt * float(limits.get("cmd_per_second", 30)))
	_chat_tokens = minf(float(limits.get("chat_burst", 3)), _chat_tokens + dt * float(limits.get("chat_per_second", 0.5)))
	if kind == "chat":
		if _chat_tokens < 1.0:
			return false
		_chat_tokens -= 1.0
		return true
	if _cmd_tokens < 1.0:
		dropped += 1
		return false
	_cmd_tokens -= 1.0
	return true
