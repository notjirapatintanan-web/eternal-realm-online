class_name GameHud
extends Control
## Phase 02 HUD and windows (status, target, minimap, hotbar, EXP, system log,
## inventory, equipment/status, NPC dialogue, death, menu). Reads WorldSim state
## and sends every change as an intent through `send` (the simulation decides).
## Final UI art (leather/metal frames, hand-drawn icons) is still an asset request.

signal request_main_menu
signal request_save
signal request_effects_cycle
signal request_lighting_cycle

const HOTBAR_SIZE := 4
const LOG_LINES := 80

var sim: WorldSim
var send: Callable                     ## func(cmd: String, args: Array) -> Dictionary
var hotbar_items: Array[String] = ["itm_red_potion", "", "", ""]
var target_id := -1

# Widgets
var _name_label: Label
var _hp_bar: ProgressBar
var _mp_bar: ProgressBar
var _hp_text: Label
var _mp_text: Label
var _target_panel: PanelContainer
var _target_name: Label
var _target_bar: ProgressBar
var _map_label: Label
var _coord_label: Label
var _minimap: Minimap
var _exp_bar: ProgressBar
var _exp_text: Label
var _hotbar: Array[ItemSlot] = []
var _log: RichTextLabel
var _missing_label: Label
var _anim_debug: Label   ## G key: animation debug panel (state / facing / clip / frame / art status)
var _inv_window: GameWindow
var _inv_slots: Array[ItemSlot] = []
var _gold_label: Label
var _eq_window: GameWindow
var _eq_slots: Dictionary = {}
var _stats_label: RichTextLabel
var _dlg_window: GameWindow
var _dlg_text: Label
var _dlg_portrait: TextureRect
var _dlg_portrait_ph: Label
var _dlg_buttons: HFlowContainer
var _dlg_npc_entity := -1
var _dlg_lines: Array = []
var _dlg_i := 0
var _shop_window: GameWindow
var _shop: ShopPanel
var _death_panel: PanelContainer
## Seconds between the player's death and the respawn panel (death animation length + a beat).
const DEATH_PANEL_DELAY := 1.5
var _death_text: Label
var _menu_window: GameWindow
var _fx_button: Button
var _light_button: Button
var _context: PopupMenu
var _context_slot := -1
var _confirm: ConfirmationDialog
var _pending_drop := -1


func setup(p_sim: WorldSim, p_send: Callable) -> void:
	sim = p_sim
	send = p_send
	theme = ErTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_status()
	_build_target()
	_build_minimap()
	_build_bottom()
	_build_log()
	_build_buttons()
	_build_inventory()
	_build_equipment()
	_build_dialogue()
	_build_shop()
	_build_death()
	_build_menu()
	_context = PopupMenu.new()
	_context.id_pressed.connect(_on_context)
	add_child(_context)
	_confirm = ConfirmationDialog.new()
	_confirm.confirmed.connect(func() -> void:
		if _pending_drop >= 0:
			_send("drop_item", [_pending_drop, int(sim.inventory.get_slot(_pending_drop).get("qty", 1))])
		_pending_drop = -1)
	add_child(_confirm)
	refresh_all()


func _send(cmd: String, args: Array = []) -> Dictionary:
	return send.call(cmd, args)


# ---------------------------------------------------------------- building

## Docks a control to an anchor point of the screen. `margin` is where the
## control's anchored corner/edge sits relative to that point; the control
## grows inward (left from the right edge, up from the bottom, both ways at
## the centre), so it stays on screen at any resolution / UI size.
static func dock(c: Control, anchor: Vector2, margin: Vector2) -> void:
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = margin.x
	c.offset_right = margin.x
	c.offset_top = margin.y
	c.offset_bottom = margin.y
	c.grow_horizontal = Control.GROW_DIRECTION_BEGIN if anchor.x >= 1.0 else (Control.GROW_DIRECTION_BOTH if anchor.x > 0.0 else Control.GROW_DIRECTION_END)
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN if anchor.y >= 1.0 else (Control.GROW_DIRECTION_BOTH if anchor.y > 0.0 else Control.GROW_DIRECTION_END)


func _panel(anchor: Vector2, margin: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(p)
	dock(p, anchor, margin)
	return p


func _bar(col: Color, w: float, h: float = 16.0) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(w, h)
	b.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("120d0b")
	bg.border_color = Color(ErTheme.GOLD, 0.5)
	bg.set_border_width_all(1)
	var fg := StyleBoxFlat.new()
	fg.bg_color = col
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	return b


func _overlay_label(bar: Control) -> Label:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 3)
	bar.add_child(l)
	return l


func _build_status() -> void:
	var p := _panel(Vector2(0, 0), Vector2(12, 12))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	var portrait := Label.new()
	portrait.text = "PORTRAIT\n(PH)"
	portrait.custom_minimum_size = Vector2(64, 64)
	portrait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	portrait.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	portrait.add_theme_font_size_override("font_size", 10)
	portrait.add_theme_color_override("font_color", Color(ErTheme.STEEL, 0.6))
	var pbg := StyleBoxFlat.new()
	pbg.bg_color = Color("1b1512")
	pbg.border_color = ErTheme.GOLD
	pbg.set_border_width_all(1)
	portrait.add_theme_stylebox_override("normal", pbg)
	h.add_child(portrait)
	var v := VBoxContainer.new()
	h.add_child(v)
	_name_label = ErTheme.header("", 16)
	v.add_child(_name_label)
	_hp_bar = _bar(Color("9c2b26"), 220)
	_hp_text = _overlay_label(_hp_bar)
	v.add_child(_hp_bar)
	_mp_bar = _bar(Color("2b4f8c"), 220, 12)
	_mp_text = _overlay_label(_mp_bar)
	v.add_child(_mp_bar)


