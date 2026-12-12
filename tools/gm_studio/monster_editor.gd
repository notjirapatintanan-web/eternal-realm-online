extends Control
## Eternal Realm — Game Master Studio: Monster Editor (local owner tool).
## Edit Level, HP, ATK, DEF, EXP, gold, drop rates, respawn time (and ranges)
## of data/content monsters, preview the monster's animation in 8 directions,
## validate with the game's own ContentDB rules, publish to the JSON files
## with an audit log, or revert. See tools/gm_studio/gm_access.gd for access.

const MENU := "res://client/scenes/main_menu.tscn"
const LABELS := {
	"level": "Level", "max_hp": "Max HP", "atk": "Attack (ATK)", "def": "Defense (DEF)",
	"exp": "Base EXP", "job_exp": "Job EXP", "gold_min": "Gold min", "gold_max": "Gold max",
	"respawn_time": "Respawn time (s)", "aggro_range": "Aggro range (tiles)",
	"chase_range": "Chase/leash range (tiles)", "move_speed": "Move speed (tiles/s)",
}

var model := GmMonsterEditorModel.new()
var current_id := ""
var _list: ItemList
var _fields_box: GridContainer
var _drops_box: GridContainer
var _drop_note: Label
var _status: Label
var _spins := {}
var _drop_spins: Array = []
var _preview_holder: Node2D
var _renderer: CharacterRenderer
var _anim_opt: OptionButton
var _dir_opt: OptionButton
var _preview_note: Label
var _loading := false
var _ai_opt: OptionButton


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
	if not model.load_docs():
		_set_status("Cannot read content: %s" % str(model.last_errors), true)
		return
	for id in model.monster_ids():
		_list.add_item("%s  (%s)" % [ContentDB.text(model.monster(id).get("name", id)), id])
	if _list.item_count > 0:
		_list.select(0)
		_select(0)


func _build_ui() -> void:
	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 12)
	root.offset_left = 12
	root.offset_top = 12
	root.offset_right = -12
	root.offset_bottom = -12
	add_child(root)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(560, 0)
	root.add_child(left)
	left.add_child(ErTheme.header("Game Master Studio — Monster Editor", 22))
	var warn := Label.new()
	warn.text = "Local owner tool (desktop editor only, not in the web build). Saves to data/content/*.json + data/gm_audit_log.jsonl."
	warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warn.add_theme_font_size_override("font_size", 12)
	warn.add_theme_color_override("font_color", ErTheme.STEEL)
	left.add_child(warn)
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(0, 70)
	_list.item_selected.connect(_select)
	left.add_child(_list)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(scroll)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	_fields_box = GridContainer.new()
	_fields_box.columns = 2
	inner.add_child(_fields_box)
	for key: String in GmMonsterEditorModel.FIELDS:
		var spec: Array = GmMonsterEditorModel.FIELDS[key]
		var l := Label.new()
		l.text = LABELS.get(key, key)
		l.custom_minimum_size = Vector2(230, 0)
		_fields_box.add_child(l)
		var sp := SpinBox.new()
		sp.name = "spin_" + key
		sp.min_value = float(spec[2])
		sp.max_value = float(spec[3])
		sp.step = 1.0 if spec[1] == "int" else 0.05
		sp.custom_minimum_size = Vector2(200, 0)
		sp.value_changed.connect(func(v: float) -> void: _on_field(key, v))
		_fields_box.add_child(sp)
		_spins[key] = sp
	var ail := Label.new()
	ail.text = "AI type (passive: detects its attacker; aggressive: also detects players in aggro range)"
	ail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ail.custom_minimum_size = Vector2(230, 0)
	_fields_box.add_child(ail)
	_ai_opt = OptionButton.new()
	for a in ContentDB.AI_TYPES:
		_ai_opt.add_item(str(a))
	_ai_opt.item_selected.connect(func(i: int) -> void:
		if not _loading and current_id != "":
			model.set_ai(current_id, _ai_opt.get_item_text(i))
			_mark_dirty())
	_fields_box.add_child(_ai_opt)
	inner.add_child(HSeparator.new())
	inner.add_child(ErTheme.header("Drop rates (% per kill, before the global drop-rate multiplier)", 15))
	_drop_note = Label.new()
	_drop_note.add_theme_font_size_override("font_size", 12)
	_drop_note.add_theme_color_override("font_color", ErTheme.STEEL)
	inner.add_child(_drop_note)
	_drops_box = GridContainer.new()
	_drops_box.columns = 2
	inner.add_child(_drops_box)
	var buttons := HBoxContainer.new()
	left.add_child(buttons)
	for b: Array in [["Validate", _on_validate], ["Publish (save)", _on_save], ["Revert", _on_revert], ["Back to menu", _on_back]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.name = "btn_" + str(b[0]).split(" ")[0].to_lower()
		btn.pressed.connect(b[1])
		buttons.add_child(btn)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_status)
	# Preview
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(right)
	var opts := HBoxContainer.new()
	right.add_child(opts)
	_anim_opt = OptionButton.new()
	_dir_opt = OptionButton.new()
	for d: String in Direction8.ALL:
		_dir_opt.add_item(d)
	_dir_opt.select(Direction8.ALL.find("SE"))
	opts.add_child(_anim_opt)
	opts.add_child(_dir_opt)
	_anim_opt.item_selected.connect(func(_i: int) -> void: _play_preview())
	_dir_opt.item_selected.connect(func(_i: int) -> void: _play_preview())
	var frame := Panel.new()
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.clip_contents = true
	right.add_child(frame)
	var bgp := ColorRect.new()
	bgp.color = Color("3b3a2c")
	bgp.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.add_child(bgp)
	_preview_holder = Node2D.new()
	frame.add_child(_preview_holder)
	frame.resized.connect(func() -> void: _preview_holder.position = Vector2(frame.size.x * 0.5, frame.size.y * 0.72))
	_preview_note = Label.new()
	_preview_note.add_theme_font_size_override("font_size", 12)
	right.add_child(_preview_note)


