extends PanelContainer
## Diplomatie-Menü (Taste J): links die fünf Mächte, in der Mitte der Gesprächspartner vor seinem Zuhause, rechts drei Blätter:
## Audienz (alles, was man ihm anbieten kann), Beziehungen (wer wen mag) und Chronik. Regeln und Texte liegen in diplomacy.gd.

const UiStyle := preload("res://scripts/ui_style.gd")
const Rival := preload("res://scripts/rival.gd")
const AnimUtil := preload("res://scripts/anim_util.gd")
const Diplo := preload("res://scripts/diplomacy.gd")
const COLORS := [Color(0.9, 0.34, 0.27), Color(0.45, 0.62, 1.0), Color(0.98, 0.68, 0.24), Color(0.8, 0.92, 1.0), Color(0.78, 0.56, 0.92)]
const FIGS := ["king", "king", "trader", "worker_hunter", "worker_knight"]
const SUN := [Color(1.0, 0.86, 0.7), Color(0.95, 0.93, 0.92), Color(1.0, 0.84, 0.58), Color(0.86, 0.93, 1.0), Color(1.0, 0.83, 0.62)]
const GOLD := Color(1, 0.85, 0.5)
const PAPER := Color(0.9, 0.83, 0.68)
const TABS := ["Audience", "Relations", "Chronicle"]
const BENEFIT := ["", "His warriors leave you alone", "He sells you goods every day", "His warriors come when you call"]
const HINT := {"flatter": "Costs nothing, but not everyone likes it", "gift": "He will remember it", "gift1": "A small sign of respect", "gift2": "Nobody overlooks this", "gift3": "Chosen for his taste",
	"wish": "Helping counts more than any gift", "war": "All treaties end at once", "help": "They fight for you for a few days", "ease": "Only once per visit of his collector", "men": "His soldiers serve you for a while"}
static var last := 0           # zuletzt gewählt

var hud: CanvasLayer
var w: Node
var at := 0
var tab := 0
var say := ""                  # letzte Antwort (sonst Begrüßung)
var _cards: VBoxContainer
var _mid: VBoxContainer
var _right: VBoxContainer
var _tabs: HBoxContainer
var _speech: Label
var _stage: Control
var _faces := []
var _t := 0.0
var _life := 0.0
var _seen := 0                 # Stand, der gerade gezeichnet ist
var _asked := -9.0             # wann ich zuletzt etwas gewählt habe: nur dann gilt die Antwort mir
var _pact := 0
var _hover := [0.0, 0.0, 0.0, 0.0]   # was die Wahl unter der Maus bewirken würde
var _head: HeadMove
var _cam: Camera3D
var _look := Vector3.ZERO
var _push := 0.0


## Nicken, Kopfschütteln und leichtes Mitgehen beim Sprechen, über der laufenden Bewegung.
class HeadMove extends SkeletonModifier3D:
	var bone := -1
	var nod := 0.0
	var shake := 0.0
	var talk := 0.0
	var t := 0.0

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null or bone < 0:
			return
		var g := sk.get_bone_global_pose(bone)
		var up := sin(t * 9.0) * 0.16 * nod + sin(t * 5.3) * 0.035 * talk
		var side := sin(t * 11.0) * 0.22 * shake + sin(t * 2.7) * 0.05 * talk
		g.basis = Basis(Vector3.UP, side) * Basis(Vector3.RIGHT, up) * g.basis
		sk.set_bone_global_pose(bone, g)


