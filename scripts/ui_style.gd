## Gemeinsamer Look für Hauptmenü und Pausenmenü (Holz/Leder-Töne wie das HUD).


static func box(bg: Color, border: Color, width := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(14)
	return sb


static func button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(300, 54)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_color_override("font_color", Color(1, 0.92, 0.75))
	b.add_theme_color_override("font_hover_color", Color(1, 0.85, 0.45))
	b.add_theme_stylebox_override("normal", box(Color(0.22, 0.15, 0.09, 0.95), Color(0.5, 0.38, 0.22)))
	b.add_theme_stylebox_override("hover", box(Color(0.32, 0.22, 0.12, 0.98), Color(0.9, 0.7, 0.35)))
	b.add_theme_stylebox_override("pressed", box(Color(0.15, 0.1, 0.06, 1.0), Color(0.9, 0.7, 0.35)))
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
