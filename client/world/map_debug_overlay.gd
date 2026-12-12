class_name MapDebugOverlay
extends Node2D
## Gameplay metadata of a map (G key): blocked cells, zones, NPC / monster
## spawn / portal markers, object footprints. Hidden in normal play.

var map: MapDef
var _font_size := 13


func setup(p_map: MapDef) -> void:
	map = p_map
	z_index = 40
	visible = false
	queue_redraw()


func _diamond(r: Rect2) -> PackedVector2Array:
	var iso := GameData.iso
	return PackedVector2Array([iso.world_to_screen(r.position), iso.world_to_screen(Vector2(r.end.x, r.position.y)),
		iso.world_to_screen(r.end), iso.world_to_screen(Vector2(r.position.x, r.end.y))])


func _outline(r: Rect2, col: Color, w: float) -> void:
	var d := _diamond(r)
	d.append(d[0])
	draw_polyline(d, col, w)


func _draw() -> void:
	if map == null:
		return
	var iso := GameData.iso
	for y in map.height:
		for x in map.width:
			if map.nav.is_blocked_cell(Vector2i(x, y)):
				draw_colored_polygon(_diamond(Rect2(x, y, 1, 1)), Color(0.9, 0.15, 0.1, 0.22))
	for z in map.raw.get("zones", []):
		var zr := MapDef._rect(z.get("rect", [0, 0, 0, 0]))
		_outline(zr, Color(0.3, 0.95, 0.4, 0.9) if bool(z.get("safe", false)) else Color(1.0, 0.6, 0.2, 0.9), 2.0)
		ErTheme.draw_outlined(self, iso.world_to_screen(zr.position + Vector2(0.3, 0.3)), str(z.get("id", "")), _font_size, Color(0.8, 1.0, 0.8))
	for o in map.objects:
		if bool(o.get("blocks", false)):
			_outline(MapDef._rect(o.get("footprint", [0, 0, 1, 1])), Color(1, 1, 1, 0.5), 1.0)
	for n in map.raw.get("npc_markers", []):
		var t: Array = n.get("tile", [0, 0])
		var p := iso.world_to_screen(Vector2(float(t[0]) + 0.5, float(t[1]) + 0.5))
		draw_circle(p, 7.0, Color(0.85, 0.55, 0.2, 0.95))
		ErTheme.draw_outlined(self, p + Vector2(10, -6), "NPC " + str(n.get("id", "")), _font_size, Color(1.0, 0.85, 0.6))
	for m in map.raw.get("monster_spawn_markers", []):
		var t: Array = m.get("tile", [0, 0])
		var p := iso.world_to_screen(Vector2(float(t[0]) + 0.5, float(t[1]) + 0.5))
		draw_circle(p, 7.0, Color(0.3, 0.7, 0.3, 0.95))
		ErTheme.draw_outlined(self, p + Vector2(10, -6), "SPAWN %s (G03)" % m.get("monster", ""), _font_size, Color(0.75, 1.0, 0.75))
	for pm in map.raw.get("portal_markers", []):
		var t: Array = pm.get("tile", [0, 0])
		var p := iso.world_to_screen(Vector2(float(t[0]) + 0.5, float(t[1]) + 0.5))
		draw_circle(p, 8.0, Color(0.55, 0.35, 0.75, 0.95))
		ErTheme.draw_outlined(self, p + Vector2(10, -6), "PORTAL %s (%s)" % [pm.get("id", ""), "enabled" if bool(pm.get("enabled", false)) else "DISABLED"], _font_size, Color(0.9, 0.8, 1.0))
	var sp := iso.world_to_screen(map.spawn_point("default"))
	draw_circle(sp, 7.0, Color(0.2, 0.55, 0.9, 0.95))
	ErTheme.draw_outlined(self, sp + Vector2(10, -6), "PLAYER SPAWN", _font_size, Color(0.7, 0.85, 1.0))
