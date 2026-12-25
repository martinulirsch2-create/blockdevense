extends PanelContainer
## Dorfübersicht mit Reitern: Leute (N), Waren (H), Dorf. Zeichnet auf Pergament wie die Diplomatie;
## ein Klick auf eine Person öffnet ihr Fenster (hud.open_worker).

const UiStyle := preload("res://scripts/ui_style.gd")
const Worker := preload("res://scripts/worker.gd")
const PAPER := Color(0.9, 0.83, 0.68)
const INK := Color(0.2, 0.13, 0.07)
const SOFT := Color(0.42, 0.31, 0.2)
const GOOD := Color(0.27, 0.5, 0.16)
const WARN := Color(0.72, 0.46, 0.05)
const BAD := Color(0.7, 0.14, 0.09)
const SIZE := Vector2(1150, 588)
const TABS := [["People", "workers_menu"], ["Goods", "production"], ["Village", ""]]
const TABW := 170.0
## Berufe nach Arbeitsfeld: wer zusammengehört, steht zusammen
const FIELDS := [["Without work", [""]], ["Wood and stone", ["wood", "stone", "pitch"]], ["Food", ["farm", "hunt", "fish", "cook", "bake", "smoke", "bees"]],
	["Workshops", ["craft", "saw", "mason", "fletch", "coal", "smelt"]], ["Defence", ["ballista", "warrior", "archer", "healer"]]]
const NEED_ICON := {"hut": "hut", "house": "house", "big_house": "big_house", "well": "well", "storage": "storage", "food_storage": "food_storage", "oven": "oven", "workbench": "workbench", "watchtower": "watchtower"}

static var last := 0
static var _mask: ShaderMaterial

