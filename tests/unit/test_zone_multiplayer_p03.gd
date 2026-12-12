extends TestCase
## Phase 03: WorldSim as a multi-player zone (the code the zone server runs).

const VILLAGE := "map_greenwood_village"
const OUTSKIRTS := "map_greenwood_outskirts"


func _zone(db: ContentDB, map_id: String) -> WorldSim:
	var z := WorldSim.new(db, 99)
	check(z.open_zone(map_id), "open_zone " + map_id)
	return z


func _join(z: WorldSim, db: ContentDB, char_name: String) -> int:
	var data := WorldSim.new_character_data(db, char_name)
	data.character["map"] = z.map.id
	var r := z.add_player(data)
	return int(r.pid)


func _run(z: WorldSim, seconds: float, pred: Callable = Callable()) -> Array:
	var evs: Array = []
	for i in int(seconds / z.tick_dt):
		z.tick()
		evs.append_array(z.take_events())
		if pred.is_valid() and pred.call():
			break
	return evs


func test_two_players_share_a_zone_with_private_state() -> void:
	var db := ContentDB.load_dir()
	var z := _zone(db, VILLAGE)
	check(z.players.is_empty(), "zone starts empty")
	var npcs := z.entities.size()
	check(npcs > 0, "zone has NPCs / monsters without players")
	var a := _join(z, db, "Aria")
	var b := _join(z, db, "Bram")
	check(a != b and z.players.has(a) and z.players.has(b), "two players in one zone")
	eq(z.entities.size(), npcs + 2, "both players are entities")
	eq((z.players[a] as WorldSim.PlayerCtx).character.name, "Aria", "ctx A name")
	eq((z.players[b] as WorldSim.PlayerCtx).character.name, "Bram", "ctx B name")
	z.take_events()
	# A moves, B does not: personal routing + independent movement.
	var start_b := (z.players[b] as WorldSim.PlayerCtx).player.pos
	var res := z.cmd(a, "move", [[24.5, 31.0]])
	check(bool(res.ok), "cmd move via network args (array -> Vector2): %s" % str(res))
	_run(z, 3.0)
	var pa := (z.players[a] as WorldSim.PlayerCtx).player.pos
	near(pa.y, 31.0, 0.6, "A walked")
	check((z.players[b] as WorldSim.PlayerCtx).player.pos.distance_to(start_b) < 0.01, "B stayed")
	# Gold belongs to one player only (shop events are personal).
	(z.players[a] as WorldSim.PlayerCtx).character["gold"] = 500
	eq(int((z.players[b] as WorldSim.PlayerCtx).character.gold), 0, "gold is per player")
	# Personal events carry "to"; zone events do not.
	z._use(a)
	z._emit({"type": "gold", "amount": 1})
	z._emit({"type": "damage", "src": 1, "dst": 2})
	var evs := z.take_events()
	eq(int(evs[0].get("to", -1)), a, "personal event addressed")
	check(not evs[1].has("to"), "zone event broadcast")


func test_command_validation_rejects_bad_input() -> void:
	var db := ContentDB.load_dir()
	var z := _zone(db, VILLAGE)
	var a := _join(z, db, "Aria")
	eq(str(z.cmd(a, "give_gold", [100]).error), "unknown_command", "unknown command")
	eq(str(z.cmd(a, "move", ["x"]).error), "bad_args", "string as vector")
	eq(str(z.cmd(a, "move", [[1, 2, 3]]).error), "bad_args", "3-vector")
	eq(str(z.cmd(a, "move", [[NAN, 2]]).error), "bad_args", "NaN")
	eq(str(z.cmd(a, "move", []).error), "bad_args", "missing arg")
	eq(str(z.cmd(a, "attack", [1.5]).error), "bad_args", "non-integer id")
	eq(str(z.cmd(a, "shop_buy", [1, "itm_potion_red", 1e12]).error), "bad_args", "huge qty")
	eq(str(z.cmd(999999, "stop", []).error), "not_in_zone", "unknown player")
	eq(str(z.cmd(a, "unequip", ["x".repeat(100)]).error), "bad_args", "long string")
	check(bool(z.cmd(a, "set_running", [true]).ok), "set_running bool")
	eq(str(z.cmd(a, "set_running", [1]).error), "bad_args", "int is not bool")


