class_name GameScene
extends Node2D
## Phase 02 playable prototype: Greenwood Village + Greenwood Outskirts.
##
## Architecture (server-ready): this scene owns NO game rules. Player input
## becomes intents sent to WorldSim (cmd_*); WorldSim events drive the views
## and HUD. In Phase 03 `sim` is replaced by a network proxy with the same
## commands/events and WorldSim moves to the zone server.

const MENU := "res://client/scenes/main_menu.tscn"
const PLAYER_MANIFEST := "res://assets/characters/novice_male/manifest.json"
const HOLD_MOVE_INTERVAL := 0.2
const SAVE_SLOT := 1

## Set by the main menu before changing scene: "continue" or "new".
static var start_mode := "continue"
## World Builder playtest: when set, a throw-away character starts on this map
## (the builder put the draft into GameData.content) and nothing is saved.
static var playtest_map := ""
static var playtest_return := ""
## Phase 03: set by the online lobby. The world comes from the zone server
## (Online.net_sim); nothing is saved locally.
static var online := false
const LOBBY := "res://client/scenes/online_lobby.tscn"

var db: ContentDB
var sim: WorldSim
var iso: IsoProjection
var world: Node2D
var ground: Polygon2D
var ground_tiles: GroundLayer       ## hand-painted ground (maps with "ground_layer")
var water: WaterLayer               ## continuous river surface (maps with "water_layer")
var env_props: Array[EnvProp] = []
var map_debug: MapDebugOverlay
var camera: Camera2D
var cam_cfg: Dictionary = {}
var zoom_target := 1.3
const CAMERA_PATH := "res://data/config/camera.json"
var effects: EnvEffects
var hud: GameHud
var player_view: WorldViews.PlayerView
var views: Dictionary = {}        ## entity id -> EntityView (monsters, npcs)
var loot_views: Dictionary = {}   ## loot id -> LootView
var load_problems: Array = []
var debug_overlay := false

var _hover: WorldViews.EntityView
var _selected := -1
var _mouse_held := false
var _hold_t := 0.0
var _last_input := Vector2.ZERO
var _autosave_t := 0.0
var _autosave_interval := 30.0
var _perf_frames := 0
var _perf_time := 0.0
var _perf_worst := 0.0
var _ready_ok := false