func _build_target() -> void:
	_target_panel = _panel(Vector2(0.5, 0), Vector2(0, 12))
	_target_panel.custom_minimum_size = Vector2(300, 0)
	_target_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	_target_panel.add_child(v)
	_target_name = Label.new()
	_target_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_target_name)
	_target_bar = _bar(Color("b8322c"), 280, 12)
	v.add_child(_target_bar)
	_target_panel.visible = false


func _build_minimap() -> void:
	var p := _panel(Vector2(1, 0), Vector2(-12, 12))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	p.add_child(v)
	_map_label = ErTheme.header("", 14)
	_map_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_map_label)
	_minimap = Minimap.new()
	_minimap.sim = sim
	v.add_child(_minimap)
	_coord_label = Label.new()
	_coord_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coord_label.add_theme_font_size_override("font_size", 12)
	v.add_child(_coord_label)
	var legend := HFlowContainer.new()
	legend.custom_minimum_size = Vector2(220, 0)
	legend.add_theme_constant_override("h_separation", 8)
	v.add_child(legend)
	for spec: Array in [["MM_YOU", Color.WHITE, "dot"], ["MM_SHOP", Minimap.MARK_SHOP, "diamond"], ["MM_SERVICE", Minimap.MARK_SERVICE, "diamond"],
			["MM_NPC", Minimap.MARK_NPC, "diamond"], ["MM_MONSTER", Minimap.MARK_MONSTER, "dot"], ["MM_PORTAL", Color(0.55, 0.75, 1.0), "square"],
			["MM_CLOSED", Minimap.MARK_CLOSED, "cross"], ["MM_TRAINING", Minimap.MARK_TRAINING, "line"]]:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 3)
		var sw := LegendSwatch.new()
		sw.col = spec[1]
		sw.shape = str(spec[2])
		item.add_child(sw)
		var l := Label.new()
		l.text = tr(str(spec[0]))
		l.add_theme_font_size_override("font_size", 10)
		item.add_child(l)
		legend.add_child(item)


func _build_bottom() -> void:
	var p := _panel(Vector2(0.5, 1), Vector2(0, -12))
	var v := VBoxContainer.new()
	p.add_child(v)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	for i in HOTBAR_SIZE:
		var s := ItemSlot.new()
		s.area = "hotbar"
		s.index = i
		s.hotkey = str(i + 1)
		s.empty_label = tr("HOTBAR_EMPTY")
		s.tooltip_builder = _tooltip
		s.activated.connect(func(_s: ItemSlot) -> void: use_hotbar(i))
		s.dropped_on.connect(_on_drop)
		s.context_requested.connect(func(_s: ItemSlot, _at: Vector2) -> void:
			hotbar_items[i] = ""
			refresh_hotbar())
		h.add_child(s)
		_hotbar.append(s)
	_exp_bar = _bar(Color("b08d57"), 300, 12)
	_exp_text = _overlay_label(_exp_bar)
	v.add_child(_exp_bar)


func _build_log() -> void:
	var p := _panel(Vector2(0, 1), Vector2(12, -12))
	p.custom_minimum_size = Vector2(430, 220)
	var v := VBoxContainer.new()
	p.add_child(v)
	var t := Label.new()
	t.text = tr("LOG_TITLE")
	t.add_theme_font_size_override("font_size", 12)
	t.add_theme_color_override("font_color", ErTheme.GOLD)
	v.add_child(t)
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_font_size_override("normal_font_size", 13)
	v.add_child(_log)
	_chat_box = v


# ---------------------------------------------------------------- chat (online)

var _chat_box: VBoxContainer
var _chat_input: LineEdit
var _chat_send: Callable
var _conn_banner: Label


## Online only: a chat line under the log. Enter focuses it, Enter sends, Esc leaves it.
func enable_chat(p_send: Callable) -> void:
	_chat_send = p_send
	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = tr("ONL_CHAT_PLACEHOLDER")
	_chat_input.max_length = NetCodec.MAX_CHAT
	_chat_input.add_theme_font_size_override("font_size", 13)
	_chat_input.text_submitted.connect(func(t: String) -> void:
		if not t.strip_edges().is_empty() and not bool(_chat_send.call(t)):
			log_msg(tr("ONL_CHAT_NOT_SENT"), ErTheme.WARN)
		_chat_input.clear()
		_chat_input.release_focus())
	_chat_box.add_child(_chat_input)


func _unhandled_key_input(event: InputEvent) -> void:
	if _chat_input == null or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k := (event as InputEventKey).keycode
	if (k == KEY_ENTER or k == KEY_KP_ENTER) and not _chat_input.has_focus():
		_chat_input.grab_focus()
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if _chat_input != null and _chat_input.has_focus() and event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		_chat_input.release_focus()
		get_viewport().set_input_as_handled()


## Online: a banner in the middle of the screen while the connection is down ("" hides it).
func set_connection_banner(text: String) -> void:
	if _conn_banner == null:
		_conn_banner = Label.new()
		_conn_banner.add_theme_font_size_override("font_size", 22)
		_conn_banner.add_theme_color_override("font_color", ErTheme.WARN)
		_conn_banner.add_theme_color_override("font_outline_color", Color.BLACK)
		_conn_banner.add_theme_constant_override("outline_size", 6)
		_conn_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_conn_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_conn_banner)
		dock(_conn_banner, Vector2(0.5, 0.3), Vector2(0, 0))
	_conn_banner.text = text
	_conn_banner.visible = not text.is_empty()


