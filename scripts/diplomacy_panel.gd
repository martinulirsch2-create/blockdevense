extends PanelContainer
## Diplomatie-Menü (Taste J): eine Macht sitzt groß in der Mitte, von ihr führen die Beziehungen strahlenförmig zu den anderen
## (Ranken = Freunde, Dornen = Feinde, Münzen = Handel). Ein Klick holt den Nächsten in die Mitte, das eigene Dorf zeigt alle Verträge.
## Neben einem Herrscher liegt sein Pergament mit Reitern: Verträge, Geschenke, Handel, Wissenswertes. Regeln und Texte: diplomacy.gd.

const UiStyle := preload("res://scripts/ui_style.gd")
const Rival := preload("res://scripts/rival.gd")
const AnimUtil := preload("res://scripts/anim_util.gd")
const Diplo := preload("res://scripts/diplomacy.gd")
const COLORS := [Color(0.9, 0.34, 0.23), Color(0.45, 0.62, 1.0), Color(0.98, 0.68, 0.24), Color(0.8, 0.92, 1.0), Color(0.78, 0.56, 0.92)]
const FIGS := ["king", "king", "trader", "worker_hunter", "worker_knight"]
const SUN := [Color(1.0, 0.86, 0.7), Color(0.95, 0.93, 0.92), Color(1.0, 0.84, 0.58), Color(0.86, 0.93, 1.0), Color(1.0, 0.83, 0.62)]
const GOLD := Color(1, 0.85, 0.5)
const PAPER := Color(0.9, 0.83, 0.68)
const INK := Color(0.2, 0.13, 0.07)
const TABS := [["Treaties", "trade"], ["Gifts", "gift"], ["Trade", "gift1"], ["About him", "book"]]
const BENEFIT := ["", "His warriors leave you alone", "He sells you goods every day", "His warriors come when you call"]
const HINT := {"flatter": "Costs nothing, but not everyone likes it", "gift": "He will remember it", "gift1": "A small sign of respect", "gift2": "Nobody overlooks this", "gift3": "Chosen for his taste",
	"wish": "Helping counts more than any gift", "war": "All treaties end at once", "help": "They fight for you for a few days", "ease": "Only once per visit of his collector", "men": "His soldiers serve you for a while"}
const SIZE := Vector2(1204, 608)
const YOU := 5                 # das eigene Dorf als sechste Figur
const BIG := 96.0              # Halbmesser in der Mitte und außen
const SMALL := 39.0
const MID := [Vector2(330, 306), Vector2(602, 320)]   # neben dem Pergament / Übersicht vom Dorf aus
const NEAR := [Vector2(-248, -62), Vector2(-206, 212), Vector2(206, 212), Vector2(248, -62), Vector2(0, -218)]   # Plätze ringsum
const WIDE := [Vector2(-400, -62), Vector2(-300, 184), Vector2(300, 184), Vector2(400, -62), Vector2(0, -232)]
const PAGE := Rect2(650, 176, 554, 432)
const TABW := 136.0
static var last := YOU           # zuletzt gewählt

var hud: CanvasLayer
var w: Node
var at := 0
var tab := 0
var say := ""                  # letzte Antwort (sonst Begrüßung)
var _root: Control
var _links: Control            # Verbindungen, hinter den Bildnissen
var _ring: Control             # Ringe, Namen und Zeichen darüber
var _side: Control             # Sprechblase und Pergament
var _hits := []
var _pos := []                 # wo die Bildnisse gerade sind (sie gleiten zu ihrem Platz)
var _rad := []
var _page: Control             # Pergament mit Reitern
var _body: Control             # Inhalt der Seite
var _speech: Label
var _stage: Control
var _faces := []
var _point := -1               # Bildnis unter der Maus: seine Verbindungen werden gezeigt
var _t := 0.0
var _life := 0.0
var _grow := 0.0               # Ranken wachsen beim Wechsel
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


## Runder Bildausschnitt.
static func _mask() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """shader_type canvas_item;
void fragment() {
	vec2 q = UV - 0.5;
	COLOR.rgb = pow(COLOR.rgb, vec3(1.4));   // kräftigere Tiefen
	COLOR.a *= 1.0 - smoothstep(0.485, 0.5, length(q));
}"""
	return m


## Platz und Größe einer Figur: die gewählte in der Mitte, das Dorf nimmt deren Platz außen ein.
func _spot(i: int) -> Vector3:
	var mid: Vector2 = MID[1 if at == YOU else 0]
	if i == at:
		return Vector3(mid.x, mid.y, BIG if at == YOU else 86.0)
	var o: Vector2 = mid + (WIDE if at == YOU else NEAR)[_slot(i)]
	return Vector3(o.x, o.y, SMALL * (1.12 if i == _point else 1.0))


func _slot(i: int) -> int:
	return at if i == YOU else i


func _name(i: int) -> String:
	return tr("Your village" if i == YOU else (w.diplo.who(i) if i < Diplo.CROWN else "King Osric"))


