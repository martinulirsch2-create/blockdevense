extends Control
## Das zerrissene Buch des letzten Türmers: liegt bei Spielbeginn neben dem Feuer (book_prop.gd). Wer es gefunden hat, trägt sein
## Zeichen links neben dem Umschlag; L schlägt es auf, Pfeiltasten oder Mausrad blättern. Wer eine Seite mit Bauplan aufschlägt,
## lernt ihn, sobald die Rohstoffe dafür im Inventar liegen (sie werden nicht verbraucht), links oben erscheint eine Meldung. Nach überstandenen Nächten finden sich lose Seiten mit der Geschichte (story.gd).
## Jede Seite wird einmal in eine Textur gezeichnet, das Umblättern biegt diese Textur wie Papier.

const UiStyle := preload("res://scripts/ui_style.gd")
const HudScript := preload("res://scripts/hud.gd")
const PAGE := Vector2(470, 610)
const RES := 1.5                       # Zeichengenauigkeit der Seiten
const INK := Color(0.2, 0.12, 0.06)
const FLY := 0.45
const TURN := 0.75
const BP := 1                          # erste Doppelseite mit Bauplänen
## Die Seiten der Reihe nach, je zwei bilden eine Doppelseite. bp = Baupläne, die man hier lernt.
const PAGES := [
	{"title": "Keeper's log", "sub": "The ninth fire", "text": "Whoever finds this book: light the fire again.\n\nWithout it no trader and no settler will ever find you. But the orcs will see it too, every night."},
	{"title": "The fire", "text": "Wood first, then stone. Give the fire what it needs and it will grow from a pit into a tower.\n\nI drew everything that kept me alive. Some pages are gone. The rest is yours."},
	{"title": "Stone Axe", "bp": ["axe"], "text": "Bind stone to wood with sinew. Bound tight, it takes a tree in the time a hand axe takes a branch."},
	{"title": "Stone Pickaxe", "bp": ["pickaxe"], "text": "Rock laughs at an axe. With this I broke stone, and later ore."},
	{"title": "Workbench", "bp": ["workbench"], "text": "Hands alone build nothing that lasts. Start here, everything else needs it."},
	{"title": "Research Table", "bp": ["research_table"], "text": "A table to think at. Palisades and spikes first, if you are clever. I was not."},
	{"title": "Wooden Sword", "bp": ["sword"], "text": "They come with claws and iron. I had a broom. Hard oak is better."},
	{"title": "Bow", "bp": ["bow"], "text": "Draw slowly, breathe out, aim for the head. And stay behind something."},
	{"title": "Arrows", "bp": ["arrows", "feather_arrows"], "text": "Pebble tips will do. With feathers they fly straight, so be kind to your chickens."},
	{"title": "Fishing Rod", "bp": ["fishing_rod"], "text": "For the quiet hours. There are few."},
	{"title": "Bread & Potatoes", "bp": ["bread", "baked_potato"], "text": "Day one: baked bread. Day two: burned bread. An oven wants patience."},
	{"title": "Meat & Fish", "bp": ["cooked_meat", "cooked_fish"], "text": "Never eat it raw. I will not write down why."},
]

var icon: Control
var stage := Control.new()             # hier wird das offene Buch gezeichnet
var hint: Label
var toasts := VBoxContainer.new()
var t := -1.0                          # Zeit seit dem Aufschlagen, < 0 = zu
var closing := -1.0
var turn := -1.0                       # 0..1 beim Umblättern, sonst -1
var dir := 1                           # 1 = vorwärts
var spread := 0                        # aufgeschlagene Doppelseite
var _next := 0
var _view := []                        # vier Zeichenflächen: links/rechts jetzt, links/rechts gleich
var _paper: NoiseTexture2D
var _leather: NoiseTexture2D
var _ink := ShaderMaterial.new()
var _ready_t := 0.0
var _told := []                         # schon gemeldet: dafür ist alles da
var _glow := 0.0                       # neue lose Seite: das Zeichen leuchtet


