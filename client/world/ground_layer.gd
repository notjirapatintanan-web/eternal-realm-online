class_name GroundLayer
extends Node2D
## Base ground of a G02 map: hand-painted tiles from one atlas
## (assets/environments/<map>/tilesets/*_atlas.png), drawn once, back to
## front, so every tile's lower edge is covered by the tile in front of it.
## One texture -> the Compatibility renderer batches the whole layer.

var atlas: Texture2D
var tile_regions: Array[Rect2] = []
var tile_anchors: Array[Vector2] = []
var tile_flip: Array[bool] = []       ## mirrored ground texture (environment only)
var tile_tint: Array[Color] = []      ## brightness match from the world builder
var cells: Array = []          ## [y][x] -> tile index (or -1)
var width := 0
var height := 0


func setup(layer: Dictionary, map_w: int, map_h: int) -> bool:
	atlas = load(str(layer.get("atlas", ""))) as Texture2D
	if atlas == null:
		push_error("GroundLayer: atlas missing: %s" % layer.get("atlas", ""))
		return false
	tile_regions.clear()
	tile_anchors.clear()
	tile_flip.clear()
	tile_tint.clear()
	for t in layer.get("tiles", []):
		var r: Array = t.get("region", [0, 0, 0, 0])
		var a: Array = t.get("anchor", [0, 0])
		tile_regions.append(Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])))
		tile_anchors.append(Vector2(float(a[0]), float(a[1])))
		tile_flip.append(bool(t.get("flip", false)))
		var k := float(t.get("tint", 1.0))
		tile_tint.append(Color(k, k, k, 1.0))
	cells = layer.get("cells", [])
	width = map_w
	height = map_h
	z_index = -10
	queue_redraw()
	return true


func tile_count() -> int:
	return tile_regions.size()


func _draw() -> void:
	if atlas == null:
		return
	var iso := GameData.iso
	for s in width + height - 1:
		for x in range(maxi(0, s - height + 1), mini(s, width - 1) + 1):
			var y := s - x
			if y >= cells.size():
				continue
			var row: Array = cells[y]
			if x >= row.size():
				continue
			var i := int(row[x])
			if i < 0 or i >= tile_regions.size():
				continue
			var c := iso.world_to_screen(Vector2(x + 0.5, y + 0.5))
			var reg := tile_regions[i]
			var anc := tile_anchors[i]
			if tile_flip[i]:
				# Mirror about the cell centre with a draw transform (a negative-size
				# rect is culled by the renderer). Environment texture only.
				draw_set_transform(c, 0.0, Vector2(-1.0, 1.0))
				draw_texture_rect_region(atlas, Rect2(-anc, reg.size), reg, tile_tint[i])
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				draw_texture_rect_region(atlas, Rect2(c - anc, reg.size), reg, tile_tint[i])
