class_name EnvEffects
extends Node2D
## G04 environment effects for a map (06 prompt section 14), built from the map
## data ("objects[].effects", "objects[].wind", "effect_types", "ambient") and
## the player's quality setting. Rendering only: no gameplay, no collision.
##
## Layers (bottom to top):
##   world canvas      contact shadows (z -7), ground fog (z -6), smoke and
##                     falling leaves (children of their EnvProp, depth-sorted
##                     with it), wind sway (shader on the prop sprite)
##   CanvasLayer 1     lighting tint (multiply) for the dusk / night presets
##   CanvasLayer 2     additive lights: lanterns, windows, forge, embers, dust
##                     (follows the camera; drawn over the tint so lights glow)
## Every texture here is a soft engine gradient, except the falling leaves,
## which are cut from the owner's tree sprites (tools/asset_importer).

const FOG_SHADER := "res://client/world/fog.gdshader"
const WIND_SHADER := "res://client/world/wind_sway.gdshader"

var quality := "high"
var preset_id := "day"
var light_scale := 0.0
var tint := Color.WHITE

var _iso: IsoProjection
var _types: Dictionary = {}
var _ambient: Dictionary = {}
var _tint_layer: CanvasLayer
var _tint_rect: ColorRect
var _light_layer: CanvasLayer
## Size of a World Builder standalone light relative to the type radius (prop lights use the sprite scale; ~2 is a typical village prop scale).
const STANDALONE_LIGHT_SCALE := 2.0
var _lights: Array[Dictionary] = []      ## {node, base, night, flicker, speed, phase, color}
var _owned: Array[Node] = []             ## nodes added under props (removed on rebuild)
var _fog: Polygon2D
var _dust: CPUParticles2D
var _camera: Camera2D
var _t := 0.0

static var _glow_tex: Texture2D
static var _soft_tex: Texture2D
static var _dot_tex: Texture2D


func _ready() -> void:
	_tint_layer = CanvasLayer.new()
	_tint_layer.layer = 1
	_tint_layer.name = "LightingTint"
	add_child(_tint_layer)
	_tint_rect = ColorRect.new()
	_tint_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tint_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mul := CanvasItemMaterial.new()
	mul.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	_tint_rect.material = mul
	_tint_layer.add_child(_tint_rect)
	_light_layer = CanvasLayer.new()
	_light_layer.layer = 2
	_light_layer.follow_viewport_enabled = true
	_light_layer.name = "Lights"
	add_child(_light_layer)