func _ready() -> void:
	iso = GameData.iso
	db = GameData.content
	if not db.is_valid():
		_show_fatal("Content errors:\n" + "\n".join(db.errors))
		return
	var data: Dictionary = {}
	var fresh := false
	if online:
		var ns: NetSim = Online.net_sim
		if ns == null or not ns.connected or ns.player == null:
			_show_fatal("Not connected to a game server.")
			return
		sim = ns
	else:
		sim = WorldSim.new(db)
		if start_mode != "new" and playtest_map.is_empty():
			data = LocalSave.load_data(SAVE_SLOT)
		fresh = data.is_empty()
		if fresh:
			data = WorldSim.new_character_data(db, tr("DEFAULT_NAME"))
		if not playtest_map.is_empty():
			data.character["map"] = playtest_map
			data.character["spawn"] = "default"
		load_problems = sim.load_character(data)
	_autosave_interval = float(db.b("save", "autosave_interval", 30.0))

	ground = Polygon2D.new()
	ground.name = "Ground"
	ground.z_index = -10
	var mat := ShaderMaterial.new()
	mat.shader = load("res://client/scenes/placeholder_ground.gdshader")
	mat.set_shader_parameter("tile_w", iso.tile_w)
	mat.set_shader_parameter("tile_h", iso.tile_h)
	ground.material = mat
	add_child(ground)
	water = WaterLayer.new()
	water.name = "Water"
	add_child(water)
	ground_tiles = GroundLayer.new()
	ground_tiles.name = "GroundTiles"
	add_child(ground_tiles)
	world = Node2D.new()
	world.name = "World"
	world.y_sort_enabled = true
	add_child(world)
	player_view = WorldViews.PlayerView.new()
	player_view.name = "PlayerView"
	player_view.entity_id = sim.player.id
	world.add_child(player_view)
	player_view.setup(PLAYER_MANIFEST)
	cam_cfg = JsonUtil.read_dict(CAMERA_PATH, [])
	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = float(cam_cfg.get("follow_smoothing", 7.0))
	camera.offset = MapDef._v2(cam_cfg.get("offset", [0, -60]))
	player_view.add_child(camera)
	set_zoom(float(cam_cfg.get("zoom_default", 1.3)), true)
	map_debug = MapDebugOverlay.new()
	map_debug.name = "MapDebug"
	add_child(map_debug)
	UserSettings.ensure_loaded()
	effects = EnvEffects.new()
	effects.name = "EnvEffects"
	add_child(effects)

	var layer := CanvasLayer.new()
	layer.layer = 10   # above the lighting tint (1) and lights (2)
	add_child(layer)
	hud = GameHud.new()
	layer.add_child(hud)
	var client_cfg: Dictionary = data.get("client", {})
	var hb: Array = client_cfg.get("hotbar", [])
	for i in mini(hb.size(), GameHud.HOTBAR_SIZE):
		hud.hotbar_items[i] = str(hb[i]) if db.items.has(str(hb[i])) else ""
	hud.setup(sim, _send)
	hud.request_save.connect(func() -> void: save_game(true))
	hud.request_main_menu.connect(_back_to_menu)
	hud.request_effects_cycle.connect(func() -> void:
		UserSettings.cycle_quality()
		_apply_effects())
	hud.request_lighting_cycle.connect(func() -> void:
		UserSettings.cycle_lighting(str(sim.map.raw.get("lighting", "")))
		_apply_effects())
	_rebuild_map()
	sim.take_events()   # initial map_changed already applied
	if online:
		_setup_online()
	else:
		hud.log_msg(tr("MSG_WELCOME_NEW") if fresh else tr("MSG_WELCOME_BACK"), ErTheme.GOLD_BRIGHT)
		hud.log_msg(tr("MSG_PROTOTYPE_NOTE"), ErTheme.STEEL)
	hud.log_msg(tr("MSG_CONTROLS"), ErTheme.BEIGE)
	if not playtest_map.is_empty():
		hud.log_msg("WORLD BUILDER PLAYTEST — %s (draft). Progress is NOT saved. Esc -> back to the builder." % playtest_map, ErTheme.WARN)
	for p in load_problems:
		hud.log_msg("Save check: " + str(p), ErTheme.WARN)
		push_warning("Save check: " + str(p))
	_ready_ok = true


func _show_fatal(text: String) -> void:
	push_error(text)
	var l := Label.new()
	l.text = text
	l.position = Vector2(40, 40)
	var layer := CanvasLayer.new()
	layer.add_child(l)
	add_child(layer)


## Intent gateway: the only way this scene changes game state.
func _send(cmd: String, args: Array = []) -> Dictionary:
	var res: Dictionary = (sim as NetSim).request(cmd, args) if sim is NetSim else sim.callv("cmd_" + cmd, args)
	if not bool(res.get("ok", false)) and str(res.get("error", "")) != "":
		hud.show_error(str(res.error))
	return res


# ---------------------------------------------------------------- map views

func _rebuild_map() -> void:
	for c in world.get_children():
		if c != player_view:
			c.queue_free()
	for c in get_children():
		if c is WorldViews.PortalView or c is WorldViews.ClosedPortalView or c is EnvProp:
			c.queue_free()
	env_props.clear()
	views.clear()
	loot_views.clear()
	_hover = null
	_selected = -1
	var m := sim.map
	var w := float(m.width)
	var h := float(m.height)
	ground.polygon = PackedVector2Array([iso.world_to_screen(Vector2(0, 0)), iso.world_to_screen(Vector2(w, 0)), iso.world_to_screen(Vector2(w, h)), iso.world_to_screen(Vector2(0, h))])
	ground.modulate = Color(str(m.raw.get("ground", {}).get("tint", "#55603f"))).lightened(0.35)
	var layer_def: Dictionary = m.raw.get("ground_layer", {})
	var tiled := not layer_def.is_empty() and ground_tiles.setup(layer_def, m.width, m.height)
	ground_tiles.visible = tiled
	ground.visible = not tiled
	var water_def: Variant = m.raw.get("water_layer", null)
	water.visible = water_def is Dictionary and water.setup(water_def as Dictionary)
	for o in m.objects:
		var ep := EnvProp.new()
		if not ep.setup(o):
			continue
		ep.player = player_view
		if ep.sort_mode == "ground":
			add_child(ep)
		else:
			world.add_child(ep)
		env_props.append(ep)
	map_debug.setup(m)
	map_debug.visible = debug_overlay
	_apply_effects()
	for p in m.props:
		var t := MapDef._v2(p.get("tile", [0, 0]))
		var sz := MapDef._v2(p.get("size", [1, 1]))
		var prop := PlaceholderProp.new()
		prop.footprint = sz
		prop.height_px = float(p.get("height", 100))
		prop.label = str(p.get("label", ""))
		prop.base_color = _prop_color(str(p.get("kind", "")))
		prop.position = iso.world_to_screen(t + sz * 0.5)
		prop.player = player_view
		world.add_child(prop)
	for p in m.portals:
		var pv := WorldViews.PortalView.new()
		pv.setup(p.rect, ContentDB.text(p.label))
		add_child(pv)
	for p in m.closed_portals:
		var cv := WorldViews.ClosedPortalView.new()
		cv.setup(p.rect, tr("PORTAL_CLOSED_LABEL") % ContentDB.text(p.label))
		add_child(cv)
	for e: SimEntity in sim.entities.values():
		_add_entity_view(e)
	for l: Dictionary in sim.loot.values():
		_add_loot_view(l)
	_place_views(1.0)
	_apply_camera_bounds()
	camera.reset_smoothing()
	hud.target_id = -1


