class_name FrameLoader
extends RefCounted
## Loads frame textures. res:// paths go through Godot's importer (mipmapped,
## works in exports); other paths (files picked in the Preview Studio) are
## decoded at runtime with mipmaps generated so down-scaled sprites stay smooth.

static var _cache: Dictionary = {}
static var _alpha_info: Dictionary = {}


const TRIM_REGISTRY := "res://data/animation/frame_trim.json"
static var _trim: Dictionary = {}
static var _trim_loaded := false


## Trimmed runtime copy of a frame (tools/assets/trim_runtime_frames.py), or {}.
static func trim_entry(path: String) -> Dictionary:
	if not _trim_loaded:
		_trim_loaded = true
		_trim = JsonUtil.read_dict(TRIM_REGISTRY, []).get("frames", {})
	return _trim.get(path, {})


## The trimmed image rebuilt to its full runtime canvas: an AtlasTexture whose
## margin restores the transparent border, so size/pivot/scale are unchanged.
static func _load_trimmed(e: Dictionary) -> Texture2D:
	var t := load(str(e.get("file", ""))) as Texture2D
	if t == null:
		return null
	var canvas: Array = e.get("canvas", [t.get_width(), t.get_height()])
	var off: Array = e.get("offset", [0, 0])
	var at := AtlasTexture.new()
	at.atlas = t
	at.region = Rect2(0, 0, t.get_width(), t.get_height())
	at.margin = Rect2(float(off[0]), float(off[1]), float(canvas[0]) - t.get_width(), float(canvas[1]) - t.get_height())
	at.filter_clip = true
	return at


static func load_texture(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path]
	var tex: Texture2D = null
	var te := trim_entry(path)
	if not te.is_empty():
		tex = _load_trimmed(te)
		if tex != null:
			_cache[path] = tex
			return tex
	if path.begins_with("res://") and ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null:
		var img := Image.load_from_file(JsonUtil.to_fs_path(path))
		if img != null and not img.is_empty():
			_alpha_info[path] = img.detect_alpha()
			if img.get_format() != Image.FORMAT_RGBA8:
				img.convert(Image.FORMAT_RGBA8)
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	if tex != null:
		_cache[path] = tex
	return tex


## Image.ALPHA_NONE / ALPHA_BIT (1-bit, jagged) / ALPHA_BLEND (smooth). -1 if unreadable.
static func alpha_mode(path: String) -> int:
	if _alpha_info.has(path):
		return _alpha_info[path]
	var img: Image = null
	var tex := load_texture(path)
	if tex != null:
		img = tex.get_image()
	if img == null or img.is_empty():
		return -1
	if img.is_compressed():
		img.decompress()
	_alpha_info[path] = img.detect_alpha()
	return _alpha_info[path]


## Slices a sprite sheet into equally sized frames, left-to-right, top-to-bottom.
static func slice_sheet(path: String, columns: int, rows: int, count: int = -1) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	var sheet := load_texture(path)
	if sheet == null or columns <= 0 or rows <= 0:
		return out
	# Cells are whole pixels; a sheet whose size is not a multiple is reported by validation.
	@warning_ignore("integer_division")
	var fw: int = sheet.get_width() / columns
	@warning_ignore("integer_division")
	var fh: int = sheet.get_height() / rows
	var total: int = columns * rows if count < 0 else mini(count, columns * rows)
	for i in total:
		var at := AtlasTexture.new()
		at.atlas = sheet
		at.region = Rect2((i % columns) * fw, floori(float(i) / columns) * fh, fw, fh)
		out.append(at)
	return out


static func clear_cache() -> void:
	_cache.clear()
	_alpha_info.clear()
