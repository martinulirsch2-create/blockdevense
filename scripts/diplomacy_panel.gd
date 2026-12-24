extends PanelContainer
## Diplomatie-Menü (Taste J): links die drei Mächte, in der Mitte der Gesprächspartner mit Sprechblase und Rufbalken, rechts alles, was
## man ihm anbieten oder von ihm verlangen kann. Regeln und Texte liegen in diplomacy.gd.

const UiStyle := preload("res://scripts/ui_style.gd")
const Rival := preload("res://scripts/rival.gd")
const AnimUtil := preload("res://scripts/anim_util.gd")
const Diplo := preload("res://scripts/diplomacy.gd")
const COLORS := [Color(0.86, 0.3, 0.24), Color(0.4, 0.56, 0.95), Color(0.74, 0.52, 0.88)]
const GOLD := Color(1, 0.85, 0.5)
static var last := 0           # zuletzt gewählt

var hud: CanvasLayer
var w: Node
var at := 0
var say := ""                  # letzte Antwort (sonst Begrüßung)
var _cards: VBoxContainer
var _mid: VBoxContainer
var _deals: VBoxContainer
var _view: SubViewport
var _speech: Label
var _faces := []
var _t := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", UiStyle.frame(Color(0.17, 0.12, 0.08), 0.97, 18))
	z_index = 60   # über Brief und Buch oben links
	at = last
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	v.add_child(UiStyle.title("Diplomacy", 30))
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 18)
	v.add_child(row)
	_cards = VBoxContainer.new()
	_cards.custom_minimum_size.x = 250
	_cards.add_theme_constant_override("separation", 10)
	row.add_child(_cards)
	_mid = VBoxContainer.new()
	_mid.custom_minimum_size.x = 400
	_mid.add_theme_constant_override("separation", 8)
	row.add_child(_mid)
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(sc)
	_deals = VBoxContainer.new()
	_deals.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deals.add_theme_constant_override("separation", 5)
	sc.add_child(_deals)
	for i in 3:   # kleine Bildnisse: einmal gerendert
		_faces.append(_portrait(i, Vector2i(72, 84), false))
	w.diplo.changed.connect(_on_change)
	Game.inventory_changed.connect(_fill_deals)
	_pick(at)


func _on_change(answer: String) -> void:
	if answer != "":
		say = answer
	_fill()


func _pick(i: int) -> void:
	at = i
	last = i
	say = ""
	for c in _mid.get_children():
		_mid.remove_child(c)
		c.queue_free()
	var name_l := UiStyle.title("The " + w.diplo.who(i) if i < 2 else w.diplo.who(i), 24, COLORS[i])
	_mid.add_child(name_l)
	var pic := _portrait(i, Vector2i(400, 300), true)
	_mid.add_child(pic)
	var bubble := PanelContainer.new()
	bubble.add_theme_stylebox_override("panel", UiStyle.box(Color(0.9, 0.83, 0.68), Color(0.45, 0.33, 0.18)))
	bubble.custom_minimum_size.y = 84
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
	info.add_theme_constant_override("separation", 5)
	_mid.add_child(info)
	_fill()


func _fill() -> void:
	_speech.text = say if say != "" else w.diplo.greeting(at)
	for c in _cards.get_children():
		_cards.remove_child(c)
		if not c in _faces:
			for f in _faces:
				if c.is_ancestor_of(f):
					f.get_parent().remove_child(f)
			c.queue_free()
	for i in 3:
		_cards.add_child(_card(i))
	var info: VBoxContainer = _mid.get_node("Info")
	for c in info.get_children():
		info.remove_child(c)
		c.queue_free()
	if w.diplo.reachable(at):
		info.add_child(_bar(at, 16.0, true))
		_line(info, w.diplo.mood_text(at), 17, GOLD)
	for t in _facts():
		_line(info, t, 15, Color(0.93, 0.86, 0.72))
	_fill_deals()


## Was man über ihn wissen sollte.
func _facts() -> Array:
	var dp: Node = w.diplo
	var lv: int = dp.loved()
	if at == Diplo.CROWN:
		var out := ["Favours the %s" % dp.who(lv) if dp.alive(lv) else "", "Despises the %s" % dp.who(1 - lv) if dp.alive(1 - lv) else "",
			"You are under his protection. The %s will not attack you." % dp.who(lv) if w.tax.protects() and dp.alive(lv) else ""]
		return out.filter(func(s): return s != "")
	if not dp.alive(at):
		return ["His camp has fallen"]
	return ["King Osric's favourite. Attack him, and you anger the crown." if at == lv else "Despised by King Osric. His friends pay higher taxes."]


func _line(parent: Node, text: String, size: int, col: Color) -> Label:
	var l := UiStyle.label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