func _prop_color(kind: String) -> Color:
	match kind:
		"house": return Color("6a5040")
		"tree": return Color("3f5232")
		"rock": return Color("5d5a55")
		"fence": return Color("6e5a40")
		"well": return Color("5a5a60")
		"ruin": return Color("595048")
		"crate": return Color("6e4f33")
	return Color("5b5148")


func _add_entity_view(e: SimEntity) -> void:
	if e.kind == SimEntity.PLAYER and e.id == sim.player.id:
		return
	var v: WorldViews.EntityView
	if e.kind == SimEntity.PLAYER:
		# Another player (online): the same official Novice art, with a name tag.
		var pv := WorldViews.PlayerView.new()
		pv.setup(PLAYER_MANIFEST)
		pv.display_name = e.display_name
		if not e.alive:
			pv.play_death()
		v = pv
	elif e.kind == SimEntity.MONSTER:
		var mv := WorldViews.MonsterView.new()
		mv.setup(db.monster(e.def_id))
		mv.set_hp(e.hp, e.max_hp())
		if not e.alive:
			mv.die()
		v = mv
	else:
		var nv := WorldViews.NpcView.new()
		nv.setup(db.npcs.get(e.def_id, {}), str(e.facing))
		v = nv
	v.entity_id = e.id
	if e.kind == SimEntity.MONSTER:
		v.add_to_group(PlaceholderProp.OCCLUDABLE_GROUP)
	world.add_child(v)
	views[e.id] = v
	_apply_debug(v)


func _add_loot_view(l: Dictionary) -> void:
	var lv := WorldViews.LootView.new()
	lv.entity_id = int(l.id)
	lv.setup(l.item)
	lv.position = iso.world_to_screen(l.pos)
	lv.add_to_group(PlaceholderProp.OCCLUDABLE_GROUP)
	world.add_child(lv)
	loot_views[int(l.id)] = lv


