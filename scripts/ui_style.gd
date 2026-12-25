## Gemeinsamer mittelalterlicher Look für HUD, Hauptmenü und Pausenmenü:
## Buchschrift für Texte, gebrochene Schrift für Überschriften, Rahmen aus Holz mit Bronzekante und Nieten.
## Die Schriften kommen vom System (Palatino/Georgia, "Old English Text MT"); fehlen sie, nimmt Godot seine eigene.

static var _theme: Theme
static var _body: SystemFont
static var _title: SystemFont
static var _frames := {}


static func body_font() -> Font:
	if _body == null:
		_body = SystemFont.new()
		_body.font_names = PackedStringArray(["Palatino Linotype", "Book Antiqua", "Georgia", "Cambria", "Times New Roman", "serif"])
		_body.font_weight = 600
	return _body


static func title_font() -> Font:
	if _title == null:
		_title = SystemFont.new()
		_title.font_names = PackedStringArray(["Old English Text MT", "Palatino Linotype", "Georgia", "serif"])
		var fb := body_font()
		_title.fallbacks = [fb]
	return _title


## Theme für das ganze Fenster: Buchschrift überall, Schaltflächen als kleine Holzschilder.
static func make_theme() -> Theme:
	if _theme:
		return _theme
	_theme = Theme.new()
	_theme.default_font = body_font()
	_theme.default_font_size = 18
	for st in ["normal", "focus"]:
		_theme.set_stylebox(st, "Button", frame(Color(0.24, 0.16, 0.09), 1.0, 8))
	_theme.set_stylebox("hover", "Button", frame(Color(0.34, 0.23, 0.12), 1.0, 8))
	_theme.set_stylebox("pressed", "Button", frame(Color(0.16, 0.1, 0.06), 1.0, 8))
	_theme.set_stylebox("disabled", "Button", frame(Color(0.17, 0.14, 0.12), 0.8, 8))
	_theme.set_color("font_color", "Button", Color(1, 0.9, 0.7))
	_theme.set_color("font_hover_color", "Button", Color(1, 0.82, 0.4))
	_theme.set_color("font_disabled_color", "Button", Color(0.6, 0.55, 0.48))
	_theme.set_stylebox("panel", "PanelContainer", frame(Color(0.17, 0.12, 0.08), 0.95))
	_theme.set_stylebox("panel", "TooltipPanel", tip_box())
	_theme.set_color("font_color", "TooltipLabel", Color(0.9, 0.86, 0.76))
	_theme.set_font_size("font_size", "TooltipLabel", 17)
	_theme.set_color("font_color", "Label", Color(0.98, 0.92, 0.8))
	return _theme


## Erklärungen: fast schwarze Tafel, dünner heller Rahmen, weicher Schatten.
static func tip_box() -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = Color(0.025, 0.022, 0.02, 0.9)
	b.set_border_width_all(1)
	b.border_color = Color(0.7, 0.68, 0.62)
	b.shadow_color = Color(0, 0, 0, 0.45)
	b.shadow_size = 7
	b.content_margin_left = 14
	b.content_margin_right = 14
	b.content_margin_top = 8
	b.content_margin_bottom = 9
	return b


## Rahmen: dunkle Eisenkante, Bronzeleiste, Nieten in den Ecken, innen gemasertes Holz (fill).
static func frame(fill: Color, alpha := 0.95, margin := 14) -> StyleBoxTexture:
	var key := "%s/%s/%d" % [fill.to_html(), alpha, margin]
	if _frames.has(key):
		return _frames[key]
	const S := 48
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var r := RandomNumberGenerator.new()
	r.seed = 77
	for y in S:
		for x in S:
			var d := mini(mini(x, y), mini(S - 1 - x, S - 1 - y))   # Abstand zum Rand
			var c: Color
			if d == 0:
				c = Color(0.08, 0.06, 0.05)
			elif d <= 3:   # Bronzeleiste, oben/links heller
				var lit := 0.12 if (x < S / 2 and y < S / 2) else -0.05
				c = Color(0.62, 0.46, 0.22).lightened(lit + (0.15 if d == 1 else 0.0)).darkened(0.25 if d == 3 else 0.0)
			elif d == 4:
				c = Color(0.1, 0.07, 0.05)
			else:   # Holzmaserung: waagrechte, leicht wellige Streifen
				var grain := sin(y * 0.9 + sin(x * 0.15) * 2.0) * 0.5 + 0.5
				c = fill.darkened(grain * 0.18 + r.randf() * 0.06)
			c.a = 1.0 if d <= 4 else alpha
			img.set_pixel(x, y, c)
	for p in [Vector2i(7, 7), Vector2i(S - 9, 7), Vector2i(7, S - 9), Vector2i(S - 9, S - 9)]:   # Nieten
		for dy in 3:
			for dx in 3:
				var hi := dx + dy <= 1
				img.set_pixel(p.x + dx, p.y + dy, Color(0.95, 0.8, 0.45) if hi else Color(0.45, 0.33, 0.15))
	var sb := StyleBoxTexture.new()
	sb.texture = ImageTexture.create_from_image(img)
	sb.set_texture_margin_all(12)
	sb.set_content_margin_all(margin)
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	_frames[key] = sb
	return sb


## Überschrift in gebrochener Schrift.
static func title(text: String, size: int, col := Color(1, 0.85, 0.5)) -> Label:
	var l := label(text, size, col)
	l.add_theme_font_override("font", title_font())
	return l


static func box(bg: Color, border: Color, width := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(2)
	sb.set_content_margin_all(14)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 3
	return sb


static func button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(300, 54)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_color_override("font_color", Color(1, 0.92, 0.75))
	b.add_theme_color_override("font_hover_color", Color(1, 0.85, 0.45))
	b.add_theme_stylebox_override("normal", frame(Color(0.24, 0.16, 0.09), 1.0, 10))
	b.add_theme_stylebox_override("hover", frame(Color(0.36, 0.24, 0.12), 1.0, 10))
	b.add_theme_stylebox_override("pressed", frame(Color(0.15, 0.1, 0.06), 1.0, 10))
	b.pressed.connect(cb)
	return b


static func label(text: String, size: int, col := Color(1, 0.92, 0.75)) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 3)
	l.add_theme_constant_override("shadow_offset_y", 3)
	return l