## Alle Baupläne des Buchs.
static func plans() -> Array:
	var out := []
	for p in PAGES:
		out.append_array(p.get("bp", []))
	return out


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 41
	_paper = _noise(0.012, 5, [Color(0.85, 0.75, 0.55), Color(0.9, 0.81, 0.62), Color(0.94, 0.87, 0.7)])
	_leather = _noise(0.05, 3, [Color(0.16, 0.08, 0.04), Color(0.27, 0.15, 0.08), Color(0.34, 0.2, 0.11)])
	_ink.shader = preload("res://shaders/ink_sketch.gdshader")
	icon = Control.new()
	icon.size = Vector2(44, 40)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(_draw_icon)
	add_child(icon)
	var key := UiStyle.label("L", 15)
	key.add_theme_constant_override("outline_size", 4)
	key.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	key.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	key.position = Vector2(43, 8)
	icon.add_child(key)
	stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED   # Leder auf dem Deckel
	stage.draw.connect(_draw_book)
	add_child(stage)
	for i in 4:
		var sv := SubViewport.new()
		sv.size = Vector2i(PAGE * RES)
		sv.transparent_bg = true
		sv.disable_3d = true
		sv.canvas_transform = Transform2D().scaled(Vector2.ONE * RES)
		sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(sv)
		_view.append(sv)
	hint = UiStyle.label("← → or mouse wheel: turn the page   ·   Enter: put the book away", 17)
	hint.add_theme_constant_override("outline_size", 5)
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.size = Vector2(800, 26)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.hide()
	add_child(hint)
	toasts.position = Vector2(16, 16)
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.add_theme_constant_override("separation", 8)
	add_child(toasts)


static func _noise(f: float, oct: int, cols: Array) -> NoiseTexture2D:
	var fn := FastNoiseLite.new()
	fn.frequency = f
	fn.fractal_octaves = oct
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.2, 0.5, 0.85])
	g.colors = PackedColorArray(cols)
	var nt := NoiseTexture2D.new()
	nt.noise = fn
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.color_ramp = g
	return nt


# ------------------------------------------------------------ Inhalt
## Alle Seiten samt der losen Geschichtsseiten, immer eine gerade Zahl; die letzte freie ist herausgerissen.
func pages() -> Array:
	var out: Array = PAGES.duplicate()
	var lore: Array = preload("res://scripts/story.gd").LORE
	for i in Game.lore.size():
		out.append({"title": "Night %d" % lore[i][0], "text": tr(lore[i][mini(Game.lore[i], lore[i].size() - 1)]).trim_prefix("'").trim_suffix("'").trim_prefix("„").trim_suffix("“"), "loose": true})
	if out.size() % 2 == 0:
		out.append({"torn": true})
	out.append({"torn": true})
	return out


func last() -> int:
	return pages().size() / 2 - 1


## Wie viele Baupläne des Buchs schon bekannt sind.
static func known() -> int:
	return plans().filter(func(b): return b in Game.blueprints).size()


## Liegt alles für diesen Bauplan im Inventar?
static func can_learn(id: String) -> bool:
	var cost: Dictionary = Game.BLUEPRINTS[id].cost
	return cost.keys().all(func(k): return Game.count(k) >= cost[k])


## Baupläne, die man jetzt lernen könnte.
static func learnable() -> Array:
	return plans().filter(func(b): return not b in Game.blueprints and can_learn(b))


## Einmal je Sekunde: Ist alles für einen Bauplan da, leuchtet das Buch und meldet sich einmal. Liegt es offen, lernt man ihn gleich.
func _look(delta: float) -> void:
	_ready_t -= delta
	if _ready_t > 0.0 or not Game.has_book:
		return
	_ready_t = 1.0
	if is_open():
		if turn < 0.0 and closing < 0.0 and t > FLY + TURN:
			_read()
		return
	for id in learnable():
		if not id in _told:
			_told.append(id)
			_glow = 1.0
			Game.notify("You have the materials for a page of the torn book: %s" % Game.BLUEPRINTS[id].name)