func _ready() -> void:
	add_theme_stylebox_override("panel", UiStyle.frame(Color(0.15, 0.105, 0.07), 0.98, 18))
	z_index = 60   # über Brief und Buch oben links
	at = last
	_root = Control.new()
	_root.custom_minimum_size = SIZE
	add_child(_root)
	_links = Control.new()
	_links.draw.connect(_draw_links)
	_ring = Control.new()
	_ring.draw.connect(_draw_ring)
	_stage = Control.new()
	_stage.size = Vector2.ONE * BIG * 2.0
	_stage.pivot_offset = _stage.size * 0.5
	for c in [_links, _ring, _stage]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_links)
	for i in 6:
		var f: Control
		if i == YOU:   # das eigene Dorf: Ausschnitt aus dem Titelbild
			f = TextureRect.new()
			f.texture = ImageTexture.create_from_image(load("res://assets/ui/menu_bg.jpg").get_image().get_region(Rect2i(720, 270, 300, 300)))
			f.self_modulate = Color(1.6, 1.5, 1.4)
			f.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			f.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:   # einmal gerendert
			f = _portrait(i, Vector2i.ONE * int(BIG * 2.0), false)
		f.material = _mask()
		f.custom_minimum_size = Vector2.ZERO
		f.size = _stage.size
		f.pivot_offset = _stage.pivot_offset
		_root.add_child(f)
		_faces.append(f)
		var to := _spot(i)
		_pos.append(Vector2(to.x, to.y))
		_rad.append(to.z)
	_root.add_child(_stage)
	_root.add_child(_ring)
	for i in 6:
		var hit := Control.new()
		hit.size = Vector2(130, 124)
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		hit.mouse_entered.connect(func(): _point = i)
		hit.mouse_exited.connect(func():
			if _point == i:
				_point = -1)
		hit.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and i != at:
				Sfx.ui("ui_open", -10.0)
				_pick(i))
		_root.add_child(hit)
		_hits.append(hit)
	_side = Control.new()
	_side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_side)
	var head := UiStyle.title("Diplomacy", 30)
	head.position = Vector2(2, -6)
	_root.add_child(head)
	var x := Button.new()
	x.text = "✕"
	x.flat = true
	x.focus_mode = Control.FOCUS_NONE
	x.add_theme_font_size_override("font_size", 24)
	x.add_theme_color_override("font_color", GOLD)
	x.position = Vector2(SIZE.x - 36, -8)
	x.pressed.connect(func(): hud.toggle_diplomacy())
	_root.add_child(x)
	var bubble := Control.new()
	bubble.position = Vector2(PAGE.position.x, 36)
	bubble.size = Vector2(PAGE.size.x, 76)
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble.draw.connect(func(): _draw_bubble(bubble))
	_side.add_child(bubble)
	_speech = _ink(bubble, "", 19)
	_speech.position = Vector2(20, 4)
	_speech.size = Vector2(PAGE.size.x - 40, 68)
	_speech.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_speech.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page = Control.new()
	_page.position = PAGE.position - Vector2(0, 38)
	_page.size = PAGE.size + Vector2(0, 38)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.draw.connect(_draw_page)
	_side.add_child(_page)
	for k in TABS.size():
		var hit := Control.new()
		hit.position = Vector2(6 + k * TABW, 0)
		hit.size = Vector2(TABW - 10, 38)
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		hit.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and k != tab:
				Sfx.ui("page_turn", -12.0)
				tab = k
				_fill_right(true))
		_page.add_child(hit)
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
		var pic: CanvasItem = _stage.get_child(0)   # sein Gesicht hellt sich auf oder läuft rot an
		pic.modulate = Color(1.5, 1.35, 1.0) if glad > 0 else Color(1.5, 0.5, 0.4)
		pic.create_tween().tween_property(pic, "modulate", Color.WHITE, 0.7)
		_speak()
	if at < Diplo.CROWN and w.diplo.d.pact[at] != _pact:
		_pact = w.diplo.d.pact[at]
		_seal(_pact)
	_fill_right(true)


