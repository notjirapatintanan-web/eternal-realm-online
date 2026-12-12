class_name WorldSim
extends RefCounted
## Authoritative gameplay simulation for one map instance (Phase 02: runs locally
## inside the client; Phase 03: the same class runs in the headless zone server).
##
## Contract:
## * The client never changes game state directly. It sends INTENTS through the
##   cmd_* methods; each one is validated here and returns {"ok", "error"}.
## * Results come out as EVENTS (take_events()); the client renders them.
## * Damage, hit/miss/crit, cooldowns, EXP, level, drops, gold, inventory and
##   movement collision are all decided here. Animation timing on the client
##   is cosmetic only.
## * Fixed time step (balance.sim.tick_rate). advance() returns the
##   interpolation alpha for rendering between ticks.

const MAX_EVENTS := 2000
const GOLD_CAP := 2000000000
const REPATH_INTERVAL := 0.4
const WAYPOINT_PASS := 0.2
const STUCK_LIMIT := 0.6
const PORTAL_COOLDOWN := 1.0

var db: ContentDB
var map: MapDef
var rng := RandomNumberGenerator.new()
var tick_dt := 1.0 / 30.0
var time := 0.0
var tick_count := 0
var entities: Dictionary = {}   ## id -> SimEntity
var loot: Dictionary = {}       ## id -> {"id", "item": {id, qty, rarity, bound}, "pos", "owner", "protect_until", "expires"}
var player: SimEntity
var character: Dictionary = {}  ## {name, class_id, gold, exp}
var inventory: Inventory
var item_ready_at := 0.0
var portal_ready_at := 0.0
var _closed_portal_id := ""     ## disabled portal marker the player stands on (notice once per visit)

## Multi-player zone mode (Phase 03, zone server). One WorldSim = one map.
## Every per-player field above (player, character, inventory, item_ready_at,
## portal_ready_at, _closed_portal_id) is the CURRENT player's; _use(pid)
## switches it, so the single-player rules run unchanged for each player.
var multi := false
var players: Dictionary = {}    ## pid (player entity id) -> PlayerCtx
var cur_pid := -1
var _transfers: Array = []      ## [{pid, data}] players that left for another map

## Events only the acting player receives (everything else is seen by the zone).
const PERSONAL_EVENTS := ["map_changed", "portal", "portal_closed", "npc_dialogue", "exp", "exp_lost", "gold",
	"level_up", "stats_changed", "inventory_changed", "pickup", "error", "healed_by_npc", "shop_bought",
	"shop_sold", "teleport", "item_used", "regen", "player_respawn", "transfer"]

## Network command surface: name -> argument types. Anything else is rejected.
const COMMANDS := {
	"move": [TYPE_VECTOR2], "set_input": [TYPE_VECTOR2], "set_running": [TYPE_BOOL],
	"attack": [TYPE_INT], "pickup": [TYPE_INT], "interact": [TYPE_INT], "stop": [],
	"npc_service": [TYPE_INT, TYPE_STRING], "shop_buy": [TYPE_INT, TYPE_STRING, TYPE_INT],
	"shop_sell": [TYPE_INT, TYPE_INT, TYPE_INT], "teleport": [TYPE_INT, TYPE_STRING],
	"use_item": [TYPE_INT], "equip": [TYPE_INT], "unequip": [TYPE_STRING],
	"move_item": [TYPE_INT, TYPE_INT], "split_item": [TYPE_INT, TYPE_INT], "sort_inventory": [],
	"drop_item": [TYPE_INT, TYPE_INT], "respawn": [],
}


class PlayerCtx extends RefCounted:
	var player: SimEntity
	var character: Dictionary
	var inventory: Inventory
	var item_ready_at := 0.0
	var portal_ready_at := 0.0
	var closed_portal_id := ""

var _next_id := 1
var _accum := 0.0
var _events: Array = []
var _c: Dictionary = {}          ## balance.combat
var _limits: Dictionary = {}
var _move_cfg: Dictionary = {}
var _iso: IsoProjection

const MOVEMENT_CONFIG := "res://data/config/movement.json"
const ISO_CONFIG := "res://data/config/iso.json"


func _init(p_db: ContentDB, seed_value: int = 0) -> void:
	db = p_db
	_c = db.balance.get("combat", {})
	_limits = db.balance.get("stat_limits", {})
	tick_dt = 1.0 / float(db.balance.get("sim", {}).get("tick_rate", 30))
	_move_cfg = JsonUtil.read_dict(MOVEMENT_CONFIG)
	_iso = IsoProjection.from_config(JsonUtil.read_dict(ISO_CONFIG))
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()


# =========================================================================
# Character lifecycle
# =========================================================================

## Fresh character data (what a "create character" call would store).
static func new_character_data(p_db: ContentDB, char_name: String, class_id: String = "cls_novice") -> Dictionary:
	var cls: Dictionary = p_db.classes.get(class_id, {})
	var inv := Inventory.new(p_db, int(p_db.b("inventory", "slots", 40)))
	var equip_after: Array[int] = []
	for s in cls.get("starting_items", []):
		var before := inv.first_empty()
		inv.add(str(s.item), int(s.get("qty", 1)))
		if bool(s.get("equip", false)) and before >= 0:
			equip_after.append(before)
	for i in equip_after:
		inv.equip(i, 1)
	var st := StatBlock.for_class(cls, 1, p_db.balance.get("stat_limits", {}))
	st.set_equipment(inv.equipment_bonus())
	return {
		"format": "eternal_realm_character", "version": 1,
		"character": {"name": char_name, "class_id": class_id, "level": 1, "exp": 0, "gold": 0,
			"hp": st.get_int("max_hp"), "mp": st.get_int("max_mp"),
			"map": str(cls.get("starting_map", "")), "spawn": str(cls.get("starting_spawn", "default")), "pos": null, "facing": "SE"},
		"inventory": inv.to_dict(),
	}


## Loads (and validates) character data, then enters its map. Returns problems found
## (bad entries are repaired or dropped, never trusted blindly).
func load_character(data: Dictionary) -> Array:
	var errors: Array = []
	var where := _load_player(data, errors)
	_enter_map(str(where.map), str(where.spawn), where.pos)
	return errors