func _ready() -> void:
	add_theme_stylebox_override("panel", UiStyle.frame(Color(0.17, 0.12, 0.08), 0.98, 18))
	z_index = 60   # über Brief und Buch oben links
	at = last
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	var head := UiStyle.title("Diplomacy", 32)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top.add_child(head)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	top.add_child(_tabs)
	for k in TABS.size():
		var b := Button.new()
		b.text = TABS[k]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(128, 38)
		b.add_theme_font_size_override("font_size", 18)
		b.add_theme_color_override("font_color", Color(0.72, 0.64, 0.5))
		b.add_theme_color_override("font_pressed_color", GOLD)
		b.pressed.connect(func():
			Sfx.ui("page_turn", -12.0)
			tab = k
			_fill_right(true))
		_tabs.add_child(b)
	var x := Button.new()
	x.text = "✕"
	x.focus_mode = Control.FOCUS_NONE
	x.custom_minimum_size = Vector2(40, 38)
	x.pressed.connect(func(): hud.toggle_diplomacy())
	top.add_child(x)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	_cards = VBoxContainer.new()
	_cards.custom_minimum_size.x = 262
	_cards.add_theme_constant_override("separation", 7)
	row.add_child(_cards)
	_mid = VBoxContainer.new()
	_mid.custom_minimum_size.x = 470
	_mid.add_theme_constant_override("separation", 8)
	row.add_child(_mid)
	_right = VBoxContainer.new()
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_right)
	for i in COLORS.size():   # kleine Bildnisse: einmal gerendert
		_faces.append(_portrait(i, Vector2i(70, 78), false))
	w.diplo.changed.connect(_on_change)
	Game.inventory_changed.connect(func(): _fill_right(false))
	_pick(at)
	modulate.a = 0.0
	await get_tree().process_frame
	var room := get_viewport_rect().size - Vector2(24, 24)   # passt sich kleinen Fenstern und großer Schrift an
	var fit := Vector2.ONE * minf(1.0, minf(room.x / size.x, room.y / size.y))
	pivot_offset = size * 0.5
	position = (get_viewport_rect().size - size) * 0.5
	scale = fit * 0.97
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "modulate:a", 1.0, 0.18)
	tw.tween_property(self, "scale", fit, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _on_change(answer: String, glad: int) -> void:
	if answer != "" and _life - _asked < 3.0:
		_asked = -9.0
		say = answer
		_head.nod = 1.0 if glad > 0 else 0.0
		_head.shake = 1.0 if glad < 0 else 0.0
		_head.t = 0.0
		_push = 1.0
		_flash(Color(1.0, 0.85, 0.5, 0.35) if glad > 0 else Color(0.8, 0.1, 0.05, 0.45))
		_speak()
	if at < Diplo.CROWN and w.diplo.d.pact[at] != _pact:
		_pact = w.diplo.d.pact[at]
		_seal(_pact)
	_fill()


func _pick(i: int) -> void:
	at = i
	last = i
	say = ""
	_hover = [0.0, 0.0, 0.0, 0.0]
	_pact = w.diplo.d.pact[i] if i < Diplo.CROWN else 0
	for c in _mid.get_children():
		_mid.remove_child(c)
		c.queue_free()
	_stage = Control.new()
	_stage.custom_minimum_size = Vector2(470, 322)
	_stage.clip_contents = true
	_mid.add_child(_stage)
	var pic := _portrait(i, Vector2i(470, 322), true)
	_stage.add_child(pic)
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	var veil := Control.new()   # Abdunklung unten für den Namen, Wappen, Rahmen
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.draw.connect(func():
		var z := veil.size
		var dark := Color(0.05, 0.03, 0.02, 0.88)
		veil.draw_polygon(PackedVector2Array([Vector2(0, z.y - 105), Vector2(z.x, z.y - 105), z, Vector2(0, z.y)]), PackedColorArray([Color(dark, 0.0), Color(dark, 0.0), dark, dark]))
		crest(veil, i, Vector2(40, z.y - 40), 25.0)
		veil.draw_rect(Rect2(Vector2(1, 1), z - Vector2(2, 2)), Color(0.09, 0.06, 0.04), false, 6.0)
		veil.draw_rect(Rect2(Vector2(3, 3), z - Vector2(6, 6)), Color(0.66, 0.5, 0.25), false, 2.0))
	_stage.add_child(veil)
	var name_l := UiStyle.title("The " + w.diplo.who(i) if i < Diplo.CROWN else w.diplo.who(i), 29, COLORS[i].lightened(0.25))
	name_l.position = Vector2(78, 254)
	_stage.add_child(name_l)
	var sub := UiStyle.label(Diplo.FOLK[i].title if i < Diplo.CROWN else "Your liege, lord of this land", 15, Color(0.93, 0.86, 0.72))
	sub.position = Vector2(80, 290)
	_stage.add_child(sub)
	var bubble := PanelContainer.new()
	var paper := UiStyle.box(PAPER, Color(0.45, 0.33, 0.18))
	paper.set_corner_radius_all(6)
	paper.set_content_margin_all(10)
	bubble.add_theme_stylebox_override("panel", paper)
	bubble.custom_minimum_size.y = 88
	_mid.add_child(bubble)
	_speech = Label.new()
	_speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_speech.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speech.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_speech.add_theme_font_size_override("font_size", 18)
	_speech.add_theme_color_override("font_color", Color(0.2, 0.13, 0.07))
	bubble.add_child(_speech)
	var info := VBoxContainer.new()
	info.name = "Info"
	info.add_theme_constant_override("separation", 6)
	_mid.add_child(info)
	_speak()
	_fill()


## Neue Zeile: Buchstabe für Buchstabe, er bewegt dabei den Kopf mit.
func _speak() -> void:
	_speech.text = say if say != "" else w.diplo.greeting(at)
	_speech.visible_ratio = 0.0
	var tw := _speech.create_tween()
	tw.tween_property(_speech, "visible_ratio", 1.0, clampf(tr(_speech.text).length() * 0.022, 0.4, 2.6))


func _fill() -> void:
	for c in _cards.get_children():
		_cards.remove_child(c)
		for f in _faces:
			if c.is_ancestor_of(f):
				f.get_parent().remove_child(f)
		c.queue_free()
	for i in COLORS.size():
		_cards.add_child(_card(i))
	var info: VBoxContainer = _mid.get_node("Info")
	for c in info.get_children():
		info.remove_child(c)
		c.queue_free()
	if at < Diplo.CROWN and w.diplo.alive(at):
		info.add_child(_steps())
	if w.diplo.reachable(at):
		info.add_child(_bar(at, 15.0, true))
		_line(info, w.diplo.mood_text(at), 16, GOLD)
	if at < Diplo.CROWN:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		info.add_child(row)
		for q in Diplo.FOLK[at].traits:
			row.add_child(_trait(q[0], q[1]))
	_fill_right(true)


## Eigenschaft: Name und in einem Satz, was das für einen selbst heißt.
func _trait(title: String, text: String) -> Control:
	var p := PanelContainer.new()
	var sb := UiStyle.box(Color(0.12, 0.085, 0.06), Color(0.42, 0.31, 0.17), 1)
	sb.set_content_margin_all(7)
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_stretch_ratio = 1.0
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	_line(v, title, 15, COLORS[at])
	_line(v, text, 13, Color(0.9, 0.84, 0.72)).custom_minimum_size.x = 200
	return p


func _line(parent: Node, text: String, font: int, col: Color) -> Label:
	var l := UiStyle.label(text, font, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


## Ohne Vertrag, aber friedlich gestimmt: noch kein Krieg.
func _pact_name(i: int, p: int) -> String:
	return "No treaty" if p == Diplo.WAR and not w.diplo.hostile(i) else Diplo.PACTS[p]


## Vier Stufen vom Krieg bis zum Bündnis, die jetzige leuchtet.
func _steps() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 46)
	var pact: int = w.diplo.d.pact[at]
	c.draw.connect(func():
		var step := c.size.x / 4.0
		c.draw_line(Vector2(step * 0.5, 14), Vector2(step * 3.5, 14), Color(0.35, 0.26, 0.15), 3.0)
		if pact > 0:
			c.draw_line(Vector2(step * 0.5, 14), Vector2(step * (pact + 0.5), 14), GOLD, 3.0)
		var font := UiStyle.body_font()
		for p in 4:
			var o := Vector2(step * (p + 0.5), 14)
			var on := p == pact
			c.draw_circle(o, 14.0 if on else 12.0, GOLD if on else Color(0.4, 0.3, 0.17))
			c.draw_circle(o, 12.0 if on else 10.5, Color(0.55, 0.12, 0.08) if on and p == 0 and w.diplo.hostile(at) else (Color(0.24, 0.36, 0.16) if on else Color(0.13, 0.09, 0.06)))
			glyph(c, ["war", "truce", "trade", "help"][p], o, 0.62, Color(1, 0.93, 0.78) if on else Color(0.6, 0.5, 0.36))
			c.draw_string(font, Vector2(step * p, 43), tr(_pact_name(at, p)), HORIZONTAL_ALIGNMENT_CENTER, step, 13, GOLD if on else Color(0.72, 0.64, 0.5)))
	return c


## Eine Macht in der Liste links: Bildnis, Name, Vertrag, Rufbalken, Zeichen für Bitten und Osrics Meinung.
func _card(i: int) -> Control:
	var dp: Node = w.diplo
	var b := PanelContainer.new()
	var sb := UiStyle.box(Color(0.31, 0.215, 0.125) if i == at else Color(0.12, 0.085, 0.06), GOLD if i == at else Color(0.4, 0.3, 0.17))
	sb.set_content_margin_all(7)
	b.add_theme_stylebox_override("panel", sb)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.mouse_entered.connect(func(): b.self_modulate = Color(1.25, 1.2, 1.1))
	b.mouse_exited.connect(func(): b.self_modulate = Color.WHITE)
	b.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			Sfx.ui("ui_open", -10.0)
			_pick(i))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	h.add_child(_faces[i])
	_faces[i].modulate = Color.WHITE if dp.reachable(i) else Color(0.4, 0.38, 0.37)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 3)
	h.add_child(v)
	_line(v, dp.who(i) if i < Diplo.CROWN else "King Osric", 18, COLORS[i]).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var state: String = "Fallen" if i < Diplo.CROWN and not dp.alive(i) else ("No contact" if not dp.reachable(i) else (_pact_name(i, dp.d.pact[i]) if i < Diplo.CROWN else "Your liege"))
	_line(v, state, 14, Color(1.0, 0.6, 0.5) if i < Diplo.CROWN and dp.alive(i) and dp.hostile(i) else Color(0.9, 0.82, 0.66)).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if dp.reachable(i):
		v.add_child(_bar(i, 9.0, false))
	var marks := Control.new()
	marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(marks)
	marks.draw.connect(func():
		var o := Vector2(marks.size.x - 6, 10)
		if i < Diplo.CROWN and not dp.d.wish[i].is_empty():
			glyph(marks, "wish", o + Vector2(0, sin(_life * 4.0) * 1.5), 0.8, GOLD)
		elif i < Diplo.CROWN and dp.alive(i) and i in [dp.loved(), dp.hated()] and dp.reachable(Diplo.CROWN):
			glyph(marks, "crown" if i == dp.loved() else "nocrown", o, 0.7, Color(0.95, 0.78, 0.35))
		var x: float = _hover[i] if i < Diplo.CROWN else 0.0
		if absf(x) >= 0.4 and dp.alive(i):   # Vorschau: wer sich freut und wer sich ärgert
			for k in clampi(ceili(absf(x) / 7.0), 1, 3):
				var p := Vector2(marks.size.x - 8 - k * 11 + 11, marks.size.y - 30)
				var y := -5.0 if x > 0.0 else 5.0
				marks.draw_colored_polygon(PackedVector2Array([p + Vector2(-5, -y), p + Vector2(5, -y), p + Vector2(0, y)]), Color(0.5, 0.9, 0.38) if x > 0.0 else Color(1.0, 0.35, 0.25)))
	marks.name = "Marks"
	return b


