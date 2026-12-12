class_name NetSim
extends WorldSim
## Client-side mirror of a zone on the server (Phase 03). Same queries as
## WorldSim, so GameScene and the HUD work unchanged, but NO rules run here:
## * tick() does nothing; positions come from server snapshots and are
##   interpolated (render time = server time - interp_delay).
## * cmd_* / request() only send intents; results come back as events.
## * Events are released when the interpolated view reaches their time, so
##   animations line up with the positions on screen.

signal outgoing(msg: Dictionary)   ## NetClient sends these

const MAX_SNAPS := 12

var my_pid := -1
var server_id := ""
var snapshot_rate := 15
var interp_delay := 0.14
var connected := false
var chat_log: Array = []

var _clock := 0.0
var _offset := 0.0
var _have_offset := false
var _snaps: Array = []          ## [{time, rows: {id: row}}] oldest first
var _pending: Array = []        ## events waiting for render time
var _seq := 0
var _render_time := 0.0


func _init(p_db: ContentDB) -> void:
	super(p_db)


func tick() -> void:
	pass   # the server simulates


func to_save() -> Dictionary:
	return {}   # the server saves online characters


# =========================================================================
# Incoming messages (NetClient -> apply)
# =========================================================================

func apply(msg: Dictionary) -> void:
	match str(msg.get("op", "")):
		"welcome":
			_on_welcome(msg)
		"snap":
			_on_snapshot(msg)
		"ev":
			for ev: Variant in msg.get("list", []):
				if ev is Dictionary:
					_pending.append(ev)
		"me":
			_apply_me(msg.get("me", {}))
		"res":
			if not bool(msg.get("ok", true)):
				_emit_now({"type": "error", "error": str(msg.get("error", ""))})
		"chat":
			var line := {"type": "chat", "ch": str(msg.get("ch", "map")), "from": str(msg.get("from", "")), "text": str(msg.get("text", ""))}
			chat_log.append(line)
			if chat_log.size() > 100:
				chat_log.pop_front()
			_emit_now(line)
		"error":
			_emit_now({"type": "net_error", "code": str(msg.get("code", ""))})


func _on_welcome(msg: Dictionary) -> void:
	var map_id := str(msg.get("map", ""))
	if not db.maps.has(map_id):
		_emit_now({"type": "net_error", "code": "unknown_map"})
		return
	server_id = str(msg.get("server", ""))
	snapshot_rate = maxi(1, int(msg.get("snapshot_rate", 15)))
	interp_delay = 2.0 / float(snapshot_rate) + 0.01
	map = MapDef.from_dict(db.maps[map_id])
	entities.clear()
	loot.clear()
	_snaps.clear()
	_pending.clear()
	_have_offset = false
	my_pid = int(msg.get("pid", -1))
	for info: Variant in msg.get("entities", []):
		if info is Dictionary:
			_add_entity(info as Dictionary)
	for l: Variant in msg.get("loot", []):
		if l is Dictionary:
			var ld := l as Dictionary
			loot[int(ld.id)] = {"id": int(ld.id), "item": ld.item, "pos": ld.pos, "owner": int(ld.get("owner", 0))}
	player = entities.get(my_pid, null)
	if player == null:
		player = SimEntity.new()
		player.id = my_pid
		player.kind = SimEntity.PLAYER
		entities[my_pid] = player
	_apply_me(msg.get("me", {}))
	_on_snapshot({"time": float(msg.get("time", 0.0)), "rows": msg.get("rows", [])})
	time = float(msg.get("time", 0.0))
	connected = true
	_emit_now({"type": "map_changed", "map": map_id})


func _add_entity(info: Dictionary) -> void:
	var e := SimEntity.new()
	e.id = int(info.get("id", 0))
	e.kind = str(info.get("kind", ""))
	e.def_id = str(info.get("def", ""))
	e.level = int(info.get("level", 1))
	e.net_max_hp = maxi(1, int(info.get("max_hp", 1)))
	e.hp = int(info.get("hp", e.net_max_hp))
	e.alive = bool(info.get("alive", true))
	e.facing = str(info.get("facing", "SE"))
	e.display_name = str(info.get("name", ""))
	var p: Variant = info.get("pos", Vector2.ZERO)
	e.pos = p if p is Vector2 else Vector2.ZERO
	e.prev_pos = e.pos
	match e.kind:
		SimEntity.PLAYER:
			e.radius = 0.25
			e.mover = MovementModel.from_config(_move_cfg, _iso)
			var cls: Dictionary = db.classes.get(e.def_id, db.classes.get("cls_novice", {}))
			e.stats = StatBlock.for_class(cls, e.level, _limits)
		SimEntity.MONSTER:
			var rec := db.monster(e.def_id)
			e.radius = float(rec.get("radius", 0.3))
			e.stats = StatBlock.new(rec.get("stats", {}), _limits)
		_:
			e.radius = 0.35
	entities[e.id] = e