## Builds player/character/inventory from (untrusted) save data. Returns where
## the character wants to be: {map, spawn, pos (Vector2(-1,-1) = use spawn)}.
func _load_player(data: Dictionary, errors: Array) -> Dictionary:
	var c: Dictionary = data.get("character", {})
	var class_id := str(c.get("class_id", "cls_novice"))
	if not db.classes.has(class_id):
		errors.append("unknown class '%s', using cls_novice" % class_id)
		class_id = "cls_novice"
	var cls: Dictionary = db.classes[class_id]
	var level := clampi(int(c.get("level", 1)), 1, db.max_level())
	if level != int(c.get("level", 1)):
		errors.append("level out of range")
	var need := db.exp_to_next(level)
	var e := clampi(int(c.get("exp", 0)), 0, maxi(0, need - 1))
	character = {"name": str(c.get("name", "Novice")).substr(0, 24), "class_id": class_id, "exp": e,
		"gold": clampi(int(c.get("gold", 0)), 0, GOLD_CAP)}
	inventory = Inventory.new(db, int(db.b("inventory", "slots", 40)))
	inventory.load_dict(data.get("inventory", {}), errors)
	player = SimEntity.new()
	player.id = _new_id()
	player.kind = SimEntity.PLAYER
	player.def_id = class_id
	player.level = level
	player.radius = 0.25
	player.mover = MovementModel.from_config(_move_cfg, _iso)
	player.stats = StatBlock.for_class(cls, level, _limits)
	player.stats.set_equipment(inventory.equipment_bonus())
	var hp := int(c.get("hp", player.max_hp()))
	player.hp = clampi(hp, 1, player.max_hp())
	player.mp = clampi(int(c.get("mp", player.max_mp())), 0, player.max_mp())
	player.facing = str(c.get("facing", "SE")) if Direction8.is_valid(str(c.get("facing", ""))) else Direction8.SE
	var map_id := str(c.get("map", ""))
	if not db.maps.has(map_id):
		if map_id != "":
			errors.append("unknown map '%s'" % map_id)
		map_id = str(cls.get("starting_map", ""))
	var pos: Variant = c.get("pos", null)
	if pos != null and map_id == str(c.get("map", "")) and int(c.get("map_rev", 1)) != int(db.maps[map_id].get("revision", 1)):
		# The map was rebuilt with a new cell layout: the saved position means something else now.
		errors.append("map '%s' layout changed (rev %d -> %d), starting at its spawn" % [map_id, int(c.get("map_rev", 1)), int(db.maps[map_id].get("revision", 1))])
		pos = null
	if int(c.get("hp", 1)) <= 0:
		# Saved while dead: come back at the respawn point, as cmd_respawn would.
		var dd: Dictionary = db.balance.get("death", {})
		player.hp = maxi(1, roundi(player.max_hp() * float(dd.get("respawn_hp_pct", 0.5))))
		map_id = str(dd.get("respawn_map", map_id))
		c = c.duplicate()
		c["spawn"] = str(dd.get("respawn_spawn", "default"))
		pos = null
	var at := Vector2(-1, -1)
	if pos is Array and (pos as Array).size() == 2:
		at = Vector2(float(pos[0]), float(pos[1]))
		if not at.is_finite():
			at = Vector2(-1, -1)
	return {"map": map_id, "spawn": str(c.get("spawn", "default")), "pos": at}


## Map a saved character belongs on (what _load_player resolves): dead -> the
## respawn map, unknown map -> the class starting map. Used by the zone server.
static func resolve_map(p_db: ContentDB, data: Dictionary) -> String:
	var c: Dictionary = data.get("character", {})
	if c.has("hp") and int(c.get("hp", 1)) <= 0:
		var dm := str(p_db.balance.get("death", {}).get("respawn_map", ""))
		if p_db.maps.has(dm):
			return dm
	var m := str(c.get("map", ""))
	if p_db.maps.has(m):
		return m
	var cls: Dictionary = p_db.classes.get(str(c.get("class_id", "cls_novice")), p_db.classes.get("cls_novice", {}))
	return str(cls.get("starting_map", ""))


## Serialisable character state (local save now, database row in Phase 03).
func to_save() -> Dictionary:
	return {
		"format": "eternal_realm_character", "version": 1,
		"character": {"name": character.name, "class_id": character.class_id, "level": player.level, "exp": character.exp,
			"gold": character.gold, "hp": player.hp if player.alive else 0, "mp": player.mp, "map": map.id, "map_rev": map.revision,
			"pos": [snappedf(player.pos.x, 0.01), snappedf(player.pos.y, 0.01)], "facing": player.facing},
		"inventory": inventory.to_dict(),
	}


# =========================================================================
# Map handling
# =========================================================================

func _enter_map(map_id: String, spawn_name: String, at: Vector2 = Vector2(-1, -1)) -> void:
	if multi:
		if map_id != map.id:
			_transfer(map_id, spawn_name)
			return
		_place_player(spawn_name, at)   # same map (teleport / respawn here)
		portal_ready_at = time + PORTAL_COOLDOWN
		_emit({"type": "map_changed", "map": map.id})
		return
	entities.clear()
	loot.clear()
	map = MapDef.from_dict(db.maps[map_id])
	_place_player(spawn_name, at)
	entities[player.id] = player
	_populate_map()
	portal_ready_at = time + PORTAL_COOLDOWN
	_emit({"type": "map_changed", "map": map.id})


func _place_player(spawn_name: String, at: Vector2) -> void:
	var p := at if (at.x >= 0.0 and map.nav.is_walkable_circle(at, player.radius)) else map.spawn_point(spawn_name)
	if not map.nav.is_walkable_circle(p, player.radius):
		var cell := map.nav.nearest_open_cell(NavGrid.cell_of(p))
		p = Vector2(cell) + Vector2(0.5, 0.5)
	player.pos = p
	player.prev_pos = p
	player.velocity = Vector2.ZERO
	player.mover.stop()
	player.mover.velocity = Vector2.ZERO
	player.clear_path()
	player.intent = ""
	player.pending_hit = {}
	_closed_portal_id = ""


## NPCs and monsters of the current map.
func _populate_map() -> void:
	for n in map.npc_placements:
		var e := SimEntity.new()
		e.id = _new_id()
		e.kind = SimEntity.NPC
		e.def_id = str(n.npc)
		e.pos = n.pos
		e.prev_pos = n.pos
		e.facing = str(n.facing)
		e.radius = 0.35
		entities[e.id] = e
	for s in map.monster_spawns:
		for i in int(s.count):
			var mon := _spawn_monster(str(s.monster), s.area, str(s.id))
			mon.territory = s.territory
			mon.respawn_override = float(s.respawn)


# =========================================================================
# Multi-player zone (Phase 03): one WorldSim per map on the zone server
# =========================================================================

## Turns this sim into an (empty) zone for map_id: NPCs and monsters, no players.
func open_zone(map_id: String) -> bool:
	if not db.maps.has(map_id):
		return false
	multi = true
	entities.clear()
	loot.clear()
	players.clear()
	map = MapDef.from_dict(db.maps[map_id])
	_populate_map()
	return true