var hud: CanvasLayer
var w: Node
var tab := 0
var _page: Control
var _body: Control
var _head: Label
var _cards := {}      # Arbeiter -> gezeichnetes Bildnis
var _state := ""      # wer da ist und wo es klemmt: nur bei Änderung neu aufbauen
var _t := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", UiStyle.frame(Color(0.15, 0.105, 0.07), 0.98, 18))
	z_index = 60   # über Brief und Buch oben links
	var root := Control.new()
	root.custom_minimum_size = SIZE
	add_child(root)
	_page = Control.new()
	_page.size = SIZE
	_page.draw.connect(_draw_page)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_page)
	for k in TABS.size():
		var hit := Control.new()
		hit.position = Vector2(8 + k * TABW, 0)
		hit.size = Vector2(TABW - 10, 38)
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		hit.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and k != tab:
				Sfx.ui("page_turn", -12.0)
				show_tab(k))
		root.add_child(hit)
	_head = UiStyle.label("", 17, Color(1, 0.88, 0.62))
	_head.position = Vector2(8 + TABS.size() * TABW + 20, 4)
	_head.size = Vector2(SIZE.x - _head.position.x - 50, 30)
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_head)
	var x := Button.new()
	x.text = "✕"
	x.flat = true
	x.focus_mode = Control.FOCUS_NONE
	x.add_theme_font_size_override("font_size", 24)
	x.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	x.position = Vector2(SIZE.x - 38, -8)
	x.pressed.connect(func(): hud.close_menus())
	root.add_child(x)
	_body = Control.new()
	_body.position = Vector2(20, 52)
	_body.size = SIZE - Vector2(40, 66)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_body)
	show_tab(tab)
	modulate.a = 0.0
	await get_tree().process_frame
	var room := get_viewport_rect().size - Vector2(24, 24)
	var fit := Vector2.ONE * minf(1.0, minf(room.x / size.x, room.y / size.y))
	pivot_offset = size * 0.5
	position = (get_viewport_rect().size - size) * 0.5
	scale = fit * 0.97
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "modulate:a", 1.0, 0.16)
	tw.tween_property(self, "scale", fit, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.7
	if _snapshot() != _state:
		show_tab(tab)
	for k in _cards:
		if is_instance_valid(k):
			_cards[k].queue_redraw()


## Ändert sich hier etwas, wird der Reiter neu aufgebaut.
func _snapshot() -> String:
	var bits := [tab]
	match tab:
		0:
			for p in w.crew():
				bits.append([p.worker_name, p.job, trouble(p)[0]])
		1:
			bits.append([stock(), w.day_yield])
		2:
			bits.append([w.camp_progress(), int(_avg_mood()), w.heating.mode, w.heating.warm, int(w.heating.days_left() * 5.0)])
	return str(bits)


func show_tab(k: int) -> void:
	tab = k
	last = k
	_cards.clear()
	for c in _body.get_children():
		c.queue_free()
	_state = _snapshot()
	var n: int = w.crew().size()
	_head.text = tr("%d people") % n + "    " + tr("Beds %d / %d") % [mini(n, _beds()), _beds()] + "    ☺ %d %%" % int(_avg_mood())
	_page.queue_redraw()
	[_people, _goods, _village][k].call()


func _beds() -> int:
	var n := 0
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id in Game.HOUSE_BEDS and s.hp > 0:
			n += int(Game.HOUSE_BEDS[s.id])
	return n


func _avg_mood() -> float:
	var c: Array = w.crew()
	return c.reduce(func(a, p): return a + p.mood, 0.0) / maxf(1.0, c.size())


# ------------------------------------------------------------ Seite und kleine Helfer
func _draw_page() -> void:
	var c := _page
	var z := c.size
	for k in range(TABS.size()).filter(func(q): return q != tab) + [-1, tab]:
		if k == -1:
			var edge := PackedVector2Array()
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
			pts.append(Vector2(x - 12 + 24 * q / 8.0, lerpf(39, top, smoothstep(0.0, 1.0, q / 8.0))))
		for q in 9:
			pts.append(Vector2(x + TABW - 22 + 24 * q / 8.0, lerpf(top, 39, smoothstep(0.0, 1.0, q / 8.0))))
		c.draw_colored_polygon(pts, PAPER if on else Color(0.62, 0.52, 0.37))
		c.draw_polyline(pts, Color(0.55, 0.42, 0.25), 1.5, true)
		if on:
			c.draw_line(Vector2(x - 11, 39), Vector2(x + TABW + 1, 39), PAPER, 4.0)
		var key: String = "" if TABS[k][1] == "" else "  (%s)" % Game.key_text(TABS[k][1])
		c.draw_string(UiStyle.body_font(), Vector2(x + 8, top + 24), tr(TABS[k][0]) + key, HORIZONTAL_ALIGNMENT_CENTER, TABW - 26, 18, INK if on else Color(0.27, 0.19, 0.11))


func _ink(parent: Node, text: String, font: int, col := INK) -> Label:
	var l := UiStyle.label(text, font, col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _icon(parent: Node, id: String, px: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = hud.model_icon(id)
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t


func _scroll(at: Vector2, area: Vector2) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.position = at
	sc.size = area
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	sc.add_child(v)
	return v


## Tintenlinie, die nach außen dünner wird
func _rule(parent: Node, at: Vector2, length: float, down := false) -> void:
	var c := Control.new()
	c.position = at
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var to := Vector2(0, length) if down else Vector2(length, 0)
		for q in 24:
			c.draw_line(to * q / 24.0, to * (q + 1) / 24.0, Color(SOFT, 0.55 * sin(PI * (q + 0.5) / 24.0)), 1.5))
	parent.add_child(c)


static func tone(v: float) -> Color:
	return BAD if v < 0.4 else (WARN if v < 0.7 else GOOD)


## Rundes Bildnis nach Beruf (aufgenommen mit tests/shot_faces.gd)
static func face(job: String, who := "") -> Texture2D:
	var p := "res://assets/ui/faces/%s.png" % Worker.figure(job, who)
	return load(p) if ResourceLoader.exists(p) else load("res://assets/ui/faces/worker_idle.png")


static func portrait(job: String, px: float, who := "") -> TextureRect:
	if _mask == null:
		_mask = ShaderMaterial.new()
		_mask.shader = Shader.new()
		_mask.shader.code = """shader_type canvas_item;
void fragment() {
	COLOR.rgb = mix(vec3(0.36, 0.29, 0.2) * (1.25 - 0.6 * UV.y), COLOR.rgb, COLOR.a);
	COLOR.a = 1.0 - smoothstep(0.48, 0.5, length(UV - 0.5));
}"""
	var t := TextureRect.new()
	t.texture = face(job, who)
	t.material = _mask
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.custom_minimum_size = Vector2(px, px)
	t.size = Vector2(px, px)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


# ------------------------------------------------------------ Leute
## Was ihn gerade aufhält: [Text oder "", Farbe]. Das Dringendste zuerst.
static func trouble(p: Node) -> Array:
	if p.hunger < 25.0:
		return ["is hungry", BAD]
	if p.thirst < 25.0:
		return ["is thirsty", BAD]
	var act: String = p.activity()
	for s in ["needs ", "Storage full", "waits for a ", "on patrol without", "sleeps outside"]:
		if act.begins_with(s):
			return [act, BAD if s != "sleeps outside" else WARN]
	if p.job == "":
		return ["has no job yet", WARN]
	if p.mood < 40.0:
		return ["is unhappy", WARN]
	return ["", GOOD]


func _people() -> void:
	var crew: Array = w.crew()
	if crew.is_empty():
		var l := _ink(_body, "You have no workers yet. Set up a market square and build the worker trader's stall on it – he arrives one day later.", 19, SOFT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.position = Vector2(120, 180)
		l.size = Vector2(_body.size.x - 240, 100)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return
	var stuck := crew.filter(func(p): return trouble(p)[0] != "")
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 26)
	flow.add_theme_constant_override("v_separation", 10)
	_scroll(Vector2.ZERO, Vector2(760, _body.size.y)).add_child(flow)
	for f in FIELDS:
		var jobs: Array = f[1]
		var folk := crew.filter(func(p): return p.job in jobs)
		if folk.is_empty():
			continue
		folk.sort_custom(func(a, b): return [jobs.find(a.job), a.worker_name] < [jobs.find(b.job), b.worker_name])
		var v := VBoxContainer.new()
		flow.add_child(v)
		_ink(v, tr(f[0]) + "  %d" % folk.size(), 17, BAD if f[0] == "Without work" else SOFT)
		var row := HFlowContainer.new()
		var big := 1.18 if crew.size() <= 14 else 1.0
		row.custom_minimum_size.x = mini(folk.size(), 8 if big == 1.0 else 6) * 92 * big
		row.add_theme_constant_override("h_separation", 4)
		v.add_child(row)
		for p in folk:
			row.add_child(_card(p, big))
	_rule(_body, Vector2(772, 0), _body.size.y, true)
	var side := _scroll(Vector2(792, 0), Vector2(_body.size.x - 792, _body.size.y))
	_ink(side, "Needs your attention" if not stuck.is_empty() else "Everyone is at work", 19, INK if not stuck.is_empty() else GOOD)
	stuck.sort_custom(func(a, b): return trouble(a)[1] == BAD and trouble(b)[1] != BAD)
	for p in stuck:
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 50)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(func(): _open(p))
		side.add_child(b)
		var pic := portrait(p.job, 40, p.worker_name)
		pic.position = Vector2(2, 5)
		b.add_child(pic)
		var nl := _ink(b, p.worker_name, 16)
		nl.position = Vector2(52, 1)
		var tl := _ink(b, trouble(p)[0], 14, trouble(p)[1])
		tl.position = Vector2(52, 23)
		tl.size = Vector2(_body.size.x - 792 - 64, 22)
		tl.clip_text = true
		tl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.tooltip_text = trouble(p)[0]
		glow(b)


## Knopf ohne Kasten, unter der Maus nur ein warmer Schimmer.
static func glow(b: Button) -> void:
	for st in ["normal", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.55, 0.38, 0.14, 0.2)
	sb.set_corner_radius_all(22)
	b.add_theme_stylebox_override("hover", sb)


func _open(p: Node) -> void:
	if is_instance_valid(p) and p.is_alive():
		Sfx.ui("ui_open", -10.0)
		hud.open_worker(p)


## Bildnis mit Ring: der Ring füllt sich mit der Zufriedenheit; ein Zeichen, wenn etwas fehlt.
func _card(p: Node, k := 1.0) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(88, 116) * k
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(func(): _open(p))
	glow(b)
	var all := Control.new()   # alles darin wächst mit
	all.scale = Vector2(k, k)
	all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(all)
	var pic := portrait(p.job, 64, p.worker_name)
	pic.position = Vector2(12, 7)
	all.add_child(pic)
	var over := Control.new()
	over.size = Vector2(88, 116)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.draw.connect(func():
		if not is_instance_valid(p):
			return
		var o := Vector2(44, 39)
		var m: float = clampf(p.mood / 100.0, 0.0, 1.0)
		over.draw_arc(o, 34, 0, TAU, 48, Color(SOFT, 0.35), 5.0, true)
		over.draw_arc(o, 34, -PI / 2, -PI / 2 + TAU * maxf(m, 0.02), 48, tone(m), 5.0, true)
		if p.hp < p.MAX_HP * 0.95:   # verletzt: roter Bogen unten
			over.draw_arc(o, 28, PI * 0.2, PI * 0.8, 24, Color(0.2, 0.05, 0.03, 0.8), 5.0, true)
			over.draw_arc(o, 28, PI * 0.8 - PI * 0.6 * p.hp / p.MAX_HP, PI * 0.8, 24, Color(0.85, 0.2, 0.15), 3.5, true)
		var tr_: Array = trouble(p)
		if tr_[0] != "":
			over.draw_circle(o + Vector2(25, -24), 11, PAPER)
			over.draw_circle(o + Vector2(25, -24), 9.5, tr_[1])
			over.draw_string(UiStyle.body_font(), o + Vector2(15, -18), "!", HORIZONTAL_ALIGNMENT_CENTER, 20, 17, Color(1, 0.96, 0.85))
		elif int(p.sleeping) in [1, 2]:   # Mond
			over.draw_circle(o + Vector2(25, -24), 10, Color(0.2, 0.24, 0.4))
			over.draw_circle(o + Vector2(24, -24), 6, Color(1, 0.93, 0.7))
			over.draw_circle(o + Vector2(27, -26), 5.5, Color(0.2, 0.24, 0.4))
		b.tooltip_text = "%s – %s\n%s\n%s" % [p.worker_name, tr(p.JOB_NAMES[p.job]), tr(p.activity()), p.mood_lines()])
	all.add_child(over)
	_cards[p] = over
	for q in [[p.worker_name, 76, 16, INK], [p.JOB_NAMES[p.job], 96, 13, SOFT]]:
		var l := _ink(all, q[0], q[2], q[3])
		l.position = Vector2(0, q[1])
		l.size = Vector2(88, 20)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
	return b


# ------------------------------------------------------------ Waren
## Alles, was in den Lagern liegt: {Ware: Menge}
func stock() -> Dictionary:
	var out := {}
	for g in ["storages", "food_storages", "ammo_depots"]:
		for s in get_tree().get_nodes_in_group(g):
			if s.inv:
				for q in s.inv.slots:
					if not q.is_empty():
						out[q.id] = out.get(q.id, 0) + int(q.n)
	return out


func _goods() -> void:
	var have := stock()
	var days: Array = w.yield_days.slice(-6)
	days.append([w.day_count, w.day_yield])
	var ids := have.keys()
	for d in days:
		for k in d[1]:
			if not k in ids:
				ids.append(k)
	if ids.is_empty():
		var l := _ink(_body, "The storages are empty. Workers deliver wood, stone, harvest ... to the storage.", 19, SOFT)
		l.position = Vector2(0, 200)
		l.size.x = _body.size.x
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return
	var sum := func(k): return days.reduce(func(a, d): return a + int(d[1].get(k, 0)), 0)
	ids.sort_custom(func(a, b): return have.get(a, 0) + sum.call(a) * 3 > have.get(b, 0) + sum.call(b) * 3)
	var wide := _body.size.x / 2.0 - 16
	for side in 2:   # links Material, rechts Vorräte
		var x := side * (wide + 32)
		var col := _scroll(Vector2(x, 0), Vector2(wide, _body.size.y))
		var top := HBoxContainer.new()
		col.add_child(top)
		var h := _ink(top, ["Materials and gear", "Food"][side], 19)
		h.custom_minimum_size.x = 184
		var c1 := _ink(top, "In store", 13, SOFT)
		c1.custom_minimum_size.x = 76
		c1.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var c2 := _ink(top, "Delivered in the last days", 13, SOFT)
		c2.custom_minimum_size.x = 176
		c2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var c3 := _ink(top, "per day", 13, SOFT)
		c3.custom_minimum_size.x = 56
		c3.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		for k in ids:
			if (k in Game.FOOD_ITEMS) == (side == 1):
				col.add_child(_good(k, have.get(k, 0), days))
	_rule(_body, Vector2(wide + 14, 0), _body.size.y, true)


func _good(id: String, n: int, days: Array) -> Control:
	var r := HBoxContainer.new()
	r.custom_minimum_size.y = 38
	_icon(r, id, 36)
	var l := _ink(r, Game.item_name(id), 16)
	l.custom_minimum_size.x = 140
	l.clip_text = true
	var s := _ink(r, str(n), 20, INK if n > 0 else BAD)
	s.custom_minimum_size.x = 76
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var vals := days.map(func(d): return int(d[1].get(id, 0)))
	var c := Control.new()
	c.custom_minimum_size = Vector2(176, 34)
	c.tooltip_text = "\n".join(PackedStringArray(range(days.size()).map(func(q): return tr("Day %d") % days[q][0] + ": %d" % vals[q])))
	r.add_child(c)
	var full := vals.slice(0, -1)   # ohne den laufenden Tag
	var avg: float = full.reduce(func(a, v): return a + v, 0) / maxf(1.0, full.size())
	c.draw.connect(func():
		var top := maxf(1.0, vals.max())
		var x0 := 88.0 - vals.size() * 10.0
		c.draw_line(Vector2(x0 - 4, 32), Vector2(x0 + vals.size() * 20.0, 32), Color(SOFT, 0.5), 1.0)
		for q in vals.size():
			var hgt: float = 28.0 * vals[q] / top
			if vals[q] > 0:
				c.draw_rect(Rect2(x0 + q * 20, 32 - hgt, 14, hgt), Color(0.72, 0.5, 0.18) if q < vals.size() - 1 else Color(0.85, 0.7, 0.42)))
	var per := _ink(r, "%d" % roundi(avg) if avg >= 0.5 else "–", 16, SOFT)
	per.custom_minimum_size.x = 38
	per.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var a := Control.new()   # Pfeil: gestern gegen den Schnitt
	a.custom_minimum_size = Vector2(18, 34)
	var trend: float = 0.0 if full.size() < 2 or avg < 0.5 else full[-1] / avg - 1.0
	if absf(trend) > 0.15 and avg >= 1.5:
		a.draw.connect(func():
			var up := -1.0 if trend > 0.0 else 1.0
			a.draw_colored_polygon(PackedVector2Array([Vector2(3, 19 - up * 4), Vector2(15, 19 - up * 4), Vector2(9, 19 + up * 5)]), GOOD if trend > 0.0 else BAD))
	r.add_child(a)
	return r


# ------------------------------------------------------------ Dorf: Stufen, Zufriedenheit, Wärme
func _village() -> void:
	var path := Control.new()
	path.size = Vector2(_body.size.x, 118)
	path.mouse_filter = Control.MOUSE_FILTER_IGNORE
	path.draw.connect(func(): _draw_path(path))
	_body.add_child(path)
	var lv: int = w.camp_level
	var prog: Array = w.camp_progress()
	if prog.is_empty():
		var done := _ink(_body, "Your village has reached its highest level.", 19, GOOD)
		done.position = Vector2(0, 170)
		done.size.x = _body.size.x
		done.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		var next := _ink(_body, tr("What is still missing for the next level: %s") % tr(w.CAMP_LEVELS[lv].name), 19)
		next.position = Vector2(0, 124)
		next.size.x = _body.size.x
		next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var keys: Array = w.CAMP_LEVELS[lv].need.keys()
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.position = Vector2(0, 156)
		row.size.x = _body.size.x
		row.add_theme_constant_override("separation", 14)
		_body.add_child(row)
		for i in prog.size():
			row.add_child(_need(keys[i], prog[i]))
	_rule(_body, Vector2(40, 304), _body.size.x - 80)
	_mood_box(Vector2(0, 318), 700.0)
	_rule(_body, Vector2(720, 318), 196, true)
	_warm_box(Vector2(744, 318), _body.size.x - 744)


func _draw_path(c: Control) -> void:
	var f := UiStyle.body_font()
	var n: int = w.CAMP_LEVELS.size()
	var at := func(i): return Vector2(c.size.x * (0.14 + 0.72 * i / (n - 1.0)), 46)
	for i in n - 1:   # getrampelter Weg, gegangene Strecke kräftig
		var a: Vector2 = at.call(i)
		var b: Vector2 = at.call(i + 1)
		for q in 26:
			var u := q / 25.0
			var p := a.lerp(b, u) + Vector2(0, sin(u * PI * 2.0) * 7.0)
			c.draw_circle(p, 3.4, Color(0.72, 0.5, 0.18) if i + 1 < w.camp_level else Color(SOFT, 0.35))
	for i in n:
		var p: Vector2 = at.call(i)
		var got: bool = i < w.camp_level
		var now: bool = i == w.camp_level - 1
		c.draw_circle(p, 37 if now else 31, Color(0.72, 0.5, 0.18) if got else Color(0.6, 0.52, 0.4))
		c.draw_circle(p, 33 if now else 28, Color(0.98, 0.93, 0.8) if got else Color(0.8, 0.73, 0.6))
		var tx: Texture2D = hud.model_icon(["campfire", "hut", "house", "big_house"][i])
		var r := 25.0 if now else 21.0
		if tx:
			c.draw_texture_rect(tx, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1, 1, 1, 1.0 if got else 0.45))
		c.draw_string(f, p + Vector2(-100, 60), tr(w.CAMP_LEVELS[i].name), HORIZONTAL_ALIGNMENT_CENTER, 200, 19 if now else 16, INK if got else SOFT)