func _place_views(alpha: float) -> void:
	var p := sim.player
	player_view.position = iso.world_to_screen(p.prev_pos.lerp(p.pos, alpha))
	for id in views:
		var e: SimEntity = sim.entity(id)
		if e != null:
			(views[id] as Node2D).position = iso.world_to_screen(e.prev_pos.lerp(e.pos, alpha))


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	if not _ready_ok:
		return
	_perf_frames += 1
	_perf_time += delta
	_perf_worst = maxf(_perf_worst, delta)
	_poll_keyboard()
	if _mouse_held and not hud.is_dead_panel_visible():
		_hold_t -= delta
		if _hold_t <= 0.0 and sim.player.intent in ["", "move"]:
			_hold_t = HOLD_MOVE_INTERVAL
			sim.cmd_move(iso.screen_to_world(get_global_mouse_position()))
	var alpha := sim.advance(delta)
	for ev: Dictionary in sim.take_events():
		_handle_event(ev)
		hud.on_event(ev)
	_place_views(alpha)
	if absf(camera.zoom.x - zoom_target) > 0.0005:
		var z := lerpf(camera.zoom.x, zoom_target, 1.0 - exp(-float(cam_cfg.get("zoom_smoothing", 10.0)) * delta))
		camera.zoom = Vector2(z, z)
	player_view.sync(sim.player, delta)
	if online:
		_sync_remote_views()
	for id in views:
		if views[id] is WorldViews.MonsterView:
			var me: SimEntity = sim.entity(id)
			if me != null:
				(views[id] as WorldViews.MonsterView).sync(me, delta)
		elif views[id] is WorldViews.PlayerView:
			var pe: SimEntity = sim.entity(id)
			var rv := views[id] as WorldViews.PlayerView
			if pe != null:
				if pe.alive and rv.dead:
					rv.play_respawn()   # other players' respawns arrive as state, not events
				rv.sync(pe, delta)
	_update_hover()
	for id in views:
		views[id].selected = id == _selected
	hud.target_id = _selected if views.has(_selected) and views[_selected] is WorldViews.MonsterView else -1
	var rr := player_view.renderer
	var miss_text := ""
	if rr.is_missing:
		if rr.is_placeholder:
			miss_text = tr("GAME_STILL_DIR") % [rr.requested_dir, rr.requested_state]
		elif rr.shown_dir != rr.requested_dir:
			miss_text = tr("GAME_MISSING_DIR") % [rr.requested_dir, rr.current_key()]
		else:
			miss_text = "MISSING ASSET: " + rr.missing_reason
	hud.set_missing_asset(miss_text)
	hud.set_anim_debug(anim_debug_text(miss_text) if debug_overlay else "")
	hud.update_frame()
	_autosave_t += delta
	if _autosave_t >= _autosave_interval and not online:
		save_game(false)


func _poll_keyboard() -> void:
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if get_viewport().gui_get_focus_owner() is LineEdit:
		input = Vector2.ZERO
	var w := iso.screen_to_world_vector(input).normalized() if input != Vector2.ZERO else Vector2.ZERO
	if w != _last_input:
		_last_input = w
		sim.cmd_set_input(w)
	sim.cmd_set_running(Input.is_action_pressed("run_modifier"))


func _handle_event(ev: Dictionary) -> void:
	match str(ev.type):
		"map_changed":
			player_view.entity_id = sim.player.id   # online: a new zone gives a new entity id
			_rebuild_map()
			save_game(false)
		"attack":
			var src := int(ev.src)
			var dst: SimEntity = sim.entity(int(ev.dst))
			if src == sim.player.id:
				player_view.play_action("attack_normal", str(ev.facing), float(ev.motion))
				if player_view.renderer.shown_anim != "attack_normal":
					# No attack frames at all: placeholder slash so the swing is visible.
					var dir := iso.world_to_screen_vector(Direction8.to_world_vector(str(ev.facing)))
					player_view.add_child(WorldViews.SwingFx.new(dir))
			elif views.has(src) and views[src] is WorldViews.PlayerView:
				(views[src] as WorldViews.PlayerView).play_action("attack_normal", str(ev.facing), float(ev.motion))
			elif views.has(src) and dst != null and views[src] is WorldViews.MonsterView:
				var a: SimEntity = sim.entity(src)
				var amv := views[src] as WorldViews.MonsterView
				if amv.has_real_art():
					amv.play_attack(str(ev.facing), float(ev.motion))
				else:
					amv.lunge(iso.world_to_screen_vector(dst.pos - a.pos))
		"damage":
			_on_damage(ev)
		"ai":
			if str(ev.state) == "detect" and views.has(int(ev.entity)):
				var e_ai: SimEntity = sim.entity(int(ev.entity))
				(views[int(ev.entity)] as WorldViews.MonsterView).alert(float(db.monster(e_ai.def_id).get("detect_time", 0.6)) if e_ai else 0.6)
		"heal":
			if views.has(int(ev.entity)):
				(views[int(ev.entity)] as WorldViews.MonsterView).set_hp(int(ev.hp), int(ev.max_hp))
		"death":
			var id := int(ev.entity)
			if id == sim.player.id:
				player_view.play_death()
				_mouse_held = false
			elif views.has(id) and views[id] is WorldViews.PlayerView:
				(views[id] as WorldViews.PlayerView).play_death()
			elif views.has(id):
				(views[id] as WorldViews.MonsterView).die()
				if _selected == id:
					_selected = -1
		"respawn":
			var id2 := int(ev.entity)
			if views.has(id2):
				var e: SimEntity = sim.entity(id2)
				var mv := views[id2] as WorldViews.MonsterView
				mv.revive()
				mv.set_hp(e.hp, e.max_hp())
		"loot_spawn":
			_add_loot_view(sim.loot.get(int(ev.loot), {"id": int(ev.loot), "item": ev.item, "pos": ev.pos}))
		"loot_remove":
			var lid := int(ev.loot)
			if loot_views.has(lid):
				loot_views[lid].queue_free()
				loot_views.erase(lid)
		"exp":
			_float_at(player_view, "+%d EXP" % int(ev.amount), ErTheme.GOLD_BRIGHT, 15, -150)
		"gold":
			_float_at(player_view, "+%d %s" % [int(ev.amount), tr("GOLD")], ErTheme.GOLD, 14, -130)
		"level_up":
			_float_at(player_view, tr("LEVEL_UP"), ErTheme.GOLD_BRIGHT, 26, -175, 2.2)
			save_game(false)
		"item_used":
			if int(ev.get("heal", 0)) > 0:
				_float_at(player_view, "+%d" % int(ev.heal), ErTheme.GOOD, 18, -120)
		"healed_by_npc":
			_float_at(player_view, tr("HEALED"), ErTheme.GOOD, 18, -130)
		"npc_dialogue":
			hud.show_dialogue(int(ev.entity), str(ev.npc))
		"player_respawn":
			player_view.play_respawn()
			save_game(false)