## Rebuilds every effect for the map. props: the map's EnvProp nodes.
func setup(map: MapDef, props: Array[EnvProp], camera: Camera2D) -> void:
	clear()
	var map_raw: Dictionary = map.raw
	_iso = GameData.iso
	_camera = camera
	quality = UserSettings.effects_quality
	_types = map_raw.get("effect_types", {})
	_ambient = map_raw.get("ambient", {})
	preset_id = UserSettings.lighting_for_map(str(map_raw.get("lighting", "")))
	var preset: Dictionary = UserSettings.lighting_presets().get(preset_id, {})
	tint = Color(str(preset.get("tint", "#ffffff")))
	light_scale = clampf(float(preset.get("light_scale", 0.0)), 0.0, 1.0)
	_tint_rect.color = tint
	_tint_layer.visible = tint != Color.WHITE
	if _ambient.is_empty() and _types.is_empty():
		return
	var wind: Dictionary = _ambient.get("wind", {})
	var shadow: Dictionary = _ambient.get("contact_shadow", {})
	var shadow_on := not shadow.is_empty() and UserSettings.quality_allows(str(shadow.get("min_quality", "low")))
	var shadow_kinds: Array = shadow.get("kinds", [])
	for p in props:
		var rec := p.rec
		if rec.has("wind") and not wind.is_empty() and UserSettings.quality_allows(str(wind.get("min_quality", "low"))):
			_add_wind(p, float(rec.wind), float(wind.get("speed", 1.0)))
		if shadow_on and str(rec.get("kind", "")) in shadow_kinds and str(rec.get("sort", "")) != "ground":
			_add_shadow(p, float(shadow.get("alpha", 0.2)))
		for e: Dictionary in rec.get("effects", []):
			var td: Dictionary = _types.get(str(e.get("type", "")), {})
			if td.is_empty() or not UserSettings.quality_allows(str(td.get("min_quality", "low"))):
				continue
			match str(td.get("layer", "")):
				"light":
					_add_light(p, e, td)
				"particles":
					if str(e.type) == "chimney_smoke":
						_add_smoke(p, e, td)
					elif str(e.type) == "leaf_fall":
						_add_leaves(p, e, td)
	# Standalone lights placed in the World Builder (map "lights": {id, type, pos, scale}).
	for l: Dictionary in map_raw.get("lights", []):
		var ltd: Dictionary = _types.get(str(l.get("type", "")), {})
		if str(ltd.get("layer", "")) != "light" or not UserSettings.quality_allows(str(ltd.get("min_quality", "low"))):
			continue
		var at := _iso.world_to_screen(MapDef._v2(l.get("pos", [0, 0])))
		var lr := float(ltd.get("radius", 16)) * float(l.get("scale", 1.0)) * STANDALONE_LIGHT_SCALE
		_add_light_at(at, lr, ltd, float(hash(str(l.get("id", ""))) % 1000) * 0.0137 + at.x * 0.01, 10.0 * STANDALONE_LIGHT_SCALE)
	var fog: Dictionary = _ambient.get("fog", {})
	if not fog.is_empty() and UserSettings.quality_allows(str(fog.get("min_quality", "low"))):
		_add_fog(float(map.width), float(map.height), fog)
	var dust: Dictionary = _ambient.get("dust", {})
	if not dust.is_empty() and UserSettings.quality_allows(str(dust.get("min_quality", "high"))):
		_add_dust(dust)


func clear() -> void:
	for n in _owned:
		if is_instance_valid(n):
			n.queue_free()
	_owned.clear()
	for c in _light_layer.get_children():
		c.queue_free()
	_lights.clear()
	if _fog:
		_fog.queue_free()
		_fog = null
	_dust = null


## Counts for tests / the debug overlay.
func stats() -> Dictionary:
	var out := {"lights": _lights.size(), "smoke": 0, "leaves": 0, "embers": 0, "wind": 0, "shadows": 0,
		"fog": _fog != null, "dust": _dust != null, "tint": _tint_layer.visible, "preset": preset_id, "quality": quality}
	for n in _owned:
		if not is_instance_valid(n):
			continue
		var k := str(n.get_meta("fx", ""))
		if out.has(k):
			out[k] = int(out[k]) + 1
	for c in _light_layer.get_children():
		if str(c.get_meta("fx", "")) == "embers":
			out.embers = int(out.embers) + 1
	return out


func _process(delta: float) -> void:
	_t += delta
	for l in _lights:
		var n: Sprite2D = l.node
		var f := float(l.flicker)
		var w := sin(_t * float(l.speed) + float(l.phase)) * 0.6 + sin(_t * float(l.speed) * 2.37 + float(l.phase) * 1.9) * 0.4
		var e := lerpf(float(l.base), float(l.night), light_scale) * (1.0 + f * w)
		n.modulate = Color(l.color, clampf(e, 0.0, 1.5))
	if _dust and _camera:
		_dust.global_position = _camera.get_screen_center_position()


# ---------------------------------------------------------------- builders

func _add_light(p: EnvProp, e: Dictionary, td: Dictionary) -> void:
	var at := p.sprite_px_to_map(MapDef._v2(e.px))
	var r := float(td.get("radius", 16)) * float(e.get("scale", 1.0)) * p.sprite_scale()
	_add_light_at(at, r, td, float(hash(str(p.rec.get("id", ""))) % 1000) * 0.0137 + at.x * 0.01, 10.0 * p.sprite_scale())