func _select(index: int) -> void:
	current_id = model.monster_ids()[index]
	_loading = true
	for key: String in _spins:
		var v: Variant = model.get_field(current_id, key)
		(_spins[key] as SpinBox).value = float(v) if v != null else 0.0
	for i in _ai_opt.item_count:
		if _ai_opt.get_item_text(i) == model.get_ai(current_id):
			_ai_opt.select(i)
	_loading = false
	_rebuild_drops()
	_build_preview()
	_set_status("Editing %s" % current_id, false)


func _rebuild_drops() -> void:
	for c in _drops_box.get_children():
		c.queue_free()
	_drop_spins.clear()
	var table := str(model.monster(current_id).get("drop_table", ""))
	var users := model.drop_table_users(table)
	_drop_note.text = "Table %s%s" % [table, ("  — shared by " + ", ".join(users)) if users.size() > 1 else ""]
	_loading = true
	for r: Dictionary in model.drop_rates(current_id):
		var l := Label.new()
		l.text = ContentDB.text(GameData.content.item(str(r.label)).get("name", r.label)) if r.kind == "item" else "Equipment piece (pool, rarity rolled separately)"
		_drops_box.add_child(l)
		var sp := SpinBox.new()
		sp.min_value = 0.0
		sp.max_value = 100.0
		sp.step = 0.01
		sp.suffix = "%"
		sp.value = float(r.value) * 100.0
		var kind := str(r.kind)
		var idx := int(r.index)
		sp.value_changed.connect(func(v: float) -> void:
			if not _loading:
				model.set_drop_rate(current_id, kind, idx, v / 100.0)
				_mark_dirty())
		_drops_box.add_child(sp)
		_drop_spins.append(sp)
	_loading = false


func _build_preview() -> void:
	if _renderer:
		_renderer.queue_free()
		_renderer = null
	_anim_opt.clear()
	var mp := str(model.monster(current_id).get("animation_asset", ""))
	if mp == "" or not FileAccess.file_exists(mp):
		_preview_note.text = "MISSING ASSET: no animation manifest for this monster (the game shows a labelled PLACEHOLDER)."
		return
	var m := CharacterManifest.load_from_file(mp)
	_renderer = CharacterRenderer.new()
	_preview_holder.add_child(_renderer)
	_renderer.setup(m, GameData.monster_animation_states)
	_renderer.character_scale = m.default_scale() * 2.0
	_renderer.show_pivot = true
	for a in m.animations():
		_anim_opt.add_item(a)
	_renderer.animation_finished.connect(func(_s: String) -> void:
		if not m.loops(_renderer.shown_anim) and not m.holds_last_frame(_renderer.shown_anim):
			_renderer.play(_renderer.shown_anim, _renderer.shown_dir, true))
	_play_preview()


func _play_preview() -> void:
	if _renderer == null or _anim_opt.item_count == 0:
		return
	var anim := _anim_opt.get_item_text(_anim_opt.selected)
	var dir := _dir_opt.get_item_text(_dir_opt.selected)
	_renderer.play(anim, dir, true)
	var m := _renderer.manifest
	_preview_note.text = "%s %s: %d frames @ %.2f fps, %s%s, pivot %s (preview at 2x game scale)" % [anim, dir, m.frame_count(anim, dir), m.fps(anim),
		"loop" if m.loops(anim) else "once", ", holds last frame" if m.holds_last_frame(anim) else "", str(m.pivot(anim, dir))]


func _on_field(key: String, v: float) -> void:
	if _loading or current_id == "":
		return
	model.set_field(current_id, key, v)
	_mark_dirty()


func _mark_dirty() -> void:
	_set_status("Draft changed (not published). Validate or Publish.", false)


func _on_validate() -> void:
	var errs := model.validate_draft()
	_set_status("Valid — ready to publish." if errs.is_empty() else "Invalid:\n" + "\n".join(errs), not errs.is_empty())


func _on_save() -> void:
	if not model.is_dirty():
		_set_status("Nothing to publish.", false)
		return
	var who := OS.get_environment("USER") if OS.get_environment("USER") != "" else OS.get_environment("USERNAME")
	var errs := model.save("local:" + (who if who != "" else "owner"))
	if errs.is_empty():
		GameData.reload()   # the running game now uses the new values
		_set_status("Published. Audit log updated (data/gm_audit_log.jsonl). New values apply to newly spawned monsters.", false)
	else:
		_set_status("Not saved:\n" + "\n".join(errs), true)


func _on_revert() -> void:
	model.revert()
	var idx := maxi(0, model.monster_ids().find(current_id))
	_select(idx)
	_set_status("Reverted to the saved files.", false)


func _on_back() -> void:
	get_tree().change_scene_to_file(MENU)


func _set_status(t: String, bad: bool) -> void:
	_status.text = t
	_status.add_theme_color_override("font_color", Color("e0574f") if bad else ErTheme.BEIGE)