func _on_damage(ev: Dictionary) -> void:
	var dst := int(ev.dst)
	var result := str(ev.result)
	var to_player := dst == sim.player.id
	var target: Node2D = player_view if to_player else views.get(dst, null)
	if target == null:
		return
	if result == "miss" or result == "out_of_range":
		_float_at(target, tr("MISS"), Color(ErTheme.STEEL, 0.9), 16, -90)
		return
	var amount := int(ev.amount)
	if to_player:
		player_view.play_hit(0.25)
		_float_at(target, str(amount), Color("e0574f"), 18, -110)
	elif target is WorldViews.PlayerView:
		(target as WorldViews.PlayerView).play_hit(0.25)
		_float_at(target, str(amount), Color("e0a07a"), 16, -110)
	else:
		var mv := target as WorldViews.MonsterView
		if amount > 0:
			mv.play_hit()
		else:
			mv.flash()
		mv.set_hp(int(ev.hp), int(ev.max_hp))
		if result == "crit":
			_float_at(target, "%d!" % amount, Color("ffd36a"), 26, -95, 1.3)
		else:
			_float_at(target, str(amount), Color.WHITE, 19, -90)


func _float_at(target: Node2D, text: String, col: Color, size: int, dy: float, life: float = 1.1) -> void:
	var f := WorldViews.FloatingText.new(text, col, size, life)
	f.position = target.position + Vector2(0, dy)
	world.add_child(f)


# ---------------------------------------------------------------- input

func _pick(screen_world_pos: Vector2) -> WorldViews.EntityView:
	var best: WorldViews.EntityView = null
	for v: WorldViews.EntityView in views.values():
		if v is WorldViews.MonsterView and not (v as WorldViews.MonsterView).alive:
			continue
		if v.contains_screen_point(screen_world_pos) and (best == null or v.position.y > best.position.y):
			best = v
	for v: WorldViews.EntityView in loot_views.values():
		if v.contains_screen_point(screen_world_pos) and (best == null or v.position.y > best.position.y or best.kind != "loot"):
			best = v
	return best


func _update_hover() -> void:
	var h := _pick(get_global_mouse_position())
	if h != _hover:
		if is_instance_valid(_hover):
			_hover.hovered = false
		_hover = h
		if h:
			h.hovered = true
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if _hover else Input.CURSOR_ARROW)


func _unhandled_input(event: InputEvent) -> void:
	if not _ready_ok:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_click(get_global_mouse_position())
			else:
				_mouse_held = false
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_zoom(zoom_target * float(cam_cfg.get("zoom_step", 1.12)))
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_zoom(zoom_target / float(cam_cfg.get("zoom_step", 1.12)))
	elif event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_I: hud.toggle_inventory()
			KEY_E: hud.toggle_equipment()
			KEY_1: hud.use_hotbar(0)
			KEY_2: hud.use_hotbar(1)
			KEY_3: hud.use_hotbar(2)
			KEY_4: hud.use_hotbar(3)
			KEY_G: _toggle_debug()
			KEY_TAB: _target_nearest()
			KEY_ESCAPE:
				if not hud.close_top_window():
					hud.toggle_menu()


