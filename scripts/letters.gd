extends Control
## Briefe: links unter dem Pergament rutscht ein Umschlag ins Bild. B öffnet ihn: er fliegt zur Bildmitte, die Klappe
## geht auf, der Brief kommt heraus und wird groß. Enter legt ihn weg. Unten steht, von wem er ist.
## Neue Briefe kommen über Game.letter / Game.letter_all; ungelesene liegen in Game.letters (auch im Spielstand).

const UiStyle := preload("res://scripts/ui_style.gd")
const ENV := Vector2(100, 66)          # Umschlag in eigenen Maßen
const ICON_K := 0.52                   # Größe des Symbols
const BIG_K := 3.4                     # Größe beim Öffnen
const PAPER := Vector2(520, 560)
const INK := Color(0.2, 0.12, 0.06)
const FLY := 0.4                       # Dauer: Umschlag zur Mitte, Klappe auf, Brief heraus
const FLAP := 0.35
const RISE := 0.8

var icon_at := Vector2(14, 120)        # Platz des Symbols (hud.gd)
var letter := {}                       # der offene Brief
var t := -1.0                          # Zeit seit dem Öffnen, < 0 = keiner offen
var closing := -1.0
var env: Control
var icon: Control
var key: Label
var paper: Control
var hint: Label
var _slide: Tween
var _marks := []       # Skizze der offenen Schatzkarte


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 40   # vor Hotbar und Kompass
	icon = _layer(ENV * ICON_K)
	icon.draw.connect(func():
		if Game.letters.is_empty():
			return
		icon.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * ICON_K)
		_draw_env(icon, 0.0, Game.letters[0].get("seal", Color(0.6, 0.12, 0.1)))
		if Game.letters.size() > 1:
			icon.draw_circle(Vector2(96, 6), 15.0, Color(0.7, 0.13, 0.1))
			icon.draw_string(UiStyle.body_font(), Vector2(82, 14), str(Game.letters.size()), HORIZONTAL_ALIGNMENT_CENTER, 28, 24))
	key = UiStyle.label("B", 15)
	key.add_theme_constant_override("outline_size", 4)
	key.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	key.position = Vector2(ENV.x * ICON_K + 7, 6)
	key.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	icon.add_child(key)
	icon.hide()
	env = _layer(ENV)
	env.draw.connect(func(): _draw_env(env, clampf((t - FLY) / FLAP, 0.0, 1.0), letter.get("seal", Color(0.6, 0.12, 0.1))))
	env.hide()
	paper = _layer(PAPER)
	paper.pivot_offset = PAPER * 0.5
	paper.draw.connect(_draw_paper)
	paper.hide()
	hint = UiStyle.label("Enter – put the letter away", 17)
	hint.add_theme_constant_override("outline_size", 5)
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.size = Vector2(PAPER.x, 26)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)
	hint.hide()
	Game.letter_came.connect(_arrive)
	if not Game.letters.is_empty():
		_arrive()


func _layer(s: Vector2) -> Control:
	var c := Control.new()
	c.size = s
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