## Eine Bedingung: Bild im Ring, der sich füllt; fertig = grün mit Haken.
func _need(key: String, p: Array) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(124, 140)
	var frac := clampf(float(p[1]) / maxf(1.0, p[2]), 0.0, 1.0)
	c.draw.connect(func():
		var o := Vector2(62, 42)
		c.draw_arc(o, 36, 0, TAU, 48, Color(SOFT, 0.3), 6.0, true)
		if frac > 0.0:
			c.draw_arc(o, 36, -PI / 2, -PI / 2 + TAU * frac, 48, GOOD if frac >= 1.0 else Color(0.8, 0.55, 0.15), 6.0, true)
		if NEED_ICON.has(key):
			var tx: Texture2D = hud.model_icon(NEED_ICON[key])
			if tx:
				c.draw_texture_rect(tx, Rect2(o - Vector2(26, 26), Vector2(52, 52)), false)
		elif key == "mood":
			_smile(c, o, 21.0, p[1] / 100.0)
		if frac >= 1.0:
			c.draw_circle(o + Vector2(27, 25), 11, GOOD)
			c.draw_polyline(PackedVector2Array([o + Vector2(22, 25), o + Vector2(26, 29), o + Vector2(33, 20)]), Color.WHITE, 2.5, true)
		c.draw_string(UiStyle.body_font(), Vector2(0, 102), "%d / %d" % [p[1], p[2]], HORIZONTAL_ALIGNMENT_CENTER, 124, 18, GOOD if frac >= 1.0 else INK))
	if key == "workers":
		var pic := portrait("", 56)
		pic.position = Vector2(34, 14)
		pic.show_behind_parent = true
		c.add_child(pic)
	var l := _ink(c, p[0], 14, SOFT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position = Vector2(0, 106)
	l.size = Vector2(124, 36)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return c


func _smile(c: Control, o: Vector2, r: float, m: float) -> void:
	c.draw_circle(o, r, Color(0.93, 0.72, 0.25))
	for s in [-1, 1]:
		c.draw_circle(o + Vector2(s * r * 0.36, -r * 0.22), r * 0.12, INK)
	if m > 0.55:
		c.draw_arc(o + Vector2(0, r * 0.08), r * 0.5, 0.3, PI - 0.3, 16, INK, 2.5, true)
	elif m > 0.4:
		c.draw_line(o + Vector2(-r * 0.4, r * 0.42), o + Vector2(r * 0.4, r * 0.42), INK, 2.5, true)
	else:
		c.draw_arc(o + Vector2(0, r * 0.75), r * 0.5, PI + 0.4, TAU - 0.4, 16, INK, 2.5, true)


## Warum sie (un)zufrieden sind: Mittel über alle, die vier Grundbedürfnisse als Balken, Kleinigkeiten als Reihe.
func _mood_box(at: Vector2, wide: float) -> void:
	var box := Control.new()
	box.position = at
	box.size = Vector2(wide, 200)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(box)
	_ink(box, "Why they are happy – and why not", 19)
	var crew: Array = w.crew()
	if crew.is_empty():
		_ink(box, "Nobody lives here yet.", 16, SOFT).position.y = 36
		return
	var parts := {}
	var extra := {}
	for p in crew:
		var mp: Dictionary = p.mood_parts()
		for k in mp:
			parts[k] = parts.get(k, 0.0) + mp[k] / crew.size()
		var ex: Dictionary = p.mood_extras()
		for k in ex:
			extra[k] = extra.get(k, 0.0) + float(ex[k]) / crew.size()
	var i := 0
	for k in parts:
		var v: float = clampf(parts[k], 0.0, 1.0)
		var l := _ink(box, k, 16)
		l.position = Vector2(0, 34 + i * 26)
		var c := Control.new()
		c.position = Vector2(112, 32 + i * 26)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.draw.connect(func():
			c.draw_line(Vector2(6, 12), Vector2(250, 12), Color(SOFT, 0.28), 11.0)
			c.draw_circle(Vector2(6, 12), 5.5, tone(v) if v > 0.0 else Color(SOFT, 0.28))
			c.draw_circle(Vector2(250, 12), 5.5, tone(v) if v >= 0.99 else Color(SOFT, 0.28))
			c.draw_line(Vector2(6, 12), Vector2(6 + 244 * v, 12), tone(v), 11.0))
		box.add_child(c)
		i += 1
	_ink(box, "Small things that count", 14, SOFT).position = Vector2(440, 6)
	var flow := VFlowContainer.new()
	flow.position = Vector2(440, 32)
	flow.size = Vector2(wide - 440, 156)
	flow.add_theme_constant_override("h_separation", 18)
	flow.add_theme_constant_override("v_separation", 0)
	box.add_child(flow)
	var ks := extra.keys().filter(func(k): return absf(extra[k]) >= 0.5)
	ks.sort_custom(func(a, b): return extra[a] > extra[b])
	for k in ks:
		_ink(flow, "%s %s" % ["▲" if extra[k] > 0 else "▼", tr(k)], 15, GOOD if extra[k] > 0 else BAD)


func _warm_box(at: Vector2, wide: float) -> void:
	var box := Control.new()
	box.position = at
	box.size = Vector2(wide, 200)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(box)
	var hz: Node = w.heating
	_ink(box, "Heating", 19)
	var st := _ink(box, "Your workers are warm" if hz.warm else ("Your workers are FREEZING" if hz.freezing() else "Your workers are cold"), 16, GOOD if hz.warm else BAD)
	st.position = Vector2(0, 32)
	var d: float = hz.days_left()
	var c := Control.new()   # zehn Scheite = zehn Tage
	c.position = Vector2(0, 60)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		for q in 10:
			var o := Vector2(12 + q * 27, 12)
			var on := d >= q + 0.5
			c.draw_circle(o, 11, Color(0.42, 0.25, 0.11) if on else Color(SOFT, 0.25))
			if on:
				c.draw_circle(o, 8.5, Color(0.8, 0.6, 0.35))
				c.draw_arc(o, 5, 0, TAU, 16, Color(0.55, 0.36, 0.18), 1.2, true)
				c.draw_circle(o, 1.6, Color(0.55, 0.36, 0.18)))
	box.add_child(c)
	var dl := _ink(box, tr("Fuel for %d days") % int(d) if d < 100 else tr("Fuel for a long time"), 15, SOFT if d >= 3.0 else BAD)
	dl.position = Vector2(0, 88)
	var b := Button.new()
	b.text = tr("Heating: " + hz.MODES[hz.mode])
	b.focus_mode = Control.FOCUS_NONE
	b.position = Vector2(0, 122)
	b.add_theme_font_size_override("font_size", 16)
	b.tooltip_text = "Click to change what your workers burn.\n1 coal heats as long as 4 wood. They take it from the Material Storage.\nIn winter they freeze and leave without heating."
	b.pressed.connect(func():
		hz.set_mode((hz.mode + 1) % hz.MODES.size())
		Sfx.ui("ui_click")
		show_tab(2))
	box.add_child(b)