## Adds a character to the zone. Data is validated like a local save. A save
## that belongs to another map (or a stale layout) starts at this map's spawn.
## Returns {pid, errors}.
func add_player(data: Dictionary, spawn_name: String = "") -> Dictionary:
	_store_cur()
	var errors: Array = []
	var where := _load_player(data, errors)
	var ctx := PlayerCtx.new()
	ctx.player = player
	ctx.character = character
	ctx.inventory = inventory
	players[player.id] = ctx
	cur_pid = player.id
	item_ready_at = 0.0
	var same := str(where.map) == map.id
	_place_player(spawn_name if not spawn_name.is_empty() else (str(where.spawn) if same else "default"), where.pos if same and spawn_name.is_empty() else Vector2(-1, -1))
	portal_ready_at = time + PORTAL_COOLDOWN
	entities[player.id] = player
	_emit({"type": "map_changed", "map": map.id})
	return {"pid": player.id, "errors": errors}


## Removes a player and returns their save data (logout / disconnect / transfer).
func remove_player(pid: int) -> Dictionary:
	if not players.has(pid):
		return {}
	_use(pid)
	var data := to_save()
	_drop_player(pid)
	return data


func _drop_player(pid: int) -> void:
	entities.erase(pid)
	players.erase(pid)
	for m: SimEntity in entities.values():
		if m.kind == SimEntity.MONSTER and m.target_id == pid:
			m.target_id = -1
			if m.alive:
				_set_ai(m, "return")
	cur_pid = -1
	player = null
	character = {}
	inventory = null


## Save data of one player without removing them (periodic save).
func save_player(pid: int) -> Dictionary:
	if not players.has(pid):
		return {}
	_use(pid)
	return to_save()


func player_ids() -> Array:
	return players.keys()


## Players that walked through a portal / teleported / respawned on another map.
## The zone server adds each to the destination zone.
func take_transfers() -> Array:
	var out := _transfers
	_transfers = []
	return out


func _transfer(map_id: String, spawn_name: String) -> void:
	var pid := cur_pid
	var data := to_save()
	data.character["map"] = map_id
	data.character["spawn"] = spawn_name
	data.character["pos"] = null
	_emit({"type": "transfer", "map": map_id, "spawn": spawn_name})
	_drop_player(pid)
	_transfers.append({"pid": pid, "data": data, "map": map_id, "spawn": spawn_name})


## Makes pid the current player (no-op in single-player mode).
func _use(pid: int) -> void:
	if not multi or pid == cur_pid or not players.has(pid):
		return
	_store_cur()
	var ctx: PlayerCtx = players[pid]
	cur_pid = pid
	player = ctx.player
	character = ctx.character
	inventory = ctx.inventory
	item_ready_at = ctx.item_ready_at
	portal_ready_at = ctx.portal_ready_at
	_closed_portal_id = ctx.closed_portal_id


func _store_cur() -> void:
	if multi and players.has(cur_pid):
		var ctx: PlayerCtx = players[cur_pid]
		ctx.item_ready_at = item_ready_at
		ctx.portal_ready_at = portal_ready_at
		ctx.closed_portal_id = _closed_portal_id


## Network entry point: runs command `name` for player pid with JSON-decoded args.
## Types are checked and converted here; unknown commands and bad args fail.
func cmd(pid: int, name: String, args: Array) -> Dictionary:
	if not players.has(pid):
		return _fail("not_in_zone")
	if not COMMANDS.has(name):
		return _fail("unknown_command")
	var types: Array = COMMANDS[name]
	if args.size() != types.size():
		return _fail("bad_args")
	var conv: Array = []
	for i in types.size():
		var v: Variant = _coerce(args[i], int(types[i]))
		if v == null:
			return _fail("bad_args")
		conv.append(v)
	_use(pid)
	if name == "set_running":
		cmd_set_running(bool(conv[0]))
		return _ok()
	var res: Variant = callv("cmd_" + name, conv)
	return res as Dictionary if res is Dictionary else _ok()


static func _coerce(v: Variant, t: int) -> Variant:
	match t:
		TYPE_INT:
			if (v is float or v is int) and is_finite(float(v)) and absf(float(v)) < 1e9 and float(v) == floorf(float(v)):
				return int(v)
		TYPE_BOOL:
			if v is bool:
				return v
		TYPE_STRING:
			if v is String and (v as String).length() <= 64:
				return v
		TYPE_VECTOR2:
			if v is Vector2 and (v as Vector2).is_finite():
				return v
			if v is Array and (v as Array).size() == 2 and ((v as Array)[0] is float or (v as Array)[0] is int) and ((v as Array)[1] is float or (v as Array)[1] is int):
				var w := Vector2(float(v[0]), float(v[1]))
				if w.is_finite() and absf(w.x) < 1e6 and absf(w.y) < 1e6:
					return w
	return null


func _spawn_monster(mon_id: String, area: Rect2, spawn_id: String) -> SimEntity:
	var rec := db.monster(mon_id)
	var e := SimEntity.new()
	e.id = _new_id()
	e.kind = SimEntity.MONSTER
	e.def_id = mon_id
	e.level = int(rec.get("level", 1))
	e.radius = float(rec.get("radius", 0.3))
	e.speed = float(rec.get("move_speed", 1.0))
	e.stats = StatBlock.new(rec.get("stats", {}), _limits)
	e.area = area
	e.spawn_id = spawn_id
	_reset_monster(e)
	entities[e.id] = e
	return e


func _reset_monster(e: SimEntity) -> void:
	e.pos = map.nav.random_point_in(e.area, e.radius, rng)
	e.prev_pos = e.pos
	e.home = e.pos
	e.hp = e.max_hp()
	e.alive = true
	e.ai_state = "idle"
	e.ai_timer = time + rng.randf_range(0.5, 3.0)
	e.target_id = -1
	e.pending_hit = {}
	e.stun_until = 0.0
	e.clear_path()
	e.facing = Direction8.ALL[rng.randi_range(0, 7)]


# =========================================================================
# Time
# =========================================================================

## Runs as many fixed ticks as fit in delta. Returns render alpha (0..1).
func advance(delta: float) -> float:
	_accum += minf(delta, 0.25)   # never spiral after a long hitch
	while _accum >= tick_dt:
		tick()
		_accum -= tick_dt
	return _accum / tick_dt