func _build_buttons() -> void:
	var p := _panel(Vector2(1, 1), Vector2(-12, -12))
	var h := HBoxContainer.new()
	p.add_child(h)
	for spec: Array in [["BTN_INVENTORY", toggle_inventory], ["BTN_EQUIPMENT", toggle_equipment], ["BTN_SAVE", func() -> void: request_save.emit()], ["BTN_MENU", toggle_menu]]:
		var b := Button.new()
		b.text = tr(str(spec[0]))
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(spec[1])
		h.add_child(b)
	_missing_label = Label.new()
	_missing_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_missing_label.add_theme_font_size_override("font_size", 12)
	_missing_label.add_theme_color_override("font_color", ErTheme.WARN)
	_missing_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_missing_label)
	dock(_missing_label, Vector2(1, 1), Vector2(-14, -66))
	_anim_debug = Label.new()
	_anim_debug.name = "AnimDebug"
	_anim_debug.add_theme_font_size_override("font_size", 12)
	_anim_debug.add_theme_color_override("font_color", ErTheme.BEIGE)
	var dbg_bg := StyleBoxFlat.new()
	dbg_bg.bg_color = Color(ErTheme.CHARCOAL, 0.85)
	dbg_bg.border_color = Color(ErTheme.GOLD, 0.6)
	dbg_bg.set_border_width_all(1)
	dbg_bg.set_content_margin_all(6)
	_anim_debug.add_theme_stylebox_override("normal", dbg_bg)
	_anim_debug.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anim_debug.visible = false
	add_child(_anim_debug)
	dock(_anim_debug, Vector2(0, 0.5), Vector2(14, -70))


func _build_inventory() -> void:
	_inv_window = GameWindow.new(tr("WIN_INVENTORY"))
	_inv_window.position = Vector2(1060, 170)
	add_child(_inv_window)
	var grid := GridContainer.new()
	grid.columns = 8
	_inv_window.body.add_child(grid)
	for i in sim.inventory.capacity():
		var s := ItemSlot.new()
		s.area = "inv"
		s.index = i
		s.tooltip_builder = _tooltip
		s.activated.connect(func(sl: ItemSlot) -> void: _activate_inv(sl.index))
		s.context_requested.connect(_on_inv_context)
		s.dropped_on.connect(_on_drop)
		grid.add_child(s)
		_inv_slots.append(s)
	var h := HBoxContainer.new()
	_inv_window.body.add_child(h)
	_gold_label = Label.new()
	_gold_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_gold_label)
	var sort := Button.new()
	sort.text = tr("BTN_SORT")
	sort.focus_mode = Control.FOCUS_NONE
	sort.pressed.connect(func() -> void: _send("sort_inventory"))
	h.add_child(sort)
	var hint := Label.new()
	hint.text = tr("INV_HINT")
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(ErTheme.STEEL, 0.8))
	_inv_window.body.add_child(hint)
	_inv_window.visible = false


func _build_equipment() -> void:
	_eq_window = GameWindow.new(tr("WIN_EQUIPMENT"))
	_eq_window.position = Vector2(560, 150)
	add_child(_eq_window)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	_eq_window.body.add_child(h)
	var grid := GridContainer.new()
	grid.columns = 2
	h.add_child(grid)
	for slot_name in sim.db.equipment_slots:
		var l := Label.new()
		l.text = tr("SLOT_" + slot_name.to_upper())
		l.add_theme_font_size_override("font_size", 12)
		grid.add_child(l)
		var s := ItemSlot.new()
		s.area = "equip"
		s.equip_slot = slot_name
		s.custom_minimum_size = Vector2(40, 40)
		s.empty_label = tr("SLOT_" + slot_name.to_upper())
		s.tooltip_builder = _tooltip
		s.activated.connect(func(sl: ItemSlot) -> void: _send("unequip", [sl.equip_slot]))
		s.dropped_on.connect(_on_drop)
		grid.add_child(s)
		_eq_slots[slot_name] = s
	var v := VBoxContainer.new()
	h.add_child(v)
	v.add_child(ErTheme.header(tr("WIN_STATUS"), 15))
	_stats_label = RichTextLabel.new()
	_stats_label.bbcode_enabled = true
	_stats_label.fit_content = true
	_stats_label.custom_minimum_size = Vector2(250, 0)
	v.add_child(_stats_label)
	var note := Label.new()
	note.text = tr("EQ_VISUAL_NOTE")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(250, 0)
	note.add_theme_font_size_override("font_size", 11)
	note.add_theme_color_override("font_color", ErTheme.WARN)
	v.add_child(note)
	_eq_window.visible = false


func _build_dialogue() -> void:
	_dlg_window = GameWindow.new("")
	_dlg_window.position = Vector2(560, 560)
	_dlg_window.custom_minimum_size = Vector2(520, 0)
	add_child(_dlg_window)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_dlg_window.body.add_child(row)
	# Portrait: the owner's assets/npcs/<id>/portrait.png when present (NpcArt).
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(96, 96)
	var fbg := StyleBoxFlat.new()
	fbg.bg_color = Color("1b1512")
	fbg.border_color = ErTheme.GOLD
	fbg.set_border_width_all(1)
	frame.add_theme_stylebox_override("panel", fbg)
	row.add_child(frame)
	_dlg_portrait = TextureRect.new()
	_dlg_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dlg_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_dlg_portrait.custom_minimum_size = Vector2(94, 94)
	frame.add_child(_dlg_portrait)
	_dlg_portrait_ph = Label.new()
	_dlg_portrait_ph.text = "PORTRAIT\n(PH)"
	_dlg_portrait_ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dlg_portrait_ph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dlg_portrait_ph.add_theme_font_size_override("font_size", 10)
	_dlg_portrait_ph.add_theme_color_override("font_color", Color(ErTheme.STEEL, 0.6))
	frame.add_child(_dlg_portrait_ph)
	_dlg_text = Label.new()
	_dlg_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dlg_text.custom_minimum_size = Vector2(390, 60)
	row.add_child(_dlg_text)
	_dlg_buttons = HFlowContainer.new()
	_dlg_buttons.alignment = FlowContainer.ALIGNMENT_END
	_dlg_window.body.add_child(_dlg_buttons)
	_dlg_window.visible = false


