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


## The delivered master frame as an Image (pixel audits, tests, Studio checks).
## Desktop/editor: read straight from the master PNG. Exports (masters are not
## shipped): the runtime copy rebuilt to its full canvas.
static func master_image(path: String) -> Image:
	var fs := ProjectSettings.globalize_path(path) if path.begins_with("res://") else path
	if not fs.is_empty() and not fs.begins_with("res://") and FileAccess.file_exists(fs):
		var raw := Image.load_from_file(fs)
		if raw != null and not raw.is_empty():
			if raw.get_format() != Image.FORMAT_RGBA8:
				raw.convert(Image.FORMAT_RGBA8)
			return raw
	var tex := load_texture(path)
	if tex == null:
		return null
	var te := trim_entry(path)
	if te.is_empty() or not (tex is AtlasTexture):
		return tex.get_image()
	var at := tex as AtlasTexture
	var src := at.atlas.get_image()
	if src.is_compressed():
		src.decompress()
	src.convert(Image.FORMAT_RGBA8)
	var canvas: Array = te.get("canvas", [src.get_width(), src.get_height()])
	var off: Array = te.get("offset", [0, 0])
	var full := Image.create(int(canvas[0]), int(canvas[1]), false, Image.FORMAT_RGBA8)
	full.blit_rect(src, Rect2i(0, 0, src.get_width(), src.get_height()), Vector2i(int(off[0]), int(off[1])))
	return full


## Pixel size of the delivered master frame (a trimmed runtime copy is smaller).
static func source_size(path: String) -> Vector2i:
	var te := trim_entry(path)
	if te.has("source_size"):
		var s: Array = te["source_size"]
		return Vector2i(int(s[0]), int(s[1]))
	var tex := load_texture(path)
	return Vector2i(tex.get_size()) if tex != null else Vector2i.ZERO


## Image.ALPHA_NONE / ALPHA_BIT (1-bit, jagged) / ALPHA_BLEND (smooth). -1 if unreadable.
static func alpha_mode(path: String) -> int:
	if _alpha_info.has(path):
		return _alpha_info[path]
	# A trimmed runtime copy is resampled; report the master the artist delivered.
	var te := trim_entry(path)
	if te.has("source_alpha"):
		var modes := {"none": Image.ALPHA_NONE, "bit": Image.ALPHA_BIT, "blend": Image.ALPHA_BLEND}
		_alpha_info[path] = int(modes.get(str(te["source_alpha"]), -1))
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
