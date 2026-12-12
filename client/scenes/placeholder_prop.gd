class_name PlaceholderProp
extends StaticBody2D
## PLACEHOLDER environment block for collision / depth-sorting / occlusion tests.
## NOT final art (master spec section 22 forbids basic shapes as final
## environment). Replace with hand-painted props from ASSET_REQUIREMENTS.md.
##
## Origin = centre of the ground footprint, so Y-sorting compares it with the
## character's feet.

@export var footprint := Vector2(1, 1)          ## tiles
@export var height_px := 120.0
@export var base_color := Color("5b5148")
@export var label := "PLACEHOLDER"
@export var occlusion_alpha := 0.42

var iso: IsoProjection
var player: Node2D
var _corners: PackedVector2Array


func _ready() -> void:
	iso = GameData.iso
	var hx := footprint.x * 0.5
	var hy := footprint.y * 0.5
	_corners = PackedVector2Array([
		iso.world_to_screen(Vector2(-hx, -hy)), iso.world_to_screen(Vector2(hx, -hy)),
		iso.world_to_screen(Vector2(hx, hy)), iso.world_to_screen(Vector2(-hx, hy))])
	var col := CollisionPolygon2D.new()
	col.polygon = _corners
	add_child(col)
	queue_redraw()


func screen_bounds() -> Rect2:
	var r := Rect2(_corners[0], Vector2.ZERO)
	for c in _corners:
		r = r.expand(c)
		r = r.expand(c - Vector2(0, height_px))
	return Rect2(r.position + global_position, r.size)


## Nodes in this group (monsters, loot) also make the prop fade when hidden behind it.
const OCCLUDABLE_GROUP := "occludable"


func _hidden_behind(n: Node2D, body_offset: float) -> bool:
	return n.global_position.y < global_position.y and screen_bounds().has_point(n.global_position - Vector2(0, body_offset))


func _process(delta: float) -> void:
	if player == null:
		return
	# Fade when the character (or a monster / item) stands behind (smaller y) and overlaps our silhouette.
	var behind := _hidden_behind(player, 60.0)
	if not behind:
		for n in get_tree().get_nodes_in_group(OCCLUDABLE_GROUP):
			if n is Node2D and _hidden_behind(n as Node2D, 14.0):
				behind = true
				break
	var target := occlusion_alpha if behind else 1.0
	modulate.a = move_toward(modulate.a, target, delta * 4.0)


func _draw() -> void:
	var up := Vector2(0, -height_px)
	var c := _corners
	var left := PackedVector2Array([c[3], c[2], c[2] + up, c[3] + up])
	var right := PackedVector2Array([c[2], c[1], c[1] + up, c[2] + up])
	var top := PackedVector2Array([c[0] + up, c[1] + up, c[2] + up, c[3] + up])
	draw_colored_polygon(left, base_color.darkened(0.25))
	draw_colored_polygon(right, base_color.darkened(0.45))
	draw_colored_polygon(top, base_color.lightened(0.08))
	# Simple hatching so the faces read as volume; still obviously a placeholder.
	var steps := int(height_px / 18.0)
	for i in range(1, steps):
		var o := Vector2(0, -i * 18.0)
		draw_line(c[3] + o, c[2] + o, Color(0, 0, 0, 0.12), 1.0)
		draw_line(c[2] + o, c[1] + o, Color(0, 0, 0, 0.12), 1.0)
	var outline := PackedVector2Array([c[3], c[2], c[1], c[1] + up, c[0] + up, c[3] + up, c[3]])
	draw_polyline(outline, Color(0.08, 0.06, 0.05, 0.9), 1.5)
	draw_line(c[2], c[2] + up, Color(0.08, 0.06, 0.05, 0.9), 1.0)
	draw_polyline(PackedVector2Array([c[3] + up, c[2] + up, c[1] + up]), Color(0.08, 0.06, 0.05, 0.9), 1.0)
	if label != "":
		var f := ThemeDB.fallback_font
		draw_string(f, c[3] + up * 0.5 + Vector2(6, 0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 1, 1, 0.35))