## Rufbalken von Rot nach Grün; Marken zeigen, ab wo er den nächsten Vertrag unterschreibt.
func _bar(i: int, height: float, marks: bool) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height + (4.0 if marks else 0.0))
	c.mouse_filter = Control.MOUSE_FILTER_PASS if marks else Control.MOUSE_FILTER_IGNORE
	var m: float = w.diplo.mood(i)
	c.draw.connect(func():
		var r := Rect2(0, 2.0 if marks else 0.0, c.size.x, height)
		c.draw_rect(r, Color(0.06, 0.045, 0.035))
		var col := Color(0.75, 0.2, 0.15).lerp(Color(0.85, 0.7, 0.25), minf(1.0, m * 2.0)).lerp(Color(0.4, 0.72, 0.3), clampf(m * 2.0 - 1.0, 0.0, 1.0))
		var full := r.size.x - 4.0
		c.draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(full * m, height - 4.0)), col)
		c.draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(full * m, (height - 4.0) * 0.4)), Color(1, 1, 1, 0.16))
		if i < Diplo.CROWN and _hover[i] != 0.0:
			var to := clampf(m + _hover[i] / 200.0, 0.0, 1.0)
			c.draw_rect(Rect2(r.position + Vector2(2.0 + full * minf(m, to), 2), Vector2(full * absf(to - m), height - 4.0)), Color(0.75, 1.0, 0.55, 0.75) if to > m else Color(0.15, 0.02, 0.02, 0.8))
		c.draw_rect(r, Color(0.55, 0.42, 0.22), false, 1.5)
		if marks and i < Diplo.CROWN:
			for p in range(1, 4):
				var x: float = (Diplo.FOLK[i].need[p] + 100.0) / 200.0 * r.size.x
				c.draw_rect(Rect2(x - 1.5, 0, 3, height + 4.0), GOLD if w.diplo.d.pact[i] >= p else Color(0.95, 0.9, 0.8, 0.75)))
	c.name = "Bar"
	if marks and i < Diplo.CROWN:
		c.tooltip_text = "The marks: truce, trade treaty, alliance"
	return c


