extends Node2D
## Phase 01 isometric test scene: Male Novice on a small placeholder map with
## props for collision, Y-sort depth and occlusion checks, a following camera
## and a HUD that reports exactly which asset is on screen.

const MAP_TILES := 14
const MENU := "res://client/scenes/main_menu.tscn"

var iso: IsoProjection
var world: Node2D
var player: PlayerCharacter
var camera: Camera2D
var ground: Polygon2D
var marker: Node2D
var hud_info: Label
var hud_warn: Label
var hud_warn_panel: PanelContainer
var _missing_text := ""
var _route_active := false
var _route_start := Vector2.ZERO
var _step_events := 0
var _perf_frames := 0
var _perf_time := 0.0
var _perf_worst := 0.0


func _ready() -> void:
	iso = GameData.iso
	_build_ground()
	world = Node2D.new()
	world.name = "World"
	world.y_sort_enabled = true
	add_child(world)
	_build_bounds()
	player = PlayerCharacter.new()
	player.name = "Player"
	world.add_child(player)
	player.global_position = iso.world_to_screen(Vector2(3.5, 3.5))
	player.asset_missing.connect(_on_asset_missing)
	player.clicked_ground.connect(_on_clicked)
	player.renderer.animation_event.connect(func(t, _d, _f): if t == "footstep": _step_events += 1)
	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 6.0
	camera.zoom = Vector2(1.4, 1.4)
	camera.offset = Vector2(0, -70)
	player.add_child(camera)
	_build_props()
	marker = _ClickMarker.new()
	world.add_child(marker)
	_build_hud()


func _build_ground() -> void:
	ground = Polygon2D.new()
	ground.name = "PlaceholderGround"
	var n := float(MAP_TILES)
	ground.polygon = PackedVector2Array([iso.world_to_screen(Vector2(0, 0)), iso.world_to_screen(Vector2(n, 0)), iso.world_to_screen(Vector2(n, n)), iso.world_to_screen(Vector2(0, n))])
	var mat := ShaderMaterial.new()
	mat.shader = load("res://client/scenes/placeholder_ground.gdshader")
	mat.set_shader_parameter("tile_w", iso.tile_w)
	mat.set_shader_parameter("tile_h", iso.tile_h)
	ground.material = mat
	ground.z_index = -10
	add_child(ground)


func _build_bounds() -> void:
	var n := float(MAP_TILES)
	var body := StaticBody2D.new()
	body.name = "MapBounds"
	var c := [Vector2(0, 0), Vector2(n, 0), Vector2(n, n), Vector2(0, n)]
	for i in 4:
		var seg := CollisionShape2D.new()
		var s := SegmentShape2D.new()
		s.a = iso.world_to_screen(c[i])
		s.b = iso.world_to_screen(c[(i + 1) % 4])
		seg.shape = s
		body.add_child(seg)
	add_child(body)


func _add_prop(tile: Vector2, h: float, col: Color, lbl := "PLACEHOLDER") -> void:
	var p := PlaceholderProp.new()
	p.height_px = h
	p.base_color = col
	p.label = lbl
	p.position = iso.world_to_screen(tile + Vector2(0.5, 0.5))
	p.player = player
	world.add_child(p)


func _build_props() -> void:
	# Pillars along the SE test route (route runs from tile 3.5,3.5 toward +X).
	_add_prop(Vector2(7, 1), 170, Color("5d5650"))
	_add_prop(Vector2(7, 6), 170, Color("5d5650"))
	# A low wall the player can walk behind / in front of.
	for x in range(2, 6):
		_add_prop(Vector2(x, 8), 95, Color("6a5a46"), "WALL (PH)" if x == 2 else "")
	# Crates in a corner.
	_add_prop(Vector2(10, 10), 60, Color("6e4f33"), "CRATE (PH)")
	_add_prop(Vector2(11, 10), 60, Color("6e4f33"))
	_add_prop(Vector2(10, 11), 60, Color("6e4f33"))
	_add_prop(Vector2(9, 4), 220, Color("4f4a47"), "TOWER (PH)")


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.theme = ErTheme.get_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	var info_panel := PanelContainer.new()
	info_panel.position = Vector2(12, 12)
	info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(info_panel)
	var iv := VBoxContainer.new()
	info_panel.add_child(iv)
	iv.add_child(ErTheme.header("Isometric Test Scene — Phase 01"))
	hud_info = Label.new()
	hud_info.add_theme_font_size_override("font_size", 13)
	iv.add_child(hud_info)

	hud_warn_panel = PanelContainer.new()
	hud_warn_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hud_warn_panel.position = Vector2(-300, 12)
	hud_warn_panel.custom_minimum_size = Vector2(600, 0)
	hud_warn_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_warn_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.35, 0.08, 0.06, 0.92)
	sb.border_color = ErTheme.WARN
	sb.set_border_width_all(2)
	sb.set_content_margin_all(8)
	hud_warn_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(hud_warn_panel)
	hud_warn = Label.new()
	hud_warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud_warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_warn_panel.add_child(hud_warn)

	var help_panel := PanelContainer.new()
	help_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help_panel.position = Vector2(12, -150)
	help_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(help_panel)
	var help := Label.new()
	help.add_theme_font_size_override("font_size", 13)
	help.text = "Left click: move   •   WASD / arrows: move   •   Shift: run (no run frames yet)\nMouse wheel or +/-: zoom   •   1/F1: pivot/hitbox/collision   •   2/F2: shadow\n3/F3: SE route test   •   R: reset position   •   Esc: menu\nGrey blocks and ground are PLACEHOLDER art for depth/collision testing only."
	help_panel.add_child(help)

	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	bar.position = Vector2(-470, 12)
	root.add_child(bar)
	_hud_button(bar, "SE route (3)", _start_route)
	_hud_button(bar, "Debug (1)", _toggle_debug)
	_hud_button(bar, "Shadow (2)", _toggle_shadow)
	_hud_button(bar, "Menu", func(): get_tree().change_scene_to_file(MENU))