func _add_light_at(at: Vector2, r: float, td: Dictionary, phase: float, ember_radius: float) -> void:
	var s := Sprite2D.new()
	s.texture = glow_texture()
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	s.material = mat
	s.position = at
	s.scale = Vector2.ONE * (r * 2.0 / float(s.texture.get_width()))
	s.set_meta("fx", "light")
	_light_layer.add_child(s)
	_lights.append({"node": s, "base": float(td.get("energy", 0.5)), "night": float(td.get("night_energy", td.get("energy", 0.5))),
		"flicker": float(td.get("flicker", 0.0)), "speed": float(td.get("flicker_speed", 3.0)),
		"phase": phase, "color": Color(str(td.get("color", "#ffb45a")))})
	var em: Dictionary = td.get("embers", {})
	if not em.is_empty() and UserSettings.quality_allows(str(em.get("min_quality", "high"))):
		var c := CPUParticles2D.new()
		c.texture = dot_texture()
		c.material = mat
		c.position = s.position
		c.amount = int(em.get("amount", 8))
		c.lifetime = float(em.get("lifetime", 1.2))
		c.preprocess = c.lifetime
		c.local_coords = false
		c.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		c.emission_sphere_radius = ember_radius
		c.direction = Vector2(0, -1)
		c.spread = float(em.get("spread", 30))
		var sp: Array = em.get("speed", [20, 40])
		c.initial_velocity_min = float(sp[0])
		c.initial_velocity_max = float(sp[1])
		c.gravity = Vector2(4, -6)
		var sz: Array = em.get("size", [1.5, 3.0])
		c.scale_amount_min = float(sz[0]) / 8.0
		c.scale_amount_max = float(sz[1]) / 8.0
		c.color = Color(str(em.get("color", "#ffb04a")))
		c.color_ramp = _fade_ramp(1.0, 0.1, 0.6)
		c.set_meta("fx", "embers")
		_light_layer.add_child(c)


func _add_smoke(p: EnvProp, e: Dictionary, td: Dictionary) -> void:
	var c := CPUParticles2D.new()
	c.texture = soft_texture()
	c.position = p.sprite_px_to_map(MapDef._v2(e.px)) - p.position
	var amt: Dictionary = td.get("amount", {})
	c.amount = maxi(1, int(amt.get(quality, amt.get("high", 6))))
	c.lifetime = float(td.get("lifetime", 4.0))
	c.preprocess = c.lifetime
	c.local_coords = false
	c.direction = Vector2(0.15, -1)
	c.spread = float(td.get("spread", 12))
	var sp: Array = td.get("speed", [14, 22])
	c.initial_velocity_min = float(sp[0])
	c.initial_velocity_max = float(sp[1])
	c.gravity = Vector2(5, -2)
	c.damping_min = 2.0
	c.damping_max = 4.0
	var sz: Array = td.get("size", [10, 30])
	var tw := float(c.texture.get_width())
	c.scale_amount_min = float(sz[0]) / tw
	c.scale_amount_max = float(sz[0]) / tw * 1.3
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, float(sz[1]) / float(sz[0])))
	curve.max_value = maxf(1.0, float(sz[1]) / float(sz[0]))
	c.scale_amount_curve = curve
	c.color = Color(str(td.get("color", "#c9c3bb")))
	c.color_ramp = _fade_ramp(float(td.get("alpha", 0.3)), 0.15, 0.55)
	c.angle_min = -180
	c.angle_max = 180
	c.angular_velocity_min = -12
	c.angular_velocity_max = 12
	c.set_meta("fx", "smoke")
	p.add_child(c)
	_owned.append(c)