func _build_shop() -> void:
	_shop_window = GameWindow.new("")
	_shop_window.position = Vector2(330, 150)
	add_child(_shop_window)
	_shop = ShopPanel.new()
	_shop_window.body.add_child(_shop)
	_shop_window.visible = false


func open_shop(entity_id: int, npc_id: String) -> void:
	_shop.open(sim, _send, _tooltip, entity_id, npc_id)
	_shop_window.set_title(_shop.shop_name())
	_shop_window.visible = true
	close_dialogue()


func close_shop() -> void:
	_shop_window.visible = false


func is_shop_open() -> bool:
	return _shop_window.visible


func _build_death() -> void:
	_death_panel = PanelContainer.new()
	_death_panel.custom_minimum_size = Vector2(400, 0)
	add_child(_death_panel)
	# Below the character (the camera keeps the player at the screen centre), so
	# the death animation stays visible behind it.
	dock(_death_panel, Vector2(0.5, 0.76), Vector2.ZERO)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_death_panel.add_child(v)
	var t := ErTheme.header(tr("DEATH_TITLE"), 24)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	_death_text = Label.new()
	_death_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_death_text)
	var b := Button.new()
	b.text = tr("BTN_RESPAWN")
	b.pressed.connect(func() -> void: _send("respawn"))
	v.add_child(b)
	_death_panel.visible = false


func _build_menu() -> void:
	_menu_window = GameWindow.new(tr("WIN_MENU"))
	_menu_window.custom_minimum_size = Vector2(300, 0)
	add_child(_menu_window)
	dock(_menu_window, Vector2(0.5, 0.5), Vector2.ZERO)
	for spec: Array in [["BTN_RESUME", toggle_menu], ["BTN_SAVE", func() -> void: request_save.emit()],
			["MENU_LANGUAGE", func() -> void:
				GameData.toggle_language()
				log_msg(tr("MSG_LANGUAGE_NEXT"), ErTheme.STEEL)],
			["BTN_MAIN_MENU", func() -> void: request_main_menu.emit()]]:
		var b := Button.new()
		b.text = tr(str(spec[0]))
		b.custom_minimum_size = Vector2(0, 40)
		b.pressed.connect(spec[1])
		_menu_window.body.add_child(b)
	# G04 display settings (player-side only; saved in user://settings.cfg)
	_fx_button = Button.new()
	_fx_button.custom_minimum_size = Vector2(0, 40)
	_fx_button.tooltip_text = tr("TIP_EFFECTS")
	_fx_button.pressed.connect(func() -> void: request_effects_cycle.emit())
	_menu_window.body.add_child(_fx_button)
	_menu_window.body.move_child(_fx_button, _menu_window.body.get_child_count() - 2)
	_light_button = Button.new()
	_light_button.custom_minimum_size = Vector2(0, 40)
	_light_button.tooltip_text = tr("TIP_LIGHTING")
	_light_button.pressed.connect(func() -> void: request_lighting_cycle.emit())
	_menu_window.body.add_child(_light_button)
	_menu_window.body.move_child(_light_button, _menu_window.body.get_child_count() - 2)
	_menu_window.visible = false


## Shows the current effect quality / lighting preset on the menu buttons.
func set_display_settings(quality: String, preset_id: String) -> void:
	if _fx_button == null:
		return
	_fx_button.text = tr("MENU_EFFECTS") % tr("FX_" + quality.to_upper())
	var preset: Dictionary = UserSettings.lighting_presets().get(preset_id, {})
	_light_button.text = tr("MENU_LIGHTING") % ContentDB.text(preset.get("name", preset_id))


# ---------------------------------------------------------------- refresh

func refresh_all() -> void:
	refresh_status()
	refresh_inventory()
	refresh_equipment()
	refresh_hotbar()
	_map_label.text = ContentDB.text(sim.map.raw.get("name", sim.map.id))
	_minimap.rebuild()


func refresh_status() -> void:
	var p := sim.player
	_name_label.text = "%s   %s %d  %s" % [sim.character.name, tr("LV"), p.level, ContentDB.text(sim.db.classes[sim.character.class_id].name)]
	_hp_bar.max_value = p.max_hp()
	_hp_bar.value = p.hp
	_hp_text.text = "HP %d / %d" % [p.hp, p.max_hp()]
	_mp_bar.max_value = maxi(1, p.max_mp())
	_mp_bar.value = p.mp
	_mp_text.text = "MP %d / %d" % [p.mp, p.max_mp()]
	var need := sim.exp_need()
	_exp_bar.max_value = maxi(1, need)
	_exp_bar.value = int(sim.character.exp)
	_exp_text.text = ("EXP %d / %d  (%.1f%%)" % [int(sim.character.exp), need, 100.0 * int(sim.character.exp) / need]) if need > 0 else "EXP MAX"


func refresh_inventory() -> void:
	for i in _inv_slots.size():
		_inv_slots[i].set_item(sim.inventory.get_slot(i))
	_gold_label.text = "%s: %d" % [tr("GOLD"), int(sim.character.gold)]
	refresh_hotbar()
	if _shop != null and _shop_window.visible:
		_shop.refresh()


func refresh_equipment() -> void:
	for k in _eq_slots:
		(_eq_slots[k] as ItemSlot).set_item(sim.inventory.equipment.get(k, {}))
	var st := sim.player.stats
	var lines: Array[String] = []
	for k: String in ["max_hp", "max_mp", "atk", "def", "hit", "flee", "crit", "aspd", "attack_range"]:
		var bonus := float(st.equipment.get(k, 0.0))
		var val := "%.2f" % st.get_stat(k) if k in ["aspd", "attack_range"] else str(st.get_int(k))
		var extra := "  [color=#7fb069](+%d)[/color]" % int(bonus) if bonus > 0.0 else ""
		lines.append("%s: [b]%s[/b]%s" % [tr("STAT_" + k.to_upper()), val, extra])
	_stats_label.text = "\n".join(lines)


