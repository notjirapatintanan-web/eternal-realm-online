class_name CharacterRenderer
extends Node2D
## Draws one character from a CharacterManifest. Knows nothing about movement,
## combat or networking: callers say play(state, facing) and set_speed_scale().
##
## Node origin == ground pivot (centre between the feet). Every animation's
## pivot is applied as a sprite offset, so switching idle <-> walk does not
## move the character on the ground.
##
## Missing assets: the renderer never mirrors or rotates frames to fake a
## facing (the outfit is asymmetric). It shows the closest real asset, marks
## the result as missing, and emits asset_missing() so tools/HUD can say so.

signal animation_event(event_type: String, data: Dictionary, frame: int)
signal animation_finished(state: String)
signal asset_missing(requested_key: String, shown_key: String, reason: String)
signal frame_changed(frame: int)

const PREFERRED_FALLBACK_DIRECTION := "SE"

var manifest: CharacterManifest
var states_def: Dictionary = {}

var sprite: AnimatedSprite2D
var onion: Sprite2D
var shadow: Sprite2D
var overlay: Node2D

var character_scale: float = 0.36: set = set_character_scale
var show_shadow := true: set = set_show_shadow
var show_pivot := false:
	set(v):
		show_pivot = v
		_set_overlay_flag(v, "pivot")
var show_hitbox := false:
	set(v):
		show_hitbox = v
		_set_overlay_flag(v, "hitbox")
var show_collision := false:
	set(v):
		show_collision = v
		_set_overlay_flag(v, "collision")
var show_bounds := false:
	set(v):
		show_bounds = v
		_set_overlay_flag(v, "bounds")
var show_onion := false

var fps_override: float = 0.0          ## > 0 replaces the manifest fps
var speed_scale: float = 1.0           ## movement-driven playback multiplier

var requested_state := "idle"
var requested_dir := "SE"
var shown_anim := ""
var shown_dir := ""
var is_missing := false
var missing_reason := ""
var is_placeholder := false   ## a PLACEHOLDER still stands in for the requested direction
var _overlay_flags := {}
## Manifest pixels per texture pixel. 1.0 for full-size frames; 2.0 when the
## importer capped a 512 px master at 256 px (process/size_limit) to save
## download size and GPU memory. Pivots/offsets stay in manifest pixels.
var tex_ratio := 1.0


func _init() -> void:
	shadow = Sprite2D.new()
	shadow.name = "Shadow"
	shadow.texture = _make_shadow_texture()
	add_child(shadow)
	onion = Sprite2D.new()
	onion.name = "OnionSkin"
	onion.centered = false
	onion.modulate = Color(0.55, 0.8, 1.0, 0.35)
	onion.visible = false
	add_child(onion)
	sprite = AnimatedSprite2D.new()
	sprite.name = "Body"
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	onion.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(sprite)
	overlay = _DebugOverlay.new()
	overlay.name = "DebugOverlay"
	overlay.renderer = self
	add_child(overlay)
	sprite.frame_changed.connect(_on_frame_changed)
	sprite.animation_finished.connect(_on_sprite_finished)


func setup(p_manifest: CharacterManifest, p_states_def: Dictionary = {}) -> void:
	manifest = p_manifest
	states_def = p_states_def
	sprite.sprite_frames = build_sprite_frames(manifest)
	character_scale = manifest.default_scale()
	shown_anim = ""
	_apply_scale()
	play(requested_state, requested_dir, true)


## One SpriteFrames animation per "<anim>_<DIR>" that has real frames.
static func build_sprite_frames(m: CharacterManifest) -> SpriteFrames:
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	for anim in m.animations():
		for d in m.directions_for(anim):
			var key := anim_key(anim, d)
			sf.add_animation(key)
			sf.set_animation_loop(key, m.loops(anim))
			sf.set_animation_speed(key, m.fps(anim))
			var dd := m.direction_data(anim, d)
			var textures: Array[Texture2D] = []
			if dd.has("frames") and not (dd["frames"] as Array).is_empty() and not dd.get("use_sheet", false):
				for p in m.frame_paths(anim, d):
					var t := FrameLoader.load_texture(p)
					if t == null:
						push_warning("CharacterRenderer: cannot load frame %s" % p)
						continue
					textures.append(t)
			elif dd.has("sheet"):
				var sh: Dictionary = dd["sheet"]
				textures = FrameLoader.slice_sheet(m.resolve_path(str(sh.path)), int(sh.columns), int(sh.rows), int(sh.get("count", -1)))
			for t in textures:
				sf.add_frame(key, t)
	return sf


static func anim_key(anim: String, dir: String) -> String:
	return "%s_%s" % [anim, dir]


