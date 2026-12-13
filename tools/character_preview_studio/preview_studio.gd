extends Control
## Character Preview Studio (master spec section 09).
##
## Developer tool to inspect a character's animation assets before they go
## into the game: direction / animation / playback / FPS / scale / zoom /
## backgrounds / grid / pivot / hitbox / collision / shadow / onion skin,
## manifest + sprite-sheet import, frame-count and missing-asset validation,
## and layer-order inspection. Uses the same CharacterRenderer as the game.

const MENU := "res://client/scenes/main_menu.tscn"
const LEFT_W := 330
const RIGHT_W := 430

const BACKGROUNDS := [
	["Checker (transparency)", "checker"],
	["Placeholder ground (in-game look)", "ground"],
	["Charcoal Gray", Color("26252a")],
	["Dark Brown", Color("2b211b")],
	["Warm Beige", Color("d8c7a6")],
	["Muted Green", Color("4f5b3a")],
	["Dark Blue", Color("22304a")],
	["Magenta (edge halo check)", Color("ff00ff")],
	["White (edge halo check)", Color("ffffff")],
	["Black", Color("000000")],
]

var manifests: Array[CharacterManifest] = []
var manifest: CharacterManifest
var states_def: Dictionary

var renderer: CharacterRenderer
var stage: Node2D
var bg: _StageBackground
var camera: Camera2D
var viewport: SubViewport

var ui := {}
var dir_buttons := {}
var current_state := "idle"
var current_dir := "SE"
var _transition_running := false
var _transition_t := 0.0
var _transition_phase := -1
var _log_lines: PackedStringArray = []
var _file_mode := ""


func _ready() -> void:
	theme = ErTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	states_def = GameData.animation_states
	_build_layout()
	for p in GameData.list_character_manifests():
		_add_manifest(CharacterManifest.load_from_file(p), false)
	if manifests.is_empty():
		_log("No character manifests found under res://assets/characters")
	else:
		_select_manifest(0)


# ---------------------------------------------------------------- layout

func _build_layout() -> void:
	var bgc := ColorRect.new()
	bgc.color = Color("120f0d")
	bgc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bgc)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.add_theme_constant_override("separation", 0)
	add_child(h)
	h.add_child(_build_left())
	var vpc := SubViewportContainer.new()
	vpc.stretch = true
	vpc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vpc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vpc.gui_input.connect(_on_viewport_input)
	h.add_child(vpc)
	viewport = SubViewport.new()
	viewport.handle_input_locally = false
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	vpc.add_child(viewport)
	stage = Node2D.new()
	viewport.add_child(stage)
	bg = _StageBackground.new()
	stage.add_child(bg)
	renderer = CharacterRenderer.new()
	renderer.frame_changed.connect(func(_f): _refresh_playback_label())
	renderer.animation_event.connect(func(t, d, f): _log("event '%s' frame %d %s" % [t, f + 1, d]))
	stage.add_child(renderer)
	camera = Camera2D.new()
	camera.position = Vector2(0, -90)
	camera.zoom = Vector2(1.6, 1.6)
	stage.add_child(camera)
	h.add_child(_build_right())
	_build_file_dialog()


func _section(parent: Control, title: String) -> VBoxContainer:
	parent.add_child(HSeparator.new())
	parent.add_child(ErTheme.header(title, 15))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	parent.add_child(v)
	return v


