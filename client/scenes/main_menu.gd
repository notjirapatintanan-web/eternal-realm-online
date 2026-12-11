extends Control
## Entry scene: routes to Phase 01 tools. Every button here does something.

const STUDIO := "res://tools/character_preview_studio/preview_studio.tscn"
const TEST_SCENE := "res://client/scenes/iso_test_scene.tscn"

var _buttons := {}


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
	_add_button(v, "studio", func(): get_tree().change_scene_to_file(STUDIO))
	_add_button(v, "test", func(): get_tree().change_scene_to_file(TEST_SCENE))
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
	_refresh_text()


func _add_button(parent: Control, id: String, cb: Callable) -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(cb)
	parent.add_child(b)
	_buttons[id] = b


func _refresh_text() -> void:
	_buttons.title.text = tr("APP_TITLE")
	_buttons.phase.text = tr("MENU_PHASE")
	_buttons.studio.text = tr("MENU_STUDIO")
	_buttons.test.text = tr("MENU_TEST_SCENE")
	_buttons.lang.text = tr("MENU_LANGUAGE")
	_buttons.quit.text = tr("MENU_QUIT")