func tick() -> void:
	tick_count += 1
	time += tick_dt
	for e: SimEntity in entities.values():
		e.prev_pos = e.pos
	if multi:
		for pid: int in players.keys():
			if players.has(pid):
				_use(pid)
				if player.alive:
					_tick_player(player, tick_dt)
	elif player.alive:
		_tick_player(player, tick_dt)
	for e: SimEntity in entities.values():
		if e.kind == SimEntity.MONSTER:
			_tick_monster(e, tick_dt)
	_tick_hits()
	_tick_loot()
	if multi:
		for pid: int in players.keys():
			_use(pid)
			_tick_regen()
	else:
		_tick_regen()


func take_events() -> Array:
	var out := _events
	_events = []
	return out


func _emit(ev: Dictionary) -> void:
	ev["t"] = time
	if multi and cur_pid >= 0 and PERSONAL_EVENTS.has(str(ev.get("type", ""))):
		ev["to"] = cur_pid
	if _events.size() < MAX_EVENTS:
		_events.append(ev)


func _new_id() -> int:
	_next_id += 1
	return _next_id - 1


# =========================================================================
# Player
# =========================================================================

func _tick_player(p: SimEntity, dt: float) -> void:
	match p.intent:
		"attack":
			var t: SimEntity = entities.get(p.target_id, null)
			if t == null or not t.alive or t.kind != SimEntity.MONSTER:
				p.intent = ""
				p.clear_path()
			elif p.pos.distance_to(t.pos) <= _reach(p, t):
				p.clear_path()
				p.mover.stop()
				p.facing = Direction8.from_world_vector(t.pos - p.pos, p.facing)
				if time >= p.attack_ready_at and p.pending_hit.is_empty():
					_start_attack(p, t)
			else:
				_follow_target(p, t.pos)
		"pickup":
			var l: Dictionary = loot.get(p.target_id, {})
			if l.is_empty():
				p.intent = ""
				p.clear_path()
			elif p.pos.distance_to(l.pos) <= float(db.b("loot", "pickup_range", 1.2)):
				p.intent = ""
				p.clear_path()
				p.mover.stop()
				_pickup(l)
			else:
				_follow_target(p, l.pos)
		"interact":
			var n: SimEntity = entities.get(p.target_id, null)
			if n == null:
				p.intent = ""
			elif p.pos.distance_to(n.pos) <= float(db.b("interaction", "npc_range", 1.6)):
				p.intent = ""
				p.clear_path()
				p.mover.stop()
				p.facing = Direction8.from_world_vector(n.pos - p.pos, p.facing)
				_emit({"type": "npc_dialogue", "entity": n.id, "npc": n.def_id})
			else:
				_follow_target(p, n.pos)
	_move_player(p, dt)
	if p.intent == "move" and not p.has_path() and not p.mover.is_moving():
		p.intent = ""
	if time >= portal_ready_at:
		var portal := map.portal_at(p.pos)
		if not portal.is_empty():
			_emit({"type": "portal", "portal": portal.id, "to_map": portal.to_map})
			_enter_map(str(portal.to_map), str(portal.to_spawn))
			return
	var closed := map.closed_portal_at(p.pos)
	var cid := str(closed.get("id", ""))
	if cid != _closed_portal_id:
		_closed_portal_id = cid
		if cid != "":
			_emit({"type": "portal_closed", "portal": cid, "label": closed.label, "required_level": closed.required_level, "reason": closed.reason})


func _follow_target(p: SimEntity, goal: Vector2) -> void:
	if not p.has_path() or time >= p.repath_at and goal.distance_to(p.target_last_pos) > 0.3:
		_set_path(p, goal)
		p.target_last_pos = goal
		p.repath_at = time + REPATH_INTERVAL


func _set_path(e: SimEntity, goal: Vector2) -> bool:
	e.path = map.nav.find_path(e.pos, goal, e.radius)
	e.path_i = 0
	e.stuck_time = 0.0
	return not e.path.is_empty()


func _move_player(p: SimEntity, dt: float) -> void:
	var m := p.mover
	if m.input_vector == Vector2.ZERO:
		while p.has_path() and p.path_i < p.path.size() - 1 and p.pos.distance_to(p.path[p.path_i]) <= WAYPOINT_PASS:
			p.path_i += 1
		if p.has_path():
			var last := p.path_i == p.path.size() - 1
			m.move_to(p.path[p.path_i], last)
		else:
			m.has_target = false
	var v := m.step(p.pos, dt)
	if p.has_path() and not m.has_target and p.path_i == p.path.size() - 1:
		p.clear_path()   # arrived
	var want := v * dt
	var new_pos := map.nav.move(p.pos, want, p.radius)
	var moved := new_pos - p.pos
	p.pos = new_pos
	p.velocity = moved / dt
	m.velocity = p.velocity   # keep the model honest when sliding along walls
	if want.length() > 0.001 and moved.length() < want.length() * 0.2:
		p.stuck_time += dt
		if p.stuck_time > STUCK_LIMIT:
			p.clear_path()
			m.stop()
			if p.intent == "move":
				p.intent = ""
	else:
		p.stuck_time = 0.0
	if p.velocity.length() > m.min_moving_speed:
		p.facing = Direction8.from_world_vector(p.velocity, p.facing)
	elif m.input_vector.length() > 0.001:
		p.facing = Direction8.from_world_vector(m.input_vector, p.facing)   # pressing into a wall still turns


func _reach(att: SimEntity, t: SimEntity) -> float:
	return att.stats.get_stat("attack_range") + t.radius


func _start_attack(a: SimEntity, t: SimEntity) -> void:
	# The swing never lasts longer than the attack interval; when attack speed
	# rises the whole motion (and its impact moment) is compressed together, so
	# the client's impact frame stays on the moment damage is resolved here.
	# Monsters may override the swing timing to match their own attack frames
	# (data/content/monsters.json attack_motion_time / attack_hit_delay).
	var rec: Dictionary = db.monster(a.def_id) if a.kind == SimEntity.MONSTER else {}
	var interval := CombatRules.attack_interval(a.stats)
	var full_motion := maxf(0.05, float(rec.get("attack_motion_time", _c.get("attack_motion_time", 0.9))))
	var motion := minf(full_motion, interval)
	var hit_delay := float(rec.get("attack_hit_delay", _c.get("attack_hit_delay", 0.45))) * motion / full_motion
	a.pending_hit = {"target": t.id, "at": time + hit_delay}
	a.attack_ready_at = time + interval
	a.last_combat = time
	_emit({"type": "attack", "src": a.id, "dst": t.id, "facing": a.facing, "motion": motion, "hit_delay": hit_delay})