func _pick(i: int) -> void:
	var was := at
	at = i
	last = i
	say = ""
	_grow = 0.0
	_hover = [0.0, 0.0, 0.0, 0.0]
	_pact = w.diplo.d.pact[i] if i < Diplo.CROWN else 0
	for c in _stage.get_children():
		_stage.remove_child(c)
		c.queue_free()
	_side.visible = i != YOU
	if i == YOU:
		return
	if was == YOU:   # das Pergament schiebt sich herein
		_side.modulate.a = 0.0
		_side.position.x = 70.0
		var tw := _side.create_tween().set_parallel()
		tw.tween_property(_side, "modulate:a", 1.0, 0.3)
		tw.tween_property(_side, "position:x", 0.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var pic := _portrait(i, Vector2i.ONE * int(BIG * 2.0), true)
	pic.material = _mask()
	_stage.add_child(pic)
	pic.size = _stage.size
	pic.modulate.a = 0.0
	pic.create_tween().tween_property(pic, "modulate:a", 1.0, 0.25).set_delay(0.25)
	_speak()
	_fill_right(true)


## Neue Zeile: Buchstabe für Buchstabe, er bewegt dabei den Kopf mit.
func _speak() -> void:
	_speech.text = say if say != "" else w.diplo.greeting(at)
	_speech.visible_ratio = 0.0
	var tw := _speech.create_tween()
	tw.tween_property(_speech, "visible_ratio", 1.0, clampf(tr(_speech.text).length() * 0.022, 0.4, 2.6))


## Ohne Vertrag, aber friedlich gestimmt: noch kein Krieg.
func _pact_name(i: int, p: int) -> String:
	return "No treaty" if p == Diplo.WAR and not w.diplo.hostile(i) else Diplo.PACTS[p]


# ------------------------------------------------------------ Oben: Bildnisse und Verbindungen
## Wie i zu k steht: > 0 Freund, < 0 Feind. Osric mag seinen Liebling und hasst den Verhassten.
func _tie(i: int, k: int) -> float:
	if i == Diplo.CROWN or k == Diplo.CROWN:
		var o := mini(i, k)
		return 0.4 if o == w.diplo.loved() else (-0.4 if o == w.diplo.hated() else 0.0)
	return Diplo.REL[i][k]


func _up(i: int) -> bool:
	return i == Diplo.CROWN or w.diplo.alive(i)


static func _trust(m: float) -> Color:
	return Color(0.8, 0.2, 0.14).lerp(Color(0.92, 0.72, 0.25), minf(1.0, m * 2.0)).lerp(Color(0.45, 0.78, 0.32), clampf(m * 2.0 - 1.0, 0.0, 1.0))


## Was die Figur in der Mitte mit k verbindet: Zeichen, Wort, Farbe und Art der Linie.
func _bond(k: int) -> Dictionary:
	var dp: Node = w.diplo
	var none := {"icon": "", "text": "", "col": Color(0.5, 0.44, 0.36), "line": "dots"}
	if at == YOU or k == YOU:   # euer Vertrag
		var i := mini(at, k)
		if not dp.reachable(i):
			return none
		if i == Diplo.CROWN:
			return {"icon": "crown", "text": "Your liege", "col": Color(0.66, 0.44, 0.82), "line": "band"}
		var p: int = dp.d.pact[i]
		if p == Diplo.WAR and not dp.hostile(i):
			return none.merged({"text": _pact_name(i, p)}, true)
		return {"icon": ["war", "truce", "trade", "help"][p], "text": Diplo.PACTS[p], "line": ["thorns", "band", "coins", "leaves"][p],
			"col": [Color(0.8, 0.2, 0.14), Color(0.62, 0.72, 0.8), Color(0.9, 0.66, 0.22), Color(0.42, 0.68, 0.28)][p]}
	var x := _tie(at, k)
	if absf(x) < 0.15 or not _up(k) or not _up(at):
		return none
	var osric := Diplo.CROWN in [at, k]
	if x > 0.0:
		return {"icon": "heart", "text": "Favourite" if osric else "Friends", "col": Color(0.42, 0.68, 0.28), "line": "leaves"}
	return {"icon": "war", "text": "Despised" if osric else "Enemies", "col": Color(0.8, 0.2, 0.14), "line": "thorns"}


func _draw_links() -> void:
	var c := _links
	var mid: Vector2 = _pos[at]
	var big: float = _rad[at]
	var tint: Color = GOLD if at == YOU else COLORS[at]
	for q in 14:   # Schein hinter der Mitte
		c.draw_circle(mid, big + 14.0 + q * 9.0, Color(tint, 0.013))
	c.draw_arc(mid, big + 34.0, 0, TAU, 96, Color(tint, 0.16), 1.5, true)
	for q in 48:
		var d := Vector2.from_angle(q * TAU / 48.0)
		c.draw_line(mid + d * (big + 34.0), mid + d * (big + (44.0 if q % 4 == 0 else 38.0)), Color(tint, 0.2), 1.5, true)
	var grown := smoothstep(0.0, 1.0, _grow)
	var font := UiStyle.body_font()
	for k in 6:
		if k == at:
			continue
		var bond := _bond(k)
		var col: Color = bond.col
		var to: Vector2 = _pos[k]
		var dir := (to - mid).normalized()
		var a := mid + dir * (big + 13.0)
		var b := to - dir * (SMALL + 9.0)
		var bow := dir.orthogonal() * (b - a).length() * 0.1 * (-1.0 if dir.x < 0.0 else 1.0)
		var n := maxi(8, int((b - a).length() / 5.0))
		var pts := PackedVector2Array()
		for q in roundi(n * grown) + 1:
			pts.append(a.bezier_interpolate(a + bow, b + bow, b, float(q) / n))
		if pts.size() < 3:
			continue
		if bond.line == "dots":
			for q in range(0, pts.size(), 3):
				c.draw_circle(pts[q], 1.8, Color(col, 0.8))
		else:
			c.draw_polyline(pts, Color(0, 0, 0, 0.5), 9.0, true)
			c.draw_polyline(pts, col.darkened(0.35), 6.0, true)
			c.draw_polyline(pts, col.lightened(0.2), 2.0, true)
		for q in range(2, pts.size() - 1, 3):
			var along := (pts[q + 1] - pts[q]).normalized()
			var side := along.orthogonal() * (1.0 if q % 2 == 0 else -1.0)
			if bond.line == "leaves":
				var o := pts[q] + side * 7.0 + along * 3.0
				c.draw_colored_polygon(PackedVector2Array([pts[q], o + along.rotated(0.9) * 4.0, o + side * 4.5 + along * 4.0, o - along.rotated(-0.5) * 3.5]), col.lightened(0.12))
			elif bond.line == "thorns":
				c.draw_colored_polygon(PackedVector2Array([pts[q] - along * 3.0, pts[q] + side * 10.0, pts[q] + along * 3.0]), col.lightened(0.05))
		if bond.line == "coins" and grown > 0.9:   # Münzen wandern hin und her
			for q in 3:
				var o: Vector2 = a.bezier_interpolate(a + bow, b + bow, b, fposmod(_life * 0.18 + q / 3.0, 1.0))
				c.draw_circle(o, 5.5, Color(0.45, 0.3, 0.08))
				c.draw_circle(o, 4.2, Color(1.0, 0.84, 0.4))
		if grown < 0.9 or bond.text == "":
			continue
		var o: Vector2 = a.bezier_interpolate(a + bow, b + bow, b, 0.5)
		if bond.icon != "":
			c.draw_circle(o, 19.0, Color(0.09, 0.06, 0.04))
			c.draw_circle(o, 16.5, col.darkened(0.45))
			c.draw_arc(o, 18.0, 0, TAU, 36, col.lightened(0.25), 2.0, true)
			glyph(c, bond.icon, o, 0.85, Color(1, 0.94, 0.8))
		var top := _slot(k) == 4   # senkrechte Linie: Wort daneben statt darunter
		var at_ := o + (Vector2(26, 6) if top else Vector2(-70 + (14.0 * signf(dir.x) if absf(dir.y) < 0.4 else 0.0), 37))
		var how := HORIZONTAL_ALIGNMENT_LEFT if top else HORIZONTAL_ALIGNMENT_CENTER
		if not top and absf(dir.y) >= 0.4:   # schräge Linie: Wort außen daneben, sonst läuft die Ranke hindurch
			at_ = o + (Vector2(26, 6) if dir.x > 0.0 else Vector2(-166, 6))
			how = HORIZONTAL_ALIGNMENT_LEFT if dir.x > 0.0 else HORIZONTAL_ALIGNMENT_RIGHT
		c.draw_string_outline(font, at_, tr(bond.text), how, 140, 16, 6, Color(0.07, 0.045, 0.03))
		c.draw_string(font, at_, tr(bond.text), how, 140, 16, col.lightened(0.45))


func _draw_ring() -> void:
	var dp: Node = w.diplo
	var c := _ring
	var font := UiStyle.body_font()
	for i in 6:
		var o: Vector2 = _pos[i]
		var r: float = _rad[i]
		var on := i == at
		var known: bool = i == YOU or dp.reachable(i)
		var wide := 7.0 if on else 5.0
		c.draw_arc(o, r + wide * 0.8, 0, TAU, 72, Color(0.07, 0.05, 0.035), wide * 1.7, true)
		if i != YOU and known and (on or at == YOU):   # Ring: wie sehr er euch vertraut, von unten im Uhrzeigersinn
			var m: float = dp.mood(i)
			c.draw_arc(o, r + wide * 0.8, PI * 0.5, PI * 0.5 + TAU * m, 72, _trust(m), wide, true)
			if i < Diplo.CROWN and absf(_hover[i]) > 0.3:   # Vorschau auf die Wahl unter der Maus
				var to := clampf(m + _hover[i] / 200.0, 0.0, 1.0)
				c.draw_arc(o, r + wide * 0.8, PI * 0.5 + TAU * minf(m, to), PI * 0.5 + TAU * maxf(m, to), 32, Color(0.85, 1.0, 0.6) if to > m else Color(0.3, 0.04, 0.03), wide, true)
		elif not on:
			c.draw_arc(o, r + wide * 0.8, 0, TAU, 72, (_bond(i).col as Color).darkened(0.1), wide * 0.7, true)
		c.draw_arc(o, r + wide * 1.7, 0, TAU, 72, GOLD if on or i == _point else Color(0.6, 0.46, 0.24), 3.0 if on else 1.8, true)
		var col: Color = GOLD if i == YOU else COLORS[i]
		if on:
			_ribbon(c, o + Vector2(0, r * 0.86), _name(i), col)
			continue
		var line := ""
		if at == YOU:
			line = dp.mood_text(i) if known else ("His camp has fallen" if i < Diplo.CROWN and not dp.alive(i) else "")
		var y := r + 34.0
		if _slot(i) == 4:   # oben: Name über dem Bildnis, darunter läuft die Verbindung
			y = -r - (36.0 if line != "" else 17.0)
		c.draw_string_outline(font, o + Vector2(-110, y), _name(i), HORIZONTAL_ALIGNMENT_CENTER, 220, 19, 6, Color(0.05, 0.03, 0.02))
		c.draw_string(font, o + Vector2(-110, y), _name(i), HORIZONTAL_ALIGNMENT_CENTER, 220, 19, col if known else col.darkened(0.4))
		if line != "":
			c.draw_string(font, o + Vector2(-110, y + 18), tr(line), HORIZONTAL_ALIGNMENT_CENTER, 220, 15, Color(0.85, 0.76, 0.6))
		if i < Diplo.CROWN and _up(i) and not dp.d.wish[i].is_empty():   # er bittet um etwas
			var q := o + Vector2(r * 0.8, -r * 0.8 + sin(_life * 4.0) * 2.0)
			c.draw_circle(q, 13.0, Color(0.35, 0.2, 0.05))
			c.draw_circle(q, 11.5, GOLD)
			glyph(c, "wish", q, 0.7, INK)
		var x: float = _hover[i] if i < Diplo.CROWN else 0.0
		if absf(x) >= 0.4 and _up(i):   # Vorschau: wer sich freut und wer sich ärgert
			var many := clampi(ceili(absf(x) / 7.0), 1, 3)
			for k in many:
				var q := o + Vector2(r + 20, 6.0 - (k - (many - 1) * 0.5) * 13.0)
				var h := -6.0 if x > 0.0 else 6.0
				c.draw_colored_polygon(PackedVector2Array([q + Vector2(-7, -h), q + Vector2(7, -h), q + Vector2(0, h)]), Color(0.5, 0.9, 0.38) if x > 0.0 else Color(1.0, 0.35, 0.25))
	if at == YOU:
		c.draw_string(font, MID[1] + Vector2(-190, 264), tr("Choose a ruler to talk to him"), HORIZONTAL_ALIGNMENT_CENTER, 380, 16, Color(0.75, 0.66, 0.5, _grow))


## Schriftband mit dem Namen, unten über dem großen Bildnis.
static func _ribbon(c: Control, o: Vector2, text: String, col: Color) -> void:
	var font := UiStyle.title_font()
	var half := maxf(84.0, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x * 0.5 + 20.0)
	var dark := col.darkened(0.68)
	for s in [-1.0, 1.0]:   # umgeschlagene Enden
		c.draw_colored_polygon(PackedVector2Array([o + Vector2(s * (half - 14), -10), o + Vector2(s * (half + 24), -8), o + Vector2(s * (half + 13), 8), o + Vector2(s * (half + 24), 24), o + Vector2(s * (half - 14), 22)]), dark.darkened(0.35))
	var pts := PackedVector2Array()
	for q in 17:
		var u := q / 8.0 - 1.0
		pts.append(o + Vector2(u * half, -18.0 + (1.0 - u * u) * 5.0))
	for q in 17:
		var u := 1.0 - q / 8.0
		pts.append(o + Vector2(u * half, 16.0 + (1.0 - u * u) * 5.0))
	c.draw_colored_polygon(pts, dark)
	pts.append(pts[0])
	c.draw_polyline(pts, Color(0.85, 0.66, 0.3), 1.8, true)
	c.draw_string(font, o + Vector2(-half, 13), text, HORIZONTAL_ALIGNMENT_CENTER, half * 2.0, 25, Color(1, 0.94, 0.82))


# ------------------------------------------------------------ Pergament
func _draw_bubble(c: Control) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER.lightened(0.12)
	sb.set_corner_radius_all(30)
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 5
	c.draw_style_box(sb, Rect2(Vector2.ZERO, c.size))
	c.draw_colored_polygon(PackedVector2Array([Vector2(30, 50), Vector2(-26, 112), Vector2(74, 74)]), sb.bg_color)   # Zipfel zeigt zu ihm hinunter


## Seite mit leicht unregelmäßigem Rand; die Reiter wachsen aus ihr heraus, der gewählte ohne Kante.
func _draw_page() -> void:
	var c := _page
	var tabs := range(TABS.size())
	tabs.erase(tab)
	for k in tabs + [-1, tab]:
		if k == -1:
			var edge := PackedVector2Array()
			var z := c.size
			for q in 41:
				edge.append(Vector2(z.x * q / 40.0, 38))
			for q in range(1, 17):
				edge.append(Vector2(z.x + sin(q * 2.7) * 1.6, 38 + (z.y - 38) * q / 16.0))
			for q in range(40, -1, -1):
				edge.append(Vector2(z.x * q / 40.0, z.y + sin(q * 1.9) * 1.8 + sin(q * 0.7) * 1.4))
			var back := edge.duplicate()
			for q in back.size():
				back[q] += Vector2(3, 5)
			c.draw_colored_polygon(back, Color(0, 0, 0, 0.35))
			c.draw_colored_polygon(edge, PAPER)
			edge.append(edge[0])
			c.draw_polyline(edge, Color(0.55, 0.42, 0.25), 1.5, true)
			continue
		var on: bool = k == tab
		var x: float = 6.0 + k * TABW
		var top := 2.0 if on else 7.0
		var pts := PackedVector2Array()
		for q in 9:   # geschwungene Schultern
			var u := q / 8.0
			pts.append(Vector2(x - 12 + 24 * u, lerpf(39, top, smoothstep(0.0, 1.0, u))))
		for q in 9:
			var u := q / 8.0
			pts.append(Vector2(x + TABW - 22 + 24 * u, lerpf(top, 39, smoothstep(0.0, 1.0, u))))
		c.draw_colored_polygon(pts, PAPER if on else Color(0.62, 0.52, 0.37))
		c.draw_polyline(pts, Color(0.55, 0.42, 0.25), 1.5, true)
		if on:
			c.draw_line(Vector2(x - 11, 39), Vector2(x + TABW + 1, 39), PAPER, 4.0)
		var ink := INK if on else Color(0.27, 0.19, 0.11)
		glyph(c, TABS[k][1], Vector2(x + 17, top + 18), 0.62, ink)
		c.draw_string(UiStyle.body_font(), Vector2(x + 31, top + 24), tr("Requests" if k == 0 and at == Diplo.CROWN else TABS[k][0]), HORIZONTAL_ALIGNMENT_LEFT, TABW - 40, 16, ink)
		if k == 1 and at < Diplo.CROWN and _up(at) and not w.diplo.d.wish[at].is_empty():
			c.draw_circle(Vector2(x + TABW - 14, top + 8), 9.0, Color(0.7, 0.12, 0.08))
			glyph(c, "wish", Vector2(x + TABW - 14, top + 8), 0.55, Color(1, 0.93, 0.78))


## Zeile in Tinte (ohne den Schatten der übrigen Menüs).
func _ink(parent: Node, text: String, font: int, col := INK) -> Label:
	var l := UiStyle.label(text, font, col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _redraw() -> void:
	_ring.queue_redraw()
	_links.queue_redraw()
	if is_instance_valid(_body):
		for c in _body.find_children("Path", "Control", true, false):
			c.queue_redraw()


func _fill_right(force: bool) -> void:
	if at == YOU:
		return
	var list: Array = w.diplo.deals(at)
	var now := hash([at, tab, w.day_count, list, list.map(func(a): return w.diplo.affordable(a.cost))])
	if not force and now == _seen:
		return
	_seen = now
	_hover = [0.0, 0.0, 0.0, 0.0]
	_page.queue_redraw()
	_ring.queue_redraw()
	if is_instance_valid(_body):
		_body.queue_free()
		_page.remove_child(_body)
	var sc := ScrollContainer.new()
	sc.position = Vector2(18, 48)
	sc.size = PAGE.size - Vector2(34, 18)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body = sc
	_page.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	sc.add_child(v)
	if tab == 3:
		_about(v)
		return
	if tab == 0 and at < Diplo.CROWN and w.diplo.reachable(at):
		v.add_child(_path())
	var some := list.filter(func(a): return a.group in [["Treaties", "Requests"], ["Words", "Gifts"], ["His wares today"]][tab] if a.id != "wish" else tab == 1)
	for a in some:
		if a.id == "wish":   # seine Bitte zuerst
			v.add_child(_deal(a))
	for a in some:
		if a.id != "wish":
			v.add_child(_deal(a))
	if some.is_empty():
		var why := "Nobody there to talk to"
		if w.diplo.reachable(at):
			why = "The king does not trade. He takes." if at == Diplo.CROWN else ("With a trade treaty he sells you goods every day" if tab == 2 else "Nothing to discuss today")
		var l := _ink(v, why, 18, Color(0.4, 0.3, 0.19))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size.y = 90
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## Der Weg zum Bündnis: vier Siegel an einem Band. Das Gold reicht so weit wie sein Vertrauen.
func _path() -> Control:
	var c := Control.new()
	c.name = "Path"
	c.custom_minimum_size = Vector2(0, 88)
	var pact: int = w.diplo.d.pact[at]
	c.draw.connect(func():
		var need: Array = Diplo.FOLK[at].need
		var along := func(rep: float) -> float:   # Ruf -> Stelle auf dem Weg (0..3)
			for p in 3:
				if rep < need[p + 1]:
					return p + clampf((rep - need[p]) / (need[p + 1] - need[p]), 0.0, 1.0)
			return 3.0
		var spot := func(u: float) -> Vector2:
			return Vector2(lerpf(0.11, 0.89, u / 3.0) * c.size.x, 30.0 + sin(u * PI) * 9.0)
		var line := func(from: float, to: float, col: Color, wide: float):
			var pts := PackedVector2Array()
			for q in 41:
				pts.append(spot.call(lerpf(from, to, q / 40.0)))
			if to - from > 0.01:
				c.draw_polyline(pts, col, wide, true)
		var rep: float = w.diplo.d.rep[at]
		var there: float = along.call(rep)
		line.call(0.0, 3.0, Color(0.55, 0.44, 0.3), 9.0)
		line.call(0.0, 3.0, Color(0.74, 0.64, 0.48), 6.0)
		line.call(0.0, there, Color(0.82, 0.55, 0.12), 6.0)
		line.call(0.0, there, Color(1.0, 0.82, 0.4), 2.0)
		if _hover[at] > 0.0:
			line.call(there, along.call(minf(100.0, rep + _hover[at])), Color(0.4, 0.62, 0.2), 6.0)
		elif _hover[at] < 0.0:
			line.call(along.call(maxf(-100.0, rep + _hover[at])), there, Color(0.65, 0.15, 0.1), 6.0)
		for p in 4:
			var o: Vector2 = spot.call(float(p))
			var on := p == pact
			var ready_: bool = p == pact + 1 and rep >= need[p]
			var r := 21.0 if on else 17.0
			if ready_:   # könnte jetzt unterschrieben werden: pulsiert
				c.draw_circle(o, r + 5.0 + sin(_life * 4.0) * 2.0, Color(0.95, 0.7, 0.2, 0.45))
			c.draw_circle(o, r + 2.0, Color(0.42, 0.3, 0.14))
			c.draw_circle(o, r, (Color(0.6, 0.13, 0.09) if w.diplo.hostile(at) else Color(0.45, 0.36, 0.24)) if on and p == 0 else (Color(0.3, 0.46, 0.2) if on else (Color(0.85, 0.62, 0.22) if p < pact or ready_ else Color(0.68, 0.58, 0.43))))
			glyph(c, ["war", "truce", "trade", "help"][p], o, 0.95 if on else 0.72, Color(1, 0.95, 0.82) if on or p < pact or ready_ else Color(0.42, 0.32, 0.2))
			c.draw_string(UiStyle.body_font(), Vector2(o.x - 90, 78), tr(_pact_name(at, p)), HORIZONTAL_ALIGNMENT_CENTER, 180, 17 if on else 15, INK if on else Color(0.42, 0.32, 0.2)))
	return c


## Was man über ihn weiß und was zwischen euch geschehen ist.
func _about(v: VBoxContainer) -> void:
	var dp: Node = w.diplo
	var soft := Color(0.36, 0.26, 0.16)
	var row := func(icon: String, title: String, text: String, col: Color):
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		v.add_child(h)
		var g := Control.new()
		g.custom_minimum_size = Vector2(28, 26)
		g.draw.connect(func(): glyph(g, icon, Vector2(14, 13), 0.72, col))
		h.add_child(g)
		if title != "":
			var t := _ink(h, title, 17, col)
			t.autowrap_mode = TextServer.AUTOWRAP_OFF
			t.custom_minimum_size.x = 112
		var l := _ink(h, text, 16, INK)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.call("fire", "", Diplo.FOLK[at].title if at < Diplo.CROWN else "Your liege, lord of this land", soft)
	if dp.reachable(at):
		row.call("heart", "", dp.mood_text(at), Color(0.6, 0.14, 0.1))
	if at < Diplo.CROWN and dp.alive(at):
		for k in 2:
			var q: Array = Diplo.FOLK[at].traits[k]
			row.call(["crown", "tower"][k], q[0], q[1], COLORS[at].darkened(0.5))
	if at == Diplo.CROWN:
		if dp.alive(dp.loved()):
			row.call("heart", "", "Favours the %s" % dp.who(dp.loved()), Color(0.3, 0.46, 0.2))
			if w.tax.protects():
				row.call("help", "", "You are under his protection. The %s will not attack you." % dp.who(dp.loved()), Color(0.3, 0.46, 0.2))
		if dp.alive(dp.hated()):
			row.call("war", "", "Despises the %s" % dp.who(dp.hated()), Color(0.6, 0.14, 0.1))
	elif not dp.alive(at):
		row.call("war", "", "His camp has fallen", Color(0.6, 0.14, 0.1))
	else:
		if at == dp.loved():
			row.call("crown", "", "King Osric's favourite. Attack him, and you anger the crown.", Color(0.65, 0.45, 0.08))
		elif at == dp.hated():
			row.call("nocrown", "", "Despised by King Osric. His friends pay higher taxes.", Color(0.65, 0.45, 0.08))
		row.call("war" if dp.hostile(at) else "truce", "", "Without a treaty he will attack you" if dp.hostile(at) else "At the moment he plans no attack", Color(0.6, 0.14, 0.1) if dp.hostile(at) else Color(0.3, 0.46, 0.2))
	for q in dp.d.log[at]:
		row.call("book", "Day %d" % q[0], q[1], soft)


## Ein Angebot als Zeile: Zeichen, Text, Preis. Kein Kasten, unter der Maus ein weicher Schein.
func _deal(a: Dictionary) -> Button:
	var b := Button.new()
	b.disabled = a.why != "" or not w.diplo.affordable(a.cost)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 50)
	for k in ["normal", "disabled", "focus"]:
		b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	var glow := StyleBoxFlat.new()
	glow.bg_color = Color(0.75, 0.5, 0.15, 0.28) if a.id != "war" else Color(0.7, 0.15, 0.1, 0.22)
	glow.set_corner_radius_all(25)
	b.add_theme_stylebox_override("hover", glow)
	b.add_theme_stylebox_override("pressed", glow)
	b.mouse_entered.connect(func():
		_hover = w.diplo.forecast(at, a.id)
		_redraw())
	b.mouse_exited.connect(func():
		_hover = [0.0, 0.0, 0.0, 0.0]
		_redraw())
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 0)
	h.offset_left = 6
	h.offset_right = -16
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 10)
	b.add_child(h)
	var pact: int = w.diplo.d.pact[at] if at < Diplo.CROWN else 0
	var g := Control.new()
	g.custom_minimum_size.x = 38
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.draw.connect(func():
		var o := g.size * 0.5
		if a.id.begins_with("buy"):
			g.draw_set_transform(o - Vector2(18, 18), 0.0, Vector2.ONE * 0.75)
			hud._draw_icon(g, w.diplo.ware(at, int(a.id.right(1))).id)
			return
		g.draw_circle(o, 18.0, Color(0.42, 0.3, 0.14))
		g.draw_circle(o, 16.0, Color(0.6, 0.13, 0.09) if a.id == "war" else Color(0.24, 0.16, 0.09))
		glyph(g, ["truce", "trade", "help"][mini(pact, 2)] if a.id == "sign" else a.id, o, 0.82, Color(1, 0.93, 0.78)))
	h.add_child(g)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", -1)
	h.add_child(v)
	var l := _ink(v, a.text, 18, Color(0.6, 0.12, 0.08) if a.id == "war" else INK)
	var below: String = a.why if a.why != "" else (BENEFIT[mini(pact + 1, 3)] if a.id == "sign" else HINT.get(a.id, ""))
	if below != "":
		_ink(v, below, 14, Color(0.62, 0.25, 0.1) if a.why != "" else Color(0.42, 0.32, 0.2))
	for id in a.cost:
		var pic: Control = hud._coin(26)
		if id != "gold":
			pic = Control.new()
			pic.custom_minimum_size = Vector2(28, 28)
			pic.draw.connect(func():
				pic.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * 0.58)
				hud._draw_icon(pic, id))
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(pic)
		var n := _ink(h, str(a.cost[id]), 18, INK if w.tax.have(id) >= a.cost[id] else Color(0.7, 0.12, 0.08))
		n.autowrap_mode = TextServer.AUTOWRAP_OFF
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if b.disabled:
		h.modulate.a = 0.55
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
	quad.size = Vector2(6.8, 3.83)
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
		preload("res://scripts/enemy.gd").crown_on(fig, sk, 0.23)
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(cam) or not is_instance_valid(sk) or not cam.is_inside_tree():
		return
	var head: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head")).origin
	var look: Vector3 = head + (Vector3(0, -0.1 if not crown else -0.03, 0) if live else Vector3(0, 0.04, 0))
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
	_grow = minf(1.0, _grow + delta * 1.8)
	for i in 6:
		var to := _spot(i)
		_pos[i] = _pos[i].lerp(Vector2(to.x, to.y), 1.0 - exp(-delta * 9.0))
		_rad[i] = lerpf(_rad[i], to.z, 1.0 - exp(-delta * 9.0))
		_faces[i].position = _pos[i] - _faces[i].pivot_offset
		_faces[i].scale = Vector2.ONE * _rad[i] / BIG
		_faces[i].modulate = Color.WHITE if i == YOU or w.diplo.reachable(i) else Color(0.42, 0.4, 0.39)
		_hits[i].position = _pos[i] - Vector2(65, 52)
	_stage.position = _pos[at] - _stage.pivot_offset
	_stage.scale = Vector2.ONE * _rad[at] / BIG
	_redraw()
	_t += delta
	if _t > 2.0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_t = 0.0
		if at == YOU or _body.find_children("*", "Button", true, false).any(func(c): return c.has_meta("sure")):
			return
		_fill_right(false)


