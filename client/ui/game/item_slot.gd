class_name ItemSlot
extends Control
## One inventory / equipment / hotbar cell. Draws the item icon (PLACEHOLDER
## icon when the icon file does not exist yet), quantity and rarity frame.
## Supports drag & drop; the owner window decides what a drop means and sends
## the intent to the simulation.

signal activated(slot: ItemSlot)               ## double click
signal context_requested(slot: ItemSlot, at: Vector2)   ## right click
signal dropped_on(slot: ItemSlot, data: Dictionary)

const SIZE := 50.0

var area := "inv"        ## inv | equip | hotbar | shop (display only)
var index := -1          ## inventory index / hotbar index
var equip_slot := ""     ## equipment slot name
var item: Dictionary = {}
var hotkey := ""
var tooltip_builder: Callable   ## func(item: Dictionary) -> String (BBCode)
var empty_label := ""
var _icon: Texture2D


func _init() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_item(it: Dictionary) -> void:
	item = it
	_icon = null
	if not it.is_empty():
		var path := str(GameData.content.item(str(it.id)).get("icon", ""))
		if path != "" and ResourceLoader.exists(path):
			_icon = load(path)
	tooltip_text = " " if not it.is_empty() else (empty_label if empty_label != "" else "")
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and event.double_click and not item.is_empty():
			activated.emit(self)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT and not item.is_empty():
			context_requested.emit(self, get_global_mouse_position())
			accept_event()


## What a drag from this slot carries (also used by tests).
func drag_payload() -> Dictionary:
	if item.is_empty():
		return {}
	return {"er_item": true, "area": area, "index": index, "equip_slot": equip_slot, "item": item}


func _get_drag_data(_at: Vector2) -> Variant:
	if item.is_empty() or area == "shop":   # shop rows only display (buy/sell via buttons)
		return null
	var preview := ItemSlot.new()
	preview.set_item(item)
	preview.modulate.a = 0.8
	set_drag_preview(preview)
	return drag_payload()


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return area != "shop" and data is Dictionary and bool((data as Dictionary).get("er_item", false))


func _drop_data(_at: Vector2, data: Variant) -> void:
	dropped_on.emit(self, data)


func _make_custom_tooltip(_for_text: String) -> Object:
	if item.is_empty() or not tooltip_builder.is_valid():
		if empty_label == "":
			return null
		var l := Label.new()
		l.text = empty_label
		return l
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.custom_minimum_size = Vector2(260, 0)
	r.add_theme_font_override("normal_font", ErTheme.font())
	r.add_theme_font_size_override("normal_font_size", 14)
	r.text = str(tooltip_builder.call(item))
	return r


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, Color("1b1512"))
	draw_rect(rect.grow(-1), Color(ErTheme.GOLD, 0.35), false, 1.0)
	if item.is_empty():
		if hotkey != "":
			ErTheme.draw_outlined(self, Vector2(4, 14), hotkey, 11, Color(ErTheme.STEEL, 0.7), HORIZONTAL_ALIGNMENT_LEFT, size.x)
		return
	var col := ErTheme.rarity_color(str(item.get("rarity", "common")))
	var inner := rect.grow(-4)
	if _icon:
		draw_texture_rect(_icon, inner, false)
	else:
		_draw_placeholder_icon(inner, col)
	draw_rect(rect.grow(-1), col, false, 2.0)
	if int(item.get("qty", 1)) > 1:
		ErTheme.draw_outlined(self, Vector2(2, size.y - 5), str(item.qty), 12, ErTheme.BEIGE, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 6)
	if hotkey != "":
		ErTheme.draw_outlined(self, Vector2(4, 14), hotkey, 11, Color(ErTheme.STEEL, 0.9), HORIZONTAL_ALIGNMENT_LEFT, size.x)


## PLACEHOLDER icon: type silhouette + short name. Replaced by hand-drawn icons.
func _draw_placeholder_icon(r: Rect2, col: Color) -> void:
	var rec := GameData.content.item(str(item.id))
	var t := str(rec.get("type", ""))
	var c := r.get_center()
	draw_rect(r, Color(col, 0.12))
	match t:
		"weapon":
			draw_line(c + Vector2(-13, 13), c + Vector2(12, -12), Color("c9ccd1"), 4.0)
			draw_line(c + Vector2(-9, 5), c + Vector2(-3, 11), Color("8a6a3a"), 3.0)
		"consumable":
			draw_circle(c + Vector2(0, 4), 10, Color("b02a2a"))
			draw_rect(Rect2(c + Vector2(-3, -12), Vector2(6, 8)), Color("d8cbb0"))
		"material":
			draw_circle(c, 11, Color("5d7a42"))
			draw_circle(c + Vector2(-4, -4), 4, Color(1, 1, 1, 0.25))
		_:
			draw_rect(Rect2(c - Vector2(11, 11), Vector2(22, 22)), Color("6b4a2e"))
	var abbr := ""
	for w in ContentDB.text(rec.get("name", item.id), "en").split(" "):
		if w.length() > 0:
			abbr += w[0]
	ErTheme.draw_outlined(self, Vector2(r.position.x + 1, r.end.y - 2), abbr.substr(0, 3) + " PH", 9, Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_LEFT, r.size.x)
