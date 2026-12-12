class_name EnvProp
extends Node2D
## One hand-painted environment object (building, tree, lantern, ...) placed
## from a map's "objects" record. Rendering only: collision lives in the map's
## nav grid (shared/world), never in this node.
##
## Depth sorting (parent World node is y-sorted):
## * "point"     - sort by the ground pivot (trees, lanterns, small props);
## * "footprint" - large objects: the exact front/behind relation of the player
##                 to the footprint rectangle decides the order while the player
##                 is near; otherwise the footprint centre is used;
## * "ground"    - flat objects walked on (bridge deck): drawn under entities.
## Occlusion: fades while the player (or an occludable entity) is behind it and
## inside its silhouette, so the character never disappears.

const FADE_ALPHA := 0.42
const NEAR_TILES := 3.0
const BODY_OFFSET := 60.0

var rec: Dictionary = {}
var footprint := Rect2()
var sort_mode := "point"
var occlude := true
var player: Node2D
var sprite: Sprite2D
var base_screen := Vector2.ZERO   ## where the sprite's ground pivot sits
var centre_sort := Vector2.ZERO
var _screen_rect := Rect2()
var _iso: IsoProjection


func setup(p_rec: Dictionary) -> bool:
	rec = p_rec
	_iso = GameData.iso
	var tex := load(str(rec.get("texture", ""))) as Texture2D
	if tex == null:
		push_error("EnvProp %s: texture missing %s" % [rec.get("id", "?"), rec.get("texture", "")])
		return false
	name = "Env_" + str(rec.get("id", "obj"))
	var fp: Array = rec.get("footprint", [0, 0, 1, 1])
	footprint = Rect2(float(fp[0]), float(fp[1]), float(fp[2]), float(fp[3]))
	sort_mode = str(rec.get("sort", "point"))
	occlude = bool(rec.get("occlude", true))
	var off: Array = rec.get("offset", [0, 0])
	if rec.has("at"):
		var at: Array = rec.at
		base_screen = _iso.world_to_screen(Vector2(float(at[0]), float(at[1])))
	else:
		base_screen = Vector2(_iso.world_to_screen(footprint.get_center()).x, _iso.world_to_screen(footprint.end).y)
	base_screen += Vector2(float(off[0]), float(off[1]))
	centre_sort = _iso.world_to_screen(footprint.get_center()) if sort_mode == "footprint" else base_screen
	sprite = Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	var s := float(rec.get("scale", 1.0))
	var flip := bool(rec.get("flip_h", false))
	# Mirror with a negative x scale: the ground pivot stays on the node origin.
	# Only used for environment art whose layout orientation needs it (bridge);
	# never for characters (CLAUDE.md rule 4).
	sprite.scale = Vector2(-s if flip else s, s)
	var piv: Array = rec.get("pivot", [tex.get_width() * 0.5, tex.get_height()])
	sprite.offset = -Vector2(float(piv[0]), float(piv[1]))
	add_child(sprite)
	if sort_mode == "ground":
		z_index = -5
	position = centre_sort
	sprite.position = base_screen - position
	var tl := base_screen + sprite.offset * s
	if flip:
		tl.x = base_screen.x - (tex.get_width() - float(piv[0])) * s
	_screen_rect = Rect2(tl, Vector2(tex.get_width(), tex.get_height()) * s)
	return true


func screen_rect() -> Rect2:
	return _screen_rect


## A pixel of the object's own sprite (same space as its pivot) in map screen
## coordinates. Effect emitters are authored this way (maps/*/effects.json).
func sprite_px_to_map(px: Vector2) -> Vector2:
	return base_screen + (px + sprite.offset) * sprite.scale


func sprite_scale() -> float:
	return absf(sprite.scale.y)


## World-space relation of a point to the footprint: +1 in front (drawn over the
## object), -1 behind, 0 when far / not applicable.
func relation_of(world_pos: Vector2) -> int:
	if sort_mode != "footprint":
		return 0
	var near := footprint.grow(NEAR_TILES)
	if not near.has_point(world_pos):
		return 0
	var front := world_pos.x >= footprint.end.x or world_pos.y >= footprint.end.y
	var behind := world_pos.x <= footprint.position.x or world_pos.y <= footprint.position.y
	if front and not behind:
		return 1
	if behind and not front:
		return -1
	# Side corners: compare depth (x + y) with the footprint centre.
	var c := footprint.get_center()
	return 1 if world_pos.x + world_pos.y >= c.x + c.y else -1


func _process(delta: float) -> void:
	if player == null or sort_mode == "ground":
		return
	var pw := _iso.screen_to_world(player.global_position)
	var rel := relation_of(pw)
	if rel != 0:
		position.y = player.global_position.y + (-0.5 if rel > 0 else 0.5)
	else:
		position.y = centre_sort.y
	sprite.position = base_screen - position
	if not occlude:
		return
	var behind := false
	if rel < 0 or (rel == 0 and sort_mode == "point" and player.global_position.y < centre_sort.y):
		behind = _screen_rect.has_point(player.global_position - Vector2(0, BODY_OFFSET))
	if not behind:
		for n in get_tree().get_nodes_in_group(PlaceholderProp.OCCLUDABLE_GROUP):
			var n2 := n as Node2D
			if n2 != null and n2.global_position.y < centre_sort.y and _screen_rect.has_point(n2.global_position - Vector2(0, 14.0)):
				behind = true
				break
	var target := FADE_ALPHA if behind else 1.0
	modulate.a = move_toward(modulate.a, target, delta * 4.0)