func _tick_hits() -> void:
	for a: SimEntity in entities.values():
		if a.pending_hit.is_empty() or time < float(a.pending_hit.at):
			continue
		var t: SimEntity = entities.get(int(a.pending_hit.target), null)
		a.pending_hit = {}
		if not a.alive or t == null or not t.alive:
			continue
		if a.pos.distance_to(t.pos) > _reach(a, t) + float(_c.get("range_leeway", 0.35)):
			_emit({"type": "damage", "src": a.id, "dst": t.id, "amount": 0, "result": "out_of_range"})
			continue
		var r := CombatRules.resolve(a.stats, t.stats, _c, rng)
		var dmg := int(r.damage)
		t.hp = maxi(0, t.hp - dmg)
		t.last_combat = time
		_emit({"type": "damage", "src": a.id, "dst": t.id, "amount": dmg, "result": r.result, "hp": t.hp, "max_hp": t.max_hp()})
		if t.kind == SimEntity.MONSTER:
			_monster_aggro(t, a)
			if dmg > 0 and t.hp > 0:
				# Take damage: a short stagger (no movement) sized by the monster's data.
				t.stun_until = time + float(db.monster(t.def_id).get("hit_stun", 0.0))
		if t.hp <= 0:
			_kill(t, a)


func _kill(t: SimEntity, killer: SimEntity) -> void:
	t.alive = false
	t.pending_hit = {}
	t.clear_path()
	t.velocity = Vector2.ZERO
	_emit({"type": "death", "entity": t.id, "killer": killer.id})
	if t.kind == SimEntity.MONSTER:
		t.ai_state = "dead"
		t.respawn_at = time + (t.respawn_override if t.respawn_override >= 0.0 else float(db.monster(t.def_id).get("respawn_time", 10.0)))
		if killer.kind == SimEntity.PLAYER and (not multi or players.has(killer.id)):
			_use(killer.id)
			_reward(t)
		for pe: SimEntity in entities.values():
			if pe.kind == SimEntity.PLAYER and pe.target_id == t.id and pe.intent == "attack":
				pe.intent = ""
	elif t.kind == SimEntity.PLAYER:
		_use(t.id)
		player.intent = ""
		player.mover.stop()
		if not map.is_safe_at(player.pos):
			var before := int(character.exp)
			character.exp = Progression.apply_death_penalty(db, player.level, before, float(db.b("death", "exp_penalty_pct", 0.0)))
			if before != int(character.exp):
				_emit({"type": "exp_lost", "amount": before - int(character.exp), "exp": character.exp})
		for m: SimEntity in entities.values():
			if m.kind == SimEntity.MONSTER and m.target_id == player.id:
				m.target_id = -1
				_set_ai(m, "return")


func _reward(m: SimEntity) -> void:
	var rec := db.monster(m.def_id)
	var amount := roundi(float(rec.get("exp", 0)) * db.rate("exp"))
	if player.level < db.max_level() and amount > 0:
		var res := Progression.add_exp(db, player.level, int(character.exp), amount)
		character.exp = int(res.exp)
		_emit({"type": "exp", "amount": amount, "exp": character.exp, "need": db.exp_to_next(int(res.level))})
		if int(res.levels_gained) > 0:
			_set_level(int(res.level))
	var g: Array = rec.get("gold", [0, 0])
	var gold := roundi(rng.randi_range(int(g[0]), int(g[1])) * db.rate("gold"))
	if gold > 0:
		character.gold = mini(GOLD_CAP, int(character.gold) + gold)
		_emit({"type": "gold", "amount": gold, "gold": character.gold})
	var drops := LootRoller.roll(db, str(rec.get("drop_table", "")), rng)
	for d in drops:
		_spawn_loot(d, m.pos, player.id)


func _set_level(level: int) -> void:
	player.level = level
	player.stats = StatBlock.for_class(db.classes[character.class_id], level, _limits)
	player.stats.set_equipment(inventory.equipment_bonus())
	if bool(db.b("progression", "level_up_full_heal", true)):
		player.hp = player.max_hp()
		player.mp = player.max_mp()
	_emit({"type": "level_up", "level": level, "max_hp": player.max_hp()})
	_emit({"type": "stats_changed"})


# =========================================================================
# Monster AI: idle <-> wander -> detect -> chase -> attack -> (take damage)
#             -> return to spawn | death -> item drop -> respawn
# =========================================================================

func _set_ai(m: SimEntity, s: String) -> void:
	if m.ai_state == s:
		return
	m.ai_state = s
	m.clear_path()
	if s == "return":
		_set_path(m, m.home)
	_emit({"type": "ai", "entity": m.id, "state": s})


func _monster_aggro(m: SimEntity, attacker: SimEntity) -> void:
	if not m.alive or attacker.kind != SimEntity.PLAYER:
		return
	if m.ai_state == "return" and m.pos.distance_to(m.home) > float(db.monster(m.def_id).get("chase_range", 8.0)):
		return
	m.target_id = attacker.id
	if m.ai_state in ["idle", "wander"]:
		_begin_detect(m, attacker)   # an unaware monster first notices its attacker
	elif m.ai_state != "detect":
		_set_ai(m, "chase")


## Detect: stop, turn to the target and wait detect_time before chasing.
func _begin_detect(m: SimEntity, t: SimEntity) -> void:
	m.target_id = t.id
	m.clear_path()
	m.velocity = Vector2.ZERO
	m.facing = Direction8.from_world_vector(t.pos - m.pos, m.facing)
	m.ai_timer = time + float(db.monster(m.def_id).get("detect_time", 0.0))
	_set_ai(m, "detect")


