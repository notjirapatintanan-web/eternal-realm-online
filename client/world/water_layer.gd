class_name WaterLayer
extends MeshInstance2D
## Continuous river surface under the ground tiles (z -11). One mesh of iso
## diamonds (one per water cell) textured in SCREEN space with the tileable
## greenwood_water_surface.png, so neighbouring cells never show seams. Vertex
## colour darkens mid-river (depth) and the shader scrolls the texture slowly
## along the river. Rendering only: water is blocked in the map's nav grid.

const SHADER := """
shader_type canvas_item;
uniform sampler2D water_tex : repeat_enable, filter_linear_mipmap;
uniform vec2 tex_size = vec2(256.0, 256.0);
uniform vec2 flow = vec2(0.035, 0.012);
varying vec2 screen_px;
void vertex() {
	screen_px = VERTEX;
}
void fragment() {
	vec2 uv = screen_px / tex_size;
	vec4 a = texture(water_tex, uv + flow * TIME);
	vec4 b = texture(water_tex, uv * 0.73 + vec2(0.31, 0.17) - flow * 0.6 * TIME);
	COLOR = vec4(mix(a.rgb, b.rgb, 0.35) * COLOR.rgb, 1.0);
}
"""

var cell_count := 0


func setup(layer: Dictionary) -> bool:
	var tex := load(str(layer.get("texture", ""))) as Texture2D
	if tex == null:
		push_error("WaterLayer: texture missing %s" % layer.get("texture", ""))
		return false
	var iso := GameData.iso
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var cells: Array = layer.get("cells", [])
	for c in cells:
		var x := float(c[0])
		var y := float(c[1])
		var depth := float(c[2]) if (c as Array).size() > 2 else 1.0
		var shade := lerpf(1.0, 0.72, depth)
		var col := Color(shade, shade, shade * 1.02, 1.0)
		var p0 := iso.world_to_screen(Vector2(x, y))
		var p1 := iso.world_to_screen(Vector2(x + 1, y))
		var p2 := iso.world_to_screen(Vector2(x + 1, y + 1))
		var p3 := iso.world_to_screen(Vector2(x, y + 1))
		verts.append_array(PackedVector2Array([p0, p1, p2, p0, p2, p3]))
		for i in 6:
			cols.append(col)
	cell_count = cells.size()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = m
	var sh := Shader.new()
	sh.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("water_tex", tex)
	var ts: Array = layer.get("texture_size", [256, 256])
	mat.set_shader_parameter("tex_size", Vector2(float(ts[0]), float(ts[1])))
	var fl: Array = layer.get("flow", [0.035, 0.012])
	mat.set_shader_parameter("flow", Vector2(float(fl[0]), float(fl[1])))
	material = mat
	z_index = -11
	return true