## Click = target what is under the cursor, otherwise walk there.
func _click(at: Vector2) -> void:
	var v := _pick(at)
	if v != null:
		match v.kind:
			"monster":
				_selected = v.entity_id
				_send("attack", [v.entity_id])
				return
			"loot":
				_send("pickup", [v.entity_id])
				return
			"npc":
				_selected = v.entity_id
				_send("interact", [v.entity_id])
				return
	_selected = -1
	_mouse_held = true
	_hold_t = HOLD_MOVE_INTERVAL
	var res := _send("move", [iso.screen_to_world(at)])
	if bool(res.ok):
		var marker := WorldViews.FloatingText.new("+", ErTheme.GOLD, 16, 0.4)
		marker.position = at
		world.add_child(marker)


## Tab: select and attack the nearest living monster (within 10 tiles).
func _target_nearest() -> void:
	var id := sim.monster_near(sim.player.pos, 10.0)
	if id < 0:
		hud.show_error("no_monster_nearby")
		return
	_selected = id
	_send("attack", [id])


## Smooth zoom toward z, clamped to camera.json. instant = jump there without
## clamping (start-up, tests and overview captures only; players use the wheel).
func set_zoom(z: float, instant := false) -> void:
	zoom_target = z if instant else clampf(z, float(cam_cfg.get("zoom_min", 0.6)), float(cam_cfg.get("zoom_max", 2.2)))
	if instant:
		camera.zoom = Vector2(zoom_target, zoom_target)


## Keeps the view on the map: limits = the map diamond's screen box + margin.
func _apply_camera_bounds() -> void:
	var w := float(sim.map.width)
	var h := float(sim.map.height)
	var pts := [iso.world_to_screen(Vector2(0, 0)), iso.world_to_screen(Vector2(w, 0)), iso.world_to_screen(Vector2(w, h)), iso.world_to_screen(Vector2(0, h))]
	var box := Rect2(pts[0], Vector2.ZERO)
	for p: Vector2 in pts:
		box = box.expand(p)
	box = box.grow(float(cam_cfg.get("bounds_margin_px", 260)))
	camera.limit_left = int(box.position.x)
	camera.limit_top = int(box.position.y)
	camera.limit_right = int(box.end.x)
	camera.limit_bottom = int(box.end.y)
	camera.limit_smoothed = true


## (Re)builds the G04 environment effects for the current map and settings.
func _apply_effects() -> void:
	effects.setup(sim.map, env_props, camera)
	hud.set_display_settings(UserSettings.effects_quality, effects.preset_id)


## The animation debug panel (G key, pack START_CLAUDE_TH step 6): what the
## state machine asked for and what the renderer shows, so system behaviour can
## be checked separately from art completeness.
func anim_debug_text(miss_text: String = "") -> String:
	var rr := player_view.renderer
	var fsm := player_view.fsm
	var pe: SimEntity = sim.player if sim != null else null
	var status := "-"
	var pv := Vector2.ZERO
	var sc := 1.0
	if rr.manifest != null and rr.manifest.has_direction(rr.shown_anim, rr.shown_dir):
		status = str(rr.manifest.direction_data(rr.shown_anim, rr.shown_dir).get("status", "?"))
		pv = rr.manifest.pivot(rr.shown_anim, rr.shown_dir)
		sc = rr.manifest.scale_correction(rr.shown_anim, rr.shown_dir)
	var lines := PackedStringArray([
		"ANIMATION DEBUG (G)",
		"state: %s   locomotion: %s" % [fsm.current_state, fsm.locomotion_state],
		"facing: %s%s   move: %s" % [fsm.facing, "  (locked)" if fsm.is_facing_locked() else "", "%.2f" % pe.velocity.length() if pe != null else "-"],
		"requested: %s_%s" % [rr.requested_state, rr.requested_dir],
		"shown: %s   frame %d/%d   x%.2f" % [rr.current_key(), rr.sprite.frame + 1, rr.frame_count(), rr.sprite.speed_scale],
		"art: %s   pivot (%d,%d)   scale %.3f" % [status, int(pv.x), int(pv.y), sc],
		"missing: %s" % (miss_text if not miss_text.is_empty() else "-"),
	])
	return "\n".join(lines)