func _tick_monster(m: SimEntity, dt: float) -> void:
	if not m.alive:
		if time >= m.respawn_at:
			_reset_monster(m)
			_emit({"type": "respawn", "entity": m.id})
		return
	var rec := db.monster(m.def_id)
	match m.ai_state:
		"idle", "wander":
			var prey := _aggro_candidate(m, rec) if str(rec.get("ai", "passive")) == "aggressive" else null
			if prey != null:
				_begin_detect(m, prey)
			elif m.ai_state == "idle" and time >= m.ai_timer:
				var w: Dictionary = rec.get("wander", {})
				var dist := float(w.get("distance", 2.0))
				var goal := m.home + Vector2(rng.randf_range(-dist, dist), rng.randf_range(-dist, dist))
				goal = Vector2(clampf(goal.x, m.area.position.x, m.area.end.x), clampf(goal.y, m.area.position.y, m.area.end.y))
				if map.nav.is_walkable_circle(goal, m.radius) and _set_path(m, goal):
					m.ai_state = "wander"
				else:
					m.ai_timer = time + 1.0
			elif m.ai_state == "wander":
				_move_monster(m, dt, 1.0)
				if not m.has_path():
					var iv: Array = rec.get("wander", {}).get("interval", [2.0, 5.0])
					m.ai_state = "idle"
					m.ai_timer = time + rng.randf_range(float(iv[0]), float(iv[1]))
		"detect":
			var dt_target: SimEntity = entities.get(m.target_id, null)
			m.velocity = Vector2.ZERO
			# Noticed by proximity: lose interest if the player walks off. Noticed by a
			# hit (passive monsters): always retaliate after detect_time.
			var lost := str(rec.get("ai", "passive")) == "aggressive" and m.hp >= m.max_hp() and m.pos.distance_to(dt_target.pos) > float(rec.get("aggro_range", 0.0)) * 1.5 if dt_target != null else true
			if dt_target == null or not dt_target.alive or lost:
				m.target_id = -1
				m.ai_timer = time + 1.0
				_set_ai(m, "idle")
			else:
				m.facing = Direction8.from_world_vector(dt_target.pos - m.pos, m.facing)
				if time >= m.ai_timer:
					_set_ai(m, "chase")
		"chase":
			var t: SimEntity = entities.get(m.target_id, null)
			if t == null or not t.alive:
				m.target_id = -1
				_set_ai(m, "return")
			elif m.pos.distance_to(m.home) > float(rec.get("chase_range", 8.0)):
				m.target_id = -1
				_set_ai(m, "return")
			elif m.pos.distance_to(t.pos) <= _reach(m, t) and not map.is_safe_at(t.pos):
				m.clear_path()
				m.velocity = Vector2.ZERO
				m.facing = Direction8.from_world_vector(t.pos - m.pos, m.facing)
				if time >= m.attack_ready_at and m.pending_hit.is_empty():
					_start_attack(m, t)
			elif map.is_safe_at(t.pos) or not _in_territory(m, t.pos):
				m.target_id = -1           # target fled into the village / off the Training Ground
				_set_ai(m, "return")
			elif time < m.stun_until:
				m.velocity = Vector2.ZERO   # staggered by a hit
			else:
				if not m.has_path() or time >= m.repath_at:
					_set_path(m, t.pos)
					m.repath_at = time + REPATH_INTERVAL
				_move_monster(m, dt, 1.0)
		"return":
			_move_monster(m, dt, 1.5)
			if not m.has_path() or m.pos.distance_to(m.home) < 0.3:
				if m.pos.distance_to(m.home) >= 0.3 and not m.has_path():
					m.home = m.pos   # could not path home: make this the new home
				m.hp = m.max_hp()
				_emit({"type": "heal", "entity": m.id, "hp": m.hp, "max_hp": m.max_hp()})
				m.ai_state = "idle"
				m.ai_timer = time + 1.0
				_emit({"type": "ai", "entity": m.id, "state": "idle"})


## Nearest living player an aggressive monster can see (outside safe zones,
## inside its territory, within aggro range), or null.
func _aggro_candidate(m: SimEntity, rec: Dictionary) -> SimEntity:
	var best: SimEntity = null
	var best_d := float(rec.get("aggro_range", 0.0))
	for p: SimEntity in entities.values():
		if p.kind != SimEntity.PLAYER or not p.alive or map.is_safe_at(p.pos) or not _in_territory(m, p.pos):
			continue
		var d := m.pos.distance_to(p.pos)
		if d <= best_d:
			best_d = d
			best = p
	return best


## Monsters with a territory (Training Ground) never chase or walk out of it.
func _in_territory(m: SimEntity, pos: Vector2) -> bool:
	return not m.territory.has_area() or m.territory.has_point(pos)


func _move_monster(m: SimEntity, dt: float, speed_mult: float) -> void:
	if not m.has_path():
		m.velocity = Vector2.ZERO
		return
	var budget := m.speed * speed_mult * dt
	var start := m.pos
	while budget > 0.0 and m.has_path():
		var wp := m.path[m.path_i]
		var to := wp - m.pos
		var d := to.length()
		if d <= budget:
			m.pos = map.nav.move(m.pos, to, m.radius)
			budget -= d
			m.path_i += 1
		else:
			m.pos = map.nav.move(m.pos, to / d * budget, m.radius)
			budget = 0.0
	if not _in_territory(m, m.pos) or (map.is_safe_at(m.pos) and not map.is_safe_at(start)):
		m.pos = start                # hard border: never step out of the territory / into a safe zone
		m.clear_path()
	var moved := m.pos - start
	m.velocity = moved / dt
	if moved.length() < m.speed * speed_mult * dt * 0.2:
		m.stuck_time += dt
		if m.stuck_time > STUCK_LIMIT:
			m.clear_path()
			m.stuck_time = 0.0
	else:
		m.stuck_time = 0.0
	if moved.length_squared() > 1e-6:
		m.facing = Direction8.from_world_vector(moved, m.facing)


# =========================================================================
# Loot, regen
# =========================================================================

func _spawn_loot(item: Dictionary, at: Vector2, owner_id: int) -> void:
	var r := float(db.b("loot", "scatter_radius", 0.8))
	var p := at
	for i in 8:
		var cand := at + Vector2(rng.randf_range(-r, r), rng.randf_range(-r, r))
		if map.nav.is_walkable_circle(cand, 0.1):
			p = cand
			break
	var id := _new_id()
	loot[id] = {"id": id, "item": item, "pos": p, "owner": owner_id,
		"protect_until": time + float(db.b("loot", "owner_protect", 10.0)),
		"expires": time + float(db.b("loot", "ground_expiry", 60.0))}
	_emit({"type": "loot_spawn", "loot": id, "item": item.duplicate(), "pos": p})


func _tick_loot() -> void:
	for id in loot.keys():
		if time >= float(loot[id].expires):
			loot.erase(id)
			_emit({"type": "loot_remove", "loot": id, "reason": "expired"})


## Atomic: the ground entry is removed BEFORE the item is added, and whatever
## does not fit is put back. An item can never be picked up twice.
func _pickup(l: Dictionary) -> void:
	if not loot.has(int(l.id)):
		return   # already taken (double request / replay): never add twice
	if int(l.owner) != player.id and int(l.owner) != 0 and time < float(l.protect_until):
		_emit({"type": "error", "error": "loot_protected"})
		return
	loot.erase(int(l.id))
	var it: Dictionary = l.item
	var left := inventory.add(str(it.id), int(it.qty), str(it.get("rarity", "common")), bool(it.get("bound", false)))
	var got := int(it.qty) - left
	if left > 0:
		it.qty = left
		loot[int(l.id)] = l
		_emit({"type": "error", "error": "inventory_full"})
	else:
		_emit({"type": "loot_remove", "loot": l.id, "reason": "picked"})
	if got > 0:
		_emit({"type": "pickup", "item": it.id, "qty": got, "rarity": it.get("rarity", "common")})
		_emit({"type": "inventory_changed"})