## Aufgeschlagene Seiten lesen: neue Baupläne lernen und melden.
func _read() -> void:
	var all := pages()
	var new := false
	for i in [spread * 2, spread * 2 + 1]:
		for id in all[i].get("bp", []):
			if can_learn(id) and Game.unlock_blueprint(id):
				new = true
				_toast(id)
	if new:
		Sfx.ui("levelup", -8.0)
		_set_page(0, spread * 2)   # jetzt mit dem Haken "gelernt"
		_set_page(1, spread * 2 + 1)
		Game.quest_changed.emit()


## Meldung links oben: Bild und Name des gelernten Bauplans.
func _toast(id: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiStyle.frame(Color(0.13, 0.085, 0.05), 0.95, 7))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	var pic := TextureRect.new()
	pic.texture = _pic(id)
	pic.custom_minimum_size = Vector2(40, 40)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(pic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	v.add_child(UiStyle.label("Blueprint learned", 13, Color(1.0, 0.8, 0.42)))
	v.add_child(UiStyle.label(Game.BLUEPRINTS[id].name, 18))
	while toasts.get_child_count() > 2:   # höchstens drei zugleich
		toasts.get_child(0).free()
	toasts.add_child(p)
	p.modulate.a = 0.0
	var wait := 0.25 * (toasts.get_child_count() - 1)
	var tw := p.create_tween()
	tw.tween_interval(wait)
	tw.tween_property(p, "modulate:a", 1.0, 0.25)
	tw.tween_interval(3.2)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


static func _pic(id: String) -> Texture2D:
	var item: String = Game.BLUEPRINTS[id].get("item", id)
	return HudScript.model_icon(item)


# ------------------------------------------------------------ Bedienung
func is_open() -> bool:
	return t >= 0.0


func open() -> void:
	if is_open() or not Game.has_book:
		return
	spread = clampi(Game.book_at, 0, last())
	var can := learnable()
	if not can.is_empty() and Game.book_at < PAGES.size() / 2:   # dort aufschlagen, wo es etwas zu lernen gibt
		for i in PAGES.size():
			if can[0] in PAGES[i].get("bp", []):
				spread = i / 2
	t = 0.0
	closing = -1.0
	turn = -1.0
	_glow = 0.0
	_set_page(0, spread * 2)
	_set_page(1, spread * 2 + 1)
	Sfx.ui("ui_open", -4.0)


func put_away() -> void:
	if closing < 0.0 and turn < 0.0 and t > FLY + TURN:
		closing = 0.0
		hint.hide()
		Game.book_at = spread
		Sfx.ui("ui_close", -4.0)


func flip(d: int) -> void:
	var to := spread + d
	if turn >= 0.0 or closing >= 0.0 or t < FLY + TURN or to < 0 or to > last():
		return
	dir = d
	_next = to
	_set_page(2, to * 2)
	_set_page(3, to * 2 + 1)
	turn = 0.0
	Sfx.ui("page_turn", -3.0)


## Neue lose Seite (story.gd): das Zeichen leuchtet, beim nächsten Öffnen liegt sie obenauf.
func new_page() -> void:
	_glow = 1.0
	Game.book_at = (PAGES.size() + Game.lore.size() - 1) / 2


func _unhandled_input(e: InputEvent) -> void:
	if not e.is_pressed() or Game.ui_open or not Game.has_book:
		return
	if e.is_action("book") and not e.is_echo():
		if is_open():
			put_away()
		else:
			open()
	elif not is_open():
		return
	elif e is InputEventKey and e.physical_keycode in [KEY_LEFT, KEY_RIGHT]:
		flip(-1 if e.physical_keycode == KEY_LEFT else 1)
	elif e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		flip(-1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	elif e is InputEventKey and e.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
		put_away()
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_look(delta)
	icon.visible = Game.has_book and not is_open() and (known() < plans().size() or _glow > 0.0)   # ausgelesen: verschwindet (L öffnet es weiterhin)
	if icon.visible and _glow > 0.0:
		_glow = 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.005)
		icon.queue_redraw()
	if not is_open():
		return
	stage.visible = not Game.ui_open
	hint.visible = stage.visible and closing < 0.0 and t > FLY + TURN
	if not stage.visible:
		return
	var was := t
	t += delta
	if was < FLY + TURN and t >= FLY + TURN:
		_read()
	if turn >= 0.0:
		turn += delta / TURN
		if turn >= 1.0:
			turn = -1.0
			spread = _next
			for i in 2:   # die neuen Seiten nach vorn
				var v = _view[i]
				_view[i] = _view[i + 2]
				_view[i + 2] = v
			_read()
	if closing >= 0.0:
		closing += delta / 0.4
		if closing >= 1.0:
			t = -1.0
			closing = -1.0
			icon.queue_redraw()
	stage.queue_redraw()


# ------------------------------------------------------------ Zeichnen: Seiten
## Zeichnet Seite i in Fläche v.
func _set_page(v: int, i: int) -> void:
	var sv: SubViewport = _view[v]
	for c in sv.get_children():
		c.queue_free()
	var pg: Dictionary = pages()[i]
	var left := i % 2 == 0
	var c := Control.new()
	c.size = PAGE
	c.theme = theme
	sv.add_child(c)
	var paper := Polygon2D.new()
	paper.polygon = _torn(i, left, pg)
	paper.texture = _paper
	paper.texture_offset = Vector2(i * 71, i * 37)
	paper.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	c.add_child(paper)
	var art := Control.new()
	art.size = PAGE
	art.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
	art.draw.connect(func(): _draw_marks(art, i, left, pg, paper.polygon))
	c.add_child(art)
	if not pg.has("torn"):
		_write(c, i, left, pg)
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE


## Umriss der Seite: innen gerade, außen und oben ausgefranst, manche Ecke fehlt. Herausgerissene lassen nur einen Streifen stehen.
func _torn(i: int, left: bool, pg: Dictionary) -> PackedVector2Array:
	var r := RandomNumberGenerator.new()
	r.seed = 90 + i * 13
	var pts := PackedVector2Array()
	var w := PAGE.x
	if pg.has("torn"):   # Fetzen am Falz
		pts.append(Vector2(0, 4))
		var y := 4.0
		while y < PAGE.y - 8:
			pts.append(Vector2(w * 0.13 + r.randf_range(-22, 26) + 26.0 * sin(y * 0.012 + i), y))
			y += r.randf_range(7, 20)
		pts.append(Vector2(0, PAGE.y - 5))
	else:
		var gap := r.randi() % 4      # welche Ecke fehlt (0 oben, 1 unten, sonst keine)
		var cut := r.randf_range(38, 92)
		if pg.has("loose"):
			gap = 1
		pts.append(Vector2(0, 5))
		var x := 0.0
		while x < w - (cut if gap == 0 else 10.0):
			x += r.randf_range(9, 26)
			pts.append(Vector2(minf(x, w - 6), 5 + r.randf_range(-2.2, 2.2)))
		var y := cut * 0.8 if gap == 0 else 10.0
		while y < PAGE.y - (cut if gap == 1 else 14.0):
			var bite := 0.0 if r.randf() > 0.07 else r.randf_range(5, 17)   # Riss am Rand
			pts.append(Vector2(w - 7 + r.randf_range(-2.6, 2.6) - bite, y))
			y += r.randf_range(7, 21)
		x = w - (cut * 0.9 if gap == 1 else 10.0)
		while x > 0.0:
			pts.append(Vector2(x, PAGE.y - 6 + r.randf_range(-2.2, 2.2)))
			x -= r.randf_range(9, 26)
		pts.append(Vector2(0, PAGE.y - 5))
	if left:   # Falz rechts
		for k in pts.size():
			pts[k].x = w - pts[k].x
	return pts


## Flecken, Brandspuren, Knicke und der Schatten zum Falz hin.
func _draw_marks(c: Control, i: int, left: bool, pg: Dictionary, pts: PackedVector2Array) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 400 + i * 7
	var ring := pts.duplicate()
	ring.append(pts[0])
	c.draw_polyline(ring, Color(0.38, 0.23, 0.1, 0.55), 3.5, true)   # vergilbter, dunkler Rand
	c.draw_polyline(ring, Color(0.98, 0.93, 0.8, 0.55), 1.2, true)
	var hinge := PAGE.x if left else 0.0
	for k in 14:
		var x := hinge + (-1.0 if left else 1.0) * k * 4.0
		c.draw_line(Vector2(x, 6), Vector2(x, PAGE.y - 7), Color(0.22, 0.12, 0.05, 0.26 * pow(1.0 - k / 14.0, 1.6)), 4.0)
	if pg.has("torn"):
		return
	var kind := r.randi() % 3
	var at := Vector2(r.randf_range(90, PAGE.x - 90), r.randf_range(PAGE.y * 0.55, PAGE.y - 90))
	if kind == 0:   # Rand eines nassen Bechers
		for k in 3:
			c.draw_arc(at + Vector2(k, k * 0.6), 46.0 + k * 0.9, r.randf() * TAU, r.randf() * 2.0 + 4.6 + k, 48, Color(0.42, 0.24, 0.09, 0.13), 2.5 + k, true)
	elif kind == 1:   # Wasserfleck
		var blot := PackedVector2Array()
		for k in 30:
			blot.append(at + Vector2.from_angle(TAU * k / 30) * (58.0 + 9.0 * sin(k * 1.3) + 5.0 * sin(k * 2.9)))
		c.draw_colored_polygon(blot, Color(0.45, 0.28, 0.12, 0.08))
		blot.append(blot[0])
		c.draw_polyline(blot, Color(0.45, 0.28, 0.12, 0.16), 2.0, true)
	for k in 5 + r.randi() % 6:   # Tintenspritzer
		c.draw_circle(Vector2(r.randf_range(30, PAGE.x - 40), r.randf_range(30, PAGE.y - 40)), r.randf_range(0.6, 2.4), Color(INK, 0.45), true, -1.0, true)
	var y := PAGE.y * r.randf_range(0.42, 0.58)   # Knick
	c.draw_line(Vector2(8, y), Vector2(PAGE.x - 14, y + 5), Color(0.45, 0.3, 0.16, 0.2), 1.6, true)
	c.draw_line(Vector2(8, y + 2), Vector2(PAGE.x - 14, y + 7), Color(1, 0.96, 0.86, 0.4), 1.2, true)
	c.draw_line(Vector2(62, 92), Vector2(PAGE.x - 62, 92), Color(INK, 0.45), 1.5, true)
	if pg.has("bp"):   # Zeichenrahmen: vier Winkel wie auf einer Bauzeichnung
		var f := Rect2(78, 112, PAGE.x - 156, 222)
		for q in [[f.position, 1, 1], [f.position + Vector2(f.size.x, 0), -1, 1], [f.position + Vector2(0, f.size.y), 1, -1], [f.end, -1, -1]]:
			c.draw_line(q[0], q[0] + Vector2(20 * q[1], 0), Color(INK, 0.6), 1.6, true)
			c.draw_line(q[0], q[0] + Vector2(0, 20 * q[2]), Color(INK, 0.6), 1.6, true)
		c.draw_line(Vector2(f.position.x + 30, f.end.y + 6), Vector2(f.end.x - 30, f.end.y + 6), Color(INK, 0.4), 1.2, true)   # Maßlinie
		for x in [f.position.x + 30, f.end.x - 30]:
			c.draw_line(Vector2(x, f.end.y), Vector2(x, f.end.y + 12), Color(INK, 0.4), 1.2, true)


func _write(c: Control, i: int, left: bool, pg: Dictionary) -> void:
	_ink_text(c, pg.title, 34, Rect2(40, 34, PAGE.x - 80, 52), UiStyle.title_font(), HORIZONTAL_ALIGNMENT_CENTER)
	if pg.has("sub"):
		_ink_text(c, pg.sub, 21, Rect2(40, 98, PAGE.x - 80, 34), UiStyle.body_font(), HORIZONTAL_ALIGNMENT_CENTER, 0.7)
	var x0 := 52.0
	var y := 150.0 if pg.has("sub") else 116.0
	if pg.has("bp"):
		var ids: Array = pg.bp
		var side := 210.0 if ids.size() == 1 else 158.0
		for k in ids.size():
			var pic := TextureRect.new()
			pic.texture = _pic(ids[k])
			pic.material = _ink
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			c.add_child(pic)
			pic.size = Vector2(side, side)
			pic.position = Vector2(PAGE.x * (k + 0.5) / ids.size(), 223) - pic.size / 2 if ids.size() == 1 else Vector2(PAGE.x * 0.5 + (k - 0.5) * 156, 223) - pic.size / 2
		y = 352.0
		for id in ids:   # Zutaten als kleine Bilder mit Anzahl
			var row := HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", 5)
			c.add_child(row)
			row.position = Vector2(20, y)
			row.size = Vector2(PAGE.x - 40, 40)
			if ids.size() > 1:
				_row_label(row, tr(Game.BLUEPRINTS[id].name) + ":", 20)
			for k in Game.BLUEPRINTS[id].cost:
				var im := TextureRect.new()
				im.texture = HudScript.model_icon(k)
				im.custom_minimum_size = Vector2(36, 36)
				im.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				im.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				row.add_child(im)
				var need: int = Game.BLUEPRINTS[id].cost[k]
				if id in Game.blueprints:
					_row_label(row, "%d" % need, 22)
				else:   # noch zu lernen: was man hat und was es braucht
					_row_label(row, "%d/%d" % [mini(Game.count(k), need), need], 22, Color(0.14, 0.36, 0.1) if Game.count(k) >= need else Color(0.62, 0.12, 0.06))
			y += 42.0
		y += 10.0
	_ink_text(c, pg.text, 23, Rect2(x0, y, PAGE.x - 104, PAGE.y - y - 70), UiStyle.body_font(), HORIZONTAL_ALIGNMENT_LEFT)
	if pg.has("bp") and pg.bp.all(func(b): return b in Game.blueprints):
		_ink_text(c, "✓ Learned", 21, Rect2(PAGE.x / 2 - 110, PAGE.y - 66, 220, 30), UiStyle.title_font(), HORIZONTAL_ALIGNMENT_CENTER, 1.0, Color(0.5, 0.13, 0.08))
	elif pg.has("bp"):
		_ink_text(c, "Carry the materials to learn this", 18, Rect2(PAGE.x / 2 - 190, PAGE.y - 64, 380, 30), UiStyle.body_font(), HORIZONTAL_ALIGNMENT_CENTER, 0.75)
	_ink_text(c, str(i + 1), 16, Rect2(26 if left else PAGE.x - 86, PAGE.y - 46, 60, 24), UiStyle.body_font(), HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT, 0.6)


func _row_label(row: Control, s: String, px: int, col := INK) -> void:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override("font", UiStyle.body_font())
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	row.add_child(l)


func _ink_text(c: Control, s: String, px: int, r: Rect2, f: Font, al: HorizontalAlignment, a := 1.0, col := INK) -> void:
	var l := Label.new()
	l.text = s
	if px == 23:   # nur der Fließtext bricht um
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", Color(col, a))
	l.add_theme_constant_override("line_spacing", 3)
	l.horizontal_alignment = al
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	c.add_child(l)
	l.position = r.position
	l.size = r.size


# ------------------------------------------------------------ Zeichnen: Buch
func _tex(v: int) -> Texture2D:
	return _view[v].get_texture()


func _draw_book() -> void:
	if not is_open():
		return
	var scr := get_viewport_rect().size
	var full := minf(1.15, minf((scr.y - 140.0) / (PAGE.y + 30.0), (scr.x - 60.0) / (PAGE.x * 2.0 + 40.0)))
	var fly := ease(clampf(t / FLY, 0.0, 1.0), -2.0)
	var cover := ease(clampf((t - FLY) / TURN, 0.0, 1.0), -1.6)   # Deckel klappt auf
	var out := ease(maxf(closing, 0.0), 2.0)
	var from := icon.position + icon.size * 0.5
	var spine := from.lerp(scr * 0.5 + Vector2(0, -10), fly)      # Buchrücken: zugeklappt liegt das Buch rechts davon
	spine.x -= PAGE.x * 0.5 * full * (1.0 - cover) * fly
	spine.y += out * scr.y * 0.6
	var k := lerpf(0.09, full, fly) * (1.0 - 0.3 * out)
	stage.draw_set_transform(spine, 0.05 * (1.0 - fly) + 0.14 * out, Vector2.ONE * k)
	stage.modulate.a = 1.0 - out
	hint.position = Vector2(scr.x * 0.5 - 400, scr.y * 0.5 - 10 + (PAGE.y * 0.5 + 16) * full)
	var h := PAGE.y * 0.5
	# Schatten, Einband, Seitenblock
	for q in 5:
		stage.draw_rect(Rect2(-PAGE.x * cover - 16 - q * 5, -h - 6 - q * 3, PAGE.x * (1.0 + cover) + 32 + q * 10, PAGE.y + 26 + q * 7), Color(0, 0, 0, 0.09))
	_board(Rect2(-6, -h - 12, PAGE.x + 20, PAGE.y + 24))
	if cover >= 0.5:
		_board(Rect2(-(PAGE.x + 14) * (cover - 0.5) * 2.0, -h - 12, (PAGE.x + 14) * (cover - 0.5) * 2.0 + 6, PAGE.y + 24))
	var n := last() + 1
	var lt := 2 + roundi(4.0 * spread / n)   # Dicke des Stapels links und rechts
	for q in range(6, -1, -1):
		stage.draw_rect(Rect2(0, -h + 3 + q * 0.7, PAGE.x - 9 + q * 1.8, PAGE.y - 8), Color(0.72, 0.61, 0.42).darkened(0.12 * (q % 2)))
		if cover >= 1.0 and q <= lt:
			stage.draw_rect(Rect2(-PAGE.x + 9 - q * 1.8, -h + 3 + q * 0.7, PAGE.x - 9 + q * 1.8, PAGE.y - 8), Color(0.72, 0.61, 0.42).darkened(0.12 * (q % 2)))
	var fwd := turn >= 0.0 and dir > 0
	var back := turn >= 0.0 and dir < 0
	_flat(_tex(3 if fwd else 1), 0.0)
	if cover >= 1.0:
		_flat(_tex(2 if back else 0), -PAGE.x)
	else:
		_leaf(cover, null, _tex(0))
	if fwd:
		_leaf(turn, _tex(1), _tex(2))
	elif back:
		_leaf(1.0 - turn, _tex(3), _tex(0))


## Lederdeckel mit Nieten an den Ecken.
func _board(r: Rect2) -> void:
	stage.draw_texture_rect(_leather, r, true)
	stage.draw_rect(r, Color(0.08, 0.04, 0.02), false, 3.0)
	stage.draw_rect(r.grow(-6), Color(0.5, 0.32, 0.16, 0.35), false, 1.5)


func _flat(tex: Texture2D, x: float) -> void:
	stage.draw_texture_rect(tex, Rect2(x, -PAGE.y * 0.5, PAGE.x, PAGE.y), false)


## Ein Blatt beim Umschlagen: p = 0 liegt rechts, 1 links. Es biegt sich wie Papier; null = der Buchdeckel (steif).
func _leaf(p: float, front: Texture2D, rear: Texture2D) -> void:
	const N := 18
	p = ease(p, -1.5) if front else p
	var bend := 0.0 if front == null else sin(p * PI) * 1.15
	var pos := Vector2.ZERO
	var rows := [[Vector2.ZERO, 0.0]]
	for i in N:
		var s := (i + 0.5) / N
		var a := clampf(PI * p + bend * (0.55 - s) * (1.0 if dir > 0 or t < FLY + TURN else -1.0), 0.0, PI)
		pos += Vector2(cos(a), sin(a)) * PAGE.x / N
		rows.append([pos, a])
	var h := PAGE.y * 0.5
	for i in N:
		var a: float = rows[i + 1][1]
		var x0: float = rows[i][0].x
		var x1: float = rows[i + 1][0].x
		var z0: float = rows[i][0].y / PAGE.x
		var z1: float = rows[i + 1][0].y / PAGE.x
		var see_front := x1 > x0
		var lift0 := z0 * 34.0   # näher am Auge: etwas größer und höher
		var lift1 := z1 * 34.0
		var q := PackedVector2Array([Vector2(x0, -h - lift0 * 1.3), Vector2(x1, -h - lift1 * 1.3), Vector2(x1, h + lift1 * 0.6), Vector2(x0, h + lift0 * 0.6)])
		if absf(x1 - x0) < 0.4:
			continue
		var tex := front if see_front else rear
		var light := 0.72 + 0.28 * absf(cos(a)) + (0.04 if see_front else -0.03)
		var u0 := i / float(N)
		var u1 := (i + 1) / float(N)
		if tex == null:   # Deckel von außen
			var uv := PackedVector2Array([Vector2(u0 * 1.8, 0), Vector2(u1 * 1.8, 0), Vector2(u1 * 1.8, 2.3), Vector2(u0 * 1.8, 2.3)])
			stage.draw_polygon(q, _tint4(light), uv, _leather)
			continue
		if not see_front:
			u0 = 1.0 - u0
			u1 = 1.0 - u1
		if front == null:   # Innenseite des Deckels unter dem ersten Blatt
			stage.draw_polygon(q, _tint4(light * 0.55))
		stage.draw_polygon(q, _tint4(light), PackedVector2Array([Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u0, 1)]), tex)