func _toggle_debug() -> void:
	debug_overlay = not debug_overlay
	var r := player_view.renderer
	r.show_pivot = debug_overlay
	r.show_hitbox = debug_overlay
	r.show_collision = debug_overlay
	map_debug.visible = debug_overlay
	for id in views:
		_apply_debug(views[id])


## Pivot / hitbox / collision overlays on monsters with real art (G key).
func _apply_debug(v: Node) -> void:
	if v is WorldViews.MonsterView and (v as WorldViews.MonsterView).renderer != null:
		var mr := (v as WorldViews.MonsterView).renderer
		mr.show_pivot = debug_overlay
		mr.show_hitbox = debug_overlay
		mr.show_collision = debug_overlay


# ---------------------------------------------------------------- save / exit

## Set when _back_to_menu already saved, so _exit_tree does not save twice.
var _exit_saved := false


func save_game(manual: bool) -> void:
	if online:
		if manual:
			hud.log_msg(tr("ONL_SERVER_SAVES"), ErTheme.STEEL)
		return
	if sim == null or sim.player == null or not playtest_map.is_empty():
		return
	_autosave_t = 0.0
	var data := sim.to_save()
	data["client"] = {"hotbar": hud.hotbar_items.duplicate()}
	var err := LocalSave.save(data, SAVE_SLOT)
	print("[save] %s map=%s level=%d exp=%d gold=%d" % [error_string(err), sim.map.id, sim.player.level, int(sim.character.exp), int(sim.character.gold)])
	if manual:
		hud.log_msg(tr("MSG_SAVED") if err == OK else tr("MSG_SAVE_FAILED") % error_string(err), ErTheme.GOOD if err == OK else ErTheme.BAD)


func _back_to_menu() -> void:
	if online:
		_exit_saved = true
		Online.leave_world()   # the server writes the final save
		get_tree().change_scene_to_file(LOBBY)
		return
	save_game(false)
	_exit_saved = true
	if not playtest_map.is_empty():
		var back := playtest_return if not playtest_return.is_empty() else MENU
		playtest_map = ""
		playtest_return = ""
		GameData.reload()   # drop the draft from memory
		get_tree().change_scene_to_file(back)
		return
	get_tree().change_scene_to_file(MENU)


# ---------------------------------------------------------------- online (Phase 03)

func _setup_online() -> void:
	hud.enable_chat(func(text: String) -> bool: return (sim as NetSim).send_chat(text))
	hud.log_msg(tr("ONL_JOINED") % [str(sim.character.name), Online.server_label()], ErTheme.GOLD_BRIGHT)
	hud.log_msg(tr("ONL_CHAT_HINT"), ErTheme.STEEL)
	var net: NetClient = Online.net
	net.connection_lost.connect(func() -> void:
		hud.set_connection_banner(tr("ONL_RECONNECTING"))
		hud.log_msg(tr("ONL_RECONNECTING"), ErTheme.WARN))
	net.reconnected.connect(func() -> void:
		hud.set_connection_banner("")
		hud.log_msg(tr("ONL_RECONNECTED"), ErTheme.GOOD))
	net.gave_up.connect(func(code: String) -> void:
		hud.set_connection_banner(tr("ONL_DISCONNECTED") % Online.error_text(code))
		hud.log_msg(tr("ONL_DISCONNECTED") % Online.error_text(code), ErTheme.BAD))


## Views follow the server's entity set (other players join / leave).
func _sync_remote_views() -> void:
	for e: SimEntity in sim.entities.values():
		if not views.has(e.id) and e.id != sim.player.id:
			_add_entity_view(e)
	for id: int in views.keys():
		if not sim.entities.has(id):
			(views[id] as Node).queue_free()
			views.erase(id)
			if _selected == id:
				_selected = -1
	for lid: int in sim.loot.keys():
		if not loot_views.has(lid):
			_add_loot_view(sim.loot[lid])


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _ready_ok:
		save_game(false)


func _exit_tree() -> void:
	if _ready_ok:
		if not _exit_saved:
			save_game(false)
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if _perf_time > 0.0:
		print("[perf] game_scene: %d frames in %.1fs, avg %.1f fps, worst frame %.1f ms, renderer %s" % [_perf_frames, _perf_time, _perf_frames / _perf_time, _perf_worst * 1000.0, RenderingServer.get_video_adapter_name()])