func _labeled_slider(parent: Control, id: String, label: String, mn: float, mx: float, step: float, val: float, cb: Callable) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(70, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.value = val
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.focus_mode = Control.FOCUS_NONE
	row.add_child(s)
	var vl := Label.new()
	vl.custom_minimum_size = Vector2(52, 0)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(vl)
	s.value_changed.connect(func(v):
		vl.text = ("%.2f" if step < 1.0 else "%.0f") % v
		cb.call(v))
	vl.text = ("%.2f" if step < 1.0 else "%.0f") % val
	parent.add_child(row)
	ui[id] = s
	ui[id + "_label"] = vl


func _check(parent: Control, id: String, text: String, on: bool, cb: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(cb)
	parent.add_child(c)
	ui[id] = c
	return c


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _build_left() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(LEFT_W, 0)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	scroll.add_child(v)
	var title := ErTheme.header("Character Preview Studio", 20)
	v.add_child(title)
	var back := HBoxContainer.new()
	v.add_child(back)
	_button(back, "<- Menu", func(): get_tree().change_scene_to_file(MENU))
	ui.import_manifest_btn = _button(back, "Import Manifest...", func(): _open_file("manifest"))

	var s := _section(v, "Character")
	var co := OptionButton.new()
	co.item_selected.connect(_select_manifest)
	s.add_child(co)
	ui.character = co
	var st := Label.new()
	st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	st.add_theme_font_size_override("font_size", 12)
	st.add_theme_color_override("font_color", ErTheme.STEEL)
	s.add_child(st)
	ui.character_status = st

	s = _section(v, "Animation")
	var ao := OptionButton.new()
	ao.item_selected.connect(func(i): _set_state(ao.get_item_metadata(i)))
	s.add_child(ao)
	ui.anim = ao
	var anim_status := Label.new()
	anim_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	anim_status.add_theme_font_size_override("font_size", 12)
	s.add_child(anim_status)
	ui.anim_status = anim_status

	s = _section(v, "Direction (screen space)")
	var grid := GridContainer.new()
	grid.columns = 3
	s.add_child(grid)
	var group := ButtonGroup.new()
	for d in ["NW", "N", "NE", "W", "", "E", "SW", "S", "SE"]:
		if d == "":
			var c := Label.new()
			c.text = "+"
			c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			c.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			grid.add_child(c)
			continue
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(96, 30)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_set_dir.bind(d))
		grid.add_child(b)
		dir_buttons[d] = b

	s = _section(v, "Playback")
	var pb := HBoxContainer.new()
	s.add_child(pb)
	_button(pb, "|<", func(): renderer.step_frame(-1); _refresh_playback_label())
	ui.play = _button(pb, "Pause", _toggle_play)
	_button(pb, ">|", func(): renderer.step_frame(1); _refresh_playback_label())
	var fl := Label.new()
	fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pb.add_child(fl)
	ui.frame_label = fl
	_check(s, "manifest_fps", "Use manifest FPS", true, func(on):
		ui.fps.editable = not on
		renderer.set_fps_override(0.0 if on else ui.fps.value)
		_refresh_playback_label())
	_labeled_slider(s, "fps", "FPS", 1, 30, 0.5, 9, func(fps_value):
		if not ui.manifest_fps.button_pressed:
			renderer.set_fps_override(fps_value)
		_refresh_playback_label())
	ui.fps.editable = false
	_button(s, "Run transition test: Idle -> Walk -> Idle", _start_transition_test)

	s = _section(v, "View")
	_labeled_slider(s, "scale", "Scale", 0.1, 1.5, 0.01, 0.36, func(val): renderer.character_scale = val)
	_labeled_slider(s, "zoom", "Zoom", 0.25, 5.0, 0.05, 1.6, func(val): camera.zoom = Vector2(val, val))
	var bo := OptionButton.new()
	for b in BACKGROUNDS:
		bo.add_item(b[0])
	bo.item_selected.connect(func(i): bg.set_mode(BACKGROUNDS[i][1]))
	s.add_child(bo)
	ui.background = bo
	var flags := GridContainer.new()
	flags.columns = 2
	s.add_child(flags)
	_check(flags, "grid", "Grid", true, func(on): bg.show_grid = on; bg.queue_redraw())
	_check(flags, "pivot", "Pivot", true, func(on): renderer.show_pivot = on)
	_check(flags, "hitbox", "Hitbox", false, func(on): renderer.show_hitbox = on)
	_check(flags, "collision", "Collision", false, func(on): renderer.show_collision = on)
	_check(flags, "bounds", "Frame bounds", false, func(on): renderer.show_bounds = on)
	_check(flags, "shadow", "Shadow", true, func(on): renderer.show_shadow = on)
	_check(flags, "onion", "Onion skin", false, func(on): renderer.show_onion = on; renderer.onion.visible = false)
	_check(flags, "ground_motion", "Ground motion", false, func(on): bg.moving = on)
	var gm := Label.new()
	gm.text = "Ground motion scrolls the floor at game walk speed while the walk plays in place: feet should stay planted (foot-slide check)."
	gm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gm.add_theme_font_size_override("font_size", 11)
	gm.add_theme_color_override("font_color", ErTheme.STEEL)
	s.add_child(gm)

	s = _section(v, "Equipment (modular layers)")
	var wo := OptionButton.new()
	wo.add_item("Weapon: Iron Sword (baked into sprite)")
	wo.disabled = true
	s.add_child(wo)
	var ar := OptionButton.new()
	ar.add_item("Armor: Novice outfit (baked into sprite)")
	ar.disabled = true
	s.add_child(ar)
	var eq := Label.new()
	eq.text = "NOT AVAILABLE YET — the delivered frames are full-body sprites. Swapping weapon/armor needs separate layer assets (see docs/ASSET_REQUIREMENTS.md, section D)."
	eq.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	eq.add_theme_font_size_override("font_size", 12)
	eq.add_theme_color_override("font_color", ErTheme.WARN)
	s.add_child(eq)

	s = _section(v, "Import Sprite Sheet")
	var g2 := GridContainer.new()
	g2.columns = 2
	s.add_child(g2)
	ui.sheet_anim = _line(g2, "Animation", "idle")
	ui.sheet_dir = OptionButton.new()
	for d in Direction8.ALL:
		ui.sheet_dir.add_item(d)
	ui.sheet_dir.select(Direction8.ALL.find("SE"))
	_pair(g2, "Direction", ui.sheet_dir)
	ui.sheet_cols = _spin(g2, "Columns", 1, 32, 3)
	ui.sheet_rows = _spin(g2, "Rows", 1, 32, 2)
	ui.sheet_count = _spin(g2, "Frames (0=all)", 0, 512, 0)
	ui.sheet_fps = _spin(g2, "FPS", 1, 60, 8)
	ui.sheet_px = _spin(g2, "Pivot X", 0, 4096, 256)
	ui.sheet_py = _spin(g2, "Pivot Y", 0, 4096, 490)
	ui.import_sheet_btn = _button(s, "Import Sprite Sheet...", func(): _open_file("sheet"))
	var note := Label.new()
	note.text = "Imported sheets are added to the selected character in memory for preview only (files are not copied or modified)."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 11)
	note.add_theme_color_override("font_color", ErTheme.STEEL)
	s.add_child(note)
	if OS.has_feature("web"):
		# The browser build has no access to the local file system.
		for k in ["import_manifest_btn", "import_sheet_btn"]:
			ui[k].disabled = true
			ui[k].tooltip_text = "Desktop only: the web build cannot read local files."
		note.text = "File import is desktop-only (open the project in Godot). The web build previews the assets shipped with the game."
		note.add_theme_color_override("font_color", ErTheme.WARN)
	return panel