## Eine Macht in der Liste links: Bildnis, Name, Vertrag, Rufbalken.
func _card(i: int) -> Control:
	var b := PanelContainer.new()
	b.add_theme_stylebox_override("panel", UiStyle.box(Color(0.3, 0.21, 0.12) if i == at else Color(0.12, 0.085, 0.06), GOLD if i == at else Color(0.4, 0.3, 0.17)))
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			Sfx.ui("ui_open", -10.0)
			_pick(i))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	h.add_child(_faces[i])
	_faces[i].modulate = Color.WHITE if w.diplo.reachable(i) else Color(0.45, 0.42, 0.4)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	_line(v, w.diplo.who(i) if i < 2 else "King Osric", 18, COLORS[i]).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var state: String = "Fallen" if i < 2 and not w.diplo.alive(i) else ("No contact" if not w.diplo.reachable(i) else (Diplo.PACTS[w.diplo.d.pact[i]] if i < 2 else "Your liege"))
	_line(v, state, 14, Color(0.9, 0.82, 0.66)).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if w.diplo.reachable(i):
		v.add_child(_bar(i, 9.0, false))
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
		c.draw_rect(Rect2(r.position + Vector2(2, 2), Vector2((r.size.x - 4.0) * m, height - 4.0)), Color(0.75, 0.2, 0.15).lerp(Color(0.85, 0.7, 0.25), minf(1.0, m * 2.0)).lerp(Color(0.4, 0.72, 0.3), clampf(m * 2.0 - 1.0, 0.0, 1.0)))
		c.draw_rect(r, Color(0.55, 0.42, 0.22), false, 1.5)
		if marks and i < 2:
			for p in range(1, 4):
				var x: float = (Diplo.NEED[p] + 100.0) / 200.0 * r.size.x
				c.draw_rect(Rect2(x - 1.5, 0, 3, height + 4.0), GOLD if w.diplo.d.pact[i] >= p else Color(0.95, 0.9, 0.8, 0.75)))
	if marks and i < 2:
		c.tooltip_text = "The marks: truce, trade treaty, alliance"
	return c


func _fill_deals() -> void:
	for c in _deals.get_children():
		_deals.remove_child(c)
		c.queue_free()
	var group := ""
	var list: Array = w.diplo.deals(at)
	for g in ["Words", "Gifts", "Treaties", "His wares today", "Requests"]:
		for a in list:
			if a.group != g:
				continue
			if group != g:
				group = g
				_line(_deals, g, 17, GOLD).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			_deals.add_child(_deal(a))


func _deal(a: Dictionary) -> Button:
	var b := Button.new()
	var rich: bool = w.diplo.affordable(a.cost)
	b.disabled = a.why != "" or not rich
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 50)
	b.tooltip_text = a.why
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", -2)
	h.add_child(v)
	var l := _line(v, a.text, 16, Color(1, 0.6, 0.5) if a.id == "war" else Color(1, 0.95, 0.85))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if a.why != "":
		_line(v, a.why, 12, Color(0.95, 0.72, 0.5)).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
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
	env.ambient_light_color = Color(0.72, 0.68, 0.66)
	env.ambient_light_energy = 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	for q in [[Vector3(-28, 40, 0), 1.5, Color(1.0, 0.86, 0.68)], [Vector3(-20, -150, 0), 1.3, COLORS[i].lightened(0.3)]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = q[0]
		sun.light_energy = q[1]
		sun.light_color = q[2]
		vp.add_child(sun)
	var fig: Node3D = load("res://assets/models/king.glb" if i < 2 else "res://assets/models/worker_knight.glb").instantiate()
	vp.add_child(fig)
	Rival.dress(fig, Rival.CLOTH[i] if i < 2 else w.tax.CLOTH, i < 2)
	AnimUtil.setup(fig, "king" if i < 2 else "worker")
	var sk: Skeleton3D = fig.find_children("*", "Skeleton3D", true, false)[0]
	var cam := Camera3D.new()
	cam.fov = 30.0
	vp.add_child(cam)
	_aim.call_deferred(cam, fig, sk, live, i == Diplo.CROWN)
	return vc


## Kamera auf den Kopf richten, sobald die Haltung steht.
func _aim(cam, fig, sk, live: bool, crown: bool) -> void:
	if crown and is_instance_valid(sk):
		preload("res://scripts/enemy.gd").crown_on(fig, sk)
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(cam) or not is_instance_valid(sk) or not cam.is_inside_tree():
		return
	var head: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head")).origin
	var look: Vector3 = head + Vector3(0, -0.12 if live else 0.04, 0)
	cam.look_at_from_position(look + Vector3(0.35, 0.05, 1.75 if live else 1.25), look)


func _process(delta: float) -> void:   # Tageszeit und Lagerbestand ändern sich, während das Menü offen ist
	_t += delta
	if _t > 2.0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_t = 0.0
		if _deals.get_children().any(func(c): return c.has_meta("sure")):
			return
		_fill_deals()