func refresh_hotbar() -> void:
	for i in _hotbar.size():
		var id := hotbar_items[i]
		if id == "":
			_hotbar[i].set_item({})
		else:
			var n := sim.inventory.count(id)
			_hotbar[i].set_item({"uid": 0, "id": id, "qty": n, "rarity": "common"} if n > 0 else {})
			if n == 0:
				_hotbar[i].tooltip_text = ContentDB.text(sim.db.item(id).get("name", id)) + " (0)"


func update_frame() -> void:
	refresh_status()
	var p := sim.player
	_coord_label.text = "%s  (%d, %d)" % [tr("COORD"), floori(p.pos.x), floori(p.pos.y)]
	var t: SimEntity = sim.entity(target_id) if target_id >= 0 else null
	_target_panel.visible = t != null and t.alive
	if _target_panel.visible:
		var rec := sim.db.monster(t.def_id)
		_target_name.text = "%s   %s %d   [%s]" % [ContentDB.text(rec.get("name", t.def_id)), tr("LV"), t.level, str(rec.get("element", "neutral")).capitalize()]
		_target_bar.max_value = t.max_hp()
		_target_bar.value = t.hp
	# Walking away from the NPC closes its dialogue / shop (the server would reject trades anyway).
	if _dlg_window.visible or _shop_window.visible:
		var npc: SimEntity = sim.entity(_shop.npc_entity if _shop_window.visible else _dlg_npc_entity)
		if npc == null or p.pos.distance_to(npc.pos) > float(sim.db.b("interaction", "npc_range", 1.6)) + 1.5:
			close_dialogue()
			close_shop()
	_minimap.queue_redraw()


func set_missing_asset(text: String) -> void:
	_missing_label.text = text


## Animation debug panel; empty text hides it.
func set_anim_debug(text: String) -> void:
	_anim_debug.visible = not text.is_empty()
	if _anim_debug.visible:
		_anim_debug.text = text


func anim_debug_text() -> String:
	return _anim_debug.text if _anim_debug.visible else ""


# ---------------------------------------------------------------- log & events

static func _escape_bb(t: String) -> String:
	return t.replace("[", "[lb]")


func log_msg(text: String, col: Color = ErTheme.BEIGE) -> void:
	_log.append_text("[color=#%s]%s[/color]\n" % [col.to_html(false), text])
	if _log.get_paragraph_count() > LOG_LINES:
		_log.remove_paragraph(0)


func item_name(id: String) -> String:
	return ContentDB.text(sim.db.item(id).get("name", id))


func on_event(ev: Dictionary) -> void:
	match str(ev.type):
		"exp":
			log_msg(tr("MSG_EXP") % int(ev.amount), ErTheme.GOLD_BRIGHT)
		"gold":
			log_msg(tr("MSG_GOLD") % int(ev.amount), ErTheme.GOLD)
			refresh_inventory()
		"level_up":
			log_msg(tr("MSG_LEVEL_UP") % int(ev.level), ErTheme.GOLD_BRIGHT)
			refresh_equipment()
		"pickup":
			log_msg(tr("MSG_PICKUP") % [item_name(str(ev.item)), int(ev.qty)], ErTheme.rarity_color(str(ev.get("rarity", "common"))))
		"inventory_changed":
			refresh_inventory()
			refresh_equipment()
		"stats_changed":
			refresh_equipment()
		"item_used":
			log_msg(tr("MSG_ITEM_USED") % item_name(str(ev.item)), ErTheme.GOOD)
		"exp_lost":
			log_msg(tr("MSG_EXP_LOST") % int(ev.amount), ErTheme.BAD)
		"healed_by_npc":
			log_msg(tr("MSG_HEALED"), ErTheme.GOOD)
		"shop_bought":
			log_msg(tr("MSG_BOUGHT") % [item_name(str(ev.item)), int(ev.qty), int(ev.cost)], ErTheme.GOLD)
			refresh_inventory()
		"shop_sold":
			log_msg(tr("MSG_SOLD") % [item_name(str(ev.item)), int(ev.qty), int(ev.gain)], ErTheme.GOLD)
			refresh_inventory()
		"teleport":
			log_msg(tr("MSG_TELEPORTED") % int(ev.cost), ErTheme.STEEL)
		"portal_closed":
			log_msg(ContentDB.text(ev.get("reason", "")) if str(ContentDB.text(ev.get("reason", ""))) != "" else tr("ERR_PORTAL_CLOSED"), ErTheme.WARN)
		"map_changed":
			refresh_all()
			log_msg(tr("MSG_ENTER_MAP") % ContentDB.text(sim.map.raw.get("name", sim.map.id)), ErTheme.STEEL)
			close_dialogue()
			close_shop()
		"error":
			show_error(str(ev.error))
		"chat":
			log_msg("[%s] %s" % [str(ev.get("from", "?")), _escape_bb(str(ev.get("text", "")))], ErTheme.BEIGE.lightened(0.2))
		"net_error":
			log_msg(tr("ONL_SERVER_SAID") % Online.error_text(str(ev.get("code", ""))), ErTheme.WARN)
		"death":
			if int(ev.entity) == sim.player.id:
				_death_text.text = tr("DEATH_TEXT")
				close_dialogue()
				# Let the death animation play first (10 x 120 ms), then offer respawn.
				get_tree().create_timer(DEATH_PANEL_DELAY).timeout.connect(func() -> void:
					if sim != null and sim.player != null and not sim.player.alive:
						_death_panel.visible = true)
			elif int(ev.entity) == target_id:
				target_id = -1
		"player_respawn":
			_death_panel.visible = false
			log_msg(tr("MSG_RESPAWNED"), ErTheme.STEEL)


