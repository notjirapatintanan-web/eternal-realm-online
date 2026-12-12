extends Control
## Eternal Realm — World Builder Studio (Greenwood spec 06 §17, G05).
## Local owner tool: create/open/duplicate/resize maps, paint ground tiles and
## collision, place/move/scale/flip/duplicate/delete art objects from the asset
## library, place NPCs, monster spawns, portals, safe/PvP zones, lights and
## spawn points, undo/redo, import/export JSON, playtest the draft in the real
## game scene, validate, publish (history + audit log) and roll back.
## Gated by GmAccess (desktop editor binary only) and excluded from the Web export.

const MENU := "res://client/scenes/main_menu.tscn"
const SELF := "res://tools/world_builder_studio/world_builder.tscn"
const TOOLS := [
	["select", "Select / move"], ["tile", "Paint tile"], ["erase", "Erase tile"],
	["block", "Collision: block"], ["unblock", "Collision: clear"], ["object", "Place object"],
	["npc", "Place NPC"], ["spawn", "Monster spawn (drag)"], ["portal", "Portal (drag)"],
	["zone_safe", "Safe zone (drag)"], ["zone_pvp", "PvP zone (drag)"], ["light", "Place light"],
	["spawn_point", "Set spawn point"],
]
const RECT_TOOLS := ["spawn", "portal", "zone_safe", "zone_pvp"]
const BRUSH_TOOLS := ["tile", "erase", "block", "unblock"]

## Re-open after a playtest (the scene is rebuilt on return).
static var reopen_map := ""

var model := WorldBuilderModel.new()
var tool := "select"
var canvas: WorldBuilderCanvas
var _vp: SubViewport
var _vpc: SubViewportContainer
var _cam: Camera2D
var _status: Label
var _map_opt: OptionButton
var _tool_buttons := {}
var _asset_list: ItemList
var _asset_search: LineEdit
var _tile_list: ItemList
var _brush_spin: SpinBox
var _npc_opt: OptionButton
var _mon_opt: OptionButton
var _portal_map_opt: OptionButton
var _portal_spawn: LineEdit
var _light_opt: OptionButton
var _spawn_name: LineEdit
var _layers_box: VBoxContainer
var _inspector: VBoxContainer
var _report: RichTextLabel
var _history: ItemList
var _editor_name: LineEdit
var _title: Label
var _undo_btn: Button
var _redo_btn: Button
var _dialog: ConfirmationDialog
var _dialog_cb: Callable
var _file_dialog: FileDialog
var _assets: Array[Dictionary] = []
var _painting := false
var _drag_start := Vector2i(-1, -1)
var _panning := false
var _moving := false


func _ready() -> void:
	theme = ErTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("16120f")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	if not GmAccess.allowed():
		var l := Label.new()
		l.text = "ACCESS DENIED — " + GmAccess.denied_reason()
		l.set_anchors_preset(Control.PRESET_CENTER)
		add_child(l)
		return
	_build_ui()
	_refresh_map_list()
	var first := reopen_map if not reopen_map.is_empty() else "map_greenwood_village"
	var use_draft := not reopen_map.is_empty()
	reopen_map = ""
	if not model.list_maps().has(first) and not model.list_maps().is_empty():
		first = model.list_maps()[0]
	open_map(first, use_draft or model.has_draft(first))


# ------------------------------------------------------------------ UI

