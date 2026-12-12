extends Control
## Phase 03 online lobby: sign in / create account (Supabase Auth), then the
## character list (3 slots): create (server-checked name rules), delete (type
## the name to confirm), choose a game server and enter the world.
## Every button works or is disabled with its reason shown.

const MENU := "res://client/scenes/main_menu.tscn"
const GAME := "res://client/game/game_scene.tscn"

var _login: VBoxContainer
var _chars: VBoxContainer
var _status: Label
var _email: LineEdit
var _password: LineEdit
var _who: Label
var _slots: Array[Button] = []
var _rows: Array = []               ## characters (ordered by slot)
var _selected_slot := 0
var _server_pick: OptionButton
var _servers: Array = []
var _create_dialog: ConfirmationDialog
var _create_name: LineEdit
var _create_rules: Label
var _delete_dialog: ConfirmationDialog
var _delete_name: LineEdit
var _busy := false
var _buttons := {}
var _title: Label
var _hint: Label


func _ready() -> void:
	theme = ErTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("16120f")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(560, 0)
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)
	_title = ErTheme.header(tr("ONL_TITLE"), 26)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_title)
	_build_login(root)
	_build_characters(root)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.custom_minimum_size = Vector2(520, 0)
	root.add_child(_status)
	_build_dialogs()
	_show_login()
	if not Online.configured():
		_set_status(Online.error_text("not_configured"), ErTheme.BAD)
		_set_busy(true)
		_buttons.back.disabled = false
		return
	_set_busy(true)
	_set_status(tr("ONL_WORKING"), ErTheme.STEEL)
	var restored: bool = Online.api.signed_in() or await Online.api.restore_session()
	_set_busy(false)
	_set_status("", ErTheme.STEEL)
	if restored:
		await _open_characters()
	elif not Online.api.email.is_empty():
		_email.text = Online.api.email


# ---------------------------------------------------------------- build

func _button(parent: Control, id: String, text_key: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = tr(text_key)
	b.custom_minimum_size = Vector2(0, 40)
	b.pressed.connect(cb)
	parent.add_child(b)
	_buttons[id] = b
	return b


func _build_login(root: VBoxContainer) -> void:
	_login = VBoxContainer.new()
	_login.add_theme_constant_override("separation", 8)
	root.add_child(_login)
	var l1 := Label.new()
	l1.text = tr("ONL_EMAIL")
	_login.add_child(l1)
	_email = LineEdit.new()
	_email.max_length = 254
	_login.add_child(_email)
	var l2 := Label.new()
	l2.text = tr("ONL_PASSWORD")
	_login.add_child(l2)
	_password = LineEdit.new()
	_password.secret = true
	_password.max_length = 72
	_password.text_submitted.connect(func(_t: String) -> void: _sign_in())
	_login.add_child(_password)
	var h := HBoxContainer.new()
	_login.add_child(h)
	_button(h, "sign_in", "ONL_SIGN_IN", _sign_in).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(h, "register", "ONL_REGISTER", _register).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(_login, "back", "ONL_BACK", func() -> void: get_tree().change_scene_to_file(MENU))


func _build_characters(root: VBoxContainer) -> void:
	_chars = VBoxContainer.new()
	_chars.add_theme_constant_override("separation", 8)
	root.add_child(_chars)
	_who = Label.new()
	_who.add_theme_color_override("font_color", ErTheme.STEEL)
	_chars.add_child(_who)
	for i in NameRules.SLOTS:
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 46)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var idx := i
		b.pressed.connect(func() -> void: _select(idx))
		_chars.add_child(b)
		_slots.append(b)
	var h := HBoxContainer.new()
	_chars.add_child(h)
	_button(h, "create", "ONL_CREATE", func() -> void: _open_create()).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(h, "delete", "ONL_DELETE", func() -> void: _open_delete()).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 12)
	_hint.add_theme_color_override("font_color", Color(ErTheme.STEEL, 0.85))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chars.add_child(_hint)
	var sh := HBoxContainer.new()
	_chars.add_child(sh)
	var sl := Label.new()
	sl.text = tr("ONL_SERVER")
	sh.add_child(sl)
	_server_pick = OptionButton.new()
	_server_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(_server_pick)
	_button(sh, "refresh", "ONL_REFRESH", func() -> void: _refresh())
	_button(_chars, "play", "ONL_PLAY", func() -> void: _play())
	var h2 := HBoxContainer.new()
	_chars.add_child(h2)
	_button(h2, "sign_out", "ONL_SIGN_OUT", func() -> void: _sign_out()).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(h2, "menu", "ONL_BACK", func() -> void: get_tree().change_scene_to_file(MENU)).size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _build_dialogs() -> void:
	_create_dialog = ConfirmationDialog.new()
	_create_dialog.title = tr("ONL_CREATE")
	var v := VBoxContainer.new()
	_create_dialog.add_child(v)
	var nl := Label.new()
	nl.text = tr("ONL_NAME")
	v.add_child(nl)
	_create_name = LineEdit.new()
	_create_name.max_length = 16
	_create_name.custom_minimum_size = Vector2(360, 0)
	_create_name.text_changed.connect(func(t: String) -> void: _check_name(t))
	v.add_child(_create_name)
	_create_rules = Label.new()
	_create_rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_create_rules.custom_minimum_size = Vector2(360, 0)
	v.add_child(_create_rules)
	var gl := Label.new()
	gl.text = tr("ONL_GENDER")
	v.add_child(gl)
	var g := OptionButton.new()
	g.add_item(tr("ONL_MALE"))
	g.add_item(tr("ONL_FEMALE_DISABLED"))
	g.set_item_disabled(1, true)
	v.add_child(g)
	_create_dialog.confirmed.connect(func() -> void: _create())
	add_child(_create_dialog)
	_delete_dialog = ConfirmationDialog.new()
	_delete_dialog.title = tr("ONL_DELETE")
	var dv := VBoxContainer.new()
	_delete_dialog.add_child(dv)
	var dl := Label.new()
	dl.name = "Prompt"
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dl.custom_minimum_size = Vector2(360, 0)
	dv.add_child(dl)
	_delete_name = LineEdit.new()
	dv.add_child(_delete_name)
	_delete_dialog.confirmed.connect(func() -> void: _delete())
	add_child(_delete_dialog)