func _add_leaves(p: EnvProp, e: Dictionary, td: Dictionary) -> void:
	var amt: Dictionary = td.get("amount", {})
	var n := int(amt.get(quality, 0))
	if n <= 0:
		return
	var tex := load(str(e.get("texture", ""))) as Texture2D
	if tex == null:
		return
	var frames := maxi(1, int(e.get("frames", 1)))
	var rect: Array = e.rect
	var a := p.sprite_px_to_map(Vector2(float(rect[0]), float(rect[1])))
	var b := p.sprite_px_to_map(Vector2(float(rect[0]) + float(rect[2]), float(rect[1]) + float(rect[3])))
	var area := Rect2(a, b - a).abs()
	var c := CPUParticles2D.new()
	c.texture = tex
	var mat := CanvasItemMaterial.new()
	mat.particles_animation = true
	mat.particles_anim_h_frames = frames
	mat.particles_anim_v_frames = 1
	mat.particles_anim_loop = false
	c.material = mat
	c.anim_offset_min = 0.0
	c.anim_offset_max = 1.0
	c.anim_speed_min = 0.0
	c.anim_speed_max = 0.0
	c.position = area.get_center() - p.position
	c.amount = n
	c.lifetime = float(td.get("lifetime", 5.0))
	c.preprocess = c.lifetime
	c.randomness = 1.0
	c.local_coords = false
	c.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	c.emission_rect_extents = area.size * 0.5
	c.direction = Vector2(1, 0)
	c.spread = 180
	var sway := float(td.get("sway", 12))
	c.initial_velocity_min = sway * 0.3
	c.initial_velocity_max = sway
	var fs: Array = td.get("fall_speed", [16, 26])
	c.gravity = Vector2(3, (float(fs[0]) + float(fs[1])) * 0.5 / maxf(0.1, c.lifetime) * 2.0)
	c.damping_min = 6.0
	c.damping_max = 12.0
	c.angle_min = -180
	c.angle_max = 180
	var spin := float(td.get("spin", 120))
	c.angular_velocity_min = -spin
	c.angular_velocity_max = spin
	c.scale_amount_min = p.sprite_scale() * 0.8
	c.scale_amount_max = p.sprite_scale() * 1.05
	c.color_ramp = _fade_ramp(1.0, 0.08, 0.8)
	c.set_meta("fx", "leaves")
	p.add_child(c)
	_owned.append(c)