func _on_snapshot(msg: Dictionary) -> void:
	var t := float(msg.get("time", 0.0))
	for info: Variant in msg.get("new", []):
		if info is Dictionary and not entities.has(int((info as Dictionary).get("id", 0))):
			_add_entity(info as Dictionary)
	for id: Variant in msg.get("gone", []):
		if int(id) != my_pid:
			entities.erase(int(id))
	var rows := {}
	for r: Variant in msg.get("rows", []):
		if r is Array and (r as Array).size() >= 9:
			rows[int(r[0])] = r
	if not _snaps.is_empty() and t <= float(_snaps.back().time):
		return   # out of order / duplicate
	_snaps.append({"time": t, "rows": rows})
	while _snaps.size() > MAX_SNAPS:
		_snaps.pop_front()
	var sample := t - _clock
	if not _have_offset or absf(sample - _offset) > 0.5:
		_offset = sample
		_have_offset = true
	else:
		_offset += (sample - _offset) * 0.1
	# Latest authoritative values (not interpolated): hp, alive, max hp.
	for id: int in rows:
		var e: SimEntity = entities.get(id, null)
		if e == null:
			continue
		var r: Array = rows[id]
		e.hp = int(r[6])
		e.net_max_hp = maxi(1, int(r[7]))
		e.alive = (int(r[8]) & 1) != 0
		if e.mover != null:
			e.mover.running = (int(r[8]) & 2) != 0


func _apply_me(me: Variant) -> void:
	if not me is Dictionary or (me as Dictionary).is_empty() or player == null:
		return
	var d := me as Dictionary
	var c: Dictionary = d.get("character", {})
	character = {"name": str(c.get("name", "")), "class_id": str(c.get("class_id", "cls_novice")), "exp": int(c.get("exp", 0)), "gold": int(c.get("gold", 0))}
	if inventory == null:
		inventory = Inventory.new(db, int(db.b("inventory", "slots", 40)))
	inventory.load_dict(d.get("inventory", {}), [])
	player.level = int(d.get("level", player.level))
	var cls: Dictionary = db.classes.get(str(character.class_id), db.classes.get("cls_novice", {}))
	player.stats = StatBlock.for_class(cls, player.level, _limits)
	player.stats.set_equipment(inventory.equipment_bonus())
	player.hp = int(d.get("hp", player.hp))
	player.mp = int(d.get("mp", player.mp))
	player.net_max_hp = maxi(1, int(d.get("max_hp", player.max_hp())))
	player.alive = bool(d.get("alive", player.alive))
	player.display_name = str(character.name)


# =========================================================================
# Time: interpolation between snapshots
# =========================================================================

func advance(delta: float) -> float:
	_clock += delta
	if _snaps.is_empty():
		return 1.0
	_render_time = _clock + _offset - interp_delay
	time = _render_time
	var i1 := 0
	while i1 < _snaps.size() and float(_snaps[i1].time) <= _render_time:
		i1 += 1
	var s0: Dictionary
	var s1: Dictionary
	var alpha := 1.0
	if i1 >= _snaps.size():
		s0 = _snaps.back()
		s1 = s0
	elif i1 == 0:
		s0 = _snaps[0]
		s1 = s0
	else:
		s0 = _snaps[i1 - 1]
		s1 = _snaps[i1]
		alpha = clampf((_render_time - float(s0.time)) / maxf(0.001, float(s1.time) - float(s0.time)), 0.0, 1.0)
	var rows0: Dictionary = s0.rows
	var rows1: Dictionary = s1.rows
	for id: int in rows1:
		var e: SimEntity = entities.get(id, null)
		if e == null:
			continue
		var r1: Array = rows1[id]
		var p1 := Vector2(float(r1[1]), float(r1[2]))
		var p0 := p1
		if rows0.has(id):
			var r0: Array = rows0[id]
			p0 = Vector2(float(r0[1]), float(r0[2]))
		if p0.distance_to(p1) > 3.0:
			p0 = p1   # respawn / teleport: jump, do not slide
		e.prev_pos = p0
		e.pos = p1
		e.velocity = Vector2(float(r1[3]), float(r1[4]))
		e.facing = NetCodec.dir_name(int(r1[5]))
	_release_events()
	return alpha