# ---------------------------------------------------------------- state

func _set_status(text: String, col: Color) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", col)


func _set_busy(on: bool) -> void:
	_busy = on
	for b: Button in _buttons.values():
		b.disabled = on
	for b: Button in _slots:
		b.disabled = on
	if not on and _chars.visible:
		_update_char_buttons()


func _show_login() -> void:
	_login.visible = true
	_chars.visible = false
	_title.text = tr("ONL_TITLE")


func _fail(r: Dictionary) -> void:
	_set_status(Online.error_text(str(r.get("error", "generic"))), ErTheme.BAD)


# ---------------------------------------------------------------- auth

func _sign_in() -> void:
	if _busy:
		return
	_set_busy(true)
	_set_status(tr("ONL_WORKING"), ErTheme.STEEL)
	var r: Dictionary = await Online.api.sign_in(_email.text, _password.text)
	_set_busy(false)
	if not r.ok:
		_fail(r)
		return
	_password.clear()
	_set_status("", ErTheme.STEEL)
	await _open_characters()


func _register() -> void:
	if _busy:
		return
	if _password.text.length() < 6:
		_set_status(tr("ONL_PASSWORD"), ErTheme.WARN)
		return
	_set_busy(true)
	_set_status(tr("ONL_WORKING"), ErTheme.STEEL)
	var r: Dictionary = await Online.api.sign_up(_email.text, _password.text)
	_set_busy(false)
	if not r.ok:
		_fail(r)
		return
	if bool(r.get("signed_in", false)):
		_password.clear()
		await _open_characters()
	else:
		_set_status(tr("ONL_CONFIRM_EMAIL"), ErTheme.GOOD)


func _sign_out() -> void:
	_set_busy(true)
	await Online.api.sign_out()
	_set_busy(false)
	_show_login()
	_set_status("", ErTheme.STEEL)


# ---------------------------------------------------------------- characters

func _open_characters() -> void:
	_login.visible = false
	_chars.visible = true
	_title.text = tr("ONL_TITLE_CHARS")
	_who.text = tr("ONL_SIGNED_IN_AS") % Online.api.email
	await _refresh()


func _refresh() -> void:
	_set_busy(true)
	_set_status(tr("ONL_WORKING"), ErTheme.STEEL)
	var r: Dictionary = await Online.api.list_characters()
	if not r.ok:
		_set_busy(false)
		if str(r.error) in ["bad_jwt", "http_401", "no_session"]:
			_show_login()
		_fail(r)
		return
	_rows = r.data if r.data is Array else []
	_servers = await Online.servers()
	_server_pick.clear()
	for s: Dictionary in _servers:
		_server_pick.add_item(str(s.name))
	_set_busy(false)
	_set_status("" if not _servers.is_empty() else tr("ONL_NO_SERVER"), ErTheme.STEEL)
	_update_char_buttons()