func _line(parent: Control, label: String, val: String) -> LineEdit:
	var e := LineEdit.new()
	e.text = val
	_pair(parent, label, e)
	return e


func _spin(parent: Control, label: String, mn: float, mx: float, val: float) -> SpinBox:
	var sp := SpinBox.new()
	sp.min_value = mn
	sp.max_value = mx
	sp.value = val
	_pair(parent, label, sp)
	return sp


func _pair(parent: Control, label: String, c: Control) -> void:
	var l := Label.new()
	l.text = label
	parent.add_child(l)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(c)


func _build_right() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(RIGHT_W, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	v.add_child(ErTheme.header("Asset Validation", 17))
	var val := RichTextLabel.new()
	val.bbcode_enabled = true
	val.size_flags_vertical = Control.SIZE_EXPAND_FILL
	val.size_flags_stretch_ratio = 2.2
	val.add_theme_font_size_override("normal_font_size", 12)
	val.add_theme_font_size_override("bold_font_size", 12)
	v.add_child(val)
	ui.validation = val
	v.add_child(ErTheme.header("Layer Ordering", 15))
	var lo := RichTextLabel.new()
	lo.bbcode_enabled = true
	lo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lo.size_flags_stretch_ratio = 0.9
	lo.add_theme_font_size_override("normal_font_size", 12)
	v.add_child(lo)
	ui.layers = lo
	v.add_child(ErTheme.header("Log", 15))
	var log_box := RichTextLabel.new()
	log_box.scroll_following = true
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_box.size_flags_stretch_ratio = 0.9
	log_box.add_theme_font_size_override("normal_font_size", 11)
	v.add_child(log_box)
	ui.log = log_box
	return panel


func _build_file_dialog() -> void:
	var fd := FileDialog.new()
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.size = Vector2i(900, 600)
	fd.use_native_dialog = false
	fd.file_selected.connect(_on_file_selected)
	add_child(fd)
	ui.file_dialog = fd


# ---------------------------------------------------------------- data

func _add_manifest(m: CharacterManifest, select: bool) -> void:
	manifests.append(m)
	var label := "%s  [%s]" % [m.display_name(), m.character_id()]
	if m.converted_from_legacy:
		label += " (legacy pack)"
	if not m.source_path.begins_with("res://"):
		label += " (external)"
	ui.character.add_item(label)
	for w in m.warnings:
		_log(w)
	for e in m.errors:
		_log("[color=#d0504a]ERROR[/color] %s" % e)
	if select:
		ui.character.select(manifests.size() - 1)
		_select_manifest(manifests.size() - 1)


func _select_manifest(i: int) -> void:
	if i < 0 or i >= manifests.size():
		return
	manifest = manifests[i]
	renderer.setup(manifest, states_def)
	ui.scale.value = manifest.default_scale()
	ui.character_status.text = "%s\nstatus: %s   frame %dx%d\n%s" % [manifest.source_path, manifest.data.get("status", "?"), manifest.frame_size().x, manifest.frame_size().y, "converted from legacy pack manifest" if manifest.converted_from_legacy else ""]
	_fill_anim_options()
	if not manifest.has_direction(current_state, current_dir):
		var a := manifest.animations()
		if not a.is_empty():
			current_state = "idle" if manifest.has_animation("idle") else a[0]
			var ds := manifest.directions_for(current_state)
			current_dir = "SE" if ds.has("SE") else ds[0]
	_apply()
	_refresh_validation()
	_log("Loaded %s (%d animations)" % [manifest.character_id(), manifest.animations().size()])


func _all_anim_names() -> Array[String]:
	var names: Array[String] = GameData.state_names()
	if manifest:
		for a in manifest.animations():
			if not names.has(a):
				names.append(a)
	return names


func _fill_anim_options() -> void:
	var ao: OptionButton = ui.anim
	ao.clear()
	var idx := 0
	for a in _all_anim_names():
		var n := manifest.directions_for(a).size()
		ao.add_item("%s   (%d/8 dirs)" % [a, n] if n > 0 else "%s   — MISSING" % a)
		ao.set_item_metadata(idx, a)
		if a == current_state:
			ao.select(idx)
		idx += 1


func _set_state(s: String) -> void:
	current_state = s
	_apply()


func _set_dir(d: String) -> void:
	current_dir = d
	_apply()


func _apply() -> void:
	if manifest == null:
		return
	renderer.play(current_state, current_dir, true)
	for d in dir_buttons:
		var b: Button = dir_buttons[d]
		var has := manifest.has_direction(current_state, d)
		b.text = d if has else "%s x" % d
		b.add_theme_color_override("font_color", ErTheme.BEIGE if has else ErTheme.BAD)
		b.add_theme_color_override("font_pressed_color", Color.WHITE if has else ErTheme.BAD)
		b.button_pressed = d == current_dir
	var r := renderer.resolve(current_state, current_dir)
	var target := int(states_def.get("states", {}).get(current_state, {}).get("target_frames", 0))
	if r.missing:
		ui.anim_status.text = "MISSING ASSET: %s_%s\nShowing %s_%s instead (never mirrored).\n%s" % [current_state, current_dir, r.anim, r.dir, r.reason]
		ui.anim_status.add_theme_color_override("font_color", ErTheme.BAD)
	else:
		var n := manifest.frame_count(current_state, current_dir)
		ui.anim_status.text = "%d frames (target %s) • %.2f fps • loop %s • pivot %s\nstatus: %s" % [n, str(target) if target > 0 else "-", manifest.fps(current_state), "on" if manifest.loops(current_state) else "off", manifest.pivot(current_state, current_dir), manifest.direction_data(current_state, current_dir).get("status", "?")]
		ui.anim_status.add_theme_color_override("font_color", ErTheme.GOOD if n == target or target == 0 else ErTheme.WARN)
	var ao: OptionButton = ui.anim
	for i in ao.item_count:
		if ao.get_item_metadata(i) == current_state:
			ao.select(i)
	ui.play.text = "Play" if renderer.is_paused() else "Pause"
	bg.walk_dir = current_dir
	_refresh_playback_label()
	_refresh_layers()


func _toggle_play() -> void:
	renderer.set_paused(not renderer.is_paused())
	ui.play.text = "Play" if renderer.is_paused() else "Pause"


func _refresh_playback_label() -> void:
	if not ui.has("frame_label"):
		return
	ui.frame_label.text = "%s  %d / %d  @ %.1f fps" % [renderer.current_key(), renderer.sprite.frame + 1, renderer.frame_count(), renderer.effective_fps()]


# ---------------------------------------------------------------- validation

## Runtime validation of the selected manifest. Returns {lines, errors, warnings, delivered, frames}.
func validate(m: CharacterManifest) -> Dictionary:
	var out := {"errors": [], "warnings": [], "delivered": 0, "combos": 0, "frames": 0, "target_frames": 0, "cells": {}}
	for a in _all_anim_names():
		if m.is_placeholder(a):
			continue   # placeholder stills are previewable but never count as delivered art
		var target := int(states_def.get("states", {}).get(a, {}).get("target_frames", 0))
		for d in Direction8.ALL:
			out.combos += 1
			out.target_frames += target
			var cell := {"state": "missing", "n": 0, "target": target, "draft": str(m.direction_data(a, d).get("status", "")) == "draft"}
			if m.has_direction(a, d):
				var paths := m.frame_paths(a, d)
				var dd := m.direction_data(a, d)
				var n := paths.size()
				var tex_list: Array = []
				if n == 0 and dd.has("sheet"):
					tex_list = FrameLoader.slice_sheet(m.resolve_path(str(dd.sheet.path)), int(dd.sheet.columns), int(dd.sheet.rows), int(dd.sheet.get("count", -1)))
					n = tex_list.size()
				cell.n = n
				cell.state = "ok"
				out.delivered += 1
				out.frames += n
				var bit := 0
				for p in paths:
					var t := FrameLoader.load_texture(p)
					if t == null:
						out.errors.append("%s/%s: cannot load %s" % [a, d, p.get_file()])
						cell.state = "error"
						continue
					var src_size := FrameLoader.source_size(p)   # the delivered master, not the trimmed runtime copy
					var fs_d := m.frame_size_for(a, d)
					if src_size != fs_d:
						out.errors.append("%s/%s: %s is %dx%d, manifest says %dx%d" % [a, d, p.get_file(), src_size.x, src_size.y, fs_d.x, fs_d.y])
						cell.state = "error"
					if FrameLoader.alpha_mode(p) == Image.ALPHA_BIT:
						bit += 1
				var dsize := m.frame_size_for(a, d)   # a pack may use its own cell size (Walk V14: 384x512)
				if not tex_list.is_empty():
					# Check the delivered sheet (not the scaled runtime copy): columns x rows cells of the frame size.
					var sp := m.sheet_path(a, d)
					var ssize := FrameLoader.source_size(sp)
					var want := Vector2i(dsize.x * int(dd.sheet.columns), dsize.y * int(dd.sheet.rows))
					if ssize != want:
						out.errors.append("%s/%s: sheet %s is %dx%d, expected %dx%d (%dx%d cells of %dx%d)" % [a, d, sp.get_file(), ssize.x, ssize.y, want.x, want.y, int(dd.sheet.columns), int(dd.sheet.rows), dsize.x, dsize.y])
						cell.state = "error"
					if FrameLoader.alpha_mode(sp) == Image.ALPHA_BIT:
						bit = n
				if bit > 0:
					out.warnings.append("%s/%s: %d/%d frames have 1-bit alpha (jagged edges) — request 8-bit alpha PNG" % [a, d, bit, n])
				var pv := m.pivot(a, d)
				if pv.x < 0 or pv.y < 0 or pv.x > dsize.x or pv.y > dsize.y:
					out.errors.append("%s/%s: pivot %s outside the %dx%d canvas" % [a, d, pv, dsize.x, dsize.y])
					cell.state = "error"
				if target > 0 and n != target and cell.state == "ok":
					cell.state = "count"
					out.warnings.append("%s/%s: %d frames, target %d" % [a, d, n, target])
			out.cells["%s/%s" % [a, d]] = cell
	return out


func _refresh_validation() -> void:
	if manifest == null:
		return
	var r := validate(manifest)
	var t := "[b]%s[/b]  —  %d / %d animation×direction sets delivered, %d / %d target frames (all %d states × 8 directions)\n\n" % [manifest.character_id(), r.delivered, r.combos, r.frames, r.target_frames, _all_anim_names().size()]
	t += "[table=9][cell][b]anim[/b]  [/cell]"
	for d in Direction8.ALL:
		t += "[cell][b]%s[/b] [/cell]" % d
	for a in _all_anim_names():
		t += "[cell]%s  [/cell]" % a
		for d in Direction8.ALL:
			if manifest.is_placeholder(a):
				t += ("[cell][color=#6fa8dc]PH[/color] [/cell]" if manifest.has_direction(a, d) else "[cell][color=#5a5048]·[/color] [/cell]")
				continue
			var c: Dictionary = r.cells["%s/%s" % [a, d]]
			match c.state:
				"ok": t += "[cell][color=#7fb069]ok%d%s[/color] [/cell]" % [c.n, "d" if c.draft else ""]
				"count": t += "[cell][color=#e0a040]%d/%d%s[/color] [/cell]" % [c.n, c.target, "d" if c.draft else ""]
				"error": t += "[cell][color=#d0504a]X[/color] [/cell]"
				_: t += "[cell][color=#5a5048]·[/color] [/cell]"
	t += "[/table]\n[color=#7fb069]okn[/color] delivered  [color=#e0a040]n/t[/color] wrong count  [color=#d0504a]X[/color] error  [color=#5a5048]·[/color] missing  [color=#6fa8dc]PH[/color] placeholder still (not counted)  d = draft pack (review required, not final art)\n\n"
	if r.errors.is_empty() and r.warnings.is_empty():
		t += "[color=#7fb069]No errors or warnings in delivered sets.[/color]\n"
	for e in r.errors:
		t += "[color=#d0504a]ERROR[/color] %s\n" % e
	for w in r.warnings:
		t += "[color=#e0a040]WARN[/color] %s\n" % w
	t += "\n[color=#a7a9ad]Missing sets: %d. Full list: docs/ASSET_REQUIREMENTS.md. Pixel-level checks (ground line, floating frames, size pop): tools/asset_audit/audit_character.py[/color]" % (r.combos - r.delivered)
	ui.validation.text = t


func _refresh_layers() -> void:
	var lo: Dictionary = GameData.layer_order
	var order: Array = lo.get("per_direction", {}).get(current_dir, lo.get("layers", []))
	var t := "Direction [b]%s[/b], back -> front:\n" % current_dir
	var parts: PackedStringArray = []
	for l in order:
		if str(l) == "full_body":
			parts.append("[color=#7fb069]full_body ok[/color]")
		else:
			parts.append("[color=#5a5048]%s[/color]" % l)
	t += " › ".join(parts)
	t += "\n[color=#a7a9ad]Only the full_body layer has assets. Grey layers are declared in data/animation/layer_order.json for modular equipment (Phase 05).[/color]"
	ui.layers.text = t


# ---------------------------------------------------------------- transition test

func _start_transition_test() -> void:
	if not manifest.has_animation("idle") or not manifest.has_animation("walk"):
		_log("[color=#d0504a]Transition test needs idle and walk frames.[/color]")
		return
	if not manifest.has_direction("walk", current_dir) or not manifest.has_direction("idle", current_dir):
		_log("[color=#e0a040]Direction %s missing for idle or walk — test runs on fallback frames.[/color]" % current_dir)
	renderer.set_paused(false)
	_transition_running = true
	_transition_t = 0.0
	_transition_phase = -1
	_log("Transition test started (%s)" % current_dir)


func _process(delta: float) -> void:
	# Ground speed that matches the walk at the current scale and playback rate.
	if renderer and manifest and renderer.shown_anim != "":
		var rate := renderer.effective_fps() / maxf(0.01, manifest.fps(renderer.shown_anim))
		bg.walk_speed_px = float(GameData.movement.get("walk_reference_speed", 135.0)) * (renderer.character_scale / manifest.default_scale()) * rate
	bg.animating = renderer != null and renderer.shown_anim == "walk" and not renderer.is_paused()
	if not _transition_running:
		return
	_transition_t += delta
	var walk_len := manifest.frame_count("walk", renderer.resolve("walk", current_dir).dir) / maxf(0.1, manifest.fps("walk"))
	var phases := [[0.0, "idle"], [1.5, "walk"], [1.5 + walk_len * 2.0, "idle"], [3.0 + walk_len * 2.0, ""]]
	for i in range(phases.size() - 1, -1, -1):
		if _transition_t >= phases[i][0]:
			if i != _transition_phase:
				_transition_phase = i
				if phases[i][1] == "":
					_transition_running = false
					_log("Transition test finished — pivot stayed at the node origin; check visually for size/pose pops.")
				else:
					current_state = phases[i][1]
					renderer.play(current_state, current_dir, true)
					var pv := manifest.pivot(renderer.shown_anim, renderer.shown_dir)
					_log("t=%.2fs -> %s (shown %s, pivot %s, sprite offset %s)" % [_transition_t, current_state, renderer.current_key(), pv, renderer.sprite.offset])
					_fill_anim_options()
					_apply()
			break


# ---------------------------------------------------------------- input / files

func _on_viewport_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			ui.zoom.value = ui.zoom.value * 1.1
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			ui.zoom.value = ui.zoom.value / 1.1
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_MIDDLE or event.button_mask & MOUSE_BUTTON_MASK_RIGHT):
		camera.position -= event.relative / camera.zoom


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_SPACE: _toggle_play()
		KEY_LEFT: renderer.step_frame(-1); _refresh_playback_label(); ui.play.text = "Play"
		KEY_RIGHT: renderer.step_frame(1); _refresh_playback_label(); ui.play.text = "Play"
		KEY_ESCAPE: get_tree().change_scene_to_file(MENU)