func _build_ui() -> void:
	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 6)
	add_child(root)
	root.add_child(_left_panel())
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(mid)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 18)
	_title.add_theme_color_override("font_color", ErTheme.GOLD_BRIGHT)
	mid.add_child(_title)
	_vpc = SubViewportContainer.new()
	_vpc.stretch = true
	_vpc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vpc.mouse_filter = Control.MOUSE_FILTER_STOP
	_vpc.gui_input.connect(_on_canvas_input)
	_vpc.mouse_exited.connect(func() -> void:
		canvas.hover = Vector2i(-1, -1)
		canvas.overlay.queue_redraw())
	mid.add_child(_vpc)
	_vp = SubViewport.new()
	_vp.handle_input_locally = false
	_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	_vpc.add_child(_vp)
	canvas = WorldBuilderCanvas.new()
	canvas.model = model
	_vp.add_child(canvas)
	_cam = Camera2D.new()
	_cam.zoom = Vector2(0.5, 0.5)
	_vp.add_child(_cam)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(0, 40)
	mid.add_child(_status)
	var help := Label.new()
	help.text = "Left: use tool   Right/Middle drag: pan   Wheel: zoom   Ctrl+Z / Ctrl+Y: undo/redo   Del: delete   Ctrl+D: duplicate   Ctrl+S: save draft   [ / ]: brush"
	help.add_theme_font_size_override("font_size", 12)
	help.add_theme_color_override("font_color", Color(ErTheme.STEEL, 0.8))
	mid.add_child(help)
	root.add_child(_right_panel())
	_dialog = ConfirmationDialog.new()
	_dialog.confirmed.connect(func() -> void: _dialog_cb.call())
	add_child(_dialog)
	_file_dialog = FileDialog.new()
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.filters = PackedStringArray(["*.json ; Map JSON"])
	_file_dialog.size = Vector2i(900, 600)
	add_child(_file_dialog)