func _add_wind(p: EnvProp, amp: float, speed: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load(WIND_SHADER)
	var sc := maxf(0.01, p.sprite_scale())
	mat.set_shader_parameter("amp", amp / sc)
	mat.set_shader_parameter("speed", speed)
	mat.set_shader_parameter("phase", fposmod(p.base_screen.x * 0.013 + p.base_screen.y * 0.007, TAU))
	mat.set_shader_parameter("top_y", minf(-1.0, p.sprite.offset.y))
	p.sprite.material = mat
	p.set_meta("wind_material", true)
	var marker := Node.new()
	marker.set_meta("fx", "wind")
	marker.tree_exiting.connect(func() -> void:
		if is_instance_valid(p) and is_instance_valid(p.sprite):
			p.sprite.material = null)
	p.add_child(marker)
	_owned.append(marker)


func _add_shadow(p: EnvProp, alpha: float) -> void:
	var s := Sprite2D.new()
	s.texture = soft_texture()
	var fp := p.footprint
	var centre := _iso.world_to_screen(fp.get_center()) if p.rec.has("footprint") and str(p.rec.get("sort", "")) == "footprint" else p.base_screen
	var size_tiles := maxf(fp.size.x, fp.size.y) if str(p.rec.get("sort", "")) == "footprint" else 1.0
	var w := float(_iso.tile_w) * size_tiles * 0.62
	s.scale = Vector2(w, w * 0.5) / float(s.texture.get_width()) * 1.6
	s.modulate = Color(0.06, 0.05, 0.04, alpha)
	s.position = centre
	s.z_index = -7
	s.set_meta("fx", "shadows")
	add_child(s)
	_owned.append(s)


func _add_fog(w: float, h: float, fog: Dictionary) -> void:
	_fog = Polygon2D.new()
	_fog.name = "GroundFog"
	var m := 6.0   # extend past the map edge so the edge mist fades out softly
	_fog.polygon = PackedVector2Array([_iso.world_to_screen(Vector2(-m, -m)), _iso.world_to_screen(Vector2(w + m, -m)),
		_iso.world_to_screen(Vector2(w + m, h + m)), _iso.world_to_screen(Vector2(-m, h + m))])
	var mat := ShaderMaterial.new()
	mat.shader = load(FOG_SHADER)
	mat.set_shader_parameter("fog_color", Color(str(fog.get("color", "#c8cfc4"))))
	mat.set_shader_parameter("alpha", float(fog.get("alpha", 0.07)))
	mat.set_shader_parameter("edge_alpha", float(fog.get("edge_alpha", 0.16)))
	mat.set_shader_parameter("noise_scale", float(fog.get("scale", 0.0016)))
	var sp: Array = fog.get("speed", [0.01, 0.004])
	mat.set_shader_parameter("drift", Vector2(float(sp[0]), float(sp[1])))
	mat.set_shader_parameter("map_size", Vector2(w, h))
	mat.set_shader_parameter("half_tile", Vector2(_iso.tile_w * 0.5, _iso.tile_h * 0.5))
	_fog.material = mat
	_fog.z_index = -6
	add_child(_fog)


func _add_dust(dust: Dictionary) -> void:
	var amt: Dictionary = dust.get("amount", {})
	var n := int(amt.get(quality, 0))
	if n <= 0:
		return
	_dust = CPUParticles2D.new()
	_dust.texture = dot_texture()
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_dust.material = mat
	_dust.amount = n
	_dust.lifetime = float(dust.get("lifetime", 7.0))
	_dust.preprocess = _dust.lifetime
	_dust.local_coords = false
	_dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_dust.emission_rect_extents = Vector2(900, 520)
	_dust.direction = Vector2(1, -0.3)
	_dust.spread = 180
	var sp: Array = dust.get("speed", [3, 9])
	_dust.initial_velocity_min = float(sp[0])
	_dust.initial_velocity_max = float(sp[1])
	_dust.gravity = Vector2(1.5, -0.8)
	var sz: Array = dust.get("size", [1.2, 2.4])
	_dust.scale_amount_min = float(sz[0]) / 8.0
	_dust.scale_amount_max = float(sz[1]) / 8.0
	_dust.color = Color(str(dust.get("color", "#ffe9b8")))
	_dust.color_ramp = _fade_ramp(float(dust.get("alpha", 0.35)), 0.3, 0.7)
	_dust.set_meta("fx", "dust")
	if _camera:
		_dust.global_position = _camera.get_screen_center_position()
	_light_layer.add_child(_dust)


# ---------------------------------------------------------------- textures

static func _fade_ramp(peak: float, fade_in: float, fade_out_from: float) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(fade_in, Color(1, 1, 1, peak))
	g.add_point(fade_out_from, Color(1, 1, 1, peak))
	return g


static func _radial(size: int, stops: Array) -> Texture2D:
	var g := Gradient.new()
	g.set_offset(0, 0.0)
	g.set_color(0, stops[0])
	g.set_offset(1, 1.0)
	g.set_color(1, stops[stops.size() - 1])
	for i in range(1, stops.size() - 1):
		g.add_point(float(i) / float(stops.size() - 1), stops[i])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = size
	t.height = size
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


## Soft warm light falloff (additive).
static func glow_texture() -> Texture2D:
	if _glow_tex == null:
		_glow_tex = _radial(128, [Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.38), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0)])
	return _glow_tex


## Soft round puff (smoke, contact shadow).
static func soft_texture() -> Texture2D:
	if _soft_tex == null:
		_soft_tex = _radial(64, [Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	return _soft_tex


## Small bright point (embers, dust motes).
static func dot_texture() -> Texture2D:
	if _dot_tex == null:
		_dot_tex = _radial(16, [Color(1, 1, 1, 1), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	return _dot_tex