func show_error(code: String) -> void:
	var key := "ERR_" + code.to_upper()
	var text := tr(key)
	log_msg(text if text != key else code, ErTheme.WARN)


# ---------------------------------------------------------------- windows

func toggle_inventory() -> void:
	_inv_window.visible = not _inv_window.visible
	refresh_inventory()


func toggle_equipment() -> void:
	_eq_window.visible = not _eq_window.visible
	refresh_equipment()


func toggle_menu() -> void:
	_menu_window.visible = not _menu_window.visible


func close_top_window() -> bool:
	for w: Control in [_dlg_window, _shop_window, _menu_window, _inv_window, _eq_window]:
		if w.visible:
			w.visible = false
			return true
	return false


func is_dead_panel_visible() -> bool:
	return _death_panel.visible


# ---------------------------------------------------------------- dialogue

func show_dialogue(entity_id: int, npc_id: String) -> void:
	var rec: Dictionary = sim.db.npcs.get(npc_id, {})
	_dlg_npc_entity = entity_id
	_dlg_lines = rec.get("dialogue", [])
	_dlg_i = 0
	_dlg_window.set_title(ContentDB.text(rec.get("name", npc_id)))
	_dlg_portrait.texture = NpcArt.load_portrait(npc_id, rec)
	_dlg_portrait_ph.visible = _dlg_portrait.texture == null
	_dlg_window.visible = true
	_show_dialogue_line(rec)


func _show_dialogue_line(rec: Dictionary) -> void:
	_dlg_text.text = ContentDB.text(_dlg_lines[_dlg_i]) if _dlg_i < _dlg_lines.size() else ""
	for c in _dlg_buttons.get_children():
		c.queue_free()
	var npc_id := str(rec.get("id", ""))
	for svc in rec.get("services", []):
		match str(svc):
			"shop":
				var b := Button.new()
				b.text = tr("SERVICE_SHOP")
				b.pressed.connect(func() -> void: open_shop(_dlg_npc_entity, npc_id))
				_dlg_buttons.add_child(b)
			"teleport":
				for d in rec.get("teleport", []):
					var tb := Button.new()
					var dest_name := ContentDB.text(d.get("label", d.get("id", "")))
					var dest_id := str(d.get("id", ""))
					if bool(d.get("enabled", true)):
						tb.text = tr("SERVICE_TELEPORT_TO") % [dest_name, int(d.get("cost", 0))]
						tb.pressed.connect(func() -> void: _send("teleport", [_dlg_npc_entity, dest_id]))
					else:
						tb.text = tr("SERVICE_TELEPORT_CLOSED") % dest_name
						tb.disabled = true
						tb.tooltip_text = ContentDB.text(d.get("reason", ""))
					_dlg_buttons.add_child(tb)
			_:
				var b2 := Button.new()
				b2.text = tr("SERVICE_" + str(svc).to_upper())
				b2.pressed.connect(func() -> void: _send("npc_service", [_dlg_npc_entity, str(svc)]))
				_dlg_buttons.add_child(b2)
	# Services that later phases add: visible but disabled, with the reason (no fake UI).
	for p in rec.get("planned_services", []):
		var pb := Button.new()
		pb.text = "%s (%s)" % [tr("SERVICE_" + str(p.get("id", "")).to_upper()), str(p.get("phase", ""))]
		pb.disabled = true
		pb.tooltip_text = tr("SERVICE_PLANNED_TIP") % str(p.get("phase", ""))
		_dlg_buttons.add_child(pb)
	if _dlg_i < _dlg_lines.size() - 1:
		var nxt := Button.new()
		nxt.text = tr("BTN_NEXT")
		nxt.pressed.connect(func() -> void:
			_dlg_i += 1
			_show_dialogue_line(rec))
		_dlg_buttons.add_child(nxt)
	var close := Button.new()
	close.text = tr("BTN_CLOSE")
	close.pressed.connect(close_dialogue)
	_dlg_buttons.add_child(close)


func close_dialogue() -> void:
	_dlg_window.visible = false


# ---------------------------------------------------------------- item actions

func use_hotbar(i: int) -> void:
	var id := hotbar_items[i]
	if id == "":
		return
	for s in sim.inventory.capacity():
		if sim.inventory.get_slot(s).get("id", "") == id:
			_activate_inv(s)
			return
	show_error("none_left")


func _activate_inv(i: int) -> void:
	var it := sim.inventory.get_slot(i)
	if it.is_empty():
		return
	if sim.db.is_equipment(str(it.id)):
		_send("equip", [i])
	else:
		_send("use_item", [i])


func _on_inv_context(sl: ItemSlot, at: Vector2) -> void:
	_context_slot = sl.index
	var it := sim.inventory.get_slot(sl.index)
	_context.clear()
	_context.add_item(tr("CTX_EQUIP") if sim.db.is_equipment(str(it.id)) else tr("CTX_USE"), 0)
	if int(it.qty) > 1:
		_context.add_item(tr("CTX_SPLIT"), 1)
	_context.add_item(tr("CTX_DROP"), 2)
	for h in HOTBAR_SIZE:
		if not sim.db.is_equipment(str(it.id)):
			_context.add_item(tr("CTX_HOTBAR") % (h + 1), 10 + h)
	_context.position = Vector2i(at)
	_context.popup()