## Resolves what can really be shown for (state, dir). Pure function of the manifest.
func resolve(state: String, dir: String) -> Dictionary:
	var res := {"anim": state, "dir": dir, "missing": false, "reason": "", "placeholder": false}
	if manifest == null:
		res.missing = true
		res.reason = "no manifest"
		return res
	var anim := state
	var guard := 0
	while not manifest.has_animation(anim) and guard < 8:
		var fb = states_def.get("states", {}).get(anim, {}).get("fallback", null)
		res.missing = true
		res.reason = "animation '%s' has no frames" % state
		if fb == null:
			break
		anim = str(fb)
		guard += 1
	if not manifest.has_animation(anim):
		var all := manifest.animations()
		if all.is_empty():
			res.reason = "manifest has no animations"
			return res
		anim = all[0]
	res.anim = anim
	if manifest.has_direction(anim, dir):
		res.dir = dir
	else:
		res.missing = true
		var why := "direction %s of '%s' not delivered" % [dir, anim]
		res.reason = why if res.reason == "" else res.reason + "; " + why
		var still := str(states_def.get("direction_still_animation", ""))
		var use_still := bool(states_def.get("states", {}).get(state, {}).get("use_direction_still", false))
		if use_still and still != "" and manifest.has_direction(still, dir):
			res.anim = still          # PLACEHOLDER still drawn for this facing (never mirrored)
			res.dir = dir
			res.placeholder = true
			return res
		var dirs := manifest.directions_for(anim)
		res.dir = PREFERRED_FALLBACK_DIRECTION if dirs.has(PREFERRED_FALLBACK_DIRECTION) else (dirs[0] if not dirs.is_empty() else dir)
	return res


func play(state: String, dir: String, force_restart: bool = false) -> void:
	requested_state = state
	requested_dir = dir
	if manifest == null:
		return
	var r := resolve(state, dir)
	var key := anim_key(r.anim, r.dir)
	var changed: bool = key != anim_key(shown_anim, shown_dir)
	is_missing = r.missing
	missing_reason = r.reason
	is_placeholder = r.placeholder
	if r.missing:
		asset_missing.emit(anim_key(state, dir), key, r.reason)
	if not sprite.sprite_frames or not sprite.sprite_frames.has_animation(key):
		return
	if changed or force_restart:
		# Turning inside the same looping animation (e.g. walk_N -> walk_NE) keeps
		# the frame and the progress inside it, so the gait never restarts.
		var keep: bool = not force_restart and r.anim == shown_anim and manifest.loops(r.anim) \
			and sprite.sprite_frames.get_frame_count(key) == frame_count() and frame_count() > 0
		var keep_frame := sprite.frame
		var keep_progress := sprite.frame_progress
		shown_anim = r.anim
		shown_dir = r.dir
		sprite.play(key)
		if keep:
			sprite.set_frame_and_progress(keep_frame, keep_progress)
		else:
			sprite.frame = 0
		tex_ratio = _texture_ratio(key)
		_apply_scale()
	_apply_speed()


func current_key() -> String:
	return anim_key(shown_anim, shown_dir)


func frame_count() -> int:
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(current_key()):
		return sprite.sprite_frames.get_frame_count(current_key())
	return 0


func set_paused(paused: bool) -> void:
	if paused:
		sprite.pause()
	else:
		sprite.play()


func is_paused() -> bool:
	return not sprite.is_playing()


func step_frame(delta_frames: int) -> void:
	var n := frame_count()
	if n == 0:
		return
	sprite.pause()
	sprite.frame = posmod(sprite.frame + delta_frames, n)
	sprite.frame_progress = 0.0


func set_fps_override(v: float) -> void:
	fps_override = v
	_apply_speed()


func set_speed_scale(v: float) -> void:
	speed_scale = v
	_apply_speed()


func effective_fps() -> float:
	if manifest == null:
		return 0.0
	var base := fps_override if fps_override > 0.0 else manifest.fps(shown_anim)
	return base * speed_scale


func _apply_speed() -> void:
	if manifest == null or shown_anim == "":
		return
	var base := manifest.fps(shown_anim)
	var target := fps_override if fps_override > 0.0 else base
	sprite.speed_scale = (target / base) * speed_scale if base > 0.0 else 1.0


func set_character_scale(v: float) -> void:
	character_scale = clampf(v, 0.02, 4.0)
	_apply_scale()


