class_name WorldBuilderCanvas
extends Node2D
## Map view of the World Builder: the real game renderers (GroundLayer,
## WaterLayer, EnvProp) for WYSIWYG, plus an overlay with the grid, collision,
## markers, selection and the brush cursor. Editor-only (not exported).

const C_GRID := Color(1, 1, 1, 0.10)
const C_BLOCK := Color(0.85, 0.15, 0.12, 0.30)
const C_AUTO_BLOCK := Color(0.95, 0.55, 0.15, 0.10)
const C_HOVER := Color(1.0, 0.85, 0.35, 0.9)
const C_SEL := Color(0.4, 0.9, 1.0, 1.0)
const MARKER_COLORS := {
	"npc": Color("e0b050"), "spawn": Color("d0504a"), "portal": Color("5aa0ff"),
	"zone_safe": Color("60c070"), "zone_pvp": Color("d050d0"), "zone": Color("a0a0a0"), "light": Color("ffd070"),
}

var iso: IsoProjection
var ground: GroundLayer
var water: WaterLayer
var world: Node2D
var overlay: Overlay
var props: Array[EnvProp] = []
var model: WorldBuilderModel
var nav_blocked: Dictionary = {}     ## cells blocked by objects/NPCs (not authored collision)
var layer_visible := {"ground": true, "water": true, "grid": true, "collision": true, "markers": true, "lights": true}
var hidden_object_layers: Dictionary = {}
var hover := Vector2i(-1, -1)
var brush := 1
var drag_rect := Rect2i()            ## rect tools preview (size 0 = none)
var selection: Array = []            ## ["object", i] or [kind, i]


func _ready() -> void:
	iso = GameData.iso
	water = WaterLayer.new()
	add_child(water)
	ground = GroundLayer.new()
	add_child(ground)
	world = Node2D.new()
	world.y_sort_enabled = true
	add_child(world)
	overlay = Overlay.new()
	overlay.canvas = self
	overlay.z_index = 50
	add_child(overlay)


func rebuild() -> void:
	for p in props:
		p.queue_free()
	props.clear()
	var d := model.doc
	var sz := model.size()
	var gl: Dictionary = d.get("ground_layer", {})
	ground.visible = layer_visible.ground and not gl.is_empty() and ground.setup(gl, sz.x, sz.y)
	var wd: Variant = d.get("water_layer", null)
	water.visible = layer_visible.water and wd is Dictionary and water.setup(wd as Dictionary)
	for o: Dictionary in d.get("objects", []):
		if hidden_object_layers.has(WorldBuilderModel.object_layer(o)):
			continue
		var ep := EnvProp.new()
		if not ep.setup(o):
			continue
		ep.set_process(false)   # no player: static editor sort / no fading
		if ep.sort_mode == "ground":
			add_child(ep)
		else:
			world.add_child(ep)
		props.append(ep)
	var m := MapDef.from_dict(d)
	nav_blocked.clear()
	for y in sz.y:
		for x in sz.x:
			var c := Vector2i(x, y)
			if m.nav.is_blocked_cell(c) and not model.is_cell_blocked(c):
				nav_blocked[c] = true
	overlay.queue_redraw()


## Ground only (fast path while painting tiles).
func refresh_ground() -> void:
	var gl: Dictionary = model.doc.get("ground_layer", {})
	if not gl.is_empty():
		ground.setup(gl, model.size().x, model.size().y)
	overlay.queue_redraw()


func cell_at_screen(local: Vector2) -> Vector2i:
	return Vector2i(iso.screen_to_world(local).floor())


func world_at_screen(local: Vector2) -> Vector2:
	return iso.screen_to_world(local)