func _tick_regen() -> void:
	var r: Dictionary = db.balance.get("regen", {})
	var p := player
	if not p.alive or time - p.last_regen < float(r.get("interval", 4.0)):
		return
	p.last_regen = time
	if bool(r.get("only_out_of_combat", true)) and time - p.last_combat < float(_c.get("in_combat_timeout", 5.0)):
		return
	var hp0 := p.hp
	var mp0 := p.mp
	p.hp = mini(p.max_hp(), p.hp + maxi(1, ceili(p.max_hp() * float(r.get("hp_pct", 0.03)))))
	p.mp = mini(p.max_mp(), p.mp + maxi(1, ceili(p.max_mp() * float(r.get("mp_pct", 0.04)))))
	if p.hp != hp0 or p.mp != mp0:
		_emit({"type": "regen", "hp": p.hp, "mp": p.mp})


# =========================================================================
# Commands (client intents). Every one validates; none trusts the caller.
# =========================================================================

static func _ok() -> Dictionary:
	return {"ok": true, "error": ""}


static func _fail(code: String) -> Dictionary:
	return {"ok": false, "error": code}


func cmd_move(world_pos: Vector2) -> Dictionary:
	if not player.alive:
		return _fail("dead")
	if not map.contains(world_pos):
		return _fail("out_of_map")
	player.intent = "move"
	player.target_id = -1
	if not _set_path(player, world_pos):
		player.intent = ""
		return _fail("no_path")
	return _ok()


## Keyboard movement (world-space direction; zero vector = release).
func cmd_set_input(world_dir: Vector2) -> Dictionary:
	if not player.alive:
		player.mover.set_input(Vector2.ZERO)
		return _fail("dead")
	if world_dir != Vector2.ZERO:
		player.intent = ""
		player.clear_path()
	player.mover.set_input(world_dir.limit_length(1.0))
	return _ok()


func cmd_set_running(on: bool) -> void:
	player.mover.running = on


func cmd_attack(entity_id: int) -> Dictionary:
	if not player.alive:
		return _fail("dead")
	var t: SimEntity = entities.get(entity_id, null)
	if t == null or t.kind != SimEntity.MONSTER or not t.alive:
		return _fail("invalid_target")
	if map.is_safe_at(player.pos) or map.is_safe_at(t.pos):
		return _fail("safe_zone")
	player.intent = "attack"
	player.target_id = entity_id
	player.clear_path()
	player.mover.set_input(Vector2.ZERO)
	return _ok()


func cmd_pickup(loot_id: int) -> Dictionary:
	if not player.alive:
		return _fail("dead")
	if not loot.has(loot_id):
		return _fail("invalid_target")
	player.intent = "pickup"
	player.target_id = loot_id
	player.clear_path()
	return _ok()


func cmd_interact(entity_id: int) -> Dictionary:
	if not player.alive:
		return _fail("dead")
	var n: SimEntity = entities.get(entity_id, null)
	if n == null or n.kind != SimEntity.NPC:
		return _fail("invalid_target")
	player.intent = "interact"
	player.target_id = entity_id
	player.clear_path()
	return _ok()


func cmd_stop() -> Dictionary:
	player.intent = ""
	player.clear_path()
	player.mover.stop()
	return _ok()


func cmd_npc_service(entity_id: int, service: String) -> Dictionary:
	var n: SimEntity = entities.get(entity_id, null)
	if not player.alive:
		return _fail("dead")
	if n == null or n.kind != SimEntity.NPC:
		return _fail("invalid_target")
	if player.pos.distance_to(n.pos) > float(db.b("interaction", "npc_range", 1.6)) + 0.5:
		return _fail("too_far")
	if not (db.npcs.get(n.def_id, {}).get("services", []) as Array).has(service):
		return _fail("unknown_service")
	match service:
		"heal_full":
			player.hp = player.max_hp()
			player.mp = player.max_mp()
			_emit({"type": "healed_by_npc", "npc": n.def_id, "hp": player.hp, "mp": player.mp})
	return _ok()


## NPC trade/teleport validation shared by the commands below.
func _service_npc(entity_id: int, service: String) -> Variant:
	var n: SimEntity = entities.get(entity_id, null)
	if not player.alive:
		return _fail("dead")
	if n == null or n.kind != SimEntity.NPC:
		return _fail("invalid_target")
	if player.pos.distance_to(n.pos) > float(db.b("interaction", "npc_range", 1.6)) + 0.5:
		return _fail("too_far")
	if not (db.npcs.get(n.def_id, {}).get("services", []) as Array).has(service):
		return _fail("unknown_service")
	return n


## Buy from an NPC shop. Price comes from data/content/shops.json; the client
## only names the item and amount (server-authoritative in Phase 03).
func cmd_shop_buy(entity_id: int, item_id: String, qty: int) -> Dictionary:
	var n: Variant = _service_npc(entity_id, "shop")
	if n is Dictionary:
		return n as Dictionary
	var shop_id := str(db.npcs[(n as SimEntity).def_id].get("shop", ""))
	var price := db.shop_price(shop_id, item_id)
	if price <= 0:
		return _fail("not_sold_here")
	if qty < 1 or qty > int(db.b("economy", "max_trade_qty", 99)):
		return _fail("invalid_amount")
	var cost := price * qty
	if int(character.gold) < cost:
		return _fail("not_enough_gold")
	if inventory.room_for(item_id) < qty:
		return _fail("inventory_full")
	var left := inventory.add(item_id, qty)
	if left != 0:   # cannot happen after room_for; never take gold for items not given
		return _fail("inventory_full")
	character.gold = int(character.gold) - cost
	_emit({"type": "shop_bought", "npc": (n as SimEntity).def_id, "item": item_id, "qty": qty, "cost": cost, "gold": character.gold})
	_emit({"type": "inventory_changed"})
	return _ok()