static func _tint4(l: float) -> PackedColorArray:
	var c := Color(l, l * 0.985, l * 0.96)
	return PackedColorArray([c, c, c, c])


## Zeichen am Bildrand: kleines, abgegriffenes Buch.
func _draw_icon() -> void:
	if _glow > 0.0:
		for q in 4:
			icon.draw_circle(Vector2(20, 20), 14.0 + q * 5.0, Color(1.0, 0.72, 0.3, 0.13 * _glow), true, -1.0, true)
	icon.draw_set_transform(Vector2(20, 20), -0.12)
	icon.draw_rect(Rect2(-14, -15, 31, 35), Color(0, 0, 0, 0.3))
	icon.draw_rect(Rect2(-16, -17, 31, 35), Color(0.2, 0.1, 0.05))
	icon.draw_colored_polygon(PackedVector2Array([Vector2(-11, -15), Vector2(13, -15), Vector2(16, -9), Vector2(14, -4), Vector2(17, 3), Vector2(14, 9), Vector2(16, 15), Vector2(-11, 15)]), Color(0.86, 0.76, 0.56))
	icon.draw_colored_polygon(PackedVector2Array([Vector2(-16, -17), Vector2(12, -17), Vector2(12, 10), Vector2(6, 18), Vector2(-16, 18)]), Color(0.36, 0.2, 0.1))
	icon.draw_line(Vector2(-11, -17), Vector2(-11, 18), Color(0.17, 0.08, 0.04), 2.0)
	icon.draw_colored_polygon(PackedVector2Array([Vector2(0.5, -8), Vector2(5, 0), Vector2(3, 6), Vector2(-2, 6), Vector2(-4, 0)]), Color(0.95, 0.65, 0.25))   # Flamme
	icon.draw_colored_polygon(PackedVector2Array([Vector2(0.5, -1), Vector2(2.6, 3), Vector2(0.5, 6), Vector2(-1.6, 3)]), Color(1.0, 0.9, 0.55))