func _open_file(mode: String) -> void:
	_file_mode = mode
	var fd: FileDialog = ui.file_dialog
	fd.filters = PackedStringArray(["*.json ; Animation manifest"]) if mode == "manifest" else PackedStringArray(["*.png, *.webp ; Sprite sheet"])
	fd.title = "Import animation manifest" if mode == "manifest" else "Import sprite sheet"
	fd.current_dir = ProjectSettings.globalize_path("res://assets/characters")
	fd.popup_centered()


func _on_file_selected(path: String) -> void:
	if _file_mode == "manifest":
		import_manifest(path)
	else:
		import_sheet(path)


func import_manifest(path: String) -> void:
	var m := CharacterManifest.load_from_file(path)
	m.source_path = path
	_add_manifest(m, true)


func import_sheet(path: String) -> void:
	if manifest == null:
		return
	var cols := int(ui.sheet_cols.value)
	var rows := int(ui.sheet_rows.value)
	var count := int(ui.sheet_count.value)
	var tex := FrameLoader.load_texture(path)
	if tex == null:
		_log("[color=#d0504a]Cannot load sheet %s[/color]" % path)
		return
	var anim: String = (ui.sheet_anim as LineEdit).text.strip_edges().to_lower()
	var dir: String = Direction8.ALL[ui.sheet_dir.selected]
	var dd := {"status": "imported-preview", "pivot": [ui.sheet_px.value, ui.sheet_py.value], "frames": [], "use_sheet": true,
		"sheet": {"path": path, "columns": cols, "rows": rows, "count": count if count > 0 else cols * rows}}
	manifest.put_direction(anim, dir, dd, float(ui.sheet_fps.value), true)
	renderer.setup(manifest, states_def)
	current_state = anim
	current_dir = dir
	_fill_anim_options()
	_apply()
	_refresh_validation()
	var cell := Vector2(float(tex.get_width()) / cols, float(tex.get_height()) / rows)
	_log("Imported sheet %s as %s_%s: %d frames of %dx%d" % [path.get_file(), anim, dir, dd.sheet.count, cell.x, cell.y])