class Overlay:
	extends Node2D
	var canvas: WorldBuilderCanvas

	func _diamond(r: Rect2) -> PackedVector2Array:
		var i := canvas.iso
		return PackedVector2Array([i.world_to_screen(r.position), i.world_to_screen(Vector2(r.end.x, r.position.y)),
			i.world_to_screen(r.end), i.world_to_screen(Vector2(r.position.x, r.end.y))])

	func _outline(r: Rect2, c: Color, w: float = 2.0) -> void:
		var p := _diamond(r)
		p.append(p[0])
		draw_polyline(p, c, w)

	func _draw() -> void:
		var m := canvas.model
		if m == null or m.doc.is_empty():
			return
		var sz := m.size()
		var font := ThemeDB.fallback_font
		if canvas.layer_visible.grid:
			for x in sz.x + 1:
				draw_line(canvas.iso.world_to_screen(Vector2(x, 0)), canvas.iso.world_to_screen(Vector2(x, sz.y)), WorldBuilderCanvas.C_GRID, 1.0)
			for y in sz.y + 1:
				draw_line(canvas.iso.world_to_screen(Vector2(0, y)), canvas.iso.world_to_screen(Vector2(sz.x, y)), WorldBuilderCanvas.C_GRID, 1.0)
		_outline(Rect2(Vector2.ZERO, Vector2(sz)), Color(1, 1, 1, 0.5), 2.0)
		if canvas.layer_visible.collision:
			for y in sz.y:
				for x in sz.x:
					var c := Vector2i(x, y)
					if m.is_cell_blocked(c):
						draw_colored_polygon(_diamond(Rect2(Vector2(c), Vector2.ONE)), WorldBuilderCanvas.C_BLOCK)
					elif canvas.nav_blocked.has(c):
						draw_colored_polygon(_diamond(Rect2(Vector2(c), Vector2.ONE)), WorldBuilderCanvas.C_AUTO_BLOCK)
		if canvas.layer_visible.markers:
			for kind in ["zone", "spawn", "portal", "npc"]:
				var arr := m.markers(kind)
				for i in arr.size():
					var mk: Dictionary = arr[i]
					var col: Color = WorldBuilderCanvas.MARKER_COLORS.get(kind, Color.WHITE)
					if kind == "zone":
						col = WorldBuilderCanvas.MARKER_COLORS.zone_pvp if bool(mk.get("pvp", false)) else (WorldBuilderCanvas.MARKER_COLORS.zone_safe if bool(mk.get("safe", false)) else WorldBuilderCanvas.MARKER_COLORS.zone)
					var r := WorldBuilderModel.marker_rect(kind, mk)
					if kind == "spawn":
						_outline(MapDef._rect(mk.get("territory", [0, 0, 0, 0])), Color(col, 0.35), 1.0)
					if kind == "npc":
						draw_colored_polygon(_diamond(r), Color(col, 0.55))
					_outline(r, col, 2.0 if kind != "zone" else 3.0)
					draw_string(font, canvas.iso.world_to_screen(r.position) + Vector2(-40, -6), WorldBuilderModel.marker_label(kind, mk), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
			var sp: Dictionary = m.doc.get("spawns", {})
			for k in sp:
				var p := canvas.iso.world_to_screen(MapDef._v2(sp[k]))
				draw_circle(p, 7.0, Color("ffffff"))
				draw_string(font, p + Vector2(9, 4), "spawn:" + str(k), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
		if canvas.layer_visible.lights:
			for l: Dictionary in m.markers("light"):
				var p := canvas.iso.world_to_screen(MapDef._v2(l.get("pos", [0, 0])))
				draw_circle(p, 18.0 * float(l.get("scale", 1.0)), Color(1.0, 0.8, 0.4, 0.25))
				draw_arc(p, 18.0 * float(l.get("scale", 1.0)), 0, TAU, 24, WorldBuilderCanvas.MARKER_COLORS.light, 2.0)
				draw_string(font, p + Vector2(-30, -22), str(l.get("type", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, WorldBuilderCanvas.MARKER_COLORS.light)
		var sel := canvas.selection
		if sel.size() == 2:
			if sel[0] == "object":
				var o := m._obj(int(sel[1]))
				if not o.is_empty():
					_outline(MapDef._rect(o.footprint), WorldBuilderCanvas.C_SEL, 3.0)
			else:
				var arr2 := m.markers(str(sel[0]))
				if int(sel[1]) < arr2.size():
					_outline(WorldBuilderModel.marker_rect(str(sel[0]), arr2[int(sel[1])]), WorldBuilderCanvas.C_SEL, 3.0)
		if canvas.drag_rect.size != Vector2i.ZERO:
			_outline(Rect2(canvas.drag_rect), WorldBuilderCanvas.C_HOVER, 3.0)
		elif canvas.hover.x >= 0:
			var b := canvas.brush
			var o2 := canvas.hover - Vector2i((b - 1) >> 1, (b - 1) >> 1)
			_outline(Rect2(Vector2(o2), Vector2(b, b)), WorldBuilderCanvas.C_HOVER, 2.0)