func _apply_scale() -> void:
	if sprite == null:
		return
	sprite.scale = Vector2.ONE * character_scale * _scale_correction() * tex_ratio
	onion.scale = sprite.scale
	if manifest:
		var sc := manifest.shadow_config()
		var tex_size := shadow.texture.get_size()
		shadow.scale = Vector2(float(sc.get("radius_x", 70)) * 2.0 / tex_size.x, float(sc.get("radius_y", 22)) * 2.0 / tex_size.y) * character_scale
		shadow.position = Vector2(0, float(sc.get("offset_y", 0)) * character_scale)
		shadow.modulate.a = float(sc.get("opacity", 0.45))
	_apply_offset()
	overlay.queue_redraw()


func _texture_ratio(key: String) -> float:
	if manifest == null or sprite.sprite_frames == null or sprite.sprite_frames.get_frame_count(key) == 0:
		return 1.0
	var t := sprite.sprite_frames.get_frame_texture(key, 0)
	var fs := manifest.frame_size_for(shown_anim, shown_dir)
	if t == null or t.get_width() <= 0 or fs.x <= 0:
		return 1.0
	return float(fs.x) / float(t.get_width())


func _scale_correction() -> float:
	if manifest == null or shown_anim == "":
		return 1.0
	return manifest.scale_correction(shown_anim, shown_dir)


func _apply_offset() -> void:
	if manifest == null or shown_anim == "":
		return
	var pv := manifest.pivot(shown_anim, shown_dir)
	var off := Vector2.ZERO
	var fo := manifest.frame_offsets(shown_anim, shown_dir)
	if sprite.frame < fo.size():
		off = Vector2(float(fo[sprite.frame][0]), float(fo[sprite.frame][1]))
	sprite.offset = (-pv + off) / tex_ratio
	onion.offset = sprite.offset
	overlay.queue_redraw()


func set_show_shadow(v: bool) -> void:
	show_shadow = v
	if shadow:
		shadow.visible = v


func _set_overlay_flag(v: bool, flag: String) -> void:
	_overlay_flags[flag] = v
	if overlay:
		overlay.queue_redraw()


func overlay_flag(flag: String) -> bool:
	return _overlay_flags.get(flag, false)


func _on_frame_changed() -> void:
	_apply_offset()
	var f := sprite.frame
	if show_onion and frame_count() > 1:
		var prev := posmod(f - 1, frame_count())
		onion.texture = sprite.sprite_frames.get_frame_texture(current_key(), prev)
		onion.visible = true
	else:
		onion.visible = false
	frame_changed.emit(f)
	if manifest:
		for ev in manifest.events(shown_anim):
			if int(ev.get("frame", -1)) == f:
				animation_event.emit(str(ev.get("type", "")), ev.get("data", {}), f)


func _on_sprite_finished() -> void:
	animation_finished.emit(requested_state)


## Visible bounds of the current frame in local (pivot) space, for tools.
func current_frame_rect() -> Rect2:
	var t := sprite.sprite_frames.get_frame_texture(current_key(), sprite.frame) if frame_count() > 0 else null
	if t == null:
		return Rect2()
	return Rect2(sprite.offset * sprite.scale.x, t.get_size() * sprite.scale.x)


static func _make_shadow_texture() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.015, 0.01, 1.0))
	g.set_color(1, Color(0.02, 0.015, 0.01, 0.0))
	g.add_point(0.55, Color(0.02, 0.015, 0.01, 0.75))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 128
	return gt


class _DebugOverlay extends Node2D:
	var renderer: CharacterRenderer

	func _draw() -> void:
		if renderer == null or renderer.manifest == null:
			return
		var s := renderer.character_scale
		if renderer.overlay_flag("bounds"):
			draw_rect(renderer.current_frame_rect(), Color(0.6, 0.6, 0.6, 0.8), false, 1.0)
		if renderer.overlay_flag("hitbox"):
			var h := renderer.manifest.hitbox()
			var r := Rect2(h.position * s, h.size * s)
			draw_rect(r, Color(0.85, 0.2, 0.2, 0.18), true)
			draw_rect(r, Color(0.95, 0.3, 0.3, 0.9), false, 1.5)
		if renderer.overlay_flag("collision"):
			var c := renderer.manifest.collision_radii() * s
			var pts := PackedVector2Array()
			for i in 33:
				var a := TAU * i / 32.0
				pts.append(Vector2(cos(a) * c.x, sin(a) * c.y))
			draw_polyline(pts, Color(0.3, 0.9, 0.5, 0.95), 1.5)
		if renderer.overlay_flag("pivot"):
			var k := 10.0
			draw_line(Vector2(-k, 0), Vector2(k, 0), Color(1, 0.85, 0.2), 2.0)
			draw_line(Vector2(0, -k), Vector2(0, k), Color(1, 0.85, 0.2), 2.0)
			draw_circle(Vector2.ZERO, 2.5, Color(1, 0.3, 0.1))