func _row_in_slot(slot: int) -> Dictionary:
	for row: Variant in _rows:
		if row is Dictionary and int((row as Dictionary).get("slot", 0)) == slot:
			return row
	return {}


func _select(idx: int) -> void:
	_selected_slot = idx
	_update_char_buttons()


func _update_char_buttons() -> void:
	for i in _slots.size():
		var row := _row_in_slot(i + 1)
		var b := _slots[i]
		b.button_pressed = i == _selected_slot
		if row.is_empty():
			b.text = "  " + tr("ONL_SLOT_EMPTY") % (i + 1)
		else:
			var cls: Dictionary = GameData.content.classes.get(str(row.get("class_id", "")), {})
			var map_name := ContentDB.text(GameData.content.maps.get(str(row.get("map_id", "")), {}).get("name", ""))
			b.text = "  " + tr("ONL_SLOT_INFO") % [str(row.name), int(row.get("level", 1)), ContentDB.text(cls.get("name", ""))] + ("   —   " + map_name if map_name != "" else "")
	var sel := _row_in_slot(_selected_slot + 1)
	if _busy:
		return
	_buttons.create.disabled = not sel.is_empty() or _rows.size() >= NameRules.SLOTS
	_buttons.create.tooltip_text = tr("ONL_ERR_slot_taken") if not sel.is_empty() else ""
	_buttons.delete.disabled = sel.is_empty()
	_buttons.play.disabled = sel.is_empty() or _servers.is_empty()
	_buttons.play.tooltip_text = tr("ONL_SELECT_FIRST") if sel.is_empty() else (tr("ONL_NO_SERVER") if _servers.is_empty() else "")
	# Disabled buttons say why, on screen (not only in a tooltip).
	if sel.is_empty():
		_hint.text = tr("ONL_HINT_EMPTY") if _rows.size() < NameRules.SLOTS else tr("ONL_ERR_slot_limit")
	else:
		_hint.text = tr("ONL_HINT_USED") + ("" if not _servers.is_empty() else "  " + tr("ONL_NO_SERVER"))


func _check_name(t: String) -> void:
	var code := NameRules.check(t)
	_create_rules.text = tr("ONL_NAME_RULES") if code.is_empty() or t.is_empty() else Online.error_text(code)
	_create_rules.add_theme_color_override("font_color", ErTheme.STEEL if code.is_empty() or t.is_empty() else ErTheme.WARN)
	_create_dialog.get_ok_button().disabled = not code.is_empty()


func _open_create() -> void:
	_create_name.clear()
	_check_name("")
	_create_dialog.popup_centered()
	_create_name.grab_focus()


func _create() -> void:
	_set_busy(true)
	_set_status(tr("ONL_WORKING"), ErTheme.STEEL)
	var r: Dictionary = await Online.api.create_character(_selected_slot + 1, _create_name.text, "male")
	_set_busy(false)
	if not r.ok:
		_fail(r)
		return
	await _refresh()


func _open_delete() -> void:
	var row := _row_in_slot(_selected_slot + 1)
	if row.is_empty():
		return
	(_delete_dialog.find_child("Prompt", true, false) as Label).text = tr("ONL_DELETE_CONFIRM") % str(row.name)
	_delete_name.clear()
	_delete_dialog.popup_centered()
	_delete_name.grab_focus()


func _delete() -> void:
	var row := _row_in_slot(_selected_slot + 1)
	if row.is_empty():
		return
	if _delete_name.text.strip_edges() != str(row.name):
		_set_status(tr("ONL_DELETE_MISMATCH"), ErTheme.WARN)
		return
	_set_busy(true)
	var r: Dictionary = await Online.api.delete_character(str(row.id))
	_set_busy(false)
	if not r.ok:
		_fail(r)
		return
	await _refresh()


func _play() -> void:
	var row := _row_in_slot(_selected_slot + 1)
	if row.is_empty() or _servers.is_empty():
		return
	var srv: Dictionary = _servers[clampi(_server_pick.selected, 0, _servers.size() - 1)]
	_set_busy(true)
	_set_status(tr("ONL_WORKING"), ErTheme.STEEL)
	var err: String = await Online.enter_world(srv, row)
	if not err.is_empty():
		_set_busy(false)
		_fail({"error": err})
		return
	GameScene.online = true
	get_tree().change_scene_to_file(GAME)