func _redraw() -> void:
	for c in find_children("Marks", "Control", true, false) + find_children("Bar", "Control", true, false):
		c.queue_redraw()


# ------------------------------------------------------------ Rechte Seite
func _fill_right(force: bool) -> void:
	for k in TABS.size():
		_tabs.get_child(k).set_pressed_no_signal(k == tab)
	var list: Array = w.diplo.deals(at)
	var now := hash([at, tab, w.day_count, list, list.map(func(a): return w.diplo.affordable(a.cost))])
	if not force and now == _seen:
		return
	_seen = now
	_hover = [0.0, 0.0, 0.0, 0.0]
	for c in _right.get_children():
		_right.remove_child(c)
		c.queue_free()
	match tab:
		0: _audience(list)
		1: _web()
		2: _chronicle()


func _scroller() -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_right.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 5)
	sc.add_child(v)
	return v


func _heading(parent: Node, text: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(UiStyle.label(text, 17, GOLD))
	var rule := Control.new()
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.draw.connect(func(): rule.draw_line(Vector2(0, rule.size.y * 0.55), Vector2(rule.size.x - 6, rule.size.y * 0.55), Color(0.55, 0.42, 0.22), 1.5))
	h.add_child(rule)
	parent.add_child(h)


func _audience(list: Array) -> void:
	var v := _scroller()
	if list.is_empty():
		_line(v, "Nobody there to talk to", 16, Color(0.8, 0.72, 0.58))
	for g in ["Requests", "Treaties", "Words", "Gifts", "His wares today"]:
		var some := list.filter(func(a): return a.group == g)
		if not some.is_empty():
			_heading(v, g)
		for a in some:
			v.add_child(_deal(a))


## Wer mag wen: alle fünf im Kreis, in der Mitte ihr selbst. Grün = Freunde, Rot = Feinde, Gold = eure Verträge.
func _web() -> void:
	var dp: Node = w.diplo
	_heading(_right, "Who likes whom")
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.custom_minimum_size.y = 340
	_right.add_child(c)
	c.draw.connect(func():
		var mid := c.size * 0.5 + Vector2(0, 6)
		var pos := []
		for i in 5:
			pos.append(mid + Vector2(0, -1).rotated([-1.257, 1.257, 2.513, -2.513, 0.0][i]) * Vector2(150, 140))
		var tie := func(a: Vector2, b: Vector2, good: bool, wide: float):
			var col := Color(0.45, 0.8, 0.35) if good else Color(0.9, 0.27, 0.2)
			c.draw_line(a, b, Color(0, 0, 0, 0.45), wide + 3.0, true)
			c.draw_line(a, b, col, wide, true)
			var o: Vector2 = a.lerp(b, 0.5)
			c.draw_circle(o, 10.0, Color(0.1, 0.07, 0.05))
			glyph(c, "heart" if good else "war", o, 0.55, col.lightened(0.25))
		for i in 4:
			for k in range(i + 1, 4):
				if Diplo.REL[i][k] != 0.0 and dp.alive(i) and dp.alive(k):
					tie.call(pos[i], pos[k], Diplo.REL[i][k] > 0.0, 2.0 + absf(Diplo.REL[i][k]) * 8.0)
		if dp.alive(dp.loved()):
			tie.call(pos[4], pos[dp.loved()], true, 5.0)
		if dp.alive(dp.hated()):
			tie.call(pos[4], pos[dp.hated()], false, 5.0)
		for i in 4:
			if dp.d.pact[i] > 0 and dp.alive(i):
				c.draw_dashed_line(mid, pos[i], GOLD, 2.5, 7.0)
		var font := UiStyle.body_font()
		for i in 5:
			crest(c, i, pos[i], 27.0 if i == at else 22.0, not dp.reachable(i))
			c.draw_string_outline(font, pos[i] + Vector2(-80, 43), tr(dp.who(i) if i < 4 else "King Osric"), HORIZONTAL_ALIGNMENT_CENTER, 160, 14, 5, Color(0.08, 0.05, 0.03))
			c.draw_string(font, pos[i] + Vector2(-80, 43), tr(dp.who(i) if i < 4 else "King Osric"), HORIZONTAL_ALIGNMENT_CENTER, 160, 14, COLORS[i])
		c.draw_circle(mid, 20.0, GOLD)
		c.draw_circle(mid, 18.0, Color(0.13, 0.09, 0.06))
		glyph(c, "fire", mid, 0.95, Color(1.0, 0.65, 0.25)))
	for q in [["heart", Color(0.55, 0.9, 0.45), "Friends: what helps one pleases the other"], ["war", Color(1.0, 0.42, 0.32), "Enemies: what helps one annoys the other"], ["trade", GOLD, "Your treaties"]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		_right.add_child(h)
		var g := Control.new()
		g.custom_minimum_size = Vector2(22, 20)
		g.draw.connect(func(): glyph(g, q[0], Vector2(11, 11), 0.6, q[1]))
		h.add_child(g)
		h.add_child(UiStyle.label(q[2], 14, Color(0.93, 0.86, 0.72)))


## Was man über ihn weiß und was zwischen euch geschehen ist.
func _chronicle() -> void:
	var dp: Node = w.diplo
	var v := _scroller()
	_heading(v, "What people say")
	var out := []
	if at == Diplo.CROWN:
		if dp.alive(dp.loved()):
			out.append("Favours the %s" % dp.who(dp.loved()))
			if w.tax.protects():
				out.append("You are under his protection. The %s will not attack you." % dp.who(dp.loved()))
		if dp.alive(dp.hated()):
			out.append("Despises the %s" % dp.who(dp.hated()))
	elif not dp.alive(at):
		out.append("His camp has fallen")
	else:
		if at == dp.loved():
			out.append("King Osric's favourite. Attack him, and you anger the crown.")
		elif at == dp.hated():
			out.append("Despised by King Osric. His friends pay higher taxes.")
		for k in Diplo.CROWN:
			if absf(Diplo.REL[at][k]) >= 0.2 and dp.alive(k):
				out.append(("Friend of the %s" if Diplo.REL[at][k] > 0.0 else "Enemy of the %s") % dp.who(k))
		out.append("Without a treaty he will attack you" if dp.hostile(at) else "At the moment he plans no attack")
	for t in out:
		_line(v, t, 15, Color(0.93, 0.86, 0.72)).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_heading(v, "Between you")
	if dp.d.log[at].is_empty():
		_line(v, "Nothing has happened yet", 15, Color(0.8, 0.72, 0.58)).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	for q in dp.d.log[at]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		v.add_child(h)
		var day := UiStyle.label("Day %d" % q[0], 14, GOLD)
		day.custom_minimum_size.x = 66
		h.add_child(day)
		var l := _line(h, q[1], 15, Color(0.93, 0.86, 0.72))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _deal(a: Dictionary) -> Button:
	var b := Button.new()
	var rich: bool = w.diplo.affordable(a.cost)
	b.disabled = a.why != "" or not rich
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 54)
	b.mouse_entered.connect(func():
		_hover = w.diplo.forecast(at, a.id)
		_redraw())
	b.mouse_exited.connect(func():
		_hover = [0.0, 0.0, 0.0, 0.0]
		_redraw())
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 8)
	b.add_child(h)
	var pact: int = w.diplo.d.pact[at] if at < Diplo.CROWN else 0
	var g := Control.new()
	g.custom_minimum_size.x = 34
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.draw.connect(func():
		var o := g.size * 0.5
		if a.id.begins_with("buy"):
			g.draw_set_transform(o - Vector2(16, 16), 0.0, Vector2.ONE * 0.67)
			hud._draw_icon(g, w.diplo.ware(at, int(a.id.right(1))).id)
			return
		g.draw_circle(o, 16.0, Color(0.55, 0.42, 0.22))
		g.draw_circle(o, 14.5, Color(0.45, 0.1, 0.07) if a.id == "war" else Color(0.13, 0.09, 0.06))
		glyph(g, ["truce", "trade", "help"][mini(pact, 2)] if a.id == "sign" else a.id, o, 0.78, Color(1, 0.93, 0.78)))
	h.add_child(g)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", -2)
	h.add_child(v)
	var l := _line(v, a.text, 16, Color(1, 0.6, 0.5) if a.id == "war" else Color(1, 0.95, 0.85))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var below: String = a.why if a.why != "" else (BENEFIT[mini(pact + 1, 3)] if a.id == "sign" else HINT.get(a.id, ""))
	if below != "":
		_line(v, below, 13, Color(0.95, 0.72, 0.5) if a.why != "" else Color(0.82, 0.75, 0.62)).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	for id in a.cost:
		var pic: Control = hud._coin(24)
		if id != "gold":
			pic = Control.new()
			pic.custom_minimum_size = Vector2(24, 24)
			pic.draw.connect(func():
				pic.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * 0.5)
				hud._draw_icon(pic, id))
			pic.tooltip_text = Game.item_name(id)
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(pic)
		var n := UiStyle.label(str(a.cost[id]), 16, Color(0.95, 0.92, 0.8) if w.tax.have(id) >= a.cost[id] else Color(1.0, 0.5, 0.42))
		h.add_child(n)
	if b.disabled:
		h.modulate.a = 0.6
	b.pressed.connect(func():
		if a.id == "war" and not b.has_meta("sure"):   # erst nachfragen
			b.set_meta("sure", true)
			l.text = "Really declare war?"
			return
		Sfx.ui("coin" if not a.cost.is_empty() else "ui_open", -8.0)
		_asked = _life
		w.diplo.choose(at, a.id))
	return b