func _hud_button(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)


func _toggle_debug() -> void:
	var r := player.renderer
	var on := not r.show_pivot
	r.show_pivot = on
	r.show_hitbox = on
	r.show_collision = on


func _toggle_shadow() -> void:
	player.renderer.show_shadow = not player.renderer.show_shadow


## Acceptance test 14: walk SE across open ground (no props on this line).
func _start_route() -> void:
	player.teleport(iso.world_to_screen(Vector2(1.5, 3.5)))
	_route_start = player.global_position
	_route_active = true
	player.move_to_screen(iso.world_to_screen(Vector2(6.0, 3.5)))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(1.1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(1.0 / 1.1)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			# F-keys can be taken by the browser, so 1/2/3 work as well.
			KEY_F1, KEY_1: _toggle_debug()
			KEY_F2, KEY_2: _toggle_shadow()
			KEY_F3, KEY_3: _start_route()
			KEY_R: player.teleport(iso.world_to_screen(Vector2(3.5, 3.5)))
			KEY_EQUAL, KEY_KP_ADD: _zoom(1.1)
			KEY_MINUS, KEY_KP_SUBTRACT: _zoom(1.0 / 1.1)
			KEY_ESCAPE: get_tree().change_scene_to_file(MENU)


func _zoom(f: float) -> void:
	camera.zoom = (camera.zoom * f).clamp(Vector2(0.5, 0.5), Vector2(3.5, 3.5))


func _on_clicked(p: Vector2) -> void:
	marker.show_at(p)


func _on_asset_missing(requested: String, shown: String, reason: String) -> void:
	_missing_text = "MISSING ASSET: %s  ->  showing %s (no mirroring)\n%s" % [requested, shown, reason]


func _exit_tree() -> void:
	# One console line per visit, so web builds can report performance too.
	if _perf_time > 0.0:
		print("[perf] iso_test_scene: %d frames in %.1fs, avg %.1f fps, worst frame %.1f ms, renderer %s" % [_perf_frames, _perf_time, _perf_frames / _perf_time, _perf_worst * 1000.0, RenderingServer.get_video_adapter_name()])


func _process(delta: float) -> void:
	_perf_frames += 1
	_perf_time += delta
	_perf_worst = maxf(_perf_worst, delta)
	var r := player.renderer
	var wp := iso.screen_to_world(player.global_position)
	hud_info.text = "State: %s   Facing: %s\nShown: %s   frame %d/%d   %.1f fps\nSpeed: %.0f px/s (%.2f tiles/s)   anim x%.2f\nTile: (%.2f, %.2f)   Zoom: %.2f   FPS: %d\nFootstep events: %d" % [
		player.fsm.current_state, player.fsm.facing, r.current_key(), r.sprite.frame + 1, r.frame_count(), r.effective_fps(),
		player.velocity.length(), player.mover.velocity.length(), r.speed_scale, wp.x, wp.y, camera.zoom.x, Engine.get_frames_per_second(), _step_events]
	hud_warn_panel.visible = r.is_missing
	if r.is_missing:
		hud_warn.text = _missing_text
	if _route_active and not player.mover.has_target and not player.mover.is_moving():
		_route_active = false


class _ClickMarker extends Node2D:
	var t := 0.0

	func _init() -> void:
		z_index = -5
		visible = false

	func show_at(p: Vector2) -> void:
		global_position = p
		t = 0.0
		visible = true

	func _process(delta: float) -> void:
		if not visible:
			return
		t += delta
		if t > 0.6:
			visible = false
		queue_redraw()

	func _draw() -> void:
		var k := 1.0 - t / 0.6
		var s := 14.0 + 10.0 * (1.0 - k)
		var pts := PackedVector2Array([Vector2(0, -s * 0.5), Vector2(s, 0), Vector2(0, s * 0.5), Vector2(-s, 0), Vector2(0, -s * 0.5)])
		draw_polyline(pts, Color(0.85, 0.72, 0.45, k), 2.0)
