class_name IsoProjection
extends RefCounted
## 2:1 dimetric projection between world (tile units, ground plane) and screen pixels.
## screen = ((x - y) * tile_w / 2, (x + y) * tile_h / 2)

var tile_w: float = 128.0
var tile_h: float = 64.0


func _init(p_tile_w: float = 128.0, p_tile_h: float = 64.0) -> void:
	tile_w = p_tile_w
	tile_h = p_tile_h


static func from_config(cfg: Dictionary) -> IsoProjection:
	return IsoProjection.new(float(cfg.get("tile_width", 128)), float(cfg.get("tile_height", 64)))


func world_to_screen(w: Vector2) -> Vector2:
	return Vector2((w.x - w.y) * tile_w * 0.5, (w.x + w.y) * tile_h * 0.5)


func screen_to_world(s: Vector2) -> Vector2:
	var a := s.x / tile_w   # (x - y) / 2
	var b := s.y / tile_h   # (x + y) / 2
	return Vector2(a + b, b - a)


## Vectors have no translation, so the same formulas apply.
func world_to_screen_vector(w: Vector2) -> Vector2:
	return world_to_screen(w)


func screen_to_world_vector(s: Vector2) -> Vector2:
	return screen_to_world(s)