## Sell an inventory slot (not equipped items) to any merchant.
func cmd_shop_sell(entity_id: int, slot: int, qty: int) -> Dictionary:
	var n: Variant = _service_npc(entity_id, "shop")
	if n is Dictionary:
		return n as Dictionary
	var it := inventory.get_slot(slot)
	if it.is_empty():
		return _fail("invalid_slot")
	var unit := db.sell_price(it)
	if unit <= 0:
		return _fail("cannot_sell")
	if qty < 1 or qty > int(it.qty):
		return _fail("invalid_amount")
	var removed := inventory.remove_at(slot, qty)
	if removed.is_empty():
		return _fail("invalid_slot")
	var gain := unit * int(removed.qty)
	character.gold = mini(GOLD_CAP, int(character.gold) + gain)
	_emit({"type": "shop_sold", "npc": (n as SimEntity).def_id, "item": str(removed.id), "qty": int(removed.qty), "gain": gain, "gold": character.gold})
	_emit({"type": "inventory_changed"})
	return _ok()


func cmd_teleport(entity_id: int, dest_id: String) -> Dictionary:
	var n: Variant = _service_npc(entity_id, "teleport")
	if n is Dictionary:
		return n as Dictionary
	var dest: Dictionary = {}
	for d in db.npcs[(n as SimEntity).def_id].get("teleport", []):
		if str(d.get("id", "")) == dest_id:
			dest = d
	if dest.is_empty():
		return _fail("invalid_target")
	if not bool(dest.get("enabled", true)):
		return _fail("portal_closed")
	if player.level < int(dest.get("min_level", 1)):
		return _fail("level_too_low")
	var cost := int(dest.get("cost", 0))
	if int(character.gold) < cost:
		return _fail("not_enough_gold")
	character.gold = int(character.gold) - cost
	_emit({"type": "teleport", "dest": dest_id, "cost": cost, "gold": character.gold})
	_enter_map(str(dest.map), str(dest.spawn))
	return _ok()


func cmd_use_item(slot: int) -> Dictionary:
	if not player.alive:
		return _fail("dead")
	var it := inventory.get_slot(slot)
	if it.is_empty():
		return _fail("invalid_slot")
	var rec := db.item(it.id)
	var use: Dictionary = rec.get("use", {})
	if use.is_empty():
		return _fail("not_usable")
	if time < item_ready_at:
		return _fail("cooldown")
	var heal := int(use.get("heal_hp", 0))
	var heal_mp := int(use.get("heal_mp", 0))
	if (heal <= 0 or player.hp >= player.max_hp()) and (heal_mp <= 0 or player.mp >= player.max_mp()):
		return _fail("already_full")
	inventory.remove_at(slot, 1)
	item_ready_at = time + float(use.get("cooldown", 0.5))
	player.hp = mini(player.max_hp(), player.hp + heal)
	player.mp = mini(player.max_mp(), player.mp + heal_mp)
	_emit({"type": "item_used", "item": it.id, "hp": player.hp, "mp": player.mp, "heal": heal})
	_emit({"type": "inventory_changed"})
	return _ok()


func cmd_equip(slot: int) -> Dictionary:
	if not player.alive:
		return _fail("dead")
	var err := inventory.equip(slot, player.level)
	if err != "":
		return _fail(err)
	_after_equipment_change()
	return _ok()


func cmd_unequip(eq_slot: String) -> Dictionary:
	if not player.alive:
		return _fail("dead")
	var err := inventory.unequip(eq_slot)
	if err != "":
		return _fail(err)
	_after_equipment_change()
	return _ok()


func _after_equipment_change() -> void:
	player.stats.set_equipment(inventory.equipment_bonus())
	player.hp = mini(player.hp, player.max_hp())
	player.mp = mini(player.mp, player.max_mp())
	_emit({"type": "inventory_changed"})
	_emit({"type": "stats_changed"})


func cmd_move_item(from: int, to: int) -> Dictionary:
	var err := inventory.move(from, to)
	if err != "":
		return _fail(err)
	_emit({"type": "inventory_changed"})
	return _ok()


func cmd_split_item(slot: int, qty: int) -> Dictionary:
	var err := inventory.split(slot, qty)
	if err != "":
		return _fail(err)
	_emit({"type": "inventory_changed"})
	return _ok()


func cmd_sort_inventory() -> Dictionary:
	inventory.sort()
	_emit({"type": "inventory_changed"})
	return _ok()


func cmd_drop_item(slot: int, qty: int) -> Dictionary:
	if not player.alive:
		return _fail("dead")
	var it := inventory.get_slot(slot)
	if it.is_empty():
		return _fail("invalid_slot")
	if bool(it.get("bound", false)):
		return _fail("bound")
	var removed := inventory.remove_at(slot, qty)
	if removed.is_empty():
		return _fail("invalid_amount")
	_spawn_loot({"id": removed.id, "qty": removed.qty, "rarity": removed.rarity, "bound": false}, player.pos, 0)
	_emit({"type": "inventory_changed"})
	return _ok()


func cmd_respawn() -> Dictionary:
	if player.alive:
		return _fail("not_dead")
	var d: Dictionary = db.balance.get("death", {})
	player.alive = true
	player.hp = maxi(1, roundi(player.max_hp() * float(d.get("respawn_hp_pct", 0.5))))
	player.attack_ready_at = 0.0
	player.last_combat = -1000.0
	var hp := player.hp
	if multi:
		_emit({"type": "player_respawn", "hp": hp})   # before a possible transfer to the respawn map
		_enter_map(str(d.get("respawn_map", map.id)), str(d.get("respawn_spawn", "default")))
		return _ok()
	_enter_map(str(d.get("respawn_map", map.id)), str(d.get("respawn_spawn", "default")))
	_emit({"type": "player_respawn", "hp": hp})
	return _ok()


# =========================================================================
# Queries for the client
# =========================================================================

func entity(id: int) -> SimEntity:
	return entities.get(id, null)


## Nearest alive monster to a world point within max_dist (for click targeting).
func monster_near(world_pos: Vector2, max_dist: float) -> int:
	var best := -1
	var best_d := max_dist
	for e: SimEntity in entities.values():
		if e.kind == SimEntity.MONSTER and e.alive:
			var d := e.pos.distance_to(world_pos)
			if d <= best_d:
				best_d = d
				best = e.id
	return best


func loot_near(world_pos: Vector2, max_dist: float) -> int:
	var best := -1
	var best_d := max_dist
	for l: Dictionary in loot.values():
		var d := (l.pos as Vector2).distance_to(world_pos)
		if d <= best_d:
			best_d = d
			best = int(l.id)
	return best


func npc_near(world_pos: Vector2, max_dist: float) -> int:
	var best := -1
	var best_d := max_dist
	for e: SimEntity in entities.values():
		if e.kind == SimEntity.NPC:
			var d := e.pos.distance_to(world_pos)
			if d <= best_d:
				best_d = d
				best = e.id
	return best


func exp_need() -> int:
	return db.exp_to_next(player.level)
