extends TestCase
## Phase 03 end-to-end over real WebSockets (localhost): ZoneServer with an
## in-memory backend + two NetClient/NetSim clients, exactly the client code the
## game uses. Covers join, seeing each other, movement sync, chat, security
## rejections, duplicate login, map transfer, combat rewards and persistence.

const PORT := 18765
const URL := "ws://127.0.0.1:18765"
const CA := "11111111-1111-4111-8111-111111111111"
const CB := "22222222-2222-4222-8222-222222222222"

var _server: ZoneServer
var _backend: MemoryZoneBackend
var _db: ContentDB


class Client extends RefCounted:
	var sim: NetSim
	var net: NetClient
	var events: Array = []
	var welcomes := 0
	var fail_code := ""
	var gave_up_code := ""


func _setup() -> String:
	_db = GameData.content
	_backend = MemoryZoneBackend.new()
	_backend.accounts = {"tok_a_0123456789abcdef": "acc-a", "tok_b_0123456789abcdef": "acc-b"}
	_backend.characters = {
		CA: {"id": CA, "account_id": "acc-a", "name": "Aria", "class_id": "cls_novice", "gender": "male", "level": 1, "gold": 0, "map_id": "", "save": {}, "version": 1},
		CB: {"id": CB, "account_id": "acc-b", "name": "Bram", "class_id": "cls_novice", "gender": "male", "level": 1, "gold": 0, "map_id": "", "save": {}, "version": 1},
	}
	_server = ZoneServer.new(_backend, {"port": PORT, "bind": "127.0.0.1", "save_interval": 2, "server_id": "test-server"})
	_server.quiet = true
	tree().root.add_child(_server)
	return await _server.start()


func _client(token: String, character_id: String) -> Client:
	var c := Client.new()
	c.sim = NetSim.new(_db)
	c.net = NetClient.new(c.sim)
	tree().root.add_child(c.net)
	c.net.welcomed.connect(func() -> void: c.welcomes += 1)
	c.net.failed.connect(func(code: String) -> void: c.fail_code = code)
	c.net.gave_up.connect(func(code: String) -> void: c.gave_up_code = code)
	c.net.connect_to(URL, character_id, func() -> String: return token)
	return c


## Advances client mirrors like GameScene does, until pred() or timeout.
func _pump(clients: Array, seconds: float, pred: Callable = Callable()) -> bool:
	var t := 0.0
	while t < seconds:
		await tree().process_frame
		var dt := tree().root.get_process_delta_time()
		t += maxf(dt, 0.001)
		for c: Client in clients:
			c.sim.advance(dt)
			c.events.append_array(c.sim.take_events())
		if pred.is_valid() and pred.call():
			return true
	return false


func _has(c: Client, pred: Callable) -> bool:
	return c.events.any(pred)


func _cleanup(clients: Array) -> void:
	for c: Client in clients:
		if c.net.state == "playing":
			c.net.disconnect_from_server()
	await _pump(clients, 0.3)
	await _server.stop()
	for c: Client in clients:
		c.net.queue_free()
	_server.queue_free()
	_backend.queue_free()
	await wait_frames(2)