func _release_events() -> void:
	while not _pending.is_empty():
		var ev: Dictionary = _pending[0]
		# Release when the picture reaches the event's moment (never hold > 0.3 s).
		if float(ev.get("t", 0.0)) > _render_time + 0.02 and float(ev.get("t", 0.0)) - _render_time < 0.3:
			break
		_pending.pop_front()
		_apply_event(ev)
		_emit_now(ev)


## State changes carried by events (so views see them before the next snapshot).
func _apply_event(ev: Dictionary) -> void:
	match str(ev.get("type", "")):
		"damage":
			var t: SimEntity = entities.get(int(ev.get("dst", -1)), null)
			if t != null and ev.has("hp"):
				t.hp = int(ev.hp)
		"death":
			var d: SimEntity = entities.get(int(ev.get("entity", -1)), null)
			if d != null:
				d.alive = false
				d.velocity = Vector2.ZERO
			if player != null and player.intent == "attack" and player.target_id == int(ev.get("entity", -1)):
				player.intent = ""
		"respawn":
			var r: SimEntity = entities.get(int(ev.get("entity", -1)), null)
			if r != null:
				r.alive = true
				r.hp = r.max_hp()
		"player_respawn":
			if player != null:
				player.alive = true
				player.hp = int(ev.get("hp", player.hp))
		"heal":
			var h: SimEntity = entities.get(int(ev.get("entity", -1)), null)
			if h != null:
				h.hp = int(ev.get("hp", h.hp))
		"loot_spawn":
			loot[int(ev.loot)] = {"id": int(ev.loot), "item": ev.item, "pos": ev.pos, "owner": int(ev.get("owner", 0))}
		"loot_remove":
			loot.erase(int(ev.loot))
		"regen", "item_used", "healed_by_npc":
			if player != null:
				player.hp = int(ev.get("hp", player.hp))
				player.mp = int(ev.get("mp", player.mp))
		"exp", "gold", "shop_bought", "shop_sold", "teleport":
			if ev.has("exp"):
				character.exp = int(ev.exp)
			if ev.has("gold"):
				character.gold = int(ev.gold)
		"level_up":
			if player != null:
				player.level = int(ev.level)
		"npc_dialogue", "pickup":
			if player != null and player.intent in ["interact", "pickup"]:
				player.intent = ""


func _emit_now(ev: Dictionary) -> void:
	if _events.size() < MAX_EVENTS:
		_events.append(ev)


# =========================================================================
# Outgoing intents
# =========================================================================

## Sends an intent. Returns ok at once; refusals come back as "error" events.
func request(name: String, args: Array = []) -> Dictionary:
	if not COMMANDS.has(name):
		return _fail("unknown_command")
	if not connected:
		return _fail("not_connected")
	if player != null and not player.alive and name in ["move", "attack", "pickup", "interact", "use_item", "equip", "unequip", "drop_item"]:
		return _fail("dead")
	var wire: Array = []
	for a: Variant in args:
		wire.append([snappedf((a as Vector2).x, 0.001), snappedf((a as Vector2).y, 0.001)] if a is Vector2 else a)
	_seq += 1
	outgoing.emit({"op": "cmd", "name": name, "args": wire, "seq": _seq})
	if player != null:
		match name:
			"move":
				player.intent = "move"
			"attack", "pickup", "interact":
				player.intent = name
				player.target_id = int(args[0])
			"stop", "set_input":
				if name == "stop" or (args[0] is Vector2 and args[0] != Vector2.ZERO):
					player.intent = ""
	return _ok()


func cmd_move(world_pos: Vector2) -> Dictionary:
	if not map.contains(world_pos):
		return _fail("out_of_map")
	return request("move", [world_pos])


func cmd_set_input(world_dir: Vector2) -> Dictionary:
	return request("set_input", [world_dir.limit_length(1.0)])


func cmd_set_running(on: bool) -> void:
	if player != null and player.mover != null and player.mover.running == on:
		return
	if player != null and player.mover != null:
		player.mover.running = on
	request("set_running", [on])


func send_chat(text: String) -> bool:
	var t := NetCodec.clean_chat(text)
	if t.is_empty() or not connected:
		return false
	outgoing.emit({"op": "chat", "text": t})
	return true


func is_online() -> bool:
	return true