func _on_context(id: int) -> void:
	var i := _context_slot
	var it := sim.inventory.get_slot(i)
	if it.is_empty():
		return
	match id:
		0:
			_activate_inv(i)
		1:
			_send("split_item", [i, floori(int(it.qty) * 0.5)])
		2:
			request_drop(i)
		_:
			if id >= 10:
				hotbar_items[id - 10] = str(it.id)
				refresh_hotbar()


## Dropping a rare-or-better item asks for confirmation first.
func request_drop(i: int) -> void:
	var it := sim.inventory.get_slot(i)
	var order: Array = sim.db.balance.rarity.order
	var from := order.find(str(sim.db.b("rarity", "confirm_from", "rare")))
	if order.find(str(it.get("rarity", "common"))) >= from:
		_pending_drop = i
		_confirm.dialog_text = tr("CONFIRM_DROP") % item_name(str(it.id))
		_confirm.popup_centered()
	else:
		_send("drop_item", [i, int(it.qty)])


func _on_drop(target: ItemSlot, data: Dictionary) -> void:
	var src_area := str(data.area)
	match target.area:
		"inv":
			if src_area == "inv":
				_send("move_item", [int(data.index), target.index])
			elif src_area == "equip":
				_send("unequip", [str(data.equip_slot)])
		"equip":
			if src_area == "inv":
				var it: Dictionary = data.item
				if str(sim.db.item(str(it.id)).get("equip_slot", "")) != target.equip_slot:
					show_error("wrong_slot")
				else:
					_send("equip", [int(data.index)])
		"hotbar":
			var id := str((data.item as Dictionary).get("id", ""))
			if sim.db.is_equipment(id):
				show_error("not_usable")
			else:
				hotbar_items[target.index] = id
				refresh_hotbar()


func _tooltip(it: Dictionary) -> String:
	var rec := sim.db.item(str(it.id))
	var rarity := str(it.get("rarity", "common"))
	var col := ErTheme.rarity_color(rarity).to_html(false)
	var out := "[b][color=#%s]%s[/color][/b]\n" % [col, ContentDB.text(rec.get("name", it.id))]
	out += "[color=#a7a9ad]%s · %s[/color]\n" % [tr("RARITY_" + rarity.to_upper()), tr("TYPE_" + str(rec.get("type", "")).to_upper())]
	if int(rec.get("required_level", 0)) > 1:
		var ok := sim.player.level >= int(rec.required_level)
		out += "[color=#%s]%s %d[/color]\n" % ["e6d6b8" if ok else "d0504a", tr("REQ_LEVEL"), int(rec.required_level)]
	var bonus := sim.inventory.item_bonus(it)
	var slot := str(rec.get("equip_slot", ""))
	var worn: Dictionary = sim.inventory.equipment.get(slot, {}) if slot != "" else {}
	var worn_bonus := sim.inventory.item_bonus(worn) if not worn.is_empty() and int(worn.get("uid", -1)) != int(it.get("uid", -2)) else {}
	var keys := {}
	for k in bonus:
		keys[k] = true
	for k in worn_bonus:
		keys[k] = true
	for k in keys:
		var v := int(bonus.get(k, 0))
		var line := "%s +%d" % [tr("STAT_" + str(k).to_upper()), v]
		if not worn.is_empty() and int(worn.get("uid", -1)) != int(it.get("uid", -2)):
			var d := v - int(worn_bonus.get(k, 0))
			if d != 0:
				line += "  [color=#%s](%s%d)[/color]" % ["7fb069" if d > 0 else "d0504a", "+" if d > 0 else "", d]
		out += line + "\n"
	if not worn.is_empty() and int(worn.get("uid", -1)) != int(it.get("uid", -2)):
		out += "[color=#a7a9ad]%s %s[/color]\n" % [tr("COMPARE_WITH"), item_name(str(worn.id))]
	var use: Dictionary = rec.get("use", {})
	if use.has("heal_hp"):
		out += "%s +%d\n" % [tr("STAT_HEAL_HP"), int(use.heal_hp)]
	out += "[i]%s[/i]\n" % ContentDB.text(rec.get("description", ""))
	if bool(it.get("bound", false)):
		out += "[color=#e0a040]%s[/color]\n" % tr("BOUND")
	out += "[color=#a7a9ad]%s %d[/color]" % [tr("SELL_PRICE"), int(rec.get("sell", 0))]
	return out


# =====================================================================

## Draggable window with title bar and close button.
class GameWindow extends PanelContainer:
	var body: VBoxContainer
	var _title: Label
	var _dragging := false

	func _init(title: String = "") -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		var v := VBoxContainer.new()
		add_child(v)
		var bar := HBoxContainer.new()
		v.add_child(bar)
		_title = ErTheme.header(title, 15)
		_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_title.mouse_filter = Control.MOUSE_FILTER_PASS
		bar.add_child(_title)
		var x := Button.new()
		x.text = "x"
		x.focus_mode = Control.FOCUS_NONE
		x.pressed.connect(func() -> void: visible = false)
		bar.add_child(x)
		body = VBoxContainer.new()
		v.add_child(body)

	func set_title(t: String) -> void:
		_title.text = t

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed and event.position.y < 30
		elif event is InputEventMouseMotion and _dragging:
			position += event.relative
			var vp := get_viewport_rect().size
			position = position.clamp(Vector2(-size.x + 60, 0), vp - Vector2(60, 30))


## Minimap legend glyph (same shapes as the minimap markers).
class LegendSwatch extends Control:
	var col := Color.WHITE
	var shape := "dot"

	func _init() -> void:
		custom_minimum_size = Vector2(10, 14)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := Vector2(5, 8)
		match shape:
			"dot":
				draw_circle(c, 3.0, col)
			"diamond":
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -4), c + Vector2(4, 0), c + Vector2(0, 4), c + Vector2(-4, 0)]), col)
			"square":
				draw_rect(Rect2(c - Vector2(3.5, 3.5), Vector2(7, 7)), col)
			"cross":
				draw_line(c + Vector2(-3, -3), c + Vector2(3, 3), col, 1.5)
				draw_line(c + Vector2(-3, 3), c + Vector2(3, -3), col, 1.5)
			_:
				draw_line(c + Vector2(-4, 0), c + Vector2(4, 0), col, 2.0)