## Vertrag geschlossen: Urkunde mit Siegel, das aufgedrückt wird. Krieg: die Urkunde zerreißt.
func _seal(p: int) -> void:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(c)
	var q := {"in": 0.0, "press": 0.0, "tear": 0.0}
	var who := at
	c.draw.connect(func():
		var o := MID[0] + Vector2(150, 100)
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
					glyph(c, "help" if p == Diplo.ALLY else "crown", Vector2(46, 38), 0.8 * s, Color(0.95, 0.6, 0.45, q.press)))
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
		"book":   # aufgeschlagenes Buch
			c.draw_colored_polygon(P.call([[-11, -6], [-5, -8], [0, -5], [0, 8], [-5, 5], [-11, 7]]), col)
			c.draw_colored_polygon(P.call([[11, -6], [5, -8], [0.8, -5], [0.8, 8], [5, 5], [11, 7]]), col.lightened(0.15))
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
		"fire", "strike":
			c.draw_colored_polygon(P.call([[0, -12], [5, -4], [7, 3], [4, 9], [-4, 9], [-7, 3], [-4, -3], [-2, 0]]), col)
			c.draw_colored_polygon(P.call([[0, -2], [3, 4], [1.5, 8], [-1.5, 8], [-3, 4]]), Color(1, 0.9, 0.5))