# ------------------------------------------------------------ Bildnis
func _portrait(i: int, px: Vector2i, live: bool) -> SubViewportContainer:
	var vc := SubViewportContainer.new()
	vc.stretch = true
	vc.custom_minimum_size = px
	vc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.size = px
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	vc.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = COLORS[i].darkened(0.82)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = SUN[i].lerp(Color(0.6, 0.7, 0.9), 0.5)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	for q in [[Vector3(-28, 40, 0), 1.6, SUN[i]], [Vector3(-20, -150, 0), 1.5, COLORS[i].lightened(0.4)]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = q[0]
		sun.light_energy = q[1]
		sun.light_color = q[2]
		sun.shadow_enabled = live
		vp.add_child(sun)
	var back := MeshInstance3D.new()   # sein Zuhause, im Spiel aufgenommen (tests/shot_diplo_bg.gd)
	var quad := QuadMesh.new()
	quad.size = Vector2(6.4, 3.6)
	back.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = load("res://assets/ui/diplo_%d.jpg" % i)
	mat.albedo_color = Color(0.86, 0.84, 0.82)
	back.material_override = mat
	back.name = "Back"
	vp.add_child(back)
	if live and i in [2, 3]:   # Flugsand bzw. Schneefall
		var fall := CPUParticles3D.new()
		fall.amount = 70 if i == 3 else 36
		fall.lifetime = 5.0
		fall.preprocess = 5.0
		fall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		fall.emission_box_extents = Vector3(1.6, 0.9, 1.2)
		fall.position = Vector3(0, 1.9, 0)
		fall.direction = Vector3(0.3, -1, 0) if i == 3 else Vector3(1, 0.05, 0)
		fall.spread = 12.0
		fall.gravity = Vector3.ZERO
		fall.initial_velocity_min = 0.2
		fall.initial_velocity_max = 0.45
		var dot := SphereMesh.new()
		dot.radius = 0.008 if i == 3 else 0.004
		dot.height = dot.radius * 2.0
		dot.radial_segments = 6
		dot.rings = 3
		var dm := StandardMaterial3D.new()
		dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dm.albedo_color = Color.WHITE if i == 3 else Color(0.95, 0.8, 0.55)
		dot.material = dm
		fall.mesh = dot
		vp.add_child(fall)
	var fig: Node3D = load("res://assets/models/%s.glb" % FIGS[i]).instantiate()
	vp.add_child(fig)
	Rival.dress(fig, Rival.CLOTH[i] if i < Diplo.CROWN else w.tax.CLOTH, i < 2)
	AnimUtil.setup(fig, "king" if i < Diplo.CROWN else "worker")
	var sk: Skeleton3D = fig.find_children("*", "Skeleton3D", true, false)[0]
	var cam := Camera3D.new()
	cam.fov = 30.0
	vp.add_child(cam)
	if live:
		_cam = cam
		var near := CameraAttributesPractical.new()   # Hintergrund leicht unscharf
		near.dof_blur_far_enabled = true
		near.dof_blur_far_distance = 2.4
		near.dof_blur_far_transition = 1.5
		near.dof_blur_amount = 0.05
		cam.attributes = near
		_head = HeadMove.new()
		_head.bone = sk.find_bone("head")
		sk.add_child(_head)
	_aim.call_deferred(cam, fig, sk, back, live, i == Diplo.CROWN)
	return vc


## Kamera auf den Kopf richten, sobald die Haltung steht.
func _aim(cam, fig, sk, back, live: bool, crown: bool) -> void:
	if crown and is_instance_valid(sk):
		preload("res://scripts/enemy.gd").crown_on(fig, sk, 0.27)
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(cam) or not is_instance_valid(sk) or not cam.is_inside_tree():
		return
	var head: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head")).origin
	var look: Vector3 = head + (Vector3(0.16, -0.1 if not crown else -0.04, 0) if live else Vector3(0, 0.04, 0))
	cam.look_at_from_position(look + Vector3(0.3, 0.05, 1.7 if live else 1.25), look)
	back.global_position = look + (look - cam.global_position).normalized() * 3.6
	back.look_at(back.global_position * 2.0 - cam.global_position)
	if live:
		if cam == _cam:
			_look = look
	else:   # kleines Bildnis: ein Bild genügt
		await get_tree().create_timer(0.3).timeout
		if is_instance_valid(cam) and cam.is_inside_tree():
			cam.get_viewport().render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(delta: float) -> void:   # Tageszeit und Lagerbestand ändern sich, während das Menü offen ist
	_life += delta
	_push = move_toward(_push, 0.0, delta * 0.7)
	if is_instance_valid(_cam) and _look != Vector3.ZERO and is_instance_valid(_head):
		var ease_in := smoothstep(0.0, 1.0, _push)
		_cam.look_at_from_position(_look + Vector3(0.3 + sin(_life * 0.35) * 0.07, 0.05 + sin(_life * 0.27) * 0.025, 1.7 - ease_in * 0.22), _look)
		_head.t += delta
		_head.nod = move_toward(_head.nod, 0.0, delta * 0.6)
		_head.shake = move_toward(_head.shake, 0.0, delta * 0.6)
		_head.talk = move_toward(_head.talk, 1.0 if _speech.visible_ratio < 1.0 else 0.0, delta * 3.0)
	for c in _cards.get_children():
		if c.has_node("Marks"):
			c.get_node("Marks").queue_redraw()
	_t += delta
	if _t > 2.0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_t = 0.0
		if _right.find_children("*", "Button", true, false).any(func(c): return c.has_meta("sure")):
			return
		_fill_right(false)


func _flash(col: Color) -> void:
	var f := ColorRect.new()
	f.color = col
	f.set_anchors_preset(Control.PRESET_FULL_RECT)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(f)
	var tw := f.create_tween()
	tw.tween_property(f, "color:a", 0.0, 0.7)
	tw.tween_callback(f.queue_free)


## Vertrag geschlossen: Urkunde mit Siegel, das aufgedrückt wird. Krieg: die Urkunde zerreißt.
func _seal(p: int) -> void:
	var c := Control.new()
	c.size = _stage.custom_minimum_size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(c)
	var q := {"in": 0.0, "press": 0.0, "tear": 0.0}
	var who := at
	c.draw.connect(func():
		var o := Vector2(335, 150)
		for side in ([-1, 1] if p == Diplo.WAR else [0]):
			c.draw_set_transform(o + Vector2(side * 40.0 * q.tear, (1.0 - q["in"]) * -260.0 + 90.0 * q.tear * q.tear), -0.05 + side * 0.4 * q.tear)
			var pts := PackedVector2Array([Vector2(-85, -62), Vector2(85, -58), Vector2(82, 64), Vector2(-88, 60)])
			if side != 0:   # zwei Hälften mit gezackter Kante
				pts = PackedVector2Array([Vector2(side * 85, -60), Vector2(0, -60), Vector2(9, -34), Vector2(-7, -8), Vector2(8, 22), Vector2(-5, 44), Vector2(2, 62), Vector2(side * 85, 62)])
			c.draw_colored_polygon(pts, PAPER)
			for k in 4:
				c.draw_line(Vector2(-60 if side <= 0 else 14, -14 + k * 11), Vector2(60 if side >= 0 else -14, -14 + k * 11), Color(0.35, 0.25, 0.15, 0.5), 1.5)
			if side == 0:
				c.draw_string(UiStyle.title_font(), Vector2(-80, -28), tr(Diplo.PACTS[p]), HORIZONTAL_ALIGNMENT_CENTER, 160, 22, Color(0.25, 0.14, 0.07))
				if q.press > 0.0:
					var s: float = 1.0 + (1.0 - q.press) * 1.6
					c.draw_circle(Vector2(46, 38), 21.0 * s, Color(0.45, 0.05, 0.04, q.press))
					c.draw_circle(Vector2(46, 38), 17.0 * s, Color(0.68, 0.1, 0.07, q.press))
					glyph(c, "help" if p == Diplo.ALLY else "crown", o + Vector2(46, 38), 0.8 * s, Color(0.95, 0.6, 0.45, q.press)))
	var redraw := func(v: float, k: String):
		q[k] = v
		c.queue_redraw()
	var tw := c.create_tween()
	tw.tween_method(redraw.bind("in"), 0.0, 1.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if p == Diplo.WAR:
		tw.tween_callback(func(): Sfx.ui("break", -6.0))
		tw.tween_method(redraw.bind("tear"), 0.0, 1.0, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		tw.tween_method(redraw.bind("press"), 0.0, 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(func(): Sfx.ui("place", -4.0))
	tw.tween_interval(1.5)
	tw.tween_property(c, "modulate:a", 0.0, 0.5)
	tw.tween_callback(c.queue_free)
	if who != at:
		c.queue_free()


# ------------------------------------------------------------ Zeichen
## Wappenschild einer Macht.
static func crest(c: Control, i: int, o: Vector2, r: float, grey := false) -> void:
	var pts := PackedVector2Array()
	for q in [[-0.85, -0.95], [0.85, -0.95], [0.85, 0.1], [0.6, 0.62], [0.0, 1.1], [-0.6, 0.62], [-0.85, 0.1]]:
		pts.append(o + Vector2(q[0], q[1]) * r)
	var col: Color = [Color(0.62, 0.1, 0.08), Color(0.12, 0.24, 0.62), Color(0.78, 0.42, 0.06), Color(0.42, 0.56, 0.68), Color(0.36, 0.16, 0.46)][i]
	if grey:
		col = Color(0.28, 0.26, 0.25)
	c.draw_colored_polygon(pts, col)
	c.draw_colored_polygon(PackedVector2Array([pts[0], o + Vector2(0, -0.95) * r, o + Vector2(0, 1.1) * r, pts[5], pts[6]]), col.lightened(0.12))
	pts.append(pts[0])
	c.draw_polyline(pts, Color(0.85, 0.66, 0.3) if not grey else Color(0.5, 0.47, 0.44), maxf(2.0, r * 0.1), true)
	glyph(c, ["war", "tower", "sun", "snow", "crown"][i], o, r / 21.0, Color(1.0, 0.9, 0.65) if not grey else Color(0.6, 0.57, 0.54))


## Kleine Zeichen, alle um o herum, bei k = 1 etwa 24 px groß.
static func glyph(c: Control, id: String, o: Vector2, k: float, col: Color) -> void:
	var w2 := maxf(1.5, 2.4 * k)
	var P := func(list: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for q in list:
			out.append(o + Vector2(q[0], q[1]) * k)
		return out
	match id:
		"war":   # gekreuzte Schwerter
			for s in [-1, 1]:
				c.draw_line(o + Vector2(-9 * s, 9) * k, o + Vector2(9 * s, -10) * k, col, w2, true)
				c.draw_line(o + Vector2(-9.5 * s, 3) * k, o + Vector2(-3 * s, 8.5) * k, col, w2, true)
		"truce":   # Friedenszweig
			c.draw_polyline(P.call([[-9, 9], [-3, 3], [3, -3], [8, -10]]), col, w2, true)
			for q in [[-5, 5], [0, 0], [4, -5]]:
				c.draw_colored_polygon(P.call([[q[0], q[1]], [q[0] - 7, q[1] - 2], [q[0] - 5, q[1] - 7]]), col)
				c.draw_colored_polygon(P.call([[q[0], q[1]], [q[0] + 2, q[1] + 7], [q[0] + 7, q[1] + 4]]), col)
		"trade", "ease":   # Waage
			c.draw_line(o + Vector2(0, -10) * k, o + Vector2(0, 9) * k, col, w2, true)
			c.draw_line(o + Vector2(-9, -7) * k, o + Vector2(9, -7) * k, col, w2, true)
			c.draw_line(o + Vector2(-5, 10) * k, o + Vector2(5, 10) * k, col, w2, true)
			for s in [-9, 9]:
				c.draw_colored_polygon(P.call([[s - 5, 1], [s + 5, 1], [s + 2.5, 5], [s - 2.5, 5]]), col)
				c.draw_polyline(P.call([[s - 5, 1], [s, -7], [s + 5, 1]]), col, maxf(1.0, k), true)
		"help", "men":   # Schild
			c.draw_colored_polygon(P.call([[-9, -10], [9, -10], [9, 1], [5, 7], [0, 11], [-5, 7], [-9, 1]]), col)
			c.draw_line(o + Vector2(0, -8) * k, o + Vector2(0, 8) * k, Color(0.15, 0.1, 0.07, col.a), w2, true)
			c.draw_line(o + Vector2(-7, -3) * k, o + Vector2(7, -3) * k, Color(0.15, 0.1, 0.07, col.a), w2, true)
		"flatter":   # Sprechblase
			c.draw_colored_polygon(P.call([[-10, -8], [10, -8], [10, 4], [0, 4], [-5, 10], [-5, 4], [-10, 4]]), col)
			for s in [-5, 0, 5]:
				c.draw_circle(o + Vector2(s, -2) * k, 1.5 * k, Color(0.15, 0.1, 0.07))
		"gift", "gift1", "gift2", "gift3":   # Geschenk mit Schleife, bei Gold: Münzen
			if id in ["gift1", "gift2"]:
				for q in ([[0, 0]] if id == "gift1" else [[-5, 4], [5, 4], [0, -4]]):
					c.draw_circle(o + Vector2(q[0], q[1]) * k, 7.0 * k, Color(0.45, 0.3, 0.08))
					c.draw_circle(o + Vector2(q[0], q[1]) * k, 6.0 * k, Color(1.0, 0.8, 0.3))
					c.draw_arc(o + Vector2(q[0], q[1]) * k, 3.6 * k, 0, TAU, 14, Color(0.75, 0.52, 0.15), 1.2)
				return
			c.draw_rect(Rect2(o + Vector2(-9, -2) * k, Vector2(18, 12) * k), col)
			c.draw_rect(Rect2(o + Vector2(-10, -5) * k, Vector2(20, 4) * k), col.darkened(0.15))
			c.draw_line(o + Vector2(0, -5) * k, o + Vector2(0, 10) * k, Color(0.7, 0.15, 0.1), w2)
			c.draw_arc(o + Vector2(-3.5, -7) * k, 3.2 * k, 0, TAU, 12, Color(0.7, 0.15, 0.1), w2 * 0.8)
			c.draw_arc(o + Vector2(3.5, -7) * k, 3.2 * k, 0, TAU, 12, Color(0.7, 0.15, 0.1), w2 * 0.8)
		"wish":   # Ausrufezeichen
			c.draw_colored_polygon(P.call([[-3, -10], [3, -10], [1.6, 3], [-1.6, 3]]), col)
			c.draw_circle(o + Vector2(0, 8) * k, 2.4 * k, col)
		"heart":
			c.draw_circle(o + Vector2(-4, -3) * k, 5.0 * k, col)
			c.draw_circle(o + Vector2(4, -3) * k, 5.0 * k, col)
			c.draw_colored_polygon(P.call([[-8.6, -1], [8.6, -1], [0, 10]]), col)
		"crown", "nocrown":
			c.draw_colored_polygon(P.call([[-9, 7], [-10, -6], [-4.5, 0], [0, -9], [4.5, 0], [10, -6], [9, 7]]), col)
			if id == "nocrown":
				c.draw_line(o + Vector2(-10, 9) * k, o + Vector2(10, -10) * k, Color(0.9, 0.2, 0.15), w2 * 1.2, true)
		"tower":
			c.draw_colored_polygon(P.call([[-6, 11], [-6, -3], [-9, -3], [-9, -10], [-5, -10], [-5, -7], [-2, -7], [-2, -10], [2, -10], [2, -7], [5, -7], [5, -10], [9, -10], [9, -3], [6, -3], [6, 11]]), col)
			c.draw_rect(Rect2(o + Vector2(-2, 3) * k, Vector2(4, 8) * k), Color(0.1, 0.14, 0.3))
		"sun":
			c.draw_circle(o, 5.0 * k, col)
			for a in 8:
				c.draw_line(o + Vector2.from_angle(a * PI / 4) * 7.0 * k, o + Vector2.from_angle(a * PI / 4) * 11.0 * k, col, w2, true)
		"snow":
			for a in 6:
				var d := Vector2.from_angle(a * PI / 3 + PI / 6) * k
				c.draw_line(o, o + d * 11.0, col, w2 * 0.8, true)
				for s in [-0.7, 0.7]:
					c.draw_line(o + d * 6.5, o + d * 6.5 + d.rotated(s) * 4.0, col, w2 * 0.7, true)
		"fire":
			c.draw_colored_polygon(P.call([[0, -12], [5, -4], [7, 3], [4, 9], [-4, 9], [-7, 3], [-4, -3], [-2, 0]]), col)
			c.draw_colored_polygon(P.call([[0, -2], [3, 4], [1.5, 8], [-1.5, 8], [-3, 4]]), Color(1, 0.9, 0.5))