## Map overview drawn from the navigation grid (no art needed).
class Minimap extends Control:
	## Static layer (terrain, blocked cells, portals) is baked into one ArrayMesh
	## on rebuild -> one draw call, whatever the map size (48x48 Greenwood had
	## ~750 polygons = ~750 draw calls per frame before).
	const TERRAIN_COLORS := {"g": Color("3f4c30"), "c": Color("7a6d5c"), "d": Color("6e5a42"), "w": Color("2f5566"), "b": Color("8a7a5e")}
	const MARK_SHOP := Color("e8b64a")
	const MARK_SERVICE := Color("7fc3e8")
	const MARK_NPC := Color("e6e1d6")
	const MARK_MONSTER := Color("d0504a")
	const MARK_CLOSED := Color("9a9aa2")
	const MARK_TRAINING := Color("c8743a")
	var sim: WorldSim
	var _scale := 1.0
	var _origin := Vector2.ZERO
	var _mesh: ArrayMesh

	func _init() -> void:
		custom_minimum_size = Vector2(220, 165)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func rebuild() -> void:
		var iso := GameData.iso
		var w := sim.map.width
		var h := sim.map.height
		var pts := [iso.world_to_screen(Vector2(0, 0)), iso.world_to_screen(Vector2(w, 0)), iso.world_to_screen(Vector2(w, h)), iso.world_to_screen(Vector2(0, h))]
		var r := Rect2(pts[0], Vector2.ZERO)
		for p: Vector2 in pts:
			r = r.expand(p)
		_scale = minf(custom_minimum_size.x / r.size.x, custom_minimum_size.y / r.size.y) * 0.95
		_origin = -r.position * _scale + (custom_minimum_size - r.size * _scale) * 0.5
		_bake()
		queue_redraw()

	func _to_mm(world: Vector2) -> Vector2:
		return GameData.iso.world_to_screen(world) * _scale + _origin

	func _bake() -> void:
		var m := sim.map
		var verts := PackedVector2Array()
		var cols := PackedColorArray()
		var add_cell := func(c: Vector2, col: Color) -> void:
			var a := _to_mm(c)
			var b := _to_mm(c + Vector2(1, 0))
			var cc := _to_mm(c + Vector2(1, 1))
			var d := _to_mm(c + Vector2(0, 1))
			verts.append_array(PackedVector2Array([a, b, cc, a, cc, d]))
			for i in 6:
				cols.append(col)
		var rows: Array = m.raw.get("terrain_rows", [])
		for y in m.height:
			var row := str(rows[y]) if y < rows.size() else ""
			for x in m.width:
				var col: Color = TERRAIN_COLORS.get(row[x], Color("2f3a24")) if x < row.length() else Color("2f3a24")
				if m.nav.blocked[y * m.width + x] == 1:
					col = Color("6a5a46") if not (x < row.length() and row[x] == "w") else col.darkened(0.2)
				add_cell.call(Vector2(x, y), col)
		for p in m.portals:
			var rr: Rect2 = p.rect
			for y in range(int(rr.position.y), int(rr.end.y)):
				for x in range(int(rr.position.x), int(rr.end.x)):
					add_cell.call(Vector2(x, y), Color(0.55, 0.75, 1.0, 0.8))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_COLOR] = cols
		_mesh = ArrayMesh.new()
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	func _draw() -> void:
		if sim == null:
			return
		if _mesh != null:
			draw_mesh(_mesh, null)
		var m := sim.map
		var tg: Variant = m.raw.get("training_ground", null)
		if tg is Array and (tg as Array).size() == 4:
			var r := Rect2(float(tg[0]), float(tg[1]), float(tg[2]), float(tg[3]))
			var poly := PackedVector2Array([_to_mm(r.position), _to_mm(Vector2(r.end.x, r.position.y)), _to_mm(r.end), _to_mm(Vector2(r.position.x, r.end.y)), _to_mm(r.position)])
			draw_polyline(poly, MARK_TRAINING, 1.2)
		for p in m.closed_portals:
			var c := _to_mm((p.rect as Rect2).get_center())
			draw_line(c + Vector2(-3, -3), c + Vector2(3, 3), MARK_CLOSED, 1.5)
			draw_line(c + Vector2(-3, 3), c + Vector2(3, -3), MARK_CLOSED, 1.5)
		for e: SimEntity in sim.entities.values():
			if e.kind == SimEntity.MONSTER and e.alive:
				draw_circle(_to_mm(e.pos), 2.0, MARK_MONSTER)
			elif e.kind == SimEntity.NPC:
				draw_npc_marker(_to_mm(e.pos), marker_color(sim.db.npcs.get(e.def_id, {})))
		draw_circle(_to_mm(sim.player.pos), 3.2, Color.BLACK)
		draw_circle(_to_mm(sim.player.pos), 2.4, Color.WHITE)

	func draw_npc_marker(c: Vector2, col: Color) -> void:
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -3.5), c + Vector2(3.5, 0), c + Vector2(0, 3.5), c + Vector2(-3.5, 0)]), col)

	## Marker colour per NPC role (shops, services, other).
	static func marker_color(rec: Dictionary) -> Color:
		var svc: Array = rec.get("services", [])
		if svc.has("shop"):
			return MARK_SHOP
		if svc.has("teleport") or svc.has("heal_full") or not (rec.get("planned_services", []) as Array).is_empty():
			return MARK_SERVICE
		return MARK_NPC
