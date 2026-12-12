class_name ErTheme
extends RefCounted
## Dark-medieval UI theme for dev tools and prototype HUD (palette from ART_DIRECTION.md).
## Final UI art (leather textures, metal frames, hand-drawn icons) is a Phase 02+ asset request.

const DARK_BROWN := Color("2b211b")
const LEATHER := Color("3a2a20")
const CHARCOAL := Color("26252a")
const BURGUNDY := Color("6e2228")
const GOLD := Color("b08d57")
const GOLD_BRIGHT := Color("d9b77a")
const BEIGE := Color("e6d6b8")
const STEEL := Color("a7a9ad")
const MUTED_GREEN := Color("4f5b3a")
const DARK_BLUE := Color("22304a")
const WARN := Color("e0a040")
const BAD := Color("d0504a")
const GOOD := Color("7fb069")

static var _theme: Theme


static func get_theme() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


static func _box(bg: Color, border: Color, bw: int = 1, radius: int = 3, margin: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin * 0.6
	sb.content_margin_bottom = margin * 0.6
	return sb


static func _build() -> Theme:
	var t := Theme.new()
	var thai := load("res://assets/fonts/NotoSansThai.ttf") as FontFile
	var base := ThemeDB.fallback_font.duplicate() as Font
	if thai and base:
		base.fallbacks = [thai]
		t.default_font = base
	t.default_font_size = 15
	t.set_stylebox("panel", "PanelContainer", _box(Color(DARK_BROWN, 0.94), GOLD, 1, 4, 10))
	t.set_stylebox("panel", "Panel", _box(Color(DARK_BROWN, 0.94), GOLD, 1, 4, 10))
	t.set_stylebox("normal", "Button", _box(LEATHER, Color(GOLD, 0.7)))
	t.set_stylebox("hover", "Button", _box(LEATHER.lightened(0.12), GOLD_BRIGHT))
	t.set_stylebox("pressed", "Button", _box(BURGUNDY, GOLD_BRIGHT))
	t.set_stylebox("disabled", "Button", _box(Color(CHARCOAL, 0.8), Color(STEEL, 0.25)))
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), GOLD_BRIGHT, 1))
	for c in ["Button", "OptionButton", "CheckBox", "CheckButton", "Label", "LineEdit", "SpinBox"]:
		t.set_color("font_color", c, BEIGE)
		t.set_color("font_hover_color", c, Color.WHITE)
		t.set_color("font_disabled_color", c, Color(STEEL, 0.45))
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_stylebox("normal", "OptionButton", _box(LEATHER, Color(GOLD, 0.7)))
	t.set_stylebox("hover", "OptionButton", _box(LEATHER.lightened(0.12), GOLD_BRIGHT))
	t.set_stylebox("pressed", "OptionButton", _box(BURGUNDY, GOLD_BRIGHT))
	t.set_stylebox("disabled", "OptionButton", _box(Color(CHARCOAL, 0.8), Color(STEEL, 0.25)))
	t.set_stylebox("normal", "LineEdit", _box(Color("1b1512"), Color(GOLD, 0.5)))
	t.set_stylebox("panel", "PopupMenu", _box(DARK_BROWN, GOLD, 1, 3, 6))
	t.set_color("font_color", "PopupMenu", BEIGE)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_stylebox("hover", "PopupMenu", _box(BURGUNDY, GOLD_BRIGHT))
	t.set_stylebox("slider", "HSlider", _box(Color("1b1512"), Color(GOLD, 0.4), 1, 2, 2))
	t.set_stylebox("grabber_area", "HSlider", _box(Color(GOLD, 0.55), Color(GOLD, 0.0), 0, 2, 2))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(GOLD_BRIGHT, Color(GOLD, 0.0), 0, 2, 2))
	t.set_stylebox("normal", "RichTextLabel", _box(Color("1b1512", 0.9), Color(GOLD, 0.35), 1, 3, 8))
	t.set_color("default_color", "RichTextLabel", BEIGE)
	t.set_stylebox("separator", "HSeparator", _box(Color(GOLD, 0.35), Color(0, 0, 0, 0), 0, 0, 0))
	t.set_constant("separation", "HSeparator", 8)
	return t


static func header(text: String, size: int = 17) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", GOLD_BRIGHT)
	return l


## Font with the bundled Thai fallback, for _draw() text in world views.
static func font() -> Font:
	return get_theme().default_font if get_theme().default_font else ThemeDB.fallback_font


## Outlined text for world-space labels (names, damage numbers).
static func draw_outlined(ci: CanvasItem, pos: Vector2, text: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER, width := 220.0) -> void:
	var f := font()
	var p := pos - Vector2(width * 0.5, 0) if align == HORIZONTAL_ALIGNMENT_CENTER else pos
	ci.draw_string_outline(f, p, text, align, width, size, 4, Color(0.05, 0.03, 0.02, col.a * 0.9))
	ci.draw_string(f, p, text, align, width, size, col)


static func rarity_color(rarity: String) -> Color:
	var cols: Dictionary = GameData.content.balance.get("rarity", {}).get("colors", {})
	return Color(str(cols.get(rarity, "#e6e1d6")))