func _log(msg: String) -> void:
	_log_lines.append(msg)
	if ui.has("log"):
		ui.log.append_text(msg + "\n")
	print_rich("[Studio] ", msg)


# ---------------------------------------------------------------- stage background

class _StageBackground extends Node2D:
	var mode = "checker"
	var show_grid := true
	var moving := false
	var animating := false
	var walk_speed_px := 135.0
	var walk_dir := "SE"
	var scroll := Vector2.ZERO
	var ground: Polygon2D

	func _ready() -> void:
		z_index = -100
		ground = Polygon2D.new()
		var e := 6000.0
		ground.polygon = PackedVector2Array([Vector2(-e, -e), Vector2(e, -e), Vector2(e, e), Vector2(-e, e)])
		var mat := ShaderMaterial.new()
		mat.shader = load("res://client/scenes/placeholder_ground.gdshader")
		ground.material = mat
		ground.visible = false
		ground.show_behind_parent = true
		add_child(ground)

	func set_mode(m) -> void:
		mode = m
		ground.visible = str(m) == "ground"
		queue_redraw()

	func _process(delta: float) -> void:
		if moving and animating:
			var dir_world := Direction8.to_world_vector(walk_dir)
			var v := GameData.iso.world_to_screen_vector(dir_world).normalized() * walk_speed_px
			scroll -= v * delta
			# Wrap by one iso tile period so the grid stays aligned (noise jumps rarely).
			if scroll.length() > 2560.0:
				scroll = Vector2(fposmod(scroll.x, 128.0), fposmod(scroll.y, 64.0))
			ground.position = scroll
			queue_redraw()

	func _draw() -> void:
		var e := 3000.0
		if typeof(mode) == TYPE_COLOR:
			draw_rect(Rect2(-e, -e, e * 2, e * 2), mode)
		elif mode == "checker":
			draw_rect(Rect2(-e, -e, e * 2, e * 2), Color("3a3a3a"))
			var s := 24.0
			for y in range(-45, 45):
				for x in range(-70, 70):
					if (x + y) % 2 == 0:
						draw_rect(Rect2(x * s, y * s, s, s), Color("4a4a4a"))
		if show_grid:
			var tw := 128.0
			var th := 64.0
			var off := Vector2(fposmod(scroll.x, tw), fposmod(scroll.y, th))
			var col := Color(0.85, 0.72, 0.45, 0.22)
			for i in range(-30, 31):
				var c := i * th
				# lines of slope +-0.5 through the iso lattice
				draw_line(Vector2(-1200, c - 600) + off, Vector2(1200, c + 600) + off, col, 1.0)
				draw_line(Vector2(-1200, c + 600) + off, Vector2(1200, c - 600) + off, col, 1.0)
			draw_line(Vector2(-400, 0), Vector2(400, 0), Color(0.85, 0.72, 0.45, 0.6), 1.0)