func test_monster_targets_nearest_player_and_leave_clears_target() -> void:
	var db := ContentDB.load_dir()
	var z := _zone(db, OUTSKIRTS)
	var a := _join(z, db, "Aria")
	var b := _join(z, db, "Bram")
	var slime: SimEntity = null
	for e: SimEntity in z.entities.values():
		if e.kind == SimEntity.MONSTER:
			slime = e
			break
	check(slime != null, "outskirts has a slime")
	var pa: SimEntity = (z.players[a] as WorldSim.PlayerCtx).player
	var pb: SimEntity = (z.players[b] as WorldSim.PlayerCtx).player
	# A attacks the slime: it retaliates against A (its attacker), not B.
	pa.pos = slime.pos + Vector2(0.6, 0)
	pb.pos = slime.pos + Vector2(4.0, 0)
	pa.prev_pos = pa.pos
	pb.prev_pos = pb.pos
	check(bool(z.cmd(a, "attack", [slime.id]).ok), "A attacks")
	var evs := _run(z, 4.0, func() -> bool: return slime.target_id == a and slime.ai_state in ["chase"])
	check(evs.any(func(e: Dictionary) -> bool: return e.type == "damage" and int(e.src) == a), "A dealt a hit")
	eq(slime.target_id, a, "slime targets its attacker A")
	# A logs out: the save comes back and the slime forgets A.
	var data := z.remove_player(a)
	check(data.has("character") and str(data.character.name) == "Aria", "remove_player returns A's save")
	check(not z.players.has(a) and not z.entities.has(a), "A gone from zone")
	check(slime.target_id != a, "slime target cleared")
	_run(z, 1.0)   # B alone keeps ticking without errors
	check(z.players.has(b), "B still in zone")


func test_portal_transfer_and_save_roundtrip() -> void:
	var db := ContentDB.load_dir()
	var village := _zone(db, VILLAGE)
	var outskirts := _zone(db, OUTSKIRTS)
	var a := _join(village, db, "Aria")
	var ctx: WorldSim.PlayerCtx = village.players[a]
	ctx.character["gold"] = 123
	ctx.inventory.add("itm_potion_red", 2)
	village.take_events()
	# Stand on the south portal (it opens after the arrival cooldown).
	ctx.player.pos = Vector2(23.5, 47.5)
	var evs := _run(village, 3.0, func() -> bool: return not village.players.has(a))
	check(not village.players.has(a), "player left the village zone")
	check(evs.any(func(e: Dictionary) -> bool: return e.type == "transfer" and int(e.get("to", -1)) == a), "transfer event sent to the player")
	var tr_list := village.take_transfers()
	eq(tr_list.size(), 1, "one transfer")
	var t: Dictionary = tr_list[0]
	eq(str(t.map), OUTSKIRTS, "transfer destination")
	eq(WorldSim.resolve_map(db, t.data), OUTSKIRTS, "resolve_map follows the save")
	var r := outskirts.add_player(t.data)
	var ctx2: WorldSim.PlayerCtx = outskirts.players[int(r.pid)]
	eq(int(ctx2.character.gold), 123, "gold kept across zones")
	eq(ctx2.inventory.count("itm_potion_red"), ctx.inventory.count("itm_potion_red"), "items kept across zones")
	var spawn := outskirts.map.spawn_point("from_village")
	check(ctx2.player.pos.distance_to(spawn) < 1.5, "arrived at the destination spawn")
	# Dead save -> respawn map.
	var dead := outskirts.save_player(int(r.pid))
	dead.character["hp"] = 0
	eq(WorldSim.resolve_map(db, dead), str(db.balance.death.respawn_map), "dead save resolves to the respawn map")


func test_netcodec_roundtrip() -> void:
	var msg := {"op": "ev", "list": [{"type": "loot_spawn", "pos": Vector2(1.25, 2.5), "loot": 7, "item": {"id": "x", "qty": 2}}]}
	var back := NetCodec.unpack(NetCodec.pack(msg))
	var ev: Dictionary = back.list[0]
	check(ev.pos is Vector2 and (ev.pos as Vector2).is_equal_approx(Vector2(1.25, 2.5)), "Vector2 survives JSON")
	check(ev.loot is int and int(ev.loot) == 7, "integral numbers come back as int")
	eq(NetCodec.unpack("not json"), {}, "garbage -> empty")
	eq(NetCodec.unpack("[1,2]"), {}, "array -> empty")
	eq(NetCodec.unpack("{\"x\":1}"), {}, "no op -> empty")
	eq(NetCodec.clean_chat("  hi\u0007 there  "), "hi there", "control characters stripped")
	eq(NetCodec.clean_chat("x".repeat(500)).length(), NetCodec.MAX_CHAT, "chat capped")