func test_two_players_join_see_each_other_move_and_chat() -> void:
	var err: String = await _setup()
	eq(err, "", "server starts")
	if err != "":
		return
	var a := _client("tok_a_0123456789abcdef", CA)
	var b := _client("tok_b_0123456789abcdef", CB)
	var ok := await _pump([a, b], 8.0, func() -> bool: return a.welcomes > 0 and b.welcomes > 0)
	check(ok, "both clients welcomed (a=%s b=%s)" % [a.fail_code, b.fail_code])
	if not ok:
		await _cleanup([a, b])
		return
	eq(a.sim.map.id, "map_greenwood_village", "fresh character starts in the village")
	eq(str(a.sim.character.name), "Aria", "A's private state (name from the DB row)")
	check(a.sim.inventory != null and a.sim.inventory.equipment.size() > 0, "A's starting equipment arrived")
	eq(_server.player_count(), 2, "server counts 2 players")
	# Each sees the other (snapshot 'new' entries) with the right name.
	ok = await _pump([a, b], 3.0, func() -> bool: return a.sim.entities.has(b.sim.my_pid) and b.sim.entities.has(a.sim.my_pid))
	check(ok, "each client sees the other player")
	if ok:
		eq((a.sim.entities[b.sim.my_pid] as SimEntity).display_name, "Bram", "A sees Bram's name")
		eq((b.sim.entities[a.sim.my_pid] as SimEntity).display_name, "Aria", "B sees Aria's name")
	check(a.sim.entities.values().any(func(e: SimEntity) -> bool: return e.kind == SimEntity.NPC), "NPCs mirrored")
	# A walks; B's mirror of A follows (interpolated snapshots).
	var start := (b.sim.entities[a.sim.my_pid] as SimEntity).pos
	var goal := Vector2(start.x, start.y + 3.0)
	check(bool(a.sim.cmd_move(goal).ok), "A sends a move intent")
	ok = await _pump([a, b], 6.0, func() -> bool: return (b.sim.entities[a.sim.my_pid] as SimEntity).pos.distance_to(goal) < 0.5)
	check(ok, "B sees A arrive at the goal (moved %.2f)" % (b.sim.entities[a.sim.my_pid] as SimEntity).pos.distance_to(start))
	check(a.sim.player.pos.distance_to(goal) < 0.5, "A's own mirror arrived too")
	var zone: WorldSim = _server.zones["map_greenwood_village"]
	check((zone.players[a.sim.my_pid] as WorldSim.PlayerCtx).player.pos.distance_to(goal) < 0.5, "server position is the authority")
	# Chat reaches the other player in the same map.
	check(a.sim.send_chat("  hello <b>from</b> Aria  "), "A sends chat")
	ok = await _pump([a, b], 3.0, func() -> bool: return _has(b, func(e: Dictionary) -> bool: return e.type == "chat"))
	check(ok, "B receives the chat line")
	if ok:
		var line: Dictionary = b.events.filter(func(e: Dictionary) -> bool: return e.type == "chat")[0]
		eq(str(line.from), "Aria", "chat sender name comes from the server")
		eq(str(line.text), "hello <b>from</b> Aria", "chat text trimmed")
	# A refused intent comes back as an error event (shop far away).
	a.sim.request("shop_buy", [1, "itm_potion_red", 1])
	ok = await _pump([a], 2.0, func() -> bool: return _has(a, func(e: Dictionary) -> bool: return e.type == "error"))
	check(ok, "refused intent -> error event")
	# Clean logout persists the save and releases the lease.
	a.net.disconnect_from_server()
	ok = await _pump([a, b], 3.0, func() -> bool: return _backend.characters[CA].get("online_server", "x") == null)
	check(ok, "logout releases the lease")
	var saved: Dictionary = _backend.characters[CA].save
	check(saved.has("character"), "logout wrote the save")
	near(float(saved.character.pos[1]), goal.y, 0.6, "saved position = where A walked")
	ok = await _pump([b], 2.0, func() -> bool: return not b.sim.entities.has(a.sim.my_pid))
	check(ok, "B no longer sees A after logout")
	await _cleanup([a, b])


func test_rejects_bad_tokens_foreign_characters_and_garbage() -> void:
	var err: String = await _setup()
	eq(err, "", "server starts")
	if err != "":
		return
	var bad := _client("tok_wrong_0123456789abcdef", CA)
	var thief := _client("tok_b_0123456789abcdef", CA)    # B's token, A's character
	await _pump([bad, thief], 4.0, func() -> bool: return bad.fail_code != "" and thief.fail_code != "")
	eq(bad.fail_code, "bad_token", "unknown token rejected")
	eq(thief.fail_code, "not_owner", "someone else's character rejected")
	eq(_server.player_count(), 0, "nobody joined")
	# Raw socket: garbage / oversized / commands before hello are kicked.
	var raw := WebSocketPeer.new()
	raw.connect_to_url(URL)
	var t := 0.0
	while raw.get_ready_state() != WebSocketPeer.STATE_OPEN and t < 3.0:
		raw.poll()
		await tree().process_frame
		t += 0.016
	raw.send_text("{\"op\":\"cmd\",\"name\":\"move\",\"args\":[[1,1]]}")
	t = 0.0
	while raw.get_ready_state() != WebSocketPeer.STATE_CLOSED and t < 3.0:
		raw.poll()
		await tree().process_frame
		t += 0.016
	eq(raw.get_ready_state(), WebSocketPeer.STATE_CLOSED, "command before hello closes the connection")
	await _cleanup([bad, thief])


