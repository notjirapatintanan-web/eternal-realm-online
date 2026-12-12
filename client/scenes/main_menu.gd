extends Control
## Entry scene: play the Phase 02 prototype or open the Phase 01 tools.
## Every button here does something.

const STUDIO := "res://tools/character_preview_studio/preview_studio.tscn"
const TEST_SCENE := "res://client/scenes/iso_test_scene.tscn"
const GAME_SCENE := "res://client/game/game_scene.tscn"
const ONLINE_LOBBY := "res://client/scenes/online_lobby.tscn"

var _buttons := {}
var _confirm_new: ConfirmationDialog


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
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.custom_minimum_size = Vector2(520, 0)
	panel.add_child(v)
	var title := ErTheme.header("", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	_buttons["title"] = title
	var sub := Label.new()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", ErTheme.STEEL)
	v.add_child(sub)
	_buttons["phase"] = sub
	v.add_child(HSeparator.new())
	_add_button(v, "online", func() -> void:
		GameScene.online = true
		get_tree().change_scene_to_file(ONLINE_LOBBY))
	_add_button(v, "play", func() -> void: _start_game("continue"))
	var info := Label.new()
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 12)
	info.add_theme_color_override("font_color", Color(ErTheme.STEEL, 0.8))
	v.add_child(info)
	_buttons["save_info"] = info
	_add_button(v, "new", func() -> void:
		if LocalSave.exists():
			_confirm_new.popup_centered()
		else:
			_start_game("new"))
	v.add_child(HSeparator.new())
	_add_button(v, "studio", func(): get_tree().change_scene_to_file(STUDIO))
	_add_button(v, "test", func(): get_tree().change_scene_to_file(TEST_SCENE))
	if GmAccess.available():
		# Local owner tool only: not shown (and not exported) in the web build.
		_add_button(v, "gm", func(): get_tree().change_scene_to_file(GmAccess.SCENE))
	if GmAccess.world_builder_available():
		_add_button(v, "wb", func(): get_tree().change_scene_to_file(GmAccess.WORLD_BUILDER_SCENE))
	_add_button(v, "lang", func():
		GameData.toggle_language()
		_refresh_text())
	_add_button(v, "quit", func(): get_tree().quit())
	var ver := Label.new()
	ver.text = "v%s  •  Godot %s" % [ProjectSettings.get_setting("application/config/version"), Engine.get_version_info().string]
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_color_override("font_color", Color(ErTheme.STEEL, 0.6))
	ver.add_theme_font_size_override("font_size", 12)
	v.add_child(ver)
	_confirm_new = ConfirmationDialog.new()
	_confirm_new.confirmed.connect(func() -> void:
		LocalSave.delete()
		_start_game("new"))
	add_child(_confirm_new)
	_refresh_text()


func _start_game(mode: String) -> void:
	GameScene.online = false
	GameScene.start_mode = mode
	get_tree().change_scene_to_file(GAME_SCENE)


func _add_button(parent: Control, id: String, cb: Callable) -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(cb)
	parent.add_child(b)
	_buttons[id] = b


func _refresh_text() -> void:
	_buttons.title.text = tr("APP_TITLE")
	_buttons.phase.text = tr("MENU_PHASE")
	var has_save := LocalSave.exists()
	_buttons.play.text = tr("MENU_PLAY_CONTINUE") if has_save else tr("MENU_PLAY_NEW")
	_buttons.new.text = tr("MENU_NEW_CHARACTER")
	_buttons.new.disabled = not has_save
	_buttons.new.tooltip_text = "" if has_save else tr("MENU_NO_SAVE")
	var d := LocalSave.load_data() if has_save else {}
	var c: Dictionary = d.get("character", {})
	if has_save:
		print("[menu] local save found: level=%d map=%s gold=%d" % [int(c.get("level", 1)), str(c.get("map", "")), int(c.get("gold", 0))])
	_buttons.save_info.text = (tr("MENU_SAVE_INFO") % [str(c.get("name", "?")), int(c.get("level", 1)), ContentDB.text(GameData.content.maps.get(str(c.get("map", "")), {}).get("name", "?"))]) if has_save else tr("MENU_NO_SAVE")
	_confirm_new.dialog_text = tr("MENU_CONFIRM_NEW")
	_buttons.online.text = tr("MENU_PLAY_ONLINE")
	_buttons.studio.text = tr("MENU_STUDIO")
	_buttons.test.text = tr("MENU_TEST_SCENE")
	if _buttons.has("gm"):
		_buttons.gm.text = tr("MENU_GM_STUDIO")
	if _buttons.has("wb"):
		_buttons.wb.text = tr("MENU_WORLD_BUILDER")
	_buttons.lang.text = tr("MENU_LANGUAGE")
	_buttons.quit.text = tr("MENU_QUIT")
