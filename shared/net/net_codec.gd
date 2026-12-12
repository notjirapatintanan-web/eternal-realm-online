class_name NetCodec
extends RefCounted
## Wire format of the zone protocol (JSON text frames over WebSocket).
## Shared by the zone server and the client. JSON has no Vector2 and turns
## every number into a float, so values go through encode()/decode():
##   Vector2 -> {"_v": [x, y]}        integral floats -> int on decode.
## Protocol messages are documented in docs/SERVER_ARCHITECTURE.md.

const PROTOCOL := 1
const MAX_CLIENT_MESSAGE := 4096      ## bytes; a client message larger than this closes the connection
const MAX_CHAT := 160                 ## characters

const DIRS := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]


static func encode(v: Variant) -> Variant:
	if v is Vector2:
		var w := v as Vector2
		return {"_v": [snappedf(w.x, 0.001), snappedf(w.y, 0.001)]}
	if v is Dictionary:
		var out := {}
		for k: Variant in (v as Dictionary):
			out[str(k)] = encode((v as Dictionary)[k])
		return out
	if v is Array:
		var a: Array = []
		for x: Variant in (v as Array):
			a.append(encode(x))
		return a
	if v is PackedVector2Array:
		var b: Array = []
		for p: Vector2 in (v as PackedVector2Array):
			b.append(encode(p))
		return b
	if v is StringName:
		return str(v)
	return v


static func decode(v: Variant) -> Variant:
	if v is Dictionary:
		var d := v as Dictionary
		if d.size() == 1 and d.has("_v") and d["_v"] is Array and (d["_v"] as Array).size() == 2:
			return Vector2(float(d["_v"][0]), float(d["_v"][1]))
		var out := {}
		for k: Variant in d:
			out[k] = decode(d[k])
		return out
	if v is Array:
		var a: Array = []
		for x: Variant in (v as Array):
			a.append(decode(x))
		return a
	if v is float and is_finite(v) and float(v) == floorf(float(v)) and absf(float(v)) < 9.0e15:
		return int(v)
	return v


static func pack(msg: Dictionary) -> String:
	return JSON.stringify(encode(msg))


## Parses one message. Returns {} for anything that is not a JSON object with an "op".
static func unpack(text: String) -> Dictionary:
	var j := JSON.new()
	if j.parse(text) != OK:
		return {}
	var parsed: Variant = j.data
	if not parsed is Dictionary or not (parsed as Dictionary).has("op"):
		return {}
	return decode(parsed) as Dictionary


static func dir_index(f: String) -> int:
	return maxi(0, DIRS.find(f))


static func dir_name(i: int) -> String:
	return DIRS[clampi(i, 0, 7)]


## Chat text the server accepts: trimmed, no control characters, length-capped.
static func clean_chat(text: String) -> String:
	var out := ""
	for ch in text.strip_edges():
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			out += ch
	return out.substr(0, MAX_CHAT)