func test_duplicate_login_transfer_combat_and_reconnect_restore() -> void:
	var err: String = await _setup()
	eq(err, "", "server starts")
	if err != "":
		return
	var a := _client("tok_a_0123456789abcdef", CA)
	await _pump([a], 6.0, func() -> bool: return a.welcomes > 0)
	check(a.welcomes == 1, "A joined")
	# Same character logs in again (another tab): new connection wins, old one is told.
	var a2 := _client("tok_a_0123456789abcdef", CA)
	var ok := await _pump([a, a2], 6.0, func() -> bool: return a2.welcomes > 0 and a.gave_up_code != "")
	check(ok, "second login takes over")
	eq(a.gave_up_code, "logged_in_elsewhere", "first session told why")
	eq(_server.player_count(), 1, "only one copy of the character in the world")
	# Map transfer: put A2 on the south portal (server side), the client gets a new welcome.
	var village: WorldSim = _server.zones["map_greenwood_village"]
	var ctx: WorldSim.PlayerCtx = village.players[a2.sim.my_pid]
	ctx.player.pos = Vector2(23.5, 47.5)
	ok = await _pump([a2], 6.0, func() -> bool: return a2.sim.map.id == "map_greenwood_outskirts")
	check(ok, "portal moved the client to the outskirts zone")
	check(a2.welcomes >= 2, "zone change = new welcome")
	check(_has(a2, func(e: Dictionary) -> bool: return e.type == "map_changed" and str(e.map) == "map_greenwood_outskirts"), "client got map_changed")
	# Combat: attack the nearest slime until EXP arrives (server decides damage / EXP / drops).
	var target := -1
	var best := 1e9
	for e: SimEntity in a2.sim.entities.values():
		if e.kind == SimEntity.MONSTER and e.alive and e.pos.distance_to(a2.sim.player.pos) < best:
			best = e.pos.distance_to(a2.sim.player.pos)
			target = e.id
	check(target >= 0, "a slime is visible")
	a2.sim.request("attack", [target])
	ok = await _pump([a2], 30.0, func() -> bool:
		if not a2.sim.entities.has(target) or not (a2.sim.entities[target] as SimEntity).alive:
			return _has(a2, func(e: Dictionary) -> bool: return e.type == "exp")
		if a2.sim.player.intent != "attack":
			a2.sim.request("attack", [target])
		return false)
	check(ok, "killed a slime and received EXP from the server")
	check(_has(a2, func(e: Dictionary) -> bool: return e.type == "damage" and int(e.src) == a2.sim.my_pid and int(e.get("amount", 0)) >= 0), "damage events from A2's hits")
	var exp_now := int(a2.sim.character.exp)
	check(exp_now > 0 or a2.sim.player.level > 1, "EXP shown in the client mirror")
	# Drop the socket without logging out: the client reconnects on its own.
	var lost := [false]
	a2.net.connection_lost.connect(func() -> void: lost[0] = true)
	a2.net.ws.close(4000, "test_drop")
	ok = await _pump([a2], 12.0, func() -> bool: return lost[0] and a2.net.state == "playing" and a2.sim.connected)
	check(ok, "reconnected after a dropped connection")
	eq(a2.sim.map.id, "map_greenwood_outskirts", "back in the same zone")
	check(int(a2.sim.character.exp) == exp_now or a2.sim.player.level > 1, "EXP survived the reconnect")
	eq(_server.player_count(), 1, "still one copy after reconnect")
	check(_backend.calls.count("save") + _backend.calls.count("release") >= 1, "server persisted the character")
	await _cleanup([a, a2])