## Neuer Brief: Umschlag rutscht von links herein und wackelt kurz.
func _arrive() -> void:
	icon.queue_redraw()
	if icon.visible and _slide and _slide.is_running():
		return
	if not icon.visible:
		icon.position = Vector2(-ENV.x * ICON_K - 30, icon_at.y)
	icon.show()
	icon.pivot_offset = icon.size * 0.5
	Sfx.ui("notify", -6.0)
	_slide = create_tween()
	_slide.tween_property(icon, "position", icon_at, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for k in 3:
		_slide.tween_property(icon, "rotation", 0.12 if k % 2 == 0 else -0.12, 0.08)
	_slide.tween_property(icon, "rotation", 0.0, 0.08)


func is_open() -> bool:
	return t >= 0.0


func open() -> void:
	if is_open() or Game.letters.is_empty():
		return
	letter = Game.letters.pop_front()
	if letter.has("map"):   # die Schatzkarte behält man, bis der Schatz gehoben ist
		Game.letters.append(letter)
	icon.hide()
	icon.queue_redraw()
	t = 0.0
	closing = -1.0
	_fill()
	Sfx.ui("ui_open", -4.0)
	_pose()


func put_away() -> void:
	if closing < 0.0 and t > FLY + FLAP:
		closing = 0.0
		hint.hide()
		Sfx.ui("ui_close", -4.0)


func _unhandled_input(e: InputEvent) -> void:
	if not e.is_pressed() or e.is_echo() or Game.ui_open:
		return
	if e.is_action("letter") and not is_open() and not Game.letters.is_empty():
		open()
	elif e is InputEventKey and e.physical_keycode in [KEY_ENTER, KEY_KP_ENTER] and is_open():
		put_away()
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_open():
		return
	visible = not Game.ui_open   # Inventar oder Karte offen: der Brief wartet dahinter
	if not visible:
		return
	t += delta
	if closing >= 0.0:
		closing += delta / 0.35
		if closing >= 1.0:
			t = -1.0
			closing = -1.0
			letter = {}
			env.hide()
			paper.hide()
			if Game.letters.any(func(l): return not l.has("map")):
				_arrive()
			elif not Game.letters.is_empty():   # nur noch Schatzkarten: still an den Rand legen
				icon.position = icon_at
				icon.show()
				icon.queue_redraw()
			return
	_pose()


## Alles an seinen Platz zur Zeit t.
func _pose() -> void:
	var scr := get_viewport_rect().size
	var mid := scr * 0.5
	var full := minf(1.0, (scr.y - 110.0) / PAPER.y)
	var fly := ease(clampf(t / FLY, 0.0, 1.0), -2.0)
	var rise := clampf((t - FLY - FLAP) / RISE, 0.0, 1.0)
	var k := lerpf(ICON_K, BIG_K, fly)
	var low := ease(clampf((rise - 0.35) / 0.5, 0.0, 1.0), 2.0)   # leerer Umschlag sinkt weg
	env.visible = low < 1.0
	env.scale = Vector2.ONE * k
	env.position = (icon_at + ENV * ICON_K * 0.5).lerp(mid + Vector2(0, 40), fly) - ENV * k * 0.5 + Vector2(0, low * 260.0)
	env.modulate.a = 1.0 - low
	env.queue_redraw()
	paper.visible = rise > 0.0
	if paper.visible:   # erst aus dem Umschlag hochziehen, dabei immer größer bis zur Bildmitte
		var g := ease(rise, -1.8)
		var s := lerpf(0.42, full, g)
		paper.scale = Vector2.ONE * s
		var start := mid + Vector2(0, 40)
		paper.position = (start + Vector2(0, -sin(rise * PI) * 130.0)).lerp(mid + Vector2(0, -14), g) - PAPER * 0.5
		paper.rotation = sin(rise * PI) * -0.05
		paper.modulate.a = clampf(rise * 6.0, 0.0, 1.0)
		if closing >= 0.0:
			var c := ease(closing, 2.0)
			paper.position.y += c * scr.y * 0.55
			paper.rotation = c * 0.18
			paper.scale = Vector2.ONE * full * (1.0 - 0.35 * c)
			paper.modulate.a = 1.0 - c
	if rise >= 1.0 and closing < 0.0:
		hint.show()
		hint.position = mid + Vector2(-PAPER.x * 0.5, PAPER.y * 0.5 * full - 4.0)


## Umschlag; open 0..1 = Klappe zu bis ganz offen.
func _draw_env(c: Control, open_k: float, seal: Color) -> void:
	var base := Color(0.87, 0.78, 0.6)
	var edge := Color(0.36, 0.25, 0.14)
	c.draw_rect(Rect2(3, 4, ENV.x, ENV.y), Color(0, 0, 0, 0.28))
	var tip := lerpf(38.0, -34.0, open_k)
	if open_k > 0.5:   # offene Klappe steht hinter dem Umschlag hoch
		var up := PackedVector2Array([Vector2(0, 1), Vector2(50, tip), Vector2(100, 1)])
		c.draw_colored_polygon(up, base.darkened(0.22))
		c.draw_polyline(up, edge, 1.4, true)
	c.draw_rect(Rect2(Vector2.ZERO, ENV), base if open_k < 0.5 else base.darkened(0.3))
	c.draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(52, 36), Vector2(0, 66)]), base.darkened(0.06))
	c.draw_colored_polygon(PackedVector2Array([Vector2(100, 0), Vector2(48, 36), Vector2(100, 66)]), base.darkened(0.06))
	c.draw_colored_polygon(PackedVector2Array([Vector2(0, 66), Vector2(50, 30), Vector2(100, 66)]), base.lightened(0.08))
	c.draw_polyline(PackedVector2Array([Vector2(0, 66), Vector2(50, 30), Vector2(100, 66)]), edge.lightened(0.25), 1.0, true)
	c.draw_rect(Rect2(Vector2.ZERO, ENV), edge, false, 1.6)
	if open_k <= 0.5:
		var dn := PackedVector2Array([Vector2(0, 0), Vector2(50, tip), Vector2(100, 0)])
		c.draw_colored_polygon(dn, base.lightened(0.05))
		c.draw_polyline(dn, edge, 1.4, true)
		if open_k < 0.05:
			_draw_seal(c, Vector2(50, 38), 9.0, seal)