func _section(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", ErTheme.GOLD_BRIGHT)
	parent.add_child(l)


func _btn(parent: Control, text: String, cb: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _left_panel() -> Control:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(330, 0)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	_section(v, "MAP")
	_map_opt = OptionButton.new()
	v.add_child(_map_opt)
	var row := HBoxContainer.new()
	v.add_child(row)
	_btn(row, "Open", func() -> void: _guard_dirty(func() -> void: open_map(_map_opt.get_item_text(_map_opt.selected), false)), "Open the published map (live file)")
	_btn(row, "Open draft", func() -> void: _guard_dirty(func() -> void: open_map(_map_opt.get_item_text(_map_opt.selected), true)), "Open the saved draft if there is one")
	var row2 := HBoxContainer.new()
	v.add_child(row2)
	_btn(row2, "New…", _ask_new)
	_btn(row2, "Duplicate…", _ask_duplicate)
	_btn(row2, "Resize…", _ask_resize)
	_section(v, "TOOLS")
	var grid := GridContainer.new()
	grid.columns = 2
	v.add_child(grid)
	for t: Array in TOOLS:
		var b := Button.new()
		b.text = str(t[1])
		b.toggle_mode = true
		b.pressed.connect(set_tool.bind(str(t[0])))
		grid.add_child(b)
		_tool_buttons[t[0]] = b
	var rot := Button.new()
	rot.text = "Rotate (disabled)"
	rot.disabled = true
	rot.tooltip_text = WorldBuilderModel.ROTATE_DISABLED_REASON
	grid.add_child(rot)
	var brow := HBoxContainer.new()
	v.add_child(brow)
	var bl := Label.new()
	bl.text = "Brush (cells)"
	brow.add_child(bl)
	_brush_spin = SpinBox.new()
	_brush_spin.min_value = 1
	_brush_spin.max_value = 9
	_brush_spin.value_changed.connect(func(x: float) -> void: canvas.brush = int(x))
	brow.add_child(_brush_spin)
	_section(v, "GROUND TILES (owner atlas)")
	_tile_list = ItemList.new()
	_tile_list.custom_minimum_size = Vector2(0, 170)
	_tile_list.max_columns = 0
	_tile_list.icon_mode = ItemList.ICON_MODE_TOP
	_tile_list.fixed_icon_size = Vector2i(56, 56)
	_tile_list.item_selected.connect(func(_i: int) -> void: set_tool("tile"))
	v.add_child(_tile_list)
	_section(v, "ASSET LIBRARY")
	_asset_search = LineEdit.new()
	_asset_search.placeholder_text = "Search assets (name, id, category)…"
	_asset_search.text_changed.connect(func(_t: String) -> void: _refresh_assets())
	v.add_child(_asset_search)
	_asset_list = ItemList.new()
	_asset_list.custom_minimum_size = Vector2(0, 260)
	_asset_list.fixed_icon_size = Vector2i(48, 48)
	_asset_list.item_selected.connect(func(_i: int) -> void: set_tool("object"))
	v.add_child(_asset_list)
	_section(v, "PLACEMENT OPTIONS")
	_npc_opt = _labeled_opt(v, "NPC")
	_mon_opt = _labeled_opt(v, "Monster")
	_portal_map_opt = _labeled_opt(v, "Portal to map")
	_portal_spawn = LineEdit.new()
	_portal_spawn.text = "default"
	_portal_spawn.placeholder_text = "target spawn name"
	v.add_child(_portal_spawn)
	_light_opt = _labeled_opt(v, "Light type")
	_spawn_name = LineEdit.new()
	_spawn_name.text = "default"
	_spawn_name.placeholder_text = "spawn point name"
	v.add_child(_spawn_name)
	for id in GameData.content.npcs:
		_npc_opt.add_item(str(id))
	for id in GameData.content.monsters:
		_mon_opt.add_item(str(id))
	return sc


func _labeled_opt(parent: Control, text: String) -> OptionButton:
	var h := HBoxContainer.new()
	parent.add_child(h)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(110, 0)
	h.add_child(l)
	var o := OptionButton.new()
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.clip_text = true
	h.add_child(o)
	return o


func _right_panel() -> Control:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(340, 0)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	var ur := HBoxContainer.new()
	v.add_child(ur)
	_undo_btn = _btn(ur, "Undo", func() -> void: _after_edit(model.undo(), true))
	_redo_btn = _btn(ur, "Redo", func() -> void: _after_edit(model.redo(), true))
	_btn(ur, "Main menu", func() -> void: _guard_dirty(func() -> void: get_tree().change_scene_to_file(MENU)))
	_section(v, "LAYERS")
	_layers_box = VBoxContainer.new()
	v.add_child(_layers_box)
	_section(v, "SELECTION")
	_inspector = VBoxContainer.new()
	v.add_child(_inspector)
	_section(v, "DRAFT / PUBLISH")
	var r1 := HBoxContainer.new()
	v.add_child(r1)
	_btn(r1, "Save draft", _save_draft, "maps/_world_builder/<map>/draft.json (the live map is not changed)")
	_btn(r1, "Validate", _validate)
	_btn(r1, "Playtest", _playtest, "Run the draft in the real game scene (nothing is saved)")
	var r2 := HBoxContainer.new()
	v.add_child(r2)
	_btn(r2, "Import JSON…", _import)
	_btn(r2, "Export JSON…", _export)
	_btn(r2, "Discard draft", func() -> void: _confirm("Delete the saved draft of %s?" % model.map_id, func() -> void:
		model.discard_draft()
		_set_status("Draft deleted.", false)))
	var nr := HBoxContainer.new()
	v.add_child(nr)
	var nl := Label.new()
	nl.text = "Editor"
	nr.add_child(nl)
	_editor_name = LineEdit.new()
	_editor_name.text = "owner"
	_editor_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nr.add_child(_editor_name)
	_btn(v, "PUBLISH to game (validate → history → write → audit)", _publish)
	_report = RichTextLabel.new()
	_report.custom_minimum_size = Vector2(0, 170)
	_report.fit_content = false
	_report.scroll_following = false
	v.add_child(_report)
	_section(v, "HISTORY (published versions)")
	_history = ItemList.new()
	_history.custom_minimum_size = Vector2(0, 140)
	v.add_child(_history)
	_btn(v, "Roll back to selected version", _rollback)
	return sc


# ------------------------------------------------------------------ map / state

func open_map(id: String, use_draft: bool) -> void:
	if not model.open_map(id, use_draft):
		_set_status("Cannot open %s: %s" % [id, str(model.last_errors)], true)
		return
	_after_open("Opened %s%s" % [id, " (draft)" if use_draft and model.has_draft(id) else ""])


func _after_open(msg: String) -> void:
	canvas.selection = []
	_refresh_map_list()
	for i in _map_opt.item_count:
		if _map_opt.get_item_text(i) == model.map_id:
			_map_opt.select(i)
	_refresh_tiles()
	_refresh_assets()
	_refresh_layers()
	_refresh_history()
	_refresh_portal_targets()
	_light_opt.clear()
	for t in model.light_types():
		_light_opt.add_item(t)
	canvas.rebuild()
	var sz := model.size()
	_cam.position = GameData.iso.world_to_screen(Vector2(sz) * 0.5)
	_refresh_inspector()
	_update_title()
	_set_status(msg, false)


func _refresh_map_list() -> void:
	_map_opt.clear()
	for id in model.list_maps():
		_map_opt.add_item(id)


func _refresh_portal_targets() -> void:
	_portal_map_opt.clear()
	for id in model.list_maps():
		_portal_map_opt.add_item(id)


func _refresh_tiles() -> void:
	_tile_list.clear()
	var gl: Dictionary = model.doc.get("ground_layer", {})
	var atlas := load(str(gl.get("atlas", ""))) as Texture2D
	for t: Dictionary in gl.get("tiles", []):
		var icon: Texture2D = null
		if atlas != null:
			var at := AtlasTexture.new()
			at.atlas = atlas
			var r: Array = t.get("region", [0, 0, 1, 1])
			at.region = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
			icon = at
		var idx := _tile_list.add_item(str(t.get("id", "")).trim_prefix("gv_tile_"), icon)
		_tile_list.set_item_tooltip(idx, str(t.get("id", "")))
	if _tile_list.item_count > 0:
		_tile_list.select(0)


func _refresh_assets() -> void:
	_asset_list.clear()
	_assets = model.asset_library(_asset_search.text)
	for a in _assets:
		var tex := load(str(a.texture)) as Texture2D
		var i := _asset_list.add_item("%s  [%s]" % [a.asset_id.trim_prefix("gv_"), a.category], tex)
		_asset_list.set_item_tooltip(i, "%s\n%s\nstatus: %s" % [a.asset_id, a.name, a.status])


func _refresh_layers() -> void:
	for c in _layers_box.get_children():
		c.queue_free()
	for k: String in ["ground", "water", "grid", "collision", "markers", "lights"]:
		_layer_check(k, bool(canvas.layer_visible[k]), func(on: bool) -> void:
			canvas.layer_visible[k] = on
			canvas.rebuild())
	for l in model.object_layers():
		_layer_check("objects: " + l, not canvas.hidden_object_layers.has(l), func(on: bool) -> void:
			if on:
				canvas.hidden_object_layers.erase(l)
			else:
				canvas.hidden_object_layers[l] = true
			canvas.rebuild())


func _layer_check(text: String, on: bool, cb: Callable) -> void:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.toggled.connect(cb)
	_layers_box.add_child(c)


func _refresh_history() -> void:
	_history.clear()
	for h in model.history():
		var i := _history.add_item("#%d  %s  rev %d" % [h.seq, h.time, h.revision])
		_history.set_item_metadata(i, h.file)


func _update_title() -> void:
	var sz := model.size()
	_title.text = "WORLD BUILDER — %s  %dx%d  rev %d%s%s" % [model.map_id, sz.x, sz.y, int(model.doc.get("revision", 1)),
		"  • unsaved changes" if model.is_dirty() else "", "  • draft on disk" if model.has_draft(model.map_id) else ""]
	_undo_btn.disabled = not model.can_undo()
	_redo_btn.disabled = not model.can_redo()


func _set_status(t: String, bad: bool) -> void:
	_status.text = t
	_status.add_theme_color_override("font_color", ErTheme.BAD if bad else ErTheme.BEIGE)


func set_tool(t: String) -> void:
	tool = t
	for k in _tool_buttons:
		(_tool_buttons[k] as Button).button_pressed = k == t
	canvas.brush = int(_brush_spin.value) if BRUSH_TOOLS.has(t) else 1
	canvas.overlay.queue_redraw()


func _after_edit(changed: bool, full: bool) -> void:
	if changed:
		if full:
			canvas.rebuild()
			_refresh_layers()
		else:
			canvas.refresh_ground()
	elif not model.last_errors.is_empty():
		_set_status(str(model.last_errors[0]), true)
		model.last_errors = []
	if not model.doc.is_empty():
		_refresh_inspector()
		_update_title()


# ------------------------------------------------------------------ canvas input

func _canvas_local(pos: Vector2) -> Vector2:
	var k := Vector2(_vp.size) / _vpc.size if _vpc.size.x > 0 else Vector2.ONE
	return _vp.get_canvas_transform().affine_inverse() * (pos * k)


func _on_canvas_input(ev: InputEvent) -> void:
	if model.doc.is_empty():
		return
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom(1.15)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom(1.0 / 1.15)
		elif mb.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_panning = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			var cell := canvas.cell_at_screen(_canvas_local(mb.position))
			if mb.pressed:
				_press(cell, canvas.world_at_screen(_canvas_local(mb.position)))
			else:
				_release(cell)
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if _panning:
			_cam.position -= mm.relative * (Vector2(_vp.size) / _vpc.size) / _cam.zoom
			return
		var cell := canvas.cell_at_screen(_canvas_local(mm.position))
		if cell != canvas.hover:
			canvas.hover = cell
			if _painting:
				_paint(cell)
			if _drag_start.x >= 0:
				canvas.drag_rect = _rect_from(_drag_start, cell)
			canvas.overlay.queue_redraw()
			_status.text = "cell %d,%d  tile %s  %s" % [cell.x, cell.y, model.tile_id(model.tile_at(cell)), "BLOCKED" if model.is_cell_blocked(cell) or canvas.nav_blocked.has(cell) else ""]


func _zoom(f: float) -> void:
	var z := clampf(_cam.zoom.x * f, 0.12, 2.5)
	_cam.zoom = Vector2(z, z)


static func _rect_from(a: Vector2i, b: Vector2i) -> Rect2i:
	var p := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	return Rect2i(p, Vector2i(absi(a.x - b.x) + 1, absi(a.y - b.y) + 1))


func _brush_rect(c: Vector2i) -> Rect2i:
	var b := canvas.brush
	var half := (b - 1) >> 1
	return Rect2i(c - Vector2i(half, half), Vector2i(b, b))


func _press(cell: Vector2i, wpos: Vector2) -> void:
	match tool:
		"tile", "erase", "block", "unblock":
			model.begin_stroke()
			_painting = true
			_paint(cell)
		"spawn", "portal", "zone_safe", "zone_pvp":
			_drag_start = cell
			canvas.drag_rect = Rect2i(cell, Vector2i.ONE)
			canvas.overlay.queue_redraw()
		"select":
			var mk := model.marker_at(cell)
			if not mk.is_empty():
				canvas.selection = mk
			else:
				var oi := model.object_at(cell)
				canvas.selection = ["object", oi] if oi >= 0 else []
			_moving = not canvas.selection.is_empty()
			_drag_start = cell
			canvas.overlay.queue_redraw()
			_refresh_inspector()
		"object":
			var sel := _asset_list.get_selected_items()
			if sel.is_empty():
				_set_status("Choose an asset in the library first.", true)
				return
			var i := model.add_object(str(_assets[sel[0]].asset_id), cell)
			if i >= 0:
				canvas.selection = ["object", i]
			_after_edit(i >= 0, true)
		"npc":
			if _npc_opt.item_count == 0:
				return
			var i := model.add_npc(_npc_opt.get_item_text(_npc_opt.selected), cell)
			if i >= 0:
				canvas.selection = ["npc", i]
			_after_edit(i >= 0, true)
		"light":
			if _light_opt.item_count == 0:
				_set_status("This map has no light effect types (effects.json).", true)
				return
			var i := model.add_light(_light_opt.get_item_text(_light_opt.selected), wpos)
			if i >= 0:
				canvas.selection = ["light", i]
			_after_edit(i >= 0, true)
		"spawn_point":
			var name_ := _spawn_name.text.strip_edges()
			_after_edit(model.set_spawn_point(name_ if not name_.is_empty() else "default", Vector2(cell) + Vector2(0.5, 0.5)), true)


func _paint(cell: Vector2i) -> void:
	var r := _brush_rect(cell)
	match tool:
		"tile":
			var sel := _tile_list.get_selected_items()
			if not sel.is_empty():
				_after_edit(model.paint_tiles(r, sel[0]) > 0, false)
		"erase":
			_after_edit(model.paint_tiles(r, -1) > 0, false)
		"block":
			_after_edit(model.paint_collision(r, true) > 0, false)
		"unblock":
			_after_edit(model.paint_collision(r, false) > 0, false)


func _release(cell: Vector2i) -> void:
	if _painting:
		_painting = false
		model.end_stroke()
		canvas.rebuild()
		_update_title()
		return
	if _moving:
		_moving = false
		if cell != _drag_start and canvas.selection.size() == 2:
			var sel := canvas.selection
			var ok := false
			if sel[0] == "object":
				var fp: Array = model._obj(int(sel[1])).footprint
				ok = model.move_object(int(sel[1]), Vector2i(int(fp[0]), int(fp[1])) + cell - _drag_start)
			else:
				var mr := WorldBuilderModel.marker_rect(str(sel[0]), model.markers(str(sel[0]))[int(sel[1])])
				ok = model.move_marker(str(sel[0]), int(sel[1]), Vector2i(mr.position) + cell - _drag_start)
			_after_edit(ok, true)
		_drag_start = Vector2i(-1, -1)
		return
	if _drag_start.x < 0:
		return
	var r := _rect_from(_drag_start, cell)
	_drag_start = Vector2i(-1, -1)
	canvas.drag_rect = Rect2i()
	var i := -1
	match tool:
		"spawn":
			if _mon_opt.item_count > 0:
				i = model.add_monster_spawn(_mon_opt.get_item_text(_mon_opt.selected), r, 3, 12.0)
		"portal":
			if _portal_map_opt.item_count > 0:
				i = model.add_portal(r, _portal_map_opt.get_item_text(_portal_map_opt.selected), _portal_spawn.text.strip_edges())
		"zone_safe":
			i = model.add_zone(r, true, false)
		"zone_pvp":
			i = model.add_zone(r, false, true)
	if i >= 0:
		canvas.selection = [{"spawn": "spawn", "portal": "portal", "zone_safe": "zone", "zone_pvp": "zone"}[tool], i]
	_after_edit(i >= 0, true)


func _unhandled_key_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k == null or not k.pressed or model.doc.is_empty():
		return
	if k.ctrl_pressed and k.keycode == KEY_Z and not k.shift_pressed:
		_after_edit(model.undo(), true)
	elif k.ctrl_pressed and (k.keycode == KEY_Y or (k.keycode == KEY_Z and k.shift_pressed)):
		_after_edit(model.redo(), true)
	elif k.ctrl_pressed and k.keycode == KEY_S:
		_save_draft()
	elif k.ctrl_pressed and k.keycode == KEY_D:
		_duplicate_selected()
	elif k.keycode == KEY_DELETE:
		_delete_selected()
	elif k.keycode == KEY_BRACKETLEFT:
		_brush_spin.value -= 1
	elif k.keycode == KEY_BRACKETRIGHT:
		_brush_spin.value += 1
	else:
		return
	get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ inspector

func _refresh_inspector() -> void:
	for c in _inspector.get_children():
		c.queue_free()
	var sel := canvas.selection
	if sel.size() != 2:
		var l := Label.new()
		l.text = "Nothing selected (Select tool: click an object or marker; drag to move)."
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inspector.add_child(l)
		return
	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector.add_child(info)
	var row := HBoxContainer.new()
	_inspector.add_child(row)
	if sel[0] == "object":
		var o := model._obj(int(sel[1]))
		if o.is_empty():
			canvas.selection = []
			return
		info.text = "%s\nasset %s (%s)\nfootprint %s  scale %.2f  %s\nblocks %s  sort %s  status %s" % [o.id, o.asset, o.kind, str(o.footprint), float(o.scale),
			"FLIPPED" if bool(o.get("flip_h", false)) else "", str(o.blocks), str(o.sort), str(o.get("status", ""))]
		_btn(row, "Scale −", func() -> void: _after_edit(model.scale_object(int(sel[1]), 1.0 / 1.1) > 0.0, true))
		_btn(row, "Scale +", func() -> void: _after_edit(model.scale_object(int(sel[1]), 1.1) > 0.0, true))
		_btn(row, "Flip", func() -> void: _after_edit(model.flip_object(int(sel[1])), true), "Mirror this environment asset (never used for characters)")
		var rot := Button.new()
		rot.text = "Rotate"
		rot.disabled = true
		rot.tooltip_text = WorldBuilderModel.ROTATE_DISABLED_REASON
		row.add_child(rot)
		var row2 := HBoxContainer.new()
		_inspector.add_child(row2)
		_btn(row2, "Duplicate", _duplicate_selected)
		_btn(row2, "Delete", _delete_selected)
		return
	var kind := str(sel[0])
	var arr := model.markers(kind)
	if int(sel[1]) >= arr.size():
		canvas.selection = []
		return
	var m: Dictionary = arr[int(sel[1])]
	info.text = "%s: %s\n%s" % [kind, WorldBuilderModel.marker_label(kind, m), JSON.stringify(m)]
	for key: String in WorldBuilderModel.MARKER_FIELDS.get(kind, []):
		var h := HBoxContainer.new()
		_inspector.add_child(h)
		var l := Label.new()
		l.text = key
		l.custom_minimum_size = Vector2(90, 0)
		h.add_child(l)
		var v: Variant = m.get(key)
		if v is bool:
			var cb := CheckBox.new()
			cb.button_pressed = bool(v)
			cb.toggled.connect(func(on: bool) -> void: _after_edit(model.set_marker_field(kind, int(sel[1]), key, on), true))
			h.add_child(cb)
		elif key in ["count", "respawn", "scale"]:
			var sp := SpinBox.new()
			sp.min_value = 0.25 if key == "scale" else (1.0 if key == "count" else 0.5)
			sp.max_value = 4.0 if key == "scale" else (50.0 if key == "count" else 86400.0)
			sp.step = 0.25 if key == "scale" else (1.0 if key == "count" else 0.5)
			sp.value = float(v)
			sp.value_changed.connect(func(x: float) -> void: _after_edit(model.set_marker_field(kind, int(sel[1]), key, x), true))
			h.add_child(sp)
		else:
			var le := LineEdit.new()
			le.text = str(v)
			le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			le.text_submitted.connect(func(t: String) -> void: _after_edit(model.set_marker_field(kind, int(sel[1]), key, t), true))
			h.add_child(le)
	_btn(row, "Delete", _delete_selected)


func _delete_selected() -> void:
	var sel := canvas.selection
	if sel.size() != 2:
		return
	var ok := model.delete_object(int(sel[1])) if sel[0] == "object" else model.remove_marker(str(sel[0]), int(sel[1]))
	canvas.selection = []
	_after_edit(ok, true)


func _duplicate_selected() -> void:
	var sel := canvas.selection
	if sel.size() != 2 or sel[0] != "object":
		_set_status("Duplicate works on objects.", true)
		return
	var i := model.duplicate_object(int(sel[1]))
	if i >= 0:
		canvas.selection = ["object", i]
	_after_edit(i >= 0, true)


# ------------------------------------------------------------------ files / publish

func _save_draft() -> void:
	if model.save_draft():
		_set_status("Draft saved: " + model.draft_path(model.map_id), false)
	else:
		_set_status("Cannot write the draft.", true)
	_update_title()


func _validate() -> bool:
	var errs := model.validate()
	var t := ""
	if errs.is_empty():
		t = "[color=#8fd07a]VALID[/color] — ready to publish.\n"
	else:
		t = "[color=#e06050]%d ERROR(S)[/color]\n" % errs.size()
		for e in errs:
			t += "• %s\n" % str(e)
	for w in model.last_warnings:
		t += "[color=#c0a060]• %s[/color]\n" % str(w)
	_report.text = t
	return errs.is_empty()


func _publish() -> void:
	if not _validate():
		_set_status("Not published: fix the errors listed on the right.", true)
		return
	var who := _editor_name.text.strip_edges()
	if who.is_empty():
		_set_status("Type the editor name (audit log).", true)
		return
	_confirm("Publish %s to the game? The current live file is archived in history first." % model.map_id, func() -> void:
		var errs := model.publish(who)
		if errs.is_empty():
			GameData.reload()
			_refresh_map_list()
			_refresh_history()
			_set_status("Published %s (audit log: %s)." % [model.map_id, model.audit_path], false)
		else:
			_set_status("Publish failed: " + str(errs[0]), true)
		_update_title())


func _rollback() -> void:
	var s := _history.get_selected_items()
	if s.is_empty():
		_set_status("Select a version in the history list.", true)
		return
	var file := str(_history.get_item_metadata(s[0]))
	var who := _editor_name.text.strip_edges()
	_confirm("Roll %s back to %s? (The current live map is archived first.)" % [model.map_id, file], func() -> void:
		var errs := model.rollback(file, who if not who.is_empty() else "owner")
		if errs.is_empty():
			GameData.reload()
			_after_open("Rolled back to " + file)
		else:
			_set_status("Rollback failed: " + str(errs[0]), true))


func _playtest() -> void:
	if not _validate():
		_set_status("Playtest needs a valid draft (see errors).", true)
		return
	model.save_draft()
	GameData.content.maps[model.map_id] = model.doc.duplicate(true)
	GameScene.playtest_map = model.map_id
	GameScene.playtest_return = SELF
	reopen_map = model.map_id
	get_tree().change_scene_to_file("res://client/game/game_scene.tscn")


func _import() -> void:
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_reconnect_file(func(path: String) -> void:
		var ok := model.import_json(path, true)
		_after_edit(ok, true)
		if ok:
			_refresh_tiles()
			_set_status("Imported %s as the draft of %s (not published)." % [path, model.map_id], false))
	_file_dialog.popup_centered()


func _export() -> void:
	_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_file_dialog.current_file = model.map_id + ".json"
	_reconnect_file(func(path: String) -> void:
		_set_status(("Exported to " + path) if model.export_json(path) else "Export failed.", false))
	_file_dialog.popup_centered()


func _reconnect_file(cb: Callable) -> void:
	for c in _file_dialog.file_selected.get_connections():
		_file_dialog.file_selected.disconnect(c.callable)
	_file_dialog.file_selected.connect(cb)


func _confirm(text: String, cb: Callable) -> void:
	_dialog.dialog_text = text
	_dialog_cb = cb
	_dialog.popup_centered()


func _guard_dirty(cb: Callable) -> void:
	if model.is_dirty() and not model.doc.is_empty():
		_confirm("There are unsaved changes (not in the draft or published). Continue and lose them?", cb)
	else:
		cb.call()


func _ask_new() -> void:
	var box := _form_dialog("New map")
	var id := _form_line(box, "Map id", "map_new_area")
	var w := _form_spin(box, "Width", 32)
	var h := _form_spin(box, "Height", 32)
	_confirm_form(box, func() -> void:
		if model.new_map(id.text.strip_edges(), int(w.value), int(h.value)):
			_after_open("New map %s (draft only until saved/published). Ground uses the Greenwood atlas." % model.map_id)
		else:
			_set_status(str(model.last_errors[0]), true))


func _ask_duplicate() -> void:
	var box := _form_dialog("Duplicate map")
	var id := _form_line(box, "New id", model.map_id + "_copy")
	_confirm_form(box, func() -> void:
		if model.duplicate_map(id.text.strip_edges()):
			_after_open("Duplicated as %s (save draft / publish to keep it)." % model.map_id)
		else:
			_set_status(str(model.last_errors[0]), true))


func _ask_resize() -> void:
	var box := _form_dialog("Resize map (crop/extend at the bottom-right; revision +1 resets saved positions)")
	var w := _form_spin(box, "Width", model.size().x)
	var h := _form_spin(box, "Height", model.size().y)
	_confirm_form(box, func() -> void:
		var removed := model.resize(int(w.value), int(h.value))
		_after_edit(true, true)
		_set_status("Resized. Removed/moved: %s" % (", ".join(removed) if not removed.is_empty() else "nothing"), not removed.is_empty()))


var _form: ConfirmationDialog


func _form_dialog(title: String) -> VBoxContainer:
	if _form != null:
		_form.queue_free()
	_form = ConfirmationDialog.new()
	_form.title = title
	var v := VBoxContainer.new()
	_form.add_child(v)
	add_child(_form)
	return v


func _form_line(box: VBoxContainer, label: String, value: String) -> LineEdit:
	var h := HBoxContainer.new()
	box.add_child(h)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(90, 0)
	h.add_child(l)
	var le := LineEdit.new()
	le.text = value
	le.custom_minimum_size = Vector2(260, 0)
	h.add_child(le)
	return le


func _form_spin(box: VBoxContainer, label: String, value: int) -> SpinBox:
	var h := HBoxContainer.new()
	box.add_child(h)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(90, 0)
	h.add_child(l)
	var s := SpinBox.new()
	s.min_value = WorldBuilderModel.MIN_SIZE
	s.max_value = WorldBuilderModel.MAX_SIZE
	s.value = value
	h.add_child(s)
	return s


func _confirm_form(_box: VBoxContainer, cb: Callable) -> void:
	_form.confirmed.connect(cb)
	_form.popup_centered(Vector2i(460, 200))