func _draw_seal(c: Control, at: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 22:   # Siegelwachs: unregelmäßiger Rand
		pts.append(at + Vector2.from_angle(TAU * i / 22) * r * (1.0 + 0.09 * sin(i * 2.7)))
	c.draw_colored_polygon(pts, col.darkened(0.25))
	c.draw_circle(at, r * 0.74, col)
	c.draw_arc(at, r * 0.74, 0, TAU, 24, col.darkened(0.4), r * 0.1, true)
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.42, 0.3) * r, at + Vector2(-0.46, -0.3) * r, at + Vector2(-0.2, 0.0) * r,
		at + Vector2(0, -0.42) * r, at + Vector2(0.2, 0.0) * r, at + Vector2(0.46, -0.3) * r, at + Vector2(0.42, 0.3) * r]), col.darkened(0.45))   # Krone


func _draw_paper() -> void:
	var n := 26
	var pts := PackedVector2Array()
	for i in n:   # Büttenrand
		pts.append(Vector2(PAPER.x * i / n, 2.5 * sin(i * 3.1)))
	for i in n:
		pts.append(Vector2(PAPER.x + 2.5 * sin(i * 2.3), PAPER.y * i / n))
	for i in n:
		pts.append(Vector2(PAPER.x * (1.0 - i / float(n)), PAPER.y + 2.5 * sin(i * 2.9)))
	for i in n:
		pts.append(Vector2(2.5 * sin(i * 2.1), PAPER.y * (1.0 - i / float(n))))
	var sh := PackedVector2Array()
	for p in pts:
		sh.append(p + Vector2(8, 10))
	paper.draw_colored_polygon(sh, Color(0, 0, 0, 0.35))
	paper.draw_colored_polygon(pts, Color(0.93, 0.86, 0.7))
	for i in 5:   # zum Rand hin dunkler
		paper.draw_rect(Rect2(Vector2.ONE * (3 + i * 4), PAPER - Vector2.ONE * (6 + i * 8)), Color(0.55, 0.38, 0.18, 0.10 - i * 0.018), false, 5.0)
	for y in [PAPER.y / 3.0, PAPER.y * 2.0 / 3.0]:   # Faltkanten
		paper.draw_line(Vector2(4, y), Vector2(PAPER.x - 4, y), Color(0.5, 0.36, 0.2, 0.28), 2.0)
		paper.draw_line(Vector2(4, y + 2), Vector2(PAPER.x - 4, y + 2), Color(1, 0.97, 0.88, 0.5), 1.5)
	paper.draw_line(Vector2(60, 104), Vector2(PAPER.x - 60, 104), Color(INK, 0.45), 1.5)
	if letter.has("map"):
		preload("res://scripts/treasure_map.gd").draw(paper, Rect2(60, 122, PAPER.x - 120, 258), _marks)
	_draw_seal(paper, Vector2(84, PAPER.y - 74), 32.0, letter.get("seal", Color(0.6, 0.12, 0.1)))


func _fill() -> void:
	for c in paper.get_children():
		c.queue_free()
	_text(letter.get("title", "Message"), 31, Rect2(40, 44, PAPER.x - 80, 50), UiStyle.title_font(), HORIZONTAL_ALIGNMENT_CENTER)
	var top := 126.0
	if letter.has("map"):
		top = 390.0
		_marks = preload("res://scripts/treasure_map.gd").sketch(Net.world(), letter.at, letter.map) if Net.world() else []
	_text(letter.get("text", ""), 21, Rect2(50, top, PAPER.x - 100, PAPER.y - 134 - top), UiStyle.body_font(), HORIZONTAL_ALIGNMENT_LEFT)
	_text("– " + letter.get("from", "Unknown"), 24, Rect2(130, PAPER.y - 104, PAPER.x - 176, 60), UiStyle.title_font(), HORIZONTAL_ALIGNMENT_RIGHT)
	paper.queue_redraw()


func _text(s: String, px: int, r: Rect2, f: Font, al: HorizontalAlignment) -> void:
	var l := Label.new()
	l.text = s
	if px == 21:   # nur der Text bricht um; Titel und Absender sind eine Zeile
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", INK)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	l.add_theme_constant_override("outline_size", 0)
	l.add_theme_constant_override("line_spacing", 4)
	l.horizontal_alignment = al
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if px > 21 else VERTICAL_ALIGNMENT_TOP
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_child(l)
	l.position = r.position
	l.size = r.size
