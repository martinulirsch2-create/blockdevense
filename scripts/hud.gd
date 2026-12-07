extends CanvasLayer
const UiStyle := preload("res://scripts/ui_style.gd")
const Inv := preload("res://scripts/inv.gd")
## HUD: Fadenkreuz, Hotbar, Status, Aufträge, Interaktionshinweis,
## Dialogfeld (nur wenn jemand spricht), Randmeldungen, Ansagen,
## Inventar (Tab) und Baumenü (F), Lebenskugel mit Ausdauerring,
## roter Bildschirmrand bei Treffern und wenig Leben.

const ICON_COLORS := {
	"stick": Color(0.6, 0.42, 0.22), "pebble": Color(0.62, 0.62, 0.6), "wood": Color(0.5, 0.31, 0.14),
	"stone": Color(0.47, 0.47, 0.5), "iron": Color(0.78, 0.8, 0.85), "axe": Color(0.55, 0.38, 0.2),
	"pickaxe": Color(0.5, 0.5, 0.52), "bow": Color(0.5, 0.33, 0.15), "sword": Color(0.62, 0.46, 0.26), "wood_block": Color(0.55, 0.38, 0.2), "stone_block": Color(0.5, 0.5, 0.52), "palisade": Color(0.5, 0.34, 0.17), "spikes": Color(0.55, 0.4, 0.22), "workbench": Color(0.55, 0.37, 0.19), "arrow": Color(0.6, 0.45, 0.25),
	"dirt_block": Color(0.45, 0.32, 0.2), "stone_wall": Color(0.52, 0.52, 0.54), "rampart": Color(0.56, 0.56, 0.58), "ladder": Color(0.55, 0.38, 0.2),
}
const HURT_SHADER := """
shader_type canvas_item;
uniform float vignette = 0.0;
uniform float flash = 0.0;
void fragment() {
	vec2 uv = UV - 0.5;
	float d = length(uv * vec2(1.0, 0.75)) * 1.7;
	float edge = smoothstep(0.45, 1.05, d);
	float a = clamp(edge * vignette + flash * (0.18 + 0.55 * edge), 0.0, 0.85);
	COLOR = vec4(0.7, 0.0, 0.0, a);
}
"""

var prompt: Label
var gold: Label
var quest: Label
var status: Label
var msg_panel: PanelContainer
var msg: Label
var msg_timer := 0.0
var feed: VBoxContainer
var banner: Label
var banner_timer := 0.0
var alert: Label
var alert_timer := 0.0
var hotbar_slots: Array[PanelContainer] = []
var hotbar_box: HBoxContainer
var inv_hotbar_spot: VBoxContainer   # hier sitzt die Hotbar, solange das Inventar offen ist
var inv_panel: PanelContainer
var inv_grid: GridContainer
var inv_info: Label
var build_panel: PanelContainer
var build_list: VBoxContainer
var build_cat := "Blöcke"
var cats_box: VBoxContainer
var orb: Control
var hurt: ColorRect
var hurt_flash := 0.0
var time := 0.0
var clock: Label


func _ready() -> void:
	_make_hurt_overlay()
	_make_chat()
	var cross := _label("+", 28)
	_place(cross, Control.PRESET_CENTER, -20, -20, 20, 20)
	cross.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cross.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Kreis ums Fadenkreuz: Nachladen (Geschütz, Bogen) und wie weit der Bogen gespannt ist
	cd_ring = Control.new()
	cd_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(cd_ring, Control.PRESET_CENTER, -1, -1, 1, 1)
	cd_ring.draw.connect(_draw_cd_ring)
	add_child(cd_ring)

	prompt = _label("", 20)
	_place(prompt, Control.PRESET_CENTER, -250, 30, 250, 70)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	gold = _label("", 20)
	gold.position = Vector2(16, 12)
	clock = _label("", 17)
	clock.position = Vector2(16, 40)

	quest = _label("", 18)
	_place(quest, Control.PRESET_TOP_RIGHT, -376, 12, -16, 400)
	quest.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	compass = Control.new()
	_place(compass, Control.PRESET_CENTER_TOP, -COMPASS_W / 2, 10, COMPASS_W / 2, 52)
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass.draw.connect(_draw_compass)
	add_child(compass)

	boss_bar = Control.new()
	_place(boss_bar, Control.PRESET_CENTER_TOP, -260, 112, 260, 150)
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar.draw.connect(_draw_boss_bar)
	add_child(boss_bar)

	status = _label("", 20)
	_place(status, Control.PRESET_CENTER_TOP, -250, 60, 250, 110)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	banner = _label("", 38)
	banner.add_theme_font_override("font", UiStyle.title_font())
	banner.add_theme_constant_override("outline_size", 6)
	banner.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.03))
	_place(banner, Control.PRESET_CENTER_TOP, -450, 130, 450, 230)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_color_override("font_color", Color(1, 0.85, 0.5))

	alert = _label("", 22)
	_place(alert, Control.PRESET_CENTER_TOP, -400, 100, 400, 132)
	alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	alert.add_theme_color_override("font_color", Color(1, 0.35, 0.3))
	alert.modulate.a = 0.0

	feed = VBoxContainer.new()
	_place(feed, Control.PRESET_BOTTOM_RIGHT, -440, -330, -16, -100)
	feed.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	feed.alignment = BoxContainer.ALIGNMENT_END
	add_child(feed)

	_make_dialog()
	_make_hotbar()
	_make_inventory()
	_make_build_menu()
	_make_orb()

	Game.inventory_changed.connect(_refresh)
	Game.quest_changed.connect(_refresh)
	Game.status_changed.connect(_refresh)
	Game.hotbar_changed.connect(_refresh)
	Game.message.connect(_on_message)
	Game.notified.connect(_on_notify)
	Game.announced.connect(_on_announce)
	Game.alerted.connect(_on_alert)
	Game.player_hit.connect(_on_player_hit)
	_refresh()


# ------------------------------------------------------------ Bausteine
func _label(text: String, size: int, parent: Node = self) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	if parent:
		parent.add_child(l)
	return l


func _place(c: Control, preset: Control.LayoutPreset, l: float, t: float, r: float, b: float) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b


func _style(bg: Color, border := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_content_margin_all(10)
	sb.set_corner_radius_all(2)   # kantig wie geschmiedetes Eisen
	if border.a > 0:
		sb.border_color = border
		sb.set_border_width_all(3)
		sb.shadow_color = Color(0, 0, 0, 0.3)
		sb.shadow_size = 2
	return sb


## Überschrift in gebrochener Schrift (mittelalterlich).
func _title(text: String, size: int, parent: Node = self) -> Label:
	var l := _label(text, size, parent)
	l.add_theme_font_override("font", UiStyle.title_font())
	l.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	return l


func _panel(w: float, h: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiStyle.frame(Color(0.17, 0.12, 0.08), 0.96, 16))
	_place(p, Control.PRESET_CENTER, -w / 2, -h / 2, w / 2, h / 2)
	add_child(p)
	p.hide()
	return p


func _make_dialog() -> void:
	msg_panel = PanelContainer.new()
	msg_panel.add_theme_stylebox_override("panel", UiStyle.frame(Color(0.2, 0.15, 0.1), 0.85, 12))
	_place(msg_panel, Control.PRESET_CENTER_BOTTOM, -250, -150, 250, -108)
	msg_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(msg_panel)
	msg = Label.new()
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.add_theme_font_size_override("font_size", 15)
	msg_panel.add_child(msg)
	msg_panel.hide()


func _make_hotbar() -> void:
	var box := HBoxContainer.new()
	hotbar_box = box
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	_place_hotbar_bottom()
	for i in Game.HOTBAR_SIZE:
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(78, 60)
		var idx: int = i
		# Symbol statt Text: Nummer oben links, Anzahl unten rechts, Name als Tooltip
		var inner := Control.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(inner)
		var icon := Control.new()
		icon.name = "Icon"
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_place(icon, Control.PRESET_CENTER, -24, -24, 24, 24)
		icon.draw.connect(func():
			if Game.hotbar[idx] != "":
				_draw_icon(icon, Game.hotbar[idx])
				_draw_wear(icon, Game.hotbar[idx]))
		inner.add_child(icon)
		var num := Label.new()
		num.text = str(i + 1)
		num.add_theme_font_size_override("font_size", 11)
		num.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
		num.position = Vector2(-2, -8)
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(num)
		var cnt := Label.new()
		cnt.name = "Count"
		cnt.add_theme_font_size_override("font_size", 13)
		cnt.add_theme_constant_override("outline_size", 4)
		cnt.add_theme_color_override("font_outline_color", Color.BLACK)
		cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_place(cnt, Control.PRESET_BOTTOM_RIGHT, -40, -16, 4, 6)
		cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(cnt)
		box.add_child(slot)
		hotbar_slots.append(slot)
		slot.gui_input.connect(func(ev):
			# Shift+Linksklick: zurück ins Inventar
			if Game.ui_open and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and ev.shift_pressed:
				Game.clear_hotbar_slot(idx))
		slot.set_drag_forwarding(
			func(_p): return _drag_data(slot, Game.hotbar[idx], idx) if Game.ui_open else null,
			func(_p, d): return d is Dictionary and d.has("id"),
			func(_p, d): _drop_on_slot(idx, d))


## Hotbar am unteren Bildschirmrand.
func _place_hotbar_bottom() -> void:
	var w := Game.HOTBAR_SIZE * 84
	_place(hotbar_box, Control.PRESET_CENTER_BOTTOM, -w / 2, -96, w / 2, -36)


## Offenes Inventar: die Hotbar rutscht unten ins Inventarfenster (nichts liegt übereinander);
## beim Schließen kommt sie wieder an den Bildschirmrand.
func _dock_hotbar(into_inventory: bool) -> void:
	var parent: Node = inv_hotbar_spot if into_inventory else self
	if hotbar_box.get_parent() == parent:
		return
	hotbar_box.get_parent().remove_child(hotbar_box)
	parent.add_child(hotbar_box)
	if into_inventory:
		hotbar_box.set_anchors_preset(Control.PRESET_TOP_LEFT)
		hotbar_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	else:
		_place_hotbar_bottom()


func _make_inventory() -> void:
	inv_panel = _panel(820, 600)
	inv_panel.visibility_changed.connect(func(): _dock_hotbar(inv_panel.visible))
	# Aus der Hotbar zurück ins Inventar ziehen = Platz leeren; Rüstung ablegen
	inv_panel.set_drag_forwarding(Callable(),
		func(_p, d): return d is Dictionary and (d.has("from") or d.has("gear")),
		func(_p, d):
			if d.has("gear"):
				Game.unequip_player(d.gear)
			else:
				Game.clear_hotbar_slot(d.from)
			_refresh_inventory())
	var v := VBoxContainer.new()
	inv_panel.add_child(v)
	# Reiter: Inventar | Fähigkeiten
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 8)
	v.add_child(tabs)
	var group := ButtonGroup.new()
	for tab in [["items", "Inventar"], ["skills", "Fähigkeiten"]]:
		var b := Button.new()
		b.text = tab[1]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = tab[0] == inv_tab
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(150, 36)
		b.add_theme_font_size_override("font_size", 18)
		var tid: String = tab[0]
		b.pressed.connect(func(): inv_tab = tid; _refresh_inventory())
		tabs.add_child(b)
	inv_items = VBoxContainer.new()
	inv_items.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(inv_items)
	inv_grid = GridContainer.new()
	inv_grid.columns = 6
	inv_grid.add_theme_constant_override("h_separation", 8)
	inv_grid.add_theme_constant_override("v_separation", 8)
	var center := CenterContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	# viele Sachen: im Raster scrollen (Mausrad), 3 Reihen sind immer zu sehen
	var inv_scroll := ScrollContainer.new()
	inv_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inv_scroll.custom_minimum_size.y = 3 * 92 + 2 * 8 + 4
	inv_scroll.add_child(inv_grid)
	row.add_child(inv_scroll)
	inv_gear = VBoxContainer.new()
	inv_gear.add_theme_constant_override("separation", 6)
	row.add_child(inv_gear)
	center.add_child(row)
	inv_items.add_child(center)
	# Hotbar (beim Öffnen hierher verschoben): hineinziehen, herausziehen, tauschen
	inv_hotbar_spot = VBoxContainer.new()
	inv_hotbar_spot.add_theme_constant_override("separation", 2)
	var hl := _label("Hotbar", 14, inv_hotbar_spot)
	hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hl.modulate.a = 0.7
	inv_items.add_child(inv_hotbar_spot)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	inv_items.add_child(bottom)
	inv_info = _label("", 16, bottom)
	inv_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inv_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sort_b := Button.new()
	sort_b.text = "Sortieren"
	sort_b.focus_mode = Control.FOCUS_NONE
	sort_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sort_b.pressed.connect(func():
		Game.sort_inventory()
		_refresh_inventory())
	bottom.add_child(sort_b)
	bottom.add_child(_make_trash())
	inv_skills = VBoxContainer.new()
	inv_skills.add_theme_constant_override("separation", 6)
	inv_skills.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(inv_skills)
	inv_hint = _label("", 14, v)
	inv_hint.modulate.a = 0.6
	Game.skill_up.connect(func(_id, _lv):
		if inv_panel.visible and inv_tab == "skills":
			_refresh_inventory())


var inv_tab := "items"
var inv_gear: VBoxContainer


## Rüstungsplätze des Spielers: hineinziehen legt an, herausziehen oder Shift+Klick legt ab.
func _build_player_gear() -> void:
	for c in inv_gear.get_children():
		c.queue_free()
	for slot in ["head", "chest", "legs", "feet", "ring1", "ring2"]:
		var id: String = Game.player_gear[slot]
		var t := Panel.new()
		t.custom_minimum_size = Vector2(70, 70)
		t.add_theme_stylebox_override("panel", _style(Color(0.16, 0.14, 0.12) if id != "" else Color(0.1, 0.09, 0.08, 0.8), Color(0.6, 0.5, 0.3) if id != "" else Color(0.3, 0.25, 0.18)))
		t.tooltip_text = (Game.item_name(id) + ("\n" + Game.RINGS[id].desc if id in Game.RINGS else "")) if id != "" else Game.GEAR_NAMES[slot]
		if slot.begins_with("ring"):   # Ringplätze: kleiner, golden umrandet
			t.custom_minimum_size = Vector2(70, 46)
			t.add_theme_stylebox_override("panel", _style(Color(0.16, 0.14, 0.12) if id != "" else Color(0.1, 0.09, 0.08, 0.8), Color(0.85, 0.7, 0.3) if id != "" else Color(0.45, 0.38, 0.2)))
		var sl: String = slot
		if id != "":
			var icon := Control.new()
			_place(icon, Control.PRESET_CENTER, -24, -24, 24, 24)
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.draw.connect(_draw_icon.bind(icon, id))
			t.add_child(icon)
		else:
			var l := _label(Game.GEAR_NAMES[slot], 12, t)
			l.modulate.a = 0.4
			l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.set_drag_forwarding(
			func(_p):
				if Game.player_gear[sl] == "":
					return null
				t.set_drag_preview(_tile(Game.player_gear[sl], 0))
				return {"id": Game.player_gear[sl], "gear": sl},
			func(_p, d): return d is Dictionary and d.has("id") and not d.has("gear") and Game.player_slot_ok(d.id, sl),
			func(_p, d):
				Game.equip_player(d.id, sl)
				_refresh_inventory())
		t.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and ev.shift_pressed:
				Game.unequip_player(sl)
				_refresh_inventory())
		inv_gear.add_child(t)
var inv_items: VBoxContainer
var inv_skills: VBoxContainer
var inv_hint: Label


## Mülleimer: Gegenstand hineinziehen = wegwerfen (der ganze Stapel).
func _make_trash() -> Control:
	var t := Panel.new()
	t.custom_minimum_size = Vector2(64, 64)
	t.tooltip_text = "Mülleimer: Gegenstand hierher ziehen, um ihn wegzuwerfen"
	t.add_theme_stylebox_override("panel", _style(Color(0.16, 0.1, 0.08), Color(0.6, 0.3, 0.22)))
	var icon := Control.new()
	_place(icon, Control.PRESET_FULL_RECT, 0, 0, 0, 0)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(func():
		var m := Color(0.7, 0.72, 0.75)
		icon.draw_colored_polygon(PackedVector2Array([Vector2(18, 22), Vector2(46, 22), Vector2(43, 54), Vector2(21, 54)]), m.darkened(0.2))
		for x in [25, 32, 39]:
			icon.draw_line(Vector2(x, 27), Vector2(x, 50), m.darkened(0.5), 2)
		icon.draw_rect(Rect2(15, 16, 34, 5), m)
		icon.draw_rect(Rect2(27, 11, 10, 5), m))
	t.add_child(icon)
	t.set_drag_forwarding(Callable(),
		func(_p, d): return d is Dictionary and d.has("id"),
		func(_p, d): _trash(d))
	return t


func _trash(d: Dictionary) -> void:
	var id: String = d.id
	if Game.count(id) > 0:
		var n := Game.count(id)
		Game.remove_items({id: n})
		Game.notify("%d %s weggeworfen" % [n, Game.item_name(id)])
	elif d.has("from"):   # Bauplan aus der Hotbar: nur den Platz leeren
		Game.clear_hotbar_slot(d.from)
	_refresh_inventory()


## Reiter "Fähigkeiten": jede Fähigkeit mit Stufe (1-100), Fortschritt und Wirkung.
func _build_skills() -> void:
	for c in inv_skills.get_children():
		c.queue_free()
	var head := _label("Du wirst besser, indem du es tust: jeder Hieb, jeder Fang, jeder Spatenstich zählt.", 15, inv_skills)
	head.modulate.a = 0.8
	for sid in Game.SKILLS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		inv_skills.add_child(row)
		var nl := _label(Game.SKILLS[sid].name, 17, row)
		nl.custom_minimum_size.x = 140
		nl.add_theme_color_override("font_color", Color(1, 0.92, 0.75))
		var lv := Game.skill(sid)
		var ll := _label("%d / %d" % [lv, Game.SKILL_MAX], 16, row)
		ll.custom_minimum_size.x = 76
		ll.add_theme_color_override("font_color", Color(0.95, 0.8, 0.4))
		var frac: float = 1.0 if lv >= Game.SKILL_MAX else Game.skill_xp.get(sid, 0.0) / Game.skill_need(lv)
		var bar := Control.new()
		bar.custom_minimum_size = Vector2(170, 14)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.tooltip_text = "Fortschritt bis zur nächsten Stufe"
		bar.draw.connect(func():
			bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Color(0.1, 0.08, 0.06))
			bar.draw_rect(Rect2(Vector2.ZERO, Vector2(bar.size.x * (lv - 1) / float(Game.SKILL_MAX - 1), bar.size.y * 0.35)), Color(0.95, 0.75, 0.3, 0.8))
			bar.draw_rect(Rect2(0, bar.size.y * 0.45, bar.size.x * frac, bar.size.y * 0.55), Color(0.45, 0.8, 0.45))
			bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Color(0.5, 0.4, 0.25), false, 1.0))
		row.add_child(bar)
		var il := _label(Game.SKILLS[sid].info, 13, row)
		il.modulate.a = 0.7


var bench_mode := false   # true: Werkbank-Menü (E an der Werkbank), nur Werkbank-Rezepte
var build_title: Label
var build_hint: Label


func _make_build_menu() -> void:
	build_panel = _panel(640, 460)
	var v := VBoxContainer.new()
	build_panel.add_child(v)
	var title := _label("Baumenü", 26, v)
	build_title = title
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	cats_box = VBoxContainer.new()
	cats_box.custom_minimum_size.x = 160
	cats_box.add_theme_constant_override("separation", 6)
	var cats_scroll := ScrollContainer.new()   # lange Listen: mit dem Mausrad scrollen
	cats_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cats_scroll.add_child(cats_box)
	h.add_child(cats_scroll)
	var sep := VSeparator.new()
	h.add_child(sep)
	build_list = VBoxContainer.new()
	build_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var list_scroll := ScrollContainer.new()
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.add_child(build_list)
	h.add_child(list_scroll)
	build_hint = _label("", 14, v)
	build_hint.modulate.a = 0.6


# ------------------------------------------------------------ Menüs
func toggle_inventory() -> void:
	var show := not inv_panel.visible
	close_menus()
	if show:
		inv_panel.show()
		_refresh_inventory()
		Game.set_ui_open(true)


func toggle_build_menu() -> void:
	var show := not build_panel.visible or bench_mode
	close_menus()
	if show:
		_open_build(false)


## Ofen (E): Baumenü gleich bei der Nahrung.
func open_oven() -> void:
	close_menus()
	build_cat = "Nahrung"
	_open_build(false)
	build_title.text = "Ofen – Kochen"


## Werkbank (E): zeigt nur, was man an der Werkbank herstellen kann.
func open_workbench() -> void:
	close_menus()
	_open_build(true)


func _open_build(bench: bool) -> void:
	bench_mode = bench
	build_title.text = "Werkbank" if bench else "Baumenü"
	build_hint.text = ""
	build_panel.show()
	_refresh_build()
	Game.set_ui_open(true)


## Gehört der Bauplan in das gerade offene Menü (Baumenü oder Werkbank)?
func _in_menu(bp: Dictionary) -> bool:
	return bp.get("bench", false) == bench_mode


func close_menus() -> void:
	inv_panel.hide()
	build_panel.hide()
	if shop_panel:
		shop_panel.hide()
	if trade_panel:
		trade_panel.hide()
	if store_panel:
		store_panel.hide()
	if workers_panel:
		workers_panel.hide()
	if map_panel:
		map_panel.hide()
	if research_panel:
		research_panel.hide()
	Game.set_ui_open(false)


# ------------------------------------------------------------ Karte (M): Einsatzgebiete
const MAP_PX := 560.0
const JOB_COLORS := {"wood": Color(0.65, 0.42, 0.2), "stone": Color(0.75, 0.75, 0.8), "farm": Color(0.95, 0.85, 0.3), "ballista": Color(0.9, 0.3, 0.25), "fish": Color(0.4, 0.7, 0.95), "cook": Color(0.95, 0.55, 0.3), "pitch": Color(0.35, 0.3, 0.25)}
var map_panel: PanelContainer
var map_view: Control
var map_tex: ImageTexture
var fog_tex: ImageTexture
var map_workers: VBoxContainer
var map_info: Label
var map_sel: Node = null
var map_radius := 18.0
var map_mouse := Vector2(-1, -1)
var map_tick := 0.0


func toggle_map() -> void:
	var show := map_panel == null or not map_panel.visible
	close_menus()
	if not show:
		return
	var world := get_parent()
	if map_panel == null:
		map_panel = _panel(MAP_PX + 330, MAP_PX + 70)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		map_panel.add_child(h)
		map_view = Control.new()
		map_view.custom_minimum_size = Vector2(MAP_PX, MAP_PX)
		map_view.mouse_filter = Control.MOUSE_FILTER_STOP
		map_view.draw.connect(_draw_map)
		map_view.gui_input.connect(_map_input)
		map_view.mouse_exited.connect(func():
			map_mouse = Vector2(-1, -1)
			map_view.queue_redraw())
		h.add_child(map_view)
		var side := VBoxContainer.new()
		side.custom_minimum_size.x = 290
		side.add_theme_constant_override("separation", 6)
		h.add_child(side)
		var title := _label("Karte – Einsatzgebiete", 22, side)
		title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
		_label("Arbeiter wählen:", 14, side).modulate.a = 0.7
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size.y = 300
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		side.add_child(scroll)
		map_workers = VBoxContainer.new()
		map_workers.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(map_workers)
		map_info = _label("", 14, side)
		map_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		map_info.custom_minimum_size.x = 280
		var help := _label("Linksklick: Einsatzkreis setzen (Holz/Stein)\nMausrad: Kreis größer/kleiner\nKlick auf Höhle/Teich: Arbeiter dorthin schicken\nRechtsklick: Gebiet aufheben\nM/Esc: schließen", 13, side)
		help.modulate.a = 0.65
	if map_tex == null:
		map_tex = ImageTexture.create_from_image(_map_image(world))
	# Nebel: nur erkundete Gegenden sind sichtbar
	if world.fog.is_empty():
		world.reveal(0, 0, world.REVEAL_R)
	var fog_img := Image.create_from_data(world.SIZE, world.SIZE, false, Image.FORMAT_LA8, world.fog)
	if fog_tex == null:
		fog_tex = ImageTexture.create_from_image(fog_img)
	else:
		fog_tex.update(fog_img)
	_map_worker_buttons()
	map_panel.show()
	Game.set_ui_open(true)


## Geländebild: Höhe als Helligkeit, Wald dunkler, Seen blau, Höhlengänge grau.
func _map_image(world: Node) -> Image:
	var n: int = world.SIZE
	var half: int = world.HALF
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for z in n:
		for x in n:
			var wx := x - half
			var wz := z - half
			var h: int = world.h_at(wx, wz)
			var c := Color(0.32, 0.5, 0.22).lightened(clampf((h - 4) * 0.035, -0.3, 0.45))
			if world.veg_noise.get_noise_2d(wx, wz) > world.FOREST:
				c = c.darkened(0.35)
			img.set_pixel(x, z, c)
	for l in world.lakes:
		var r := ceili(l.r)
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if Vector2(dx, dz).length() < l.r:
					var px: int = int(l.center.x) + dx + half
					var pz: int = int(l.center.y) + dz + half
					if px >= 0 and pz >= 0 and px < n and pz < n:
						img.set_pixel(px, pz, Color(0.25, 0.45, 0.75))
	for ps in world.pitch_spots:   # karger Boden um Pechquellen
		for dz in range(-16, 17):
			for dx in range(-16, 17):
				var wx: int = ps.center.x + dx
				var wz: int = ps.center.y + dz
				var lv: int = world.pitch_soil(wx, wz)
				if lv > 0 and wx + half >= 0 and wz + half >= 0 and wx + half < n and wz + half < n:
					var base := img.get_pixel(wx + half, wz + half)
					img.set_pixel(wx + half, wz + half, base.lerp([base, Color(0.5, 0.47, 0.25), Color(0.38, 0.33, 0.28), Color(0.1, 0.08, 0.07)][lv], 0.75))
	return img


func _world_to_map(p: Vector2) -> Vector2:
	var world := get_parent()
	return (p + Vector2(world.HALF, world.HALF)) * (MAP_PX / world.SIZE)


func _map_to_world(m: Vector2) -> Vector2:
	var world := get_parent()
	return m / (MAP_PX / world.SIZE) - Vector2(world.HALF, world.HALF)


func _map_worker_buttons() -> void:
	for c in map_workers.get_children():
		c.queue_free()
	var workers := get_tree().get_nodes_in_group("workers")
	if workers.is_empty():
		_label("Noch keine Arbeiter.", 15, map_workers)
		map_sel = null
	elif map_sel == null or not is_instance_valid(map_sel) or map_sel not in workers:
		map_sel = workers[0]
	for w in workers:
		var b := Button.new()
		b.text = "%s – %s" % [w.worker_name, w.JOB_NAMES[w.job]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.button_pressed = w == map_sel
		b.add_theme_color_override("font_color", JOB_COLORS.get(w.job, Color(0.7, 0.7, 0.7)).lightened(0.3))
		var worker = w
		b.pressed.connect(func():
			map_sel = worker
			_map_worker_buttons())
		map_workers.add_child(b)
	_map_update_info()
	map_view.queue_redraw()


func _map_update_info() -> void:
	if map_sel == null or not is_instance_valid(map_sel):
		map_info.text = "Kaufe Arbeiter beim Sklavenhändler am Lager."
		return
	var a: Dictionary = map_sel.area
	var where := "frei um das Lager"
	if a.has("circle"):
		where = "Kreis (%d m)" % int(a.r)
	elif a.has("mine"):
		where = get_parent().mines[a.mine].name
	elif a.has("lake"):
		where = get_parent().lakes[a.lake].name
	map_info.text = "%s (%s)\nGebiet: %s\n%s" % [map_sel.worker_name, map_sel.JOB_NAMES[map_sel.job], where, map_sel.activity()]


# Kartensymbole
func _sym_camp(v: Control, p: Vector2) -> void:
	var tent := PackedVector2Array([p + Vector2(-9, 6), p + Vector2(0, -9), p + Vector2(9, 6)])
	v.draw_colored_polygon(tent, Color(0.85, 0.75, 0.55))
	v.draw_polyline(tent + PackedVector2Array([tent[0]]), Color(0.3, 0.2, 0.1), 1.5)
	v.draw_colored_polygon(PackedVector2Array([p + Vector2(-2, 6), p + Vector2(0, 0), p + Vector2(2, 6)]), Color(0.3, 0.2, 0.1))
	v.draw_circle(p + Vector2(10, 4), 3.0, Color(1, 0.55, 0.1))
	v.draw_circle(p + Vector2(10, 3), 1.5, Color(1, 0.9, 0.4))


func _sym_storage(v: Control, p: Vector2) -> void:
	var r := Rect2(p - Vector2(5, 5), Vector2(10, 10))
	v.draw_rect(r, Color(0.62, 0.42, 0.2))
	v.draw_rect(r, Color(0.25, 0.15, 0.07), false, 1.5)
	v.draw_line(r.position, r.end, Color(0.25, 0.15, 0.07), 1.2)
	v.draw_line(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), Color(0.25, 0.15, 0.07), 1.2)


func _sym_ruin(v: Control, p: Vector2) -> void:
	var stone := Color(0.72, 0.72, 0.68)
	v.draw_rect(Rect2(p + Vector2(-9, 7), Vector2(18, 3)), stone.darkened(0.3))
	for col in [[-7, 12], [-1, 7], [5, 10]]:
		v.draw_rect(Rect2(p + Vector2(col[0], 7 - col[1]), Vector2(4, col[1])), stone)
		v.draw_rect(Rect2(p + Vector2(col[0], 7 - col[1]), Vector2(4, col[1])), Color(0.25, 0.25, 0.25), false, 1.0)


## Teich: blaue Wasserfläche mit Wellen und Schilf.
func _sym_pond(v: Control, p: Vector2, hover: bool) -> void:
	var s := 1.25 if hover else 1.0
	var pts := PackedVector2Array()
	for i in 12:
		var a := i * TAU / 12.0
		pts.append(p + Vector2(cos(a) * 11.0, sin(a) * 7.0 + (1.0 if i % 3 == 0 else 0.0)) * s)
	v.draw_colored_polygon(pts, Color(0.25, 0.5, 0.85))
	v.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.75, 0.9, 1.0), 1.5)
	for wy in [-2.0, 2.5]:
		v.draw_arc(p + Vector2(-3, wy) * s, 2.5 * s, PI * 1.1, PI * 1.9, 5, Color(0.85, 0.95, 1.0), 1.2)
		v.draw_arc(p + Vector2(2, wy) * s, 2.5 * s, PI * 1.1, PI * 1.9, 5, Color(0.85, 0.95, 1.0), 1.2)
	for rx in [8.0, 10.0]:   # Schilf am Rand
		v.draw_line(p + Vector2(rx, 4) * s, p + Vector2(rx + 1, -6) * s, Color(0.3, 0.6, 0.25), 1.5)


## Teich unter dem Mauszeiger (nur erkundete), sonst -1.
func _map_lake_at(mp: Vector2) -> int:
	var lakes: Array = get_parent().lakes
	for i in lakes.size():
		var l: Dictionary = lakes[i]
		if get_parent().is_explored(floori(l.center.x), floori(l.center.y)) and _world_to_map(Vector2(l.center)).distance_to(mp) < 12.0:
			return i
	return -1


## Felshügel mit dunklem Höhleneingang; accent färbt den Rand (hell = Steinquelle, lila = Kristallhöhle).
func _sym_cave(v: Control, p: Vector2, accent: Color, hover: bool) -> void:
	var s := 1.25 if hover else 1.0
	var hill := PackedVector2Array([p + Vector2(-11, 7) * s, p + Vector2(-7, -3) * s, p + Vector2(-2, -8) * s, p + Vector2(4, -7) * s, p + Vector2(9, -1) * s, p + Vector2(11, 7) * s])
	v.draw_colored_polygon(hill, Color(0.45, 0.43, 0.4))
	v.draw_polyline(hill + PackedVector2Array([hill[0]]), accent, 1.5)
	var mouth := PackedVector2Array()
	for i in 9:
		var a := PI + i * PI / 8.0
		mouth.append(p + Vector2(cos(a) * 4.5, 7 + sin(a) * 6.0))
	v.draw_colored_polygon(mouth, Color(0.05, 0.05, 0.07))


## Höhle unter dem Mauszeiger (nur entdeckte), sonst -1.
func _map_mine_at(mp: Vector2) -> int:
	var mines: Array = get_parent().mines
	for i in mines.size():
		if mines[i].discovered and _world_to_map(_mine_flat(mines[i])).distance_to(mp) < 11.0:
			return i
	return -1


func _mine_flat(m: Dictionary) -> Vector2:
	var d: Vector3 = get_parent().mine_door(m)
	return Vector2(d.x, d.z)


func _map_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		map_mouse = e.position
		map_view.queue_redraw()
		return
	if not (e is InputEventMouseButton and e.pressed):
		return
	map_view.accept_event()
	if e.button_index == MOUSE_BUTTON_WHEEL_UP:
		map_radius = minf(60.0, map_radius + 2.0)
	elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		map_radius = maxf(6.0, map_radius - 2.0)
	elif map_sel and is_instance_valid(map_sel):
		if e.button_index == MOUSE_BUTTON_RIGHT:
			map_sel.set_area({})
			Game.notify("%s arbeitet wieder frei um das Lager" % map_sel.worker_name)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			var mi := _map_mine_at(e.position)
			var li := _map_lake_at(e.position)
			if mi >= 0:
				map_sel.set_area({"mine": mi})
				Game.notify("%s geht in %s" % [map_sel.worker_name, get_parent().mines[mi].name])
			elif li >= 0:
				map_sel.set_area({"lake": li})
				Game.notify("%s: %s%s" % [map_sel.worker_name, get_parent().lakes[li].name, "" if map_sel.gear.tool == "hoe" else " (Hacke fehlt)"])
			elif not _map_explored(e.position):
				Game.notify("Unerkundet")
			elif map_sel.job in ["wood", "stone"]:
				map_sel.set_area({"circle": _map_to_world(e.position), "r": map_radius})
				Game.notify("%s: neues Einsatzgebiet" % map_sel.worker_name)
			else:
				Game.notify("Nur Höhle oder Teich")
		_map_worker_buttons()
	map_view.queue_redraw()


func _map_explored(mp: Vector2) -> bool:
	var w := _map_to_world(mp)
	return get_parent().is_explored(floori(w.x), floori(w.y))


func _draw_map() -> void:
	var world := get_parent()
	var v := map_view
	var k: float = MAP_PX / world.SIZE
	var full := Rect2(Vector2.ZERO, Vector2(MAP_PX, MAP_PX))
	v.draw_texture_rect(map_tex, full, false)
	v.draw_texture_rect(fog_tex, full, false)
	var font := ThemeDB.fallback_font
	# Lager mit Schutzzone
	var camp := _world_to_map(Vector2.ZERO)
	var zone: float = world.SAFE_ZONE * k
	v.draw_rect(Rect2(camp - Vector2(zone, zone), Vector2(zone, zone) * 2), Color(1, 0.9, 0.4, 0.8), false, 1.0)
	_sym_camp(v, camp)
	for s in get_tree().get_nodes_in_group("storages"):
		_sym_storage(v, _world_to_map(Vector2(s.global_position.x, s.global_position.z)))
	# Ruinen und Kristallhöhlen, sobald erkundet
	for r in world.ruins:
		if world.is_explored(r.center.x, r.center.y):
			var rp := _world_to_map(Vector2(r.center))
			_sym_ruin(v, rp)
			v.draw_string(font, rp + Vector2(11, 5), "Ruine", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.9, 0.8))
	for c in world.caves:
		if world.is_explored(c.center.x, c.center.y) or c.get("found", false) and Game.has_research("scouting"):
			var cp := _world_to_map(Vector2(c.center))
			_sym_ruin(v, cp)
			var royal: bool = c.get("style", "") == "royal"
			v.draw_string(font, cp + Vector2(12, 5), world.castle_style(c).name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14 if royal else 12, Color(1.0, 0.85, 0.3) if royal else Color(1.0, 0.75, 0.7))
	for c in world.camps:
		if world.is_explored(c.center.x, c.center.y) or c.get("found", false) and Game.has_research("scouting"):
			var cp := _world_to_map(Vector2(c.center))
			v.draw_circle(cp, 6.0, Color(0.4, 0.25, 0.1))
			v.draw_arc(cp, 6.0, 0, TAU, 16, Color(0.9, 0.3, 0.2), 1.5)
			v.draw_string(font, cp + Vector2(10, 5), "Feindlager", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.75, 0.6))
	for dg in world.dungeons:
		var de: Vector2i = dg.origin - dg.fwd * 10   # Eingang
		if world.is_explored(de.x, de.y):
			var dp := _world_to_map(Vector2(de))
			var temple: bool = dg.kind == "temple"
			_sym_cave(v, dp, Color(0.75, 0.35, 1.0) if temple else Color(1.0, 0.6, 0.25), false)
			var nm: String = dg.name + (" ✔" if dg.get("cleared", false) else "")
			v.draw_string(font, dp + Vector2(13, 5), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.88, 0.7, 1.0) if temple else Color(1.0, 0.8, 0.55))
	for ps in world.pitch_spots:
		if ps.found or world.is_explored(ps.center.x, ps.center.y):
			var pp := _world_to_map(Vector2(ps.center))
			v.draw_circle(pp, 6.0, Color(0.05, 0.04, 0.03))
			v.draw_arc(pp, 6.0, 0, TAU, 16, Color(1, 0.55, 0.15), 1.5)
			v.draw_string(font, pp + Vector2(10, 5), "Pechquelle", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.8, 0.55))
	# Teiche (erkundet): Bauern legen dort Felder an
	for i in world.lakes.size():
		var l: Dictionary = world.lakes[i]
		if world.is_explored(floori(l.center.x), floori(l.center.y)):
			var lp := _world_to_map(Vector2(l.center))
			_sym_pond(v, lp, lp.distance_to(map_mouse) < 12.0)
			v.draw_string(font, lp + Vector2(13, 5), l.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.8, 0.92, 1.0))
	# Höhlen mit Steinquelle (nur entdeckte): anklickbar
	for i in world.mines.size():
		var m: Dictionary = world.mines[i]
		if not m.discovered:
			continue
		var mp := _world_to_map(_mine_flat(m))
		_sym_cave(v, mp, Color(0.85, 0.85, 0.95), mp.distance_to(map_mouse) < 11.0)
		v.draw_string(font, mp + Vector2(12, 5), m.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.95, 1.0))
	# Einsatzkreise und Höhlenzuweisungen
	for w in get_tree().get_nodes_in_group("workers"):
		var sel: bool = w == map_sel
		var col: Color = JOB_COLORS.get(w.job, Color(0.7, 0.7, 0.7))
		var wp := _world_to_map(Vector2(w.global_position.x, w.global_position.z))
		if w.area.has("circle"):
			var cp := _world_to_map(w.area.circle)
			v.draw_circle(cp, w.area.r * k, Color(col, 0.18 if sel else 0.08))
			v.draw_arc(cp, w.area.r * k, 0, TAU, 48, Color(col, 0.95 if sel else 0.45), 2.0 if sel else 1.0)
		elif w.area.has("mine") and sel:
			v.draw_dashed_line(wp, _world_to_map(_mine_flat(world.mines[w.area.mine])), Color(col, 0.9), 2.0, 5.0)
		elif w.area.has("lake") and sel:
			v.draw_dashed_line(wp, _world_to_map(Vector2(world.lakes[w.area.lake].center)), Color(col, 0.9), 2.0, 5.0)
	for w in get_tree().get_nodes_in_group("workers"):
		var wp := _world_to_map(Vector2(w.global_position.x, w.global_position.z))
		var sel: bool = w == map_sel
		v.draw_circle(wp, 5.0 if sel else 3.5, JOB_COLORS.get(w.job, Color(0.7, 0.7, 0.7)))
		v.draw_arc(wp, 5.0 if sel else 3.5, 0, TAU, 12, Color.WHITE if sel else Color.BLACK, 1.5)
		if sel:
			v.draw_string(font, wp + Vector2(7, -6), w.worker_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	# Spieler als Pfeil in Blickrichtung
	var pl = world.player
	if pl:
		var pp := _world_to_map(Vector2(pl.global_position.x, pl.global_position.z))
		var fwd: Vector3 = -pl.global_transform.basis.z
		var f := Vector2(fwd.x, fwd.z).normalized()
		var r := Vector2(-f.y, f.x)
		v.draw_colored_polygon(PackedVector2Array([pp + f * 8, pp - f * 5 + r * 5, pp - f * 5 - r * 5]), Color.WHITE)
	# Vorschau des Kreises am Mauszeiger
	if map_mouse.x >= 0 and map_sel and is_instance_valid(map_sel) and map_sel.job in ["wood", "stone"] and _map_mine_at(map_mouse) < 0 and _map_lake_at(map_mouse) < 0:
		v.draw_arc(map_mouse, map_radius * k, 0, TAU, 48, Color(1, 1, 1, 0.7), 1.5)


# ------------------------------------------------------------ Arbeiterübersicht (G)
const JOB_BUTTONS := [["", "Keine"], ["wood", "Holz"], ["stone", "Stein"], ["farm", "Bauer"], ["fish", "Angler"], ["cook", "Koch"], ["ballista", "Schütze"], ["pitch", "Pech"], ["warrior", "Krieger"]]
const STAT_SHORT := {"accuracy": "Gen", "speed": "Tem", "wood": "Hol", "stone": "Ste", "farm": "Anb", "fish": "Ang", "cook": "Koc", "fight": "Kpf"}
const STAT_LONG := {"accuracy": "Genauigkeit", "speed": "Tempo", "wood": "Holz", "stone": "Stein", "farm": "Anbau", "fish": "Angeln", "cook": "Kochen", "fight": "Kampf"}
var workers_panel: PanelContainer
var workers_list: VBoxContainer
var workers_summary: Label
var workers_title: Label
var workers_hint: Label
var worker_rows := {}   # Arbeiter -> {"activity": Label, "hp": Label, "job": Label}
var workers_tick := 0.0
var worker_sel: Node = null   # Detailansicht dieses Arbeiters (null = Übersicht)


func toggle_workers() -> void:
	var show := workers_panel == null or not workers_panel.visible
	close_menus()
	if show:
		_open_workers(null)


## E am Arbeiter: gleich seine ausführliche Ansicht mit Inventar.
func open_worker(w: Node) -> void:
	close_menus()
	_open_workers(w)


func _open_workers(w: Node) -> void:
	if workers_panel == null:
		workers_panel = _panel(900, 640)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		workers_panel.add_child(v)
		workers_title = _label("Deine Arbeiter", 24, v)
		workers_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		workers_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
		workers_summary = _label("", 14, v)
		workers_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		workers_summary.modulate.a = 0.85
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		v.add_child(scroll)
		workers_list = VBoxContainer.new()
		workers_list.add_theme_constant_override("separation", 4)
		workers_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(workers_list)
		workers_hint = _label("", 13, v)
		workers_hint.modulate.a = 0.6
		workers_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	worker_sel = w
	_build_worker_view()
	workers_panel.show()
	Game.set_ui_open(true)


func _build_worker_view() -> void:
	for c in workers_list.get_children():
		workers_list.remove_child(c)
		c.queue_free()
	worker_rows.clear()
	if worker_sel != null and (not is_instance_valid(worker_sel) or not worker_sel.is_alive()):
		worker_sel = null
	if worker_sel:
		_build_worker_detail(worker_sel)
	else:
		_build_worker_rows()
	_update_worker_rows()


## Kompakte Übersicht: eine schmale Zeile je Arbeiter, Klick öffnet die Detailansicht.
func _build_worker_rows() -> void:
	workers_title.text = "Deine Arbeiter"
	workers_hint.text = ""
	var workers := get_tree().get_nodes_in_group("workers")
	if workers.is_empty():
		_label("Du hast noch keine Arbeiter. Der Sklavenhändler am Lager verkauft welche.", 17, workers_list)
	# nach Beruf sortiert (ohne Arbeit zuletzt), innerhalb nach Name
	var order := ["wood", "stone", "farm", "fish", "cook", "ballista", ""]
	workers.sort_custom(func(a, b):
		var ia := order.find(a.job)
		var ib := order.find(b.job)
		return ia < ib if ia != ib else a.worker_name < b.worker_name)
	var last_job := "-"
	for w in workers:
		if w.job != last_job:
			last_job = w.job
			var n := workers.filter(func(x): return x.job == w.job).size()
			var hl := _label("%s (%d)" % [w.JOB_NAMES[w.job] if w.job != "" else "Ohne Arbeit", n], 15, workers_list)
			hl.add_theme_color_override("font_color", JOB_COLORS.get(w.job, Color(0.75, 0.75, 0.75)))
		var row := Button.new()
		row.focus_mode = Control.FOCUS_NONE
		row.custom_minimum_size = Vector2(0, 34)
		row.add_theme_stylebox_override("normal", _style(Color(0.2, 0.14, 0.08, 0.9)))
		row.add_theme_stylebox_override("hover", _style(Color(0.3, 0.21, 0.12, 0.95), Color(0.7, 0.55, 0.3)))
		row.add_theme_stylebox_override("pressed", _style(Color(0.3, 0.21, 0.12, 0.95)))
		workers_list.add_child(row)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		_place(h, Control.PRESET_FULL_RECT, 10, 0, -10, 0)
		row.add_child(h)
		var nl := _label(w.worker_name, 16, h)
		nl.custom_minimum_size.x = 100
		nl.add_theme_color_override("font_color", Color(1, 0.92, 0.75))
		var jl := _label("", 14, h)
		jl.custom_minimum_size.x = 84
		for k in STAT_SHORT:
			var val: int = w.stats.get(k, 1)
			var sb := HBoxContainer.new()
			sb.add_theme_constant_override("separation", 2)
			sb.custom_minimum_size.x = 40
			sb.tooltip_text = STAT_LONG[k]
			sb.add_child(_stat_icon(k))
			var sl := _label(str(val), 14, sb)
			sl.add_theme_color_override("font_color", _stat_color(val))
			h.add_child(sb)
		var hp_l := _label("", 13, h)
		hp_l.custom_minimum_size.x = 58
		hp_l.add_theme_color_override("font_color", Color(1, 0.55, 0.5))
		var act := _label("", 12, h)
		act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act.clip_text = true
		act.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		act.add_theme_color_override("font_color", Color(0.75, 0.9, 0.65))
		_ignore_mouse(h)
		var wk = w
		row.pressed.connect(func():
			worker_sel = wk
			_build_worker_view())
		worker_rows[w] = {"activity": act, "hp": hp_l, "job": jl}


func _ignore_mouse(n: Node) -> void:
	if n is Control:
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_ignore_mouse(c)


## Kleines Symbol für einen Wert: Zielscheibe (Genauigkeit), Stiefel (Tempo),
## Holzscheit (Holz), Stein (Stein), Ähre (Anbau).
func _stat_icon(k: String) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(20, 20)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		c.draw_set_transform(Vector2(0, 3))   # auf Höhe der Zahl daneben
		match k:
			"accuracy":
				c.draw_circle(Vector2(10, 10), 8, Color(0.9, 0.25, 0.2))
				c.draw_circle(Vector2(10, 10), 5.5, Color(0.95, 0.95, 0.9))
				c.draw_circle(Vector2(10, 10), 3, Color(0.9, 0.25, 0.2))
			"speed":
				var boot := PackedVector2Array([Vector2(5, 2), Vector2(11, 2), Vector2(11, 12), Vector2(18, 14), Vector2(18, 18), Vector2(5, 18)])
				c.draw_colored_polygon(boot, Color(0.55, 0.38, 0.22))
				c.draw_line(Vector2(0, 8), Vector2(4, 8), Color(0.9, 0.9, 0.9), 1.5)
				c.draw_line(Vector2(1, 12), Vector2(4, 12), Color(0.9, 0.9, 0.9), 1.5)
			"wood":
				c.draw_rect(Rect2(2, 6, 13, 9), Color(0.5, 0.31, 0.14))
				c.draw_circle(Vector2(15, 10.5), 5, Color(0.78, 0.6, 0.36))
				c.draw_arc(Vector2(15, 10.5), 2.5, 0, TAU, 10, Color(0.45, 0.3, 0.15), 1.0)
			"stone":
				var pts := PackedVector2Array([Vector2(2, 17), Vector2(5, 6), Vector2(11, 2), Vector2(18, 8), Vector2(17, 17)])
				c.draw_colored_polygon(pts, Color(0.6, 0.6, 0.63))
				c.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.3, 0.3, 0.32), 1.2)
			"farm":
				c.draw_line(Vector2(10, 19), Vector2(10, 4), Color(0.75, 0.6, 0.2), 1.5)
				for i in 3:
					c.draw_circle(Vector2(7.5, 6 + i * 4), 2.2, Color(0.95, 0.8, 0.3))
					c.draw_circle(Vector2(12.5, 6 + i * 4), 2.2, Color(0.95, 0.8, 0.3))
			"fish":
				var body := PackedVector2Array([Vector2(1, 10), Vector2(6, 5), Vector2(13, 5), Vector2(16, 10), Vector2(13, 15), Vector2(6, 15)])
				c.draw_colored_polygon(body, Color(0.45, 0.68, 0.9))
				c.draw_colored_polygon(PackedVector2Array([Vector2(15, 10), Vector2(20, 5), Vector2(20, 15)]), Color(0.35, 0.55, 0.8))
				c.draw_circle(Vector2(5, 9), 1.2, Color(0.1, 0.1, 0.15))
			"cook":
				c.draw_colored_polygon(PackedVector2Array([Vector2(3, 8), Vector2(17, 8), Vector2(15, 17), Vector2(5, 17)]), Color(0.45, 0.45, 0.5))
				c.draw_rect(Rect2(1, 7, 18, 2.5), Color(0.6, 0.6, 0.65))
				for i in 3:
					c.draw_arc(Vector2(6 + i * 4, 4), 2, PI * 0.5, PI * 1.5, 6, Color(0.9, 0.9, 0.9, 0.8), 1.2)
	)
	return c


func _stat_color(val: int) -> Color:
	return Color(0.45, 0.88, 0.5) if val >= 7 else (Color(0.92, 0.78, 0.38) if val >= 4 else Color(0.92, 0.45, 0.38))


## 10 Punkte, davon val gefüllt.
func _dots(val: int, r := 4.5) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(10 * (r * 2 + 3), r * 2 + 2)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := _stat_color(val)
	c.draw.connect(func():
		for i in 10:
			var p := Vector2(r + 1 + i * (r * 2 + 3), r + 1)
			if i < val:
				c.draw_circle(p, r, col)
				c.draw_circle(p - Vector2(r * 0.3, r * 0.3), r * 0.35, col.lightened(0.4))
			else:
				c.draw_circle(p, r, Color(1, 1, 1, 0.1))
				c.draw_arc(p, r, 0, TAU, 12, Color(1, 1, 1, 0.18), 1.0))
	return c


## Ausführliche Ansicht: Werte, Beruf, Ausrüstung (6 Plätze), Tasche und dein Vorrat.
func _build_worker_detail(w: Node) -> void:
	workers_title.text = w.worker_name
	workers_hint.text = ""
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	workers_list.add_child(top)
	var back := Button.new()
	back.text = "← Alle Arbeiter"
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func():
		worker_sel = null
		_build_worker_view())
	top.add_child(back)
	var hp_l := _label("", 16, top)
	hp_l.add_theme_color_override("font_color", Color(1, 0.55, 0.5))
	var food_l := _label("", 15, top)
	food_l.add_theme_color_override("font_color", Color(0.95, 0.7, 0.35))
	var armor_l := _label("Rüstung: %d %%" % int(w.armor_value() * 100.0), 15, top)
	armor_l.add_theme_color_override("font_color", Color(0.75, 0.8, 0.9))
	var act := _label("", 15, top)
	act.add_theme_color_override("font_color", Color(0.75, 0.9, 0.65))
	act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act.clip_text = true
	# Werte mit je 10 Punkten
	var sg := GridContainer.new()
	sg.columns = 4
	sg.add_theme_constant_override("h_separation", 12)
	workers_list.add_child(sg)
	for k in STAT_LONG:
		var nh := HBoxContainer.new()
		nh.custom_minimum_size.x = 120
		nh.add_child(_stat_icon(k))
		_label(STAT_LONG[k], 14, nh)
		sg.add_child(nh)
		var row := HBoxContainer.new()
		row.add_child(_dots(w.stats.get(k, 1), 6.0))
		_label(" %d" % w.stats.get(k, 1), 14, row)
		sg.add_child(row)
	# Beruf
	var jh := HBoxContainer.new()
	jh.add_theme_constant_override("separation", 6)
	workers_list.add_child(jh)
	_label("Beruf:", 16, jh)
	for jb in JOB_BUTTONS:
		var b := Button.new()
		b.text = jb[1]
		b.toggle_mode = true
		b.button_pressed = w.job == jb[0]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(80, 34)
		var jid: String = jb[0]
		b.pressed.connect(func():
			if is_instance_valid(w) and w.is_alive():
				w.set_job(jid, true)
			_build_worker_view())
		jh.add_child(b)
	# Ausrüstung und Tasche
	var eh := HBoxContainer.new()
	eh.add_theme_constant_override("separation", 30)
	workers_list.add_child(eh)
	var gv := VBoxContainer.new()
	eh.add_child(gv)
	_label("Ausrüstung", 16, gv)
	var gg := GridContainer.new()
	gg.columns = 3
	gg.add_theme_constant_override("h_separation", 6)
	gg.add_theme_constant_override("v_separation", 6)
	gv.add_child(gg)
	for slot in w.gear_slots():
		var it: String = w.gear[slot]
		var sl: String = slot
		gg.add_child(_slot(it, 1 if it != "" else 0, Game.GEAR_NAMES[slot], func(_b):
			w.unequip(sl)
			_build_worker_view()))
	var bv := VBoxContainer.new()
	eh.add_child(bv)
	_label("Tasche (Samen, Setzlinge, Munition …)", 16, bv)
	var bg := GridContainer.new()
	bg.columns = 3
	bg.add_theme_constant_override("h_separation", 6)
	bg.add_theme_constant_override("v_separation", 6)
	bv.add_child(bg)
	for i in w.bag.size():
		var s: Dictionary = w.bag.slots[i]
		var idx: int = i
		bg.add_child(_slot(s.get("id", ""), s.get("n", 0), "", func(btn):
			var cur: Dictionary = w.bag.slots[idx]
			if cur.is_empty():
				return
			var n: int = 1 if btn == MOUSE_BUTTON_RIGHT else cur.n
			w.bag_take(cur.id, n)
			_build_worker_view()))
	# Vorrat des Spielers
	_label("Dein Vorrat", 16, workers_list)
	workers_list.add_child(_player_grid(func(id, btn):
		if Game.is_gear(id):
			if not w.can_equip(id):
				Game.notify("%s passt nicht zum Beruf %s." % [Game.item_name(id), w.JOB_NAMES[w.job]])
			elif w.equip(id):
				Game.notify("%s legt %s an" % [w.worker_name, Game.item_name(id)])
		else:
			var n: int = 1 if btn == MOUSE_BUTTON_RIGHT else mini(Game.count(id), 64)
			var left: int = w.bag_put(id, n)
			if left == n:
				Game.notify("Die Tasche ist voll.")
		_build_worker_view()))
	worker_rows[w] = {"activity": act, "hp": hp_l, "food": food_l}


## Gitter mit allem, was der Spieler hat; on_click(id, Maustaste).
func _player_grid(on_click: Callable) -> Control:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 220)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var g := GridContainer.new()
	sc.add_child(g)
	g.columns = 10
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	var ids := []
	for id in Game.inventory:
		if Game.inventory[id] > 0:
			ids.append(id)
	if ids.is_empty():
		_label("(leer)", 14, g)
	for id in ids:
		var iid: String = id
		g.add_child(_slot(id, Game.count(id), "", func(btn): on_click.call(iid, btn)))
	return sc


## Ein Platz wie in einer Minecraft-Truhe: Symbol, Anzahl, Beschriftung; on_click(Maustaste).
func _slot(id: String, n: int, caption: String, on_click: Callable) -> Panel:
	var t := Panel.new()
	t.custom_minimum_size = Vector2(66, 66)
	var filled := id != ""
	t.add_theme_stylebox_override("panel", _style(Color(0.24, 0.19, 0.13) if filled else Color(0.13, 0.11, 0.08, 0.85), Color(0.55, 0.43, 0.27) if filled else Color(0.3, 0.24, 0.16)))
	if caption != "":
		var cl := Label.new()
		cl.text = caption
		cl.add_theme_font_size_override("font_size", 11)
		cl.modulate.a = 0.55 if not filled else 0.8
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_place(cl, Control.PRESET_TOP_WIDE, 0, 1, 0, 16)
		cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.add_child(cl)
	if filled:
		t.tooltip_text = Game.item_name(id)
		var icon := Control.new()
		_place(icon, Control.PRESET_CENTER, -24, -22, 24, 26)
		icon.scale = Vector2(0.85, 0.85)
		icon.pivot_offset = Vector2(24, 24)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.draw.connect(_draw_icon.bind(icon, id))
		t.add_child(icon)
		if n > 1 or (n == 1 and Inv.stack_max(id) > 1):
			var nl := _label(str(n), 15, t)
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			_place(nl, Control.PRESET_BOTTOM_RIGHT, -44, -22, -4, -2)
			nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			on_click.call(ev.button_index))
	return t


# ------------------------------------------------------------ Übersicht am Spielende
var end_panel: PanelContainer
var end_rows: GridContainer


func show_end(title: String, ws: Dictionary, on_continue: Callable, button := "Weiter") -> void:
	close_menus()
	if end_panel:
		end_panel.queue_free()
	end_panel = PanelContainer.new()
	end_panel.add_theme_stylebox_override("panel", UiStyle.frame(Color(0.17, 0.12, 0.08), 0.96, 18))
	_place(end_panel, Control.PRESET_CENTER, -330, -260, 330, 260)
	add_child(end_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	end_panel.add_child(v)
	var t := _title(title, 44, v)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_color", Color(1, 0.6, 0.45))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 30)
	v.add_child(g)
	for k in ws:
		_label(k, 19, g)
		_label(str(ws[k]), 19, g).add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	_label("Spieler", 22, v).add_theme_color_override("font_color", Color(0.95, 0.8, 0.6))
	end_rows = GridContainer.new()
	end_rows.columns = 1 + Game.STAT_NAMES.size()
	end_rows.add_theme_constant_override("h_separation", 18)
	v.add_child(end_rows)
	_label("", 15, end_rows)
	for k in Game.STAT_NAMES:
		_label(Game.STAT_NAMES[k], 15, end_rows).modulate.a = 0.75
	var b := Button.new()
	b.text = button
	b.add_theme_font_size_override("font_size", 22)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(on_continue)
	v.add_child(b)
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Spielende: Übersicht ein-/ausblenden (dazwischen schaut man zu).
func toggle_end() -> void:
	if end_panel == null or not is_instance_valid(end_panel):
		return
	end_panel.visible = not end_panel.visible
	Game.ui_open = end_panel.visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if end_panel.visible else Input.MOUSE_MODE_CAPTURED


## Zuschauen: rote Anzeige unten (mit ablaufendem Balken nach dem Tod).
var spectate_box: VBoxContainer
var spectate_label: Label
var spectate_bar: ProgressBar
func set_spectate(text: String, frac := -1.0) -> void:
	if spectate_box == null:
		spectate_box = VBoxContainer.new()
		_place(spectate_box, Control.PRESET_CENTER_BOTTOM, -360, -210, 360, -130)
		spectate_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(spectate_box)
		spectate_label = _label("", 24, spectate_box)
		spectate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		spectate_label.add_theme_color_override("font_color", Color(1, 0.25, 0.2))
		spectate_label.add_theme_color_override("font_outline_color", Color(0.15, 0, 0))
		spectate_label.add_theme_constant_override("outline_size", 8)
		spectate_bar = ProgressBar.new()
		spectate_bar.custom_minimum_size = Vector2(420, 12)
		spectate_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		spectate_bar.show_percentage = false
		spectate_bar.max_value = 1.0
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0.85, 0.1, 0.08)
		fill.set_corner_radius_all(4)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.15, 0.03, 0.02, 0.8)
		bg.set_corner_radius_all(4)
		spectate_bar.add_theme_stylebox_override("fill", fill)
		spectate_bar.add_theme_stylebox_override("background", bg)
		spectate_box.add_child(spectate_bar)
	spectate_box.visible = text != "" and not (end_panel != null and is_instance_valid(end_panel) and end_panel.visible)
	spectate_label.text = text
	spectate_bar.visible = frac >= 0.0
	spectate_bar.value = clampf(frac, 0.0, 1.0)


func close_end() -> void:
	if end_panel and is_instance_valid(end_panel):
		end_panel.queue_free()
	end_panel = null
	Game.ui_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func add_end_row(who: String, st: Dictionary) -> void:
	if end_rows == null or not is_instance_valid(end_rows):
		return
	_label(who, 18, end_rows).add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	for k in Game.STAT_NAMES:
		_label(str(st.get(k, 0)), 18, end_rows)


# ------------------------------------------------------------ Chat (Mehrspieler, Taste T)
var chat_log: VBoxContainer
var chat_edit: LineEdit


func _make_chat() -> void:
	chat_log = VBoxContainer.new()
	chat_log.alignment = BoxContainer.ALIGNMENT_END
	chat_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(chat_log, Control.PRESET_BOTTOM_LEFT, 18, -430, 560, -250)
	add_child(chat_log)
	chat_edit = LineEdit.new()
	chat_edit.placeholder_text = "Nachricht an alle … (Enter senden, Esc abbrechen)"
	chat_edit.max_length = 200
	chat_edit.visible = false
	chat_edit.add_theme_font_size_override("font_size", 17)
	_place(chat_edit, Control.PRESET_BOTTOM_LEFT, 18, -244, 560, -212)
	add_child(chat_edit)
	chat_edit.text_submitted.connect(func(t):
		Net.chat_send(t)
		close_chat())
	chat_edit.gui_input.connect(func(ev):
		if ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_ESCAPE:
			chat_edit.accept_event()
			close_chat())
	Game.chat.connect(_chat_line)


func open_chat() -> void:
	chat_edit.text = ""
	chat_edit.visible = true
	chat_edit.grab_focus()
	Game.ui_open = true


func close_chat() -> void:
	chat_edit.release_focus()
	chat_edit.visible = false
	Game.ui_open = false


func _chat_line(t: String) -> void:
	var l := _label(t, 17, chat_log)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	while chat_log.get_child_count() > 8:
		chat_log.get_child(0).free()
	var tw := l.create_tween()
	tw.tween_interval(20.0)
	tw.tween_property(l, "modulate:a", 0.0, 2.0)
	tw.tween_callback(l.queue_free)


## Nur Texte auffrischen (Zeilen bleiben, damit Klicks nicht verloren gehen).
func _update_worker_rows() -> void:
	var counts := {}
	for w in get_tree().get_nodes_in_group("workers"):
		counts[w.job] = counts.get(w.job, 0) + 1
	for w in worker_rows:
		var r: Dictionary = worker_rows[w]
		if not is_instance_valid(w) or not w.is_alive():
			r.activity.text = "gefallen"
			continue
		r.activity.text = w.activity()
		r.hp.text = "♥ %d/%d" % [ceili(w.hp), int(w.MAX_HP)]
		if r.has("food"):
			r.food.text = "Satt %d %% · Wasser %d %% · ☺ %d %%" % [int(w.hunger), int(w.thirst), int(w.mood)]
			r.food.tooltip_text = w.mood_text() + "
Unter 50 % arbeitet er langsamer, über 80 % schneller."
			r.food.mouse_filter = Control.MOUSE_FILTER_PASS
			r.food.add_theme_color_override("font_color", Color(0.95, 0.5, 0.4) if w.mood < 40.0 else (Color(0.6, 0.9, 0.55) if w.mood > 75.0 else Color(0.9, 0.88, 0.8)))
		if r.has("job"):
			r.job.text = w.JOB_NAMES[w.job]
			r.job.add_theme_color_override("font_color", JOB_COLORS.get(w.job, Color(0.7, 0.7, 0.7)))
	var parts := []
	for jb in JOB_BUTTONS:
		parts.append("%s: %d" % [jb[1] if jb[0] != "" else "ohne Arbeit", counts.get(jb[0], 0)])
	workers_summary.text = "  ".join(PackedStringArray(parts))
	var w0 := Net.world()
	if w0 and w0.has_method("camp_progress"):
		var prog: Array = w0.camp_progress()
		if not prog.is_empty():
			var bits := []
			for p in prog:
				bits.append("%s %s%d/%d" % [p[0], "✓ " if p[1] >= p[2] else "", p[1], p[2]])
			workers_summary.text += "
Nächste Stufe – %s: %s" % [w0.CAMP_LEVELS[w0.camp_level].name, " · ".join(PackedStringArray(bits))]


# ------------------------------------------------------------ Lager (wie eine Truhe)
var store_panel: PanelContainer
var store_box: VBoxContainer
var store_sel: Node = null
var store_hash := ""
var store_tick := 0.0


func open_store(s: Node) -> void:
	close_menus()
	store_sel = s
	if store_panel == null:
		store_panel = _panel(780, 600)
		store_box = VBoxContainer.new()
		store_box.add_theme_constant_override("separation", 8)
		store_panel.add_child(store_box)
	_build_store()
	store_panel.show()
	Game.set_ui_open(true)


func _build_store() -> void:
	for c in store_box.get_children():
		store_box.remove_child(c)
		c.queue_free()
	var s := store_sel
	if s == null or not is_instance_valid(s):
		close_menus()
		return
	store_hash = str(s.inv.slots)
	var nm: String = Game.BLUEPRINTS[s.id].name.get_slice(" (", 0)
	var title := _label("%s%s – %d %% voll" % [nm, ("  (Stufe %d)" % s.level) if s.id == "storage" else "", int(s.inv.fill() * 100.0)], 24, store_box)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, 8)
	var f: float = s.inv.fill()
	bar.draw.connect(func():
		bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Color(0, 0, 0, 0.5))
		bar.draw_rect(Rect2(Vector2.ZERO, Vector2(bar.size.x * f, bar.size.y)), Color(0.85, 0.4, 0.3) if f > 0.85 else Color(0.5, 0.8, 0.45)))
	store_box.add_child(bar)
	var g := GridContainer.new()
	g.columns = 9
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	var cc := CenterContainer.new()
	cc.add_child(g)
	store_box.add_child(cc)
	for i in s.inv.size():
		var sl: Dictionary = s.inv.slots[i]
		var idx: int = i
		g.add_child(_slot(sl.get("id", ""), sl.get("n", 0), "", func(btn):
			var cur: Dictionary = s.inv.slots[idx]
			if cur.is_empty():
				return
			var id: String = cur.id
			var n: int = 1 if btn == MOUSE_BUTTON_RIGHT else cur.n
			if n >= cur.n:
				s.inv.take_slot(idx)
			else:
				cur.n -= n
				s.inv.changed.emit()
			Game.add_item(id, n)
			_store_sync(s)
			_build_store()))
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 10)
	bh.alignment = BoxContainer.ALIGNMENT_CENTER
	store_box.add_child(bh)
	var all := Button.new()
	all.text = "Alles nehmen"
	all.focus_mode = Control.FOCUS_NONE
	all.pressed.connect(func():
		var c: Dictionary = s.inv.contents()
		for k in c:
			s.inv.take(k, c[k])
			Game.add_item(k, c[k])
		_store_sync(s)
		_build_store())
	bh.add_child(all)
	var put := Button.new()
	put.text = "Alles einlagern"
	put.tooltip_text = "Legt alles hinein, was hier passt – außer Werkzeugen und Sachen in der Hotbar"
	put.focus_mode = Control.FOCUS_NONE
	put.pressed.connect(func():
		var moved := 0
		var full := false
		for id in Game.inventory.keys():
			var have: int = Game.count(id)
			if have <= 0 or id in Game.TOOLS or id in Game.hotbar or not s.inv.accepts(id):
				continue
			var left: int = s.inv.add(id, have)
			if have - left > 0:
				Game.remove_items({id: have - left})
				moved += have - left
			if left > 0:
				full = true
		Game.notify(("%d Sachen eingelagert." % moved) + (" Das Lager ist voll." if full else ""))
		_store_sync(s)
		_build_store())
	bh.add_child(put)
	if s.id == "storage":
		var w: Node = s.get_parent()
		var up := Button.new()
		up.focus_mode = Control.FOCUS_NONE
		if s.level >= w.STORAGE_LEVELS.size():
			up.text = "Voll ausgebaut (%d Plätze)" % s.inv.size()
			up.disabled = true
		else:
			var cost: Dictionary = w.STORAGE_UPGRADE[s.level - 1]
			up.text = "Ausbauen auf Stufe %d (%d Plätze): %s" % [s.level + 1, w.STORAGE_LEVELS[s.level], Game.cost_text(cost)]
			up.disabled = not Game.has_items(cost)
			up.pressed.connect(func():
				var err: String = w.upgrade_storage(s)
				Game.notify(err if err != "" else "Werkstofflager ausgebaut!")
				_build_store())
		bh.add_child(up)
	elif s.inv.allowed.size() > 0:
		_label("Nur Munition: " + ", ".join(PackedStringArray(s.inv.allowed.map(func(a): return Game.item_name(a)))), 14, bh).modulate.a = 0.7
	store_box.add_child(HSeparator.new())
	_label("Dein Vorrat", 16, store_box)
	store_box.add_child(_player_grid(func(id, btn):
		if not s.inv.accepts(id):
			Game.notify("Hier passt nur Munition hinein.")
			return
		var n: int = 1 if btn == MOUSE_BUTTON_RIGHT else (Game.count(id) if Input.is_key_pressed(KEY_SHIFT) else mini(Game.count(id), Inv.stack_max(id)))
		var left: int = s.inv.add(id, n)
		Game.remove_items({id: n - left})
		if left > 0:
			Game.notify("Das Lager ist voll." + (" Ausbauen geht unten." if s.id == "storage" else ""))
		_store_sync(s)
		_build_store()))
	_label("Klick: ganzen Stapel verschieben · Rechtsklick: 1 Stück · Shift+Klick: alle einlagern · E / Esc: schließen", 13, store_box).modulate.a = 0.6


## Mehrspieler: Lagerinhalt an die Mitspieler (Lager gehören allen).
func _store_sync(s: Node) -> void:
	var w := Net.world()
	if w:
		w.net_store(s)


# ------------------------------------------------------------ Rohstoffhändler (Burg)
var trade_panel: PanelContainer
var trade_list: VBoxContainer
var trade_npc: Node


func open_trade(t: Node) -> void:
	close_menus()
	trade_npc = t
	if trade_panel == null:
		trade_panel = _panel(620, 600)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		trade_panel.add_child(v)
		var title := _label("Rohstoffhändler", 24, v)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_color_override("font_color", Color(0.7, 1.0, 0.6))
		var sc := ScrollContainer.new()
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(sc)
		trade_list = VBoxContainer.new()
		trade_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		trade_list.add_theme_constant_override("separation", 6)
		sc.add_child(trade_list)
	_refresh_trade()
	trade_panel.show()
	Game.set_ui_open(true)


func _refresh_trade() -> void:
	for c in trade_list.get_children():
		trade_list.remove_child(c)
		c.queue_free()
	_label("Gold: %d" % Game.money, 17, trade_list)
	var any := false
	for id in trade_npc.BASE:
		var n := Game.count(id)
		if n <= 0:
			continue
		any = true
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var l := _label("%s (%d) · %.1f Gold" % [Game.item_name(id), n, trade_npc.price(id)], 16, row)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var amts := [1]
		if n >= 10:
			amts.append(10)
		if n > 1 and n != 10:
			amts.append(n)
		for amt in amts:
			var b := Button.new()
			b.text = "Alle" if amt == n and amt > 1 else str(amt)
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(56, 30)
			var k: String = id
			var a: int = amt
			b.pressed.connect(func():
				trade_npc.sell(k, a)
				_refresh_trade())
			row.add_child(b)
		trade_list.add_child(row)
	if not any:
		_label("Nichts zu verkaufen", 16, trade_list).modulate.a = 0.6


# ------------------------------------------------------------ Gelehrter: Forschung
var research_panel: PanelContainer
var research_list: VBoxContainer
var _research_t := 0.0


func open_research(_npc: Node) -> void:
	close_menus()
	if research_panel == null:
		research_panel = _panel(760, 620)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		research_panel.add_child(v)
		var title := _title("Gelehrter – Forschung", 34, v)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_color_override("font_color", Color(0.7, 0.8, 1.0))
		var sc := ScrollContainer.new()
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(sc)
		research_list = VBoxContainer.new()
		research_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		research_list.add_theme_constant_override("separation", 10)
		sc.add_child(research_list)
	_refresh_research()
	research_panel.show()
	Game.set_ui_open(true)


func _refresh_research() -> void:
	for c in research_list.get_children():
		research_list.remove_child(c)
		c.queue_free()
	for id in Game.RESEARCH:
		var r: Dictionary = Game.RESEARCH[id]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var head := _label(r.name, 19, info)
		head.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
		_label(r.desc, 15, info).modulate.a = 0.85
		var done := Game.research_known(id)
		if not done:
			var cl := _label(Game.research_cost_text(r.cost), 14, info)
			cl.add_theme_color_override("font_color", Color(0.7, 1, 0.6) if Game.can_pay(r.cost) else Color(1, 0.6, 0.5))
		var right: Control
		if done:
			right = _label("✓ erforscht" if Game.has_research(id) else "✓ schon bekannt", 17)
			right.add_theme_color_override("font_color", Color(0.6, 1, 0.6))
		elif Game.research_active == id:
			right = _label("forscht ... %d s" % ceili(Game.research_left), 17)
			right.add_theme_color_override("font_color", Color(0.7, 0.85, 1))
		else:
			var b := Button.new()
			b.text = "Erforschen"
			b.focus_mode = Control.FOCUS_NONE
			b.disabled = Game.research_active != "" or not Game.can_pay(r.cost)
			b.tooltip_text = "Der Gelehrte forscht schon an etwas anderem" if Game.research_active != "" else ""
			var k: String = id
			b.pressed.connect(func(): _do_research(k))
			right = b
		right.custom_minimum_size = Vector2(150, 36)
		if right.get_parent():
			right.get_parent().remove_child(right)
		row.add_child(right)
		research_list.add_child(row)


func _do_research(id: String) -> void:
	var cost: Dictionary = Game.RESEARCH[id].cost
	if Game.research_active != "" or not Game.can_pay(cost):
		return
	var items := cost.duplicate()
	items.erase("gold")
	Game.remove_items(items)
	if cost.has("gold"):
		Game.add_money(-cost.gold)
	Game.inventory_changed.emit()
	var w := get_tree().current_scene
	if w and not w.has_method("start_research"):
		w = Net.world()
	if w:
		w.start_research(id)
	_refresh_research()


# ------------------------------------------------------------ Händler
var shop_panel: PanelContainer
var shop_list: VBoxContainer
var shop_merchant: Node


func open_shop(m: Node) -> void:
	close_menus()
	shop_merchant = m
	if shop_panel == null:
		shop_panel = _panel(820, 660)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		shop_panel.add_child(v)
		var title := _label("Sklavenhändler – Arbeiter & Baupläne", 24, v)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
		shop_list = VBoxContainer.new()
		shop_list.add_theme_constant_override("separation", 10)
		shop_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(shop_list)
		_label("Neue Arbeiter warten am Lagerfeuer · Beruf und Ausrüstung: E am Arbeiter oder G · Esc: schließen", 13, v).modulate.a = 0.6
	_refresh_shop()
	shop_panel.show()
	Game.set_ui_open(true)


func _refresh_shop() -> void:
	for c in shop_list.get_children():
		shop_list.remove_child(c)
		c.queue_free()
	_label("Dein Gold: %d" % Game.money, 17, shop_list)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	shop_list.add_child(grid)
	for i in shop_merchant.offers.size():
		var o: Dictionary = shop_merchant.offers[i]
		var tile := PanelContainer.new()
		tile.custom_minimum_size = Vector2(250, 0)
		tile.add_theme_stylebox_override("panel", _style(Color(0.2, 0.14, 0.08, 0.92), Color(0.55, 0.42, 0.24)))
		grid.add_child(tile)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 3)
		tile.add_child(v)
		var top := HBoxContainer.new()
		v.add_child(top)
		var nl := _label(o.name, 19, top)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.add_theme_color_override("font_color", Color(1, 0.92, 0.75))
		var pl := _label("%d G" % o.price, 16, top)
		pl.add_theme_color_override("font_color", Color(1, 0.82, 0.3))
		for k in shop_merchant.STAT_KEYS:
			var r := HBoxContainer.new()
			r.add_theme_constant_override("separation", 6)
			v.add_child(r)
			r.add_child(_stat_icon(k))
			var sl := _label(STAT_LONG.get(k, k), 13, r)
			sl.custom_minimum_size.x = 82
			sl.modulate.a = 0.85
			r.add_child(_dots(o.stats[k], 5.0))
		var buy := Button.new()
		buy.text = "Kaufen"
		buy.custom_minimum_size = Vector2(0, 32)
		buy.focus_mode = Control.FOCUS_NONE
		var no_hut: bool = shop_merchant.get_parent().free_huts() <= 0
		buy.disabled = Game.money < o.price or no_hut
		if no_hut:
			buy.text = "Kein freies Haus"
			buy.tooltip_text = "Jeder Arbeiter braucht eine eigene Hütte. Baue erst eine."
		buy.pressed.connect(func():
			if shop_merchant.buy(i):
				_refresh_shop())
		v.add_child(buy)
	# Baupläne für Belagerungsgeschütze
	var plans: Array = shop_merchant.plan_offers()
	if not plans.is_empty():
		_label("Baupläne", 17, shop_list)
		var ph := HBoxContainer.new()
		ph.add_theme_constant_override("separation", 10)
		shop_list.add_child(ph)
		for p in plans:
			var pb := Button.new()
			pb.text = "%s\n%d Gold" % [Game.BLUEPRINTS[p.id].name, p.price]
			pb.custom_minimum_size = Vector2(160, 60)
			pb.focus_mode = Control.FOCUS_NONE
			pb.disabled = Game.money < p.price
			var pid: String = p.id
			pb.pressed.connect(func():
				if shop_merchant.buy_plan(pid):
					_refresh_shop())
			ph.add_child(pb)


func _refresh_inventory() -> void:
	for c in inv_grid.get_children():
		c.queue_free()
	var items := []
	for id in Game.inventory:
		if Game.inventory[id] > 0:
			items.append([id, Game.inventory[id]])
	items = items.filter(func(it): return not Game.hotbar.has(it[0]))   # liegt schon in der Hotbar
	for i in maxi(18, ceili(items.size() / 6.0) * 6):
		inv_grid.add_child(_tile(items[i][0], items[i][1]) if i < items.size() else _tile("", 0))
	inv_info.text = "Gold: %d" % Game.money
	_build_player_gear()
	inv_items.visible = inv_tab == "items"
	inv_skills.visible = inv_tab == "skills"
	if inv_tab == "skills":
		_build_skills()
		inv_hint.text = ""
	else:
		inv_hint.text = ""


## Eine Inventarkachel: Symbol, Name, Anzahl oben rechts.
func _tile(id: String, amount: int) -> Panel:
	var t := Panel.new()
	t.custom_minimum_size = Vector2(92, 92)
	var filled := id != ""
	t.add_theme_stylebox_override("panel", _style(Color(0.2, 0.16, 0.11) if filled else Color(0.13, 0.11, 0.08, 0.8), Color(0.5, 0.4, 0.25) if filled else Color(0.25, 0.2, 0.14)))
	if not filled:
		return t
	t.tooltip_text = "Holzaxt" if id == "axe" else Game.item_name(id)
	t.set_drag_forwarding(func(_p): return _drag_data(t, id, -1), Callable(), Callable())
	t.gui_input.connect(func(ev):
		# Shift+Linksklick: auf den ersten freien Hotbarplatz
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and ev.shift_pressed:
			if Game.player_gear.has(Game.gear_slot(id)) or id in Game.RINGS:   # Rüstung und Ringe: gleich anlegen
				Game.equip_player(id)
				_refresh_inventory()
			else:
				Game.quick_to_hotbar(id))
	var icon := Control.new()
	_place(icon, Control.PRESET_CENTER_TOP, -24, 10, 24, 58)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(_draw_icon.bind(icon, id))
	t.add_child(icon)
	var name_l := Label.new()
	name_l.text = t.tooltip_text
	name_l.add_theme_font_size_override("font_size", 12)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(name_l, Control.PRESET_BOTTOM_WIDE, 2, -24, -2, -4)
	t.add_child(name_l)
	if id not in Game.TOOLS:
		var n := _label(str(amount), 18, t)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_place(n, Control.PRESET_TOP_RIGHT, -50, 2, -6, 26)
	return t


## Startet das Ziehen eines Gegenstands (from = Hotbarplatz oder -1 fürs Inventar).
func _drag_data(src: Control, id: String, from: int) -> Variant:
	if id == "":
		return null
	var prev: Control
	if Game.BLUEPRINTS.has(id):
		var l := _label(Game.slot_name(id), 16, null)
		prev = l
	else:
		prev = _tile(id, 0)
	prev.modulate.a = 0.8
	src.set_drag_preview(prev)
	var d := {"id": id}
	if from >= 0:
		d["from"] = from
	return d


func _drop_on_slot(idx: int, d: Dictionary) -> void:
	if d.has("from"):
		Game.swap_hotbar(d.from, idx)
	else:
		Game.set_hotbar_slot(idx, d.id)


## Einfache gezeichnete Symbole für die Rohstoffe.
## Werkzeuge und Waffen: Bilder der Blender-Modelle (tests/make_icons.tscn rendert sie).
const MODEL_ICONS := ["axe", "iron_axe", "pickaxe", "iron_pickaxe", "sword", "iron_sword", "bow"]
static var _model_icon_cache := {}


static func model_icon(id: String) -> Texture2D:
	if not id in MODEL_ICONS:
		return null
	if not _model_icon_cache.has(id):
		var path := "res://assets/icons/%s.png" % id
		_model_icon_cache[id] = load(path) if ResourceLoader.exists(path) else null
	return _model_icon_cache[id]


## Haltbarkeitsbalken unter einem Werkzeug (nur wenn schon abgenutzt).
func _draw_wear(c: Control, id: String) -> void:
	var f := Game.durability(id)
	if f >= 0.999 or Game.count(id) <= 0:
		return
	c.draw_rect(Rect2(2, 50, 44, 5), Color(0, 0, 0, 0.75))
	c.draw_rect(Rect2(3, 51, 42 * f, 3), Color(1.0 - f, 0.2 + 0.7 * f, 0.15).lerp(Color(0.9, 0.1, 0.1), 0.0 if f > 0.25 else 0.4))


## Schlüssel: Ring als Griff, langer Schaft, Bart mit Zacken. Bronze, Silber, Gold; Tempel mit violettem Stein.
func _draw_key(c: Control, id: String) -> void:
	var tier := int(id.right(1))
	var col: Color = [Color(0.75, 0.5, 0.25), Color(0.8, 0.82, 0.86), Color(0.95, 0.78, 0.25)][clampi(tier - 1, 0, 2)]
	var dark := col.darkened(0.5)
	var bow := Vector2(14, 14)
	c.draw_arc(bow, 8, 0, TAU, 24, dark, 6)
	c.draw_arc(bow, 8, 0, TAU, 24, col, 3.5)
	c.draw_line(Vector2(19, 19), Vector2(40, 40), dark, 6)
	c.draw_line(Vector2(19, 19), Vector2(40, 40), col, 3.5)
	for t in [Vector2(30, 30), Vector2(36, 36)]:   # Bart
		c.draw_line(t, t + Vector2(6, -6), dark, 5)
		c.draw_line(t, t + Vector2(6, -6), col, 2.5)
	c.draw_arc(bow, 7, PI * 1.1, PI * 1.5, 6, col.lightened(0.5), 1.5)
	if id.begins_with("key_t"):
		c.draw_circle(bow, 3, Color(0.6, 0.2, 0.85))


## Ringe: Goldreif (Königsring mit Krone) mit einem Stein in der Farbe seiner Wirkung.
const RING_GEMS := {"ring_strength": Color(0.85, 0.15, 0.12), "ring_guard": Color(0.3, 0.45, 0.9), "ring_archer": Color(0.2, 0.7, 0.3),
	"ring_swift": Color(0.6, 0.9, 1.0), "ring_life": Color(1.0, 0.45, 0.6), "ring_stamina": Color(1.0, 0.75, 0.15),
	"ring_gold": Color(1.0, 0.95, 0.5), "ring_king": Color(0.6, 0.2, 0.85)}
func _draw_ring(c: Control, id: String) -> void:
	var band := Color(0.92, 0.74, 0.25) if id != "ring_guard" else Color(0.8, 0.82, 0.86)
	c.draw_arc(Vector2(24, 30), 13, 0, TAU, 32, band.darkened(0.45), 7)
	c.draw_arc(Vector2(24, 30), 13, 0, TAU, 32, band, 4)
	c.draw_arc(Vector2(24, 30), 13, PI * 1.1, PI * 1.5, 8, band.lightened(0.5), 1.5)
	var gem: Color = RING_GEMS.get(id, Color.WHITE)
	var g := PackedVector2Array([Vector2(24, 8), Vector2(32, 16), Vector2(24, 24), Vector2(16, 16)])
	c.draw_colored_polygon(g, gem)
	c.draw_polyline(g + PackedVector2Array([g[0]]), gem.darkened(0.5), 1.5)
	c.draw_colored_polygon(PackedVector2Array([Vector2(24, 10), Vector2(28, 14), Vector2(24, 15)]), gem.lightened(0.6))
	if id == "ring_king":   # kleine Krone über dem Stein
		c.draw_colored_polygon(PackedVector2Array([Vector2(15, 7), Vector2(17, 1), Vector2(20, 5), Vector2(24, 0), Vector2(28, 5), Vector2(31, 1), Vector2(33, 7)]), Color(1, 0.82, 0.2))


func _draw_icon(c: Control, id: String) -> void:
	var tex := model_icon(id)
	if tex:
		c.draw_texture_rect(tex, Rect2(-4, -4, 56, 56), false)
		return
	if id.begins_with("ring_"):
		_draw_ring(c, id)
		return
	if id.begins_with("key_"):
		_draw_key(c, id)
		return
	var col: Color = ICON_COLORS.get(id, Color.GRAY)
	var dark := col.darkened(0.4)
	match id:
		"stick":
			c.draw_line(Vector2(8, 42), Vector2(40, 6), dark, 7)
			c.draw_line(Vector2(8, 42), Vector2(40, 6), col, 4)
			c.draw_line(Vector2(26, 22), Vector2(36, 26), col, 3)
		"pebble":   # flache, kantige Kiesel (Steinkugeln sind rund)
			for pb in [[Vector2(14, 34), 1.0], [Vector2(32, 30), 0.8], [Vector2(24, 18), 0.6]]:
				var q: Vector2 = pb[0]
				var k: float = pb[1]
				var poly := PackedVector2Array([q + Vector2(-11, 2) * k, q + Vector2(-5, -7) * k, q + Vector2(6, -6) * k, q + Vector2(11, 1) * k, q + Vector2(4, 7) * k, q + Vector2(-7, 6) * k])
				c.draw_colored_polygon(poly, dark)
				c.draw_colored_polygon(PackedVector2Array(Array(poly).map(func(v): return q + (v - q) * 0.8 - Vector2(1, 1))), col)
		"wood":
			c.draw_rect(Rect2(6, 14, 30, 20), dark)
			c.draw_rect(Rect2(6, 16, 28, 16), col)
			c.draw_circle(Vector2(36, 24), 10, Color(0.75, 0.58, 0.35))
			c.draw_arc(Vector2(36, 24), 6, 0, TAU, 16, dark, 1.5)
		"stone":
			var pts := PackedVector2Array([Vector2(6, 38), Vector2(12, 14), Vector2(28, 6), Vector2(42, 18), Vector2(40, 40)])
			c.draw_colored_polygon(pts, col)
			c.draw_polyline(pts + PackedVector2Array([pts[0]]), dark, 2)
		"iron":
			var ingot := PackedVector2Array([Vector2(4, 36), Vector2(12, 18), Vector2(36, 18), Vector2(44, 36)])
			c.draw_colored_polygon(ingot, col)
			c.draw_polyline(ingot + PackedVector2Array([ingot[0]]), dark, 2)
		"axe":
			c.draw_line(Vector2(10, 44), Vector2(34, 6), Color(0.45, 0.3, 0.15), 5)
			c.draw_colored_polygon(PackedVector2Array([Vector2(26, 6), Vector2(44, 2), Vector2(42, 22), Vector2(30, 16)]), Color(0.55, 0.55, 0.52))
		"pickaxe":
			c.draw_line(Vector2(12, 44), Vector2(30, 10), Color(0.45, 0.3, 0.15), 5)
			c.draw_polyline(PackedVector2Array([Vector2(8, 14), Vector2(22, 6), Vector2(32, 8), Vector2(44, 20)]), col, 6)
		"iron_axe":
			c.draw_line(Vector2(10, 44), Vector2(34, 6), Color(0.45, 0.3, 0.15), 5)
			c.draw_colored_polygon(PackedVector2Array([Vector2(26, 6), Vector2(44, 2), Vector2(42, 22), Vector2(30, 16)]), Color(0.78, 0.8, 0.85))
		"iron_pickaxe":
			c.draw_line(Vector2(12, 44), Vector2(30, 10), Color(0.45, 0.3, 0.15), 5)
			c.draw_polyline(PackedVector2Array([Vector2(8, 14), Vector2(22, 6), Vector2(32, 8), Vector2(44, 20)]), Color(0.78, 0.8, 0.85), 6)
		"iron_sword":
			c.draw_line(Vector2(10, 38), Vector2(42, 6), Color(0.8, 0.82, 0.88), 6)
			c.draw_line(Vector2(8, 30), Vector2(18, 40), Color(0.6, 0.5, 0.2), 4)
			c.draw_line(Vector2(5, 43), Vector2(12, 36), Color(0.3, 0.2, 0.1), 4)
		"armor", "copper_armor":
			var ac := Color(0.68, 0.7, 0.75) if id == "armor" else Color(0.82, 0.5, 0.26)
			var pl := PackedVector2Array([Vector2(10, 8), Vector2(18, 4), Vector2(24, 9), Vector2(30, 4), Vector2(38, 8), Vector2(42, 18), Vector2(36, 20), Vector2(36, 42), Vector2(12, 42), Vector2(12, 20), Vector2(6, 18)])
			c.draw_colored_polygon(pl, ac)
			c.draw_polyline(pl + PackedVector2Array([pl[0]]), ac.darkened(0.5), 2)
			c.draw_line(Vector2(24, 12), Vector2(24, 40), ac.darkened(0.25), 2)
		"copper_ore":
			var cpts := PackedVector2Array([Vector2(6, 38), Vector2(12, 14), Vector2(28, 6), Vector2(42, 18), Vector2(40, 40)])
			c.draw_colored_polygon(cpts, Color(0.47, 0.47, 0.5))
			c.draw_polyline(cpts + PackedVector2Array([cpts[0]]), Color(0.28, 0.28, 0.3), 2)
			for pt in [Vector2(18, 20), Vector2(30, 16), Vector2(24, 30), Vector2(34, 32)]:
				c.draw_circle(pt, 4, Color(0.88, 0.52, 0.25))
			c.draw_circle(Vector2(15, 32), 2.5, Color(0.35, 0.65, 0.5))
		"archer_tower":
			for x in [12, 36]:
				c.draw_line(Vector2(x, 46), Vector2(x, 28), Color(0.4, 0.27, 0.13), 4)
			c.draw_rect(Rect2(6, 22, 36, 5), Color(0.5, 0.35, 0.18))
			for x in [8, 18, 28, 38]:
				c.draw_rect(Rect2(x - 3, 14, 6, 9), Color(0.45, 0.3, 0.15))
			c.draw_arc(Vector2(30, 8), 9, -PI * 0.5, PI * 0.5, 8, Color(0.4, 0.28, 0.12), 3)
			c.draw_line(Vector2(30, -1), Vector2(30, 17), Color(0.9, 0.88, 0.8), 1)
		"rampart":
			c.draw_rect(Rect2(4, 18, 40, 28), col)
			for x in [4, 20, 36]:
				c.draw_rect(Rect2(x, 8, 8, 10), col.lightened(0.1))
			for y in [26, 36]:
				c.draw_line(Vector2(4, y), Vector2(44, y), dark, 2)
			for x in [16, 32]:
				c.draw_line(Vector2(x, 18), Vector2(x, 26), dark, 2)
		"ladder":
			for x in [14, 34]:
				c.draw_line(Vector2(x, 46), Vector2(x, 2), col.darkened(0.2), 4)
			for y in range(8, 46, 9):
				c.draw_line(Vector2(14, y), Vector2(34, y), col, 3)
		"crossbow_tower":
			for x in [12, 36]:
				c.draw_line(Vector2(x, 46), Vector2(x, 22), Color(0.4, 0.27, 0.13), 4)
			c.draw_line(Vector2(12, 30), Vector2(36, 40), Color(0.3, 0.2, 0.1), 2)
			c.draw_rect(Rect2(6, 18, 36, 5), Color(0.5, 0.35, 0.18))
			c.draw_line(Vector2(10, 12), Vector2(38, 12), Color(0.5, 0.35, 0.18), 4)
			c.draw_arc(Vector2(24, 16), 12, -PI * 0.85, -PI * 0.15, 10, Color(0.4, 0.28, 0.12), 3)
			c.draw_line(Vector2(24, 12), Vector2(24, 2), Color(0.75, 0.75, 0.78), 2)
		"catapult":
			for x in [12, 36]:
				c.draw_circle(Vector2(x, 40), 6, Color(0.3, 0.2, 0.1))
			c.draw_rect(Rect2(6, 32, 36, 6), Color(0.5, 0.35, 0.18))
			c.draw_line(Vector2(18, 34), Vector2(40, 8), Color(0.55, 0.4, 0.2), 4)
			c.draw_circle(Vector2(40, 8), 5, Color(0.55, 0.55, 0.55))
			c.draw_line(Vector2(14, 34), Vector2(22, 18), Color(0.4, 0.27, 0.13), 3)
		"cannon":
			c.draw_line(Vector2(10, 32), Vector2(42, 18), Color(0.18, 0.18, 0.2), 10)
			c.draw_circle(Vector2(20, 36), 9, Color(0.4, 0.27, 0.13))
			c.draw_circle(Vector2(20, 36), 3, Color(0.2, 0.2, 0.22))
			c.draw_rect(Rect2(6, 40, 20, 5), Color(0.35, 0.24, 0.12))
		"wall_crossbow":   # Armbrust auf einem Mauerstück
			c.draw_rect(Rect2(8, 30, 32, 16), Color(0.55, 0.55, 0.57))
			for y in [36, 42]:
				c.draw_line(Vector2(8, y), Vector2(40, y), Color(0.38, 0.38, 0.4), 1)
			c.draw_line(Vector2(24, 30), Vector2(24, 20), Color(0.45, 0.3, 0.15), 4)
			c.draw_line(Vector2(8, 18), Vector2(40, 18), Color(0.5, 0.35, 0.18), 4)
			c.draw_arc(Vector2(24, 26), 16, -PI * 0.85, -PI * 0.15, 12, Color(0.4, 0.28, 0.12), 3)
			c.draw_line(Vector2(24, 18), Vector2(24, 4), Color(0.75, 0.75, 0.78), 2)
		"ballista":
			c.draw_line(Vector2(8, 40), Vector2(40, 40), Color(0.35, 0.25, 0.12), 4)
			c.draw_line(Vector2(24, 40), Vector2(24, 24), Color(0.45, 0.3, 0.15), 4)
			c.draw_line(Vector2(6, 22), Vector2(42, 22), Color(0.5, 0.35, 0.18), 5)
			c.draw_arc(Vector2(24, 30), 18, -PI * 0.85, -PI * 0.15, 12, Color(0.4, 0.28, 0.12), 3)
			c.draw_line(Vector2(24, 22), Vector2(24, 6), Color(0.75, 0.75, 0.78), 2)
		"wheat":
			for x in [14, 24, 34]:
				c.draw_line(Vector2(x, 44), Vector2(x, 16), Color(0.7, 0.62, 0.28), 2)
				c.draw_colored_polygon(PackedVector2Array([Vector2(x - 4, 16), Vector2(x, 4), Vector2(x + 4, 16), Vector2(x, 22)]), Color(0.92, 0.8, 0.35))
		"potato", "baked_potato":
			var pc := Color(0.62, 0.45, 0.25) if id == "potato" else Color(0.75, 0.5, 0.2)
			c.draw_circle(Vector2(20, 28), 12, pc)
			c.draw_circle(Vector2(30, 24), 10, pc)
			c.draw_circle(Vector2(18, 26), 2, pc.darkened(0.4))
			c.draw_circle(Vector2(31, 21), 2, pc.darkened(0.4))
			if id == "baked_potato":
				c.draw_line(Vector2(16, 26), Vector2(34, 22), Color(1, 0.9, 0.5), 3)
		"carrot":
			c.draw_colored_polygon(PackedVector2Array([Vector2(18, 14), Vector2(32, 14), Vector2(25, 46)]), Color(0.95, 0.5, 0.1))
			for dx in [-6, 0, 6]:
				c.draw_line(Vector2(25, 14), Vector2(25 + dx, 2), Color(0.25, 0.6, 0.2), 3)
		"hoe":
			c.draw_line(Vector2(12, 44), Vector2(32, 10), Color(0.45, 0.3, 0.15), 4)
			c.draw_colored_polygon(PackedVector2Array([Vector2(28, 6), Vector2(42, 10), Vector2(40, 18), Vector2(30, 14)]), Color(0.6, 0.6, 0.64))
		"sapling":
			c.draw_line(Vector2(24, 44), Vector2(24, 20), Color(0.45, 0.3, 0.15), 4)
			c.draw_rect(Rect2(14, 8, 20, 16), Color(0.3, 0.6, 0.25))
			c.draw_rect(Rect2(18, 4, 12, 6), Color(0.4, 0.7, 0.3))
			c.draw_rect(Rect2(14, 42, 20, 5), Color(0.35, 0.24, 0.12))
		"seed_wheat", "seed_potato", "seed_carrot":
			# Saatbeutel mit ein paar Körnern
			var sc: Color = {"seed_wheat": Color(0.92, 0.8, 0.35), "seed_potato": Color(0.62, 0.45, 0.25), "seed_carrot": Color(0.95, 0.5, 0.1)}[id]
			c.draw_colored_polygon(PackedVector2Array([Vector2(12, 18), Vector2(36, 18), Vector2(42, 44), Vector2(6, 44)]), Color(0.7, 0.58, 0.4))
			c.draw_line(Vector2(14, 18), Vector2(34, 18), Color(0.4, 0.3, 0.2), 3)
			c.draw_line(Vector2(24, 18), Vector2(24, 10), Color(0.4, 0.3, 0.2), 2)
			match id:   # Pflanze aufgedruckt, damit man die Beutel sicher unterscheidet
				"seed_wheat":
					for x in [18, 24, 30]:
						c.draw_line(Vector2(x, 42), Vector2(x, 28), Color(0.5, 0.4, 0.15), 2)
						c.draw_colored_polygon(PackedVector2Array([Vector2(x - 3, 30), Vector2(x, 22), Vector2(x + 3, 30), Vector2(x, 34)]), sc)
				"seed_potato":
					c.draw_circle(Vector2(20, 34), 6, sc)
					c.draw_circle(Vector2(29, 32), 5, sc)
					c.draw_circle(Vector2(20, 33), 1.5, sc.darkened(0.5))
					c.draw_circle(Vector2(30, 31), 1.5, sc.darkened(0.5))
				"seed_carrot":
					c.draw_colored_polygon(PackedVector2Array([Vector2(19, 28), Vector2(29, 28), Vector2(24, 43)]), sc)
					for dx in [-3, 0, 3]:
						c.draw_line(Vector2(24, 28), Vector2(24 + dx, 22), Color(0.25, 0.6, 0.2), 2)
		"bread":
			c.draw_colored_polygon(PackedVector2Array([Vector2(6, 34), Vector2(10, 18), Vector2(24, 12), Vector2(38, 18), Vector2(42, 34)]), Color(0.78, 0.52, 0.22))
			for x in [16, 24, 32]:
				c.draw_line(Vector2(x - 3, 20), Vector2(x + 3, 28), Color(0.95, 0.8, 0.5), 2)
		"shovel":   # senkrechter Spaten mit breitem, rundem Blatt und Quergriff
			c.draw_line(Vector2(24, 8), Vector2(24, 28), Color(0.45, 0.3, 0.15), 4)
			c.draw_line(Vector2(17, 6), Vector2(31, 6), Color(0.45, 0.3, 0.15), 4)
			var blade := PackedVector2Array([Vector2(14, 26), Vector2(34, 26), Vector2(34, 38)])
			for i in 9:
				var a := PI * i / 8.0
				blade.append(Vector2(24 + cos(a) * 10, 38 + sin(a) * 9))
			blade.append(Vector2(14, 38))
			c.draw_colored_polygon(blade, Color(0.6, 0.6, 0.64))
			c.draw_line(Vector2(17, 28), Vector2(17, 40), Color(0.78, 0.78, 0.82), 2)
		"dirt":   # Erdhaufen mit Krümeln und Grashalm
			c.draw_colored_polygon(PackedVector2Array([Vector2(4, 42), Vector2(12, 26), Vector2(22, 18), Vector2(32, 22), Vector2(42, 34), Vector2(44, 42)]), Color(0.36, 0.25, 0.15))
			c.draw_colored_polygon(PackedVector2Array([Vector2(12, 30), Vector2(22, 22), Vector2(30, 25), Vector2(22, 30)]), Color(0.47, 0.34, 0.21))
			for pt in [Vector2(14, 38), Vector2(26, 34), Vector2(34, 39), Vector2(20, 41), Vector2(38, 36)]:
				c.draw_rect(Rect2(pt, Vector2(3, 3)), Color(0.26, 0.17, 0.1))
			c.draw_line(Vector2(24, 19), Vector2(21, 9), Color(0.3, 0.6, 0.22), 2)
			c.draw_line(Vector2(25, 19), Vector2(29, 11), Color(0.35, 0.65, 0.25), 2)
		"stone_ball":   # runde Geschosse mit Glanzpunkt, gestapelt
			for pt in [Vector2(14, 36), Vector2(34, 36), Vector2(24, 20)]:
				c.draw_circle(pt, 10, Color(0.22, 0.22, 0.24))
				c.draw_circle(pt, 8.5, Color(0.5, 0.5, 0.53))
				c.draw_circle(pt - Vector2(3, 3), 2.5, Color(0.85, 0.85, 0.88))
		"stone_wall":   # Mauerstück aus Ziegeln (Steinblock ist ein glatter Würfel)
			c.draw_rect(Rect2(4, 12, 40, 32), Color(0.4, 0.4, 0.42))
			for row in 4:
				var y := 12 + row * 8
				var off := 0 if row % 2 == 0 else 6
				for bx in range(-1, 4):
					var x0 := 4 + off + bx * 12
					var r := Rect2(maxf(x0, 4), y + 1, minf(x0 + 11, 44) - maxf(x0, 4), 6)
					if r.size.x > 1:
						c.draw_rect(r, Color(0.6, 0.6, 0.62) if (row + bx) % 3 else Color(0.54, 0.54, 0.56))
			for x in [4, 18, 32]:   # Zinnen
				c.draw_rect(Rect2(x, 4, 10, 8), Color(0.58, 0.58, 0.6))
		"wood_block", "stone_block", "dirt_block":
			var top := PackedVector2Array([Vector2(24, 4), Vector2(44, 14), Vector2(24, 24), Vector2(4, 14)])
			c.draw_colored_polygon(top, col.lightened(0.25))
			c.draw_colored_polygon(PackedVector2Array([Vector2(4, 14), Vector2(24, 24), Vector2(24, 46), Vector2(4, 36)]), col)
			c.draw_colored_polygon(PackedVector2Array([Vector2(24, 24), Vector2(44, 14), Vector2(44, 36), Vector2(24, 46)]), dark)
		"palisade":
			for x in [8, 20, 32]:
				c.draw_colored_polygon(PackedVector2Array([Vector2(x, 46), Vector2(x, 12), Vector2(x + 4, 4), Vector2(x + 8, 12), Vector2(x + 8, 46)]), col if x != 20 else dark)
			c.draw_line(Vector2(4, 30), Vector2(44, 30), Color(0.3, 0.2, 0.1), 3)
		"spikes":   # schräger Spitzpfahl mit Kieseln am Fuß
			c.draw_line(Vector2(18, 42), Vector2(38, 8), col.darkened(0.4), 7)
			c.draw_line(Vector2(18, 42), Vector2(38, 8), col, 4)
			c.draw_colored_polygon(PackedVector2Array([Vector2(35, 12), Vector2(42, 2), Vector2(40, 14)]), col.lightened(0.2))
			for pb in [Vector2(10, 42), Vector2(17, 45), Vector2(26, 43), Vector2(33, 45), Vector2(22, 38)]:
				c.draw_circle(pb, 4, Color(0.58, 0.58, 0.56))
				c.draw_circle(pb - Vector2(1, 1), 2, Color(0.72, 0.72, 0.7))
		"hut":
			c.draw_rect(Rect2(10, 22, 28, 22), Color(0.55, 0.38, 0.2))
			c.draw_colored_polygon(PackedVector2Array([Vector2(5, 24), Vector2(24, 6), Vector2(43, 24)]), Color(0.42, 0.24, 0.14))
			c.draw_rect(Rect2(20, 30, 9, 14), Color(0.25, 0.16, 0.08))
			c.draw_rect(Rect2(31, 27, 5, 5), Color(0.95, 0.8, 0.45))
		"torch":
			c.draw_line(Vector2(24, 46), Vector2(24, 18), Color(0.42, 0.28, 0.14), 5)
			c.draw_circle(Vector2(24, 14), 8, Color(1, 0.55, 0.1))
			c.draw_circle(Vector2(24, 12), 4, Color(1, 0.9, 0.4))
		"workbench":
			c.draw_rect(Rect2(4, 16, 40, 8), col)
			c.draw_rect(Rect2(7, 24, 5, 20), dark)
			c.draw_rect(Rect2(36, 24, 5, 20), dark)
			c.draw_line(Vector2(14, 14), Vector2(26, 4), Color(0.55, 0.55, 0.52), 3)
		"sword":
			c.draw_line(Vector2(10, 38), Vector2(40, 8), col, 6)
			c.draw_line(Vector2(8, 30), Vector2(18, 40), Color(0.42, 0.28, 0.14), 4)
			c.draw_line(Vector2(5, 43), Vector2(12, 36), Color(0.3, 0.2, 0.1), 4)
		"bow":
			c.draw_arc(Vector2(14, 24), 22, -PI / 2.4, PI / 2.4, 16, col, 5)
			c.draw_line(Vector2(14 + 22 * cos(PI / 2.4), 24 - 22 * sin(PI / 2.4)), Vector2(14 + 22 * cos(PI / 2.4), 24 + 22 * sin(PI / 2.4)), Color(0.9, 0.88, 0.8), 1.5)
		"arrow":
			c.draw_line(Vector2(6, 42), Vector2(40, 8), col, 3)
			c.draw_colored_polygon(PackedVector2Array([Vector2(42, 4), Vector2(34, 8), Vector2(40, 14)]), Color(0.55, 0.55, 0.57))
			c.draw_line(Vector2(6, 42), Vector2(12, 42), Color(0.9, 0.9, 0.9), 3)
			c.draw_line(Vector2(6, 42), Vector2(6, 36), Color(0.9, 0.9, 0.9), 3)
		"chief_helmet":
			var m := Color(0.3, 0.29, 0.32)
			c.draw_line(Vector2(10, 28), Vector2(2, 8), Color(0.92, 0.87, 0.72), 5)   # Hörner
			c.draw_line(Vector2(38, 28), Vector2(46, 8), Color(0.92, 0.87, 0.72), 5)
			c.draw_arc(Vector2(24, 30), 16, PI, TAU, 20, m, 12)
			c.draw_rect(Rect2(6, 28, 36, 6), Color(0.65, 0.12, 0.08))
			c.draw_line(Vector2(24, 12), Vector2(24, 26), Color(0.75, 0.6, 0.25), 3)
		"copper_helmet", "iron_helmet":
			var m := _metal(id)
			c.draw_arc(Vector2(24, 30), 16, PI, TAU, 20, m, 12)
			c.draw_rect(Rect2(6, 28, 36, 6), m.darkened(0.25))
			c.draw_line(Vector2(24, 12), Vector2(24, 26), m.lightened(0.3), 2)
		"copper_armor", "armor":
			var m := _metal(id)
			var body := PackedVector2Array([Vector2(8, 10), Vector2(18, 6), Vector2(30, 6), Vector2(40, 10), Vector2(36, 22), Vector2(34, 42), Vector2(14, 42), Vector2(12, 22)])
			c.draw_colored_polygon(body, m)
			c.draw_polyline(body + PackedVector2Array([body[0]]), m.darkened(0.4), 2)
			c.draw_line(Vector2(24, 10), Vector2(24, 40), m.lightened(0.25), 2)
		"copper_legs", "iron_legs":
			var m := _metal(id)
			c.draw_rect(Rect2(10, 6, 28, 8), m.darkened(0.2))
			c.draw_rect(Rect2(10, 14, 11, 30), m)
			c.draw_rect(Rect2(27, 14, 11, 30), m)
		"copper_boots", "iron_boots":
			var m := _metal(id).darkened(0.15)
			for bx in [6, 26]:
				c.draw_colored_polygon(PackedVector2Array([Vector2(bx, 14), Vector2(bx + 9, 14), Vector2(bx + 9, 34), Vector2(bx + 17, 36), Vector2(bx + 17, 42), Vector2(bx, 42)]), m)
		"fish", "cooked_fish":
			var fc := Color(0.55, 0.65, 0.78) if id == "fish" else Color(0.75, 0.45, 0.18)
			c.draw_colored_polygon(PackedVector2Array([Vector2(4, 26), Vector2(14, 15), Vector2(30, 14), Vector2(36, 24), Vector2(30, 34), Vector2(14, 34)]), fc)
			c.draw_colored_polygon(PackedVector2Array([Vector2(34, 24), Vector2(46, 14), Vector2(46, 34)]), fc.darkened(0.2))
			c.draw_circle(Vector2(12, 22), 2.2, Color(0.1, 0.1, 0.12))
			if id == "cooked_fish":
				for x in [18, 24, 30]:
					c.draw_line(Vector2(x, 17), Vector2(x - 3, 31), Color(0.4, 0.2, 0.08), 2)
		"meat", "cooked_meat":
			var mc := Color(0.82, 0.3, 0.3) if id == "meat" else Color(0.6, 0.32, 0.15)
			c.draw_circle(Vector2(20, 22), 13, mc)
			c.draw_circle(Vector2(17, 19), 5, mc.lightened(0.25))
			c.draw_line(Vector2(28, 30), Vector2(40, 42), Color(0.95, 0.92, 0.85), 5)
			c.draw_circle(Vector2(41, 43), 4, Color(0.95, 0.92, 0.85))
		"hide":
			c.draw_colored_polygon(PackedVector2Array([Vector2(8, 12), Vector2(18, 8), Vector2(30, 8), Vector2(40, 12), Vector2(36, 26), Vector2(42, 40), Vector2(24, 36), Vector2(6, 40), Vector2(12, 26)]), Color(0.6, 0.42, 0.25))
			c.draw_circle(Vector2(24, 22), 6, Color(0.7, 0.52, 0.32))
		"copper_bar":
			c.draw_colored_polygon(PackedVector2Array([Vector2(6, 32), Vector2(14, 20), Vector2(42, 20), Vector2(36, 32)]), Color(0.85, 0.5, 0.25))
			c.draw_colored_polygon(PackedVector2Array([Vector2(6, 32), Vector2(36, 32), Vector2(36, 38), Vector2(6, 38)]), Color(0.65, 0.35, 0.15))
		"fur_vest":
			c.draw_colored_polygon(PackedVector2Array([Vector2(10, 8), Vector2(18, 8), Vector2(24, 14), Vector2(30, 8), Vector2(38, 8), Vector2(40, 42), Vector2(8, 42)]), Color(0.6, 0.42, 0.25))
			c.draw_line(Vector2(24, 16), Vector2(24, 42), Color(0.4, 0.26, 0.14), 2)
		"fur_boots":
			for bx in [6, 26]:
				c.draw_colored_polygon(PackedVector2Array([Vector2(bx, 14), Vector2(bx + 9, 14), Vector2(bx + 9, 34), Vector2(bx + 17, 36), Vector2(bx + 17, 42), Vector2(bx, 42)]), Color(0.6, 0.42, 0.25))
		"well":
			c.draw_rect(Rect2(8, 26, 32, 16), Color(0.55, 0.55, 0.57))
			c.draw_rect(Rect2(11, 26, 26, 4), Color(0.25, 0.5, 0.8))
			c.draw_line(Vector2(10, 26), Vector2(10, 8), Color(0.42, 0.28, 0.14), 3)
			c.draw_line(Vector2(38, 26), Vector2(38, 8), Color(0.42, 0.28, 0.14), 3)
			c.draw_colored_polygon(PackedVector2Array([Vector2(4, 10), Vector2(24, 2), Vector2(44, 10)]), Color(0.6, 0.28, 0.16))
		"water_barrel":
			c.draw_rect(Rect2(12, 8, 24, 36), Color(0.55, 0.38, 0.2))
			for y in [14, 36]:
				c.draw_rect(Rect2(11, y, 26, 3), Color(0.3, 0.3, 0.32))
			c.draw_rect(Rect2(14, 8, 20, 3), Color(0.25, 0.5, 0.8))
		"watchtower":
			c.draw_line(Vector2(14, 44), Vector2(16, 16), Color(0.42, 0.28, 0.14), 3)
			c.draw_line(Vector2(34, 44), Vector2(32, 16), Color(0.42, 0.28, 0.14), 3)
			c.draw_rect(Rect2(10, 16, 28, 4), Color(0.5, 0.34, 0.17))
			c.draw_colored_polygon(PackedVector2Array([Vector2(8, 10), Vector2(24, 0), Vector2(40, 10)]), Color(0.6, 0.28, 0.16))
			c.draw_colored_polygon(PackedVector2Array([Vector2(20, 16), Vector2(22, 10), Vector2(26, 10), Vector2(28, 16)]), Color(0.85, 0.65, 0.2))
		"fishing_rod":
			c.draw_line(Vector2(8, 44), Vector2(38, 4), Color(0.5, 0.36, 0.2), 3)
			c.draw_line(Vector2(38, 4), Vector2(40, 30), Color(0.9, 0.9, 0.85), 1)
			c.draw_circle(Vector2(14, 36), 4, Color(0.4, 0.4, 0.45))
			c.draw_rect(Rect2(37, 30, 6, 5), Color(0.9, 0.15, 0.1))
		"oven":
			var st := Color(0.6, 0.55, 0.52)
			c.draw_rect(Rect2(6, 18, 36, 26), st)
			c.draw_rect(Rect2(10, 10, 28, 10), st.lightened(0.08))
			c.draw_rect(Rect2(30, 2, 7, 10), st.darkened(0.3))
			c.draw_rect(Rect2(16, 28, 16, 12), Color(0.1, 0.06, 0.04))
			c.draw_rect(Rect2(18, 35, 12, 4), Color(0.95, 0.5, 0.15))
		"food_storage":
			var wd2 := Color(0.6, 0.42, 0.22)
			c.draw_rect(Rect2(8, 6, 32, 38), wd2.darkened(0.2))
			for y in [18, 31]:
				c.draw_rect(Rect2(8, y, 32, 3), wd2)
			c.draw_circle(Vector2(17, 14), 4, Color(0.78, 0.52, 0.22))
			c.draw_rect(Rect2(25, 23, 10, 7), Color(0.55, 0.65, 0.78))
			c.draw_circle(Vector2(20, 38), 4, Color(0.62, 0.45, 0.25))
		"pitch_bucket":
			c.draw_rect(Rect2(12, 16, 24, 26), Color(0.5, 0.34, 0.18))
			for y in [20, 34]:
				c.draw_rect(Rect2(11, y, 26, 3), Color(0.3, 0.3, 0.32))
			c.draw_rect(Rect2(13, 16, 22, 4), Color(0.05, 0.04, 0.03))
			c.draw_arc(Vector2(24, 16), 12, PI, TAU, 12, Color(0.3, 0.3, 0.32), 2)
		"storage", "ammo_depot", "ammo_box":
			var wd := Color(0.6, 0.42, 0.22)
			c.draw_rect(Rect2(6, 14, 36, 28), wd)
			c.draw_rect(Rect2(6, 14, 36, 28), wd.darkened(0.45), false, 2)
			c.draw_line(Vector2(6, 28), Vector2(42, 28), wd.darkened(0.45), 2)
			if id != "storage":
				for i in 4:
					c.draw_line(Vector2(12 + i * 7, 18), Vector2(12 + i * 7, 4), Color(0.85, 0.85, 0.85), 2)
		"pitch":   # glänzender schwarzer Pechklumpen mit Tropfen
			c.draw_colored_polygon(PackedVector2Array([Vector2(8, 38), Vector2(10, 24), Vector2(20, 16), Vector2(32, 18), Vector2(40, 28), Vector2(38, 40), Vector2(22, 44)]), Color(0.08, 0.07, 0.06))
			c.draw_line(Vector2(16, 24), Vector2(26, 20), Color(0.45, 0.42, 0.38), 2)
			c.draw_circle(Vector2(30, 46), 3, Color(0.08, 0.07, 0.06))
			c.draw_line(Vector2(30, 40), Vector2(30, 45), Color(0.08, 0.07, 0.06), 3)
		"bucket":   # Holzeimer mit Eisenreifen und Henkel
			c.draw_arc(Vector2(24, 18), 14, PI, TAU, 12, Color(0.5, 0.5, 0.52), 2)
			c.draw_colored_polygon(PackedVector2Array([Vector2(10, 18), Vector2(38, 18), Vector2(34, 44), Vector2(14, 44)]), Color(0.58, 0.4, 0.2))
			for x in [18, 24, 30]:
				c.draw_line(Vector2(x, 19), Vector2(x - (x - 24) * 0.15, 43), Color(0.45, 0.3, 0.15), 1)
			c.draw_line(Vector2(11, 24), Vector2(37, 24), Color(0.4, 0.4, 0.43), 3)
			c.draw_line(Vector2(13, 38), Vector2(35, 38), Color(0.4, 0.4, 0.43), 3)
			c.draw_line(Vector2(10, 18), Vector2(38, 18), Color(0.3, 0.5, 0.8), 2)
		"fire_arrow":   # Pfeil mit brennender Spitze
			c.draw_line(Vector2(8, 42), Vector2(32, 18), Color(0.55, 0.4, 0.2), 3)
			c.draw_line(Vector2(8, 42), Vector2(4, 38), Color(0.9, 0.9, 0.9), 3)
			c.draw_line(Vector2(8, 42), Vector2(12, 46), Color(0.9, 0.9, 0.9), 3)
			c.draw_colored_polygon(PackedVector2Array([Vector2(28, 22), Vector2(34, 4), Vector2(46, 10), Vector2(40, 24), Vector2(32, 26)]), Color(0.95, 0.45, 0.08))
			c.draw_colored_polygon(PackedVector2Array([Vector2(31, 21), Vector2(36, 9), Vector2(42, 13), Vector2(37, 22)]), Color(1, 0.85, 0.3))
		"gate":   # Holztor: zwei Flügel unter einem Steinbogen
			c.draw_rect(Rect2(4, 10, 40, 36), Color(0.52, 0.52, 0.55))
			c.draw_rect(Rect2(10, 18, 28, 28), Color(0.55, 0.38, 0.18))
			c.draw_arc(Vector2(24, 18), 14, PI, TAU, 12, Color(0.55, 0.38, 0.18), 8)
			c.draw_line(Vector2(24, 8), Vector2(24, 46), Color(0.3, 0.2, 0.1), 2)
			for y in [24, 38]:
				c.draw_line(Vector2(10, y), Vector2(38, y), Color(0.35, 0.35, 0.38), 3)
			c.draw_circle(Vector2(20, 32), 2, Color(0.25, 0.25, 0.27))
			c.draw_circle(Vector2(28, 32), 2, Color(0.25, 0.25, 0.27))
		"pit_trap":   # Grube im Boden mit Spitzen darin
			c.draw_rect(Rect2(2, 18, 44, 6), Color(0.3, 0.55, 0.22))
			c.draw_colored_polygon(PackedVector2Array([Vector2(8, 22), Vector2(40, 22), Vector2(36, 44), Vector2(12, 44)]), Color(0.15, 0.1, 0.06))
			for x in [16, 24, 32]:
				c.draw_colored_polygon(PackedVector2Array([Vector2(x - 3, 44), Vector2(x, 28), Vector2(x + 3, 44)]), Color(0.65, 0.48, 0.26))
			for x in [10, 20, 30]:
				c.draw_line(Vector2(x, 20), Vector2(x + 8, 20), Color(0.55, 0.4, 0.2), 2)
		"pitch_nose":   # Mauer mit Erker, aus dem schwarzes Pech tropft
			c.draw_rect(Rect2(4, 20, 22, 26), Color(0.55, 0.55, 0.57))
			c.draw_rect(Rect2(4, 12, 36, 10), Color(0.48, 0.48, 0.5))
			for x in [6, 16, 26, 34]:
				c.draw_rect(Rect2(x, 6, 5, 6), Color(0.5, 0.5, 0.52))
			c.draw_rect(Rect2(30, 22, 8, 4), Color(0.35, 0.35, 0.37))
			c.draw_line(Vector2(34, 26), Vector2(34, 40), Color(0.08, 0.07, 0.06), 4)
			c.draw_circle(Vector2(34, 43), 4, Color(0.08, 0.07, 0.06))
		_:
			c.draw_rect(Rect2(8, 8, 32, 32), col)


func _metal(id: String) -> Color:
	return Color(0.82, 0.5, 0.27) if id.begins_with("copper") else Color(0.74, 0.76, 0.8)


func _craft(id: String) -> void:
	var p = get_tree().get_first_node_in_group("player")
	var near: bool = bench_mode or (p != null and p.world != null and p.world.near_workbench(p.global_position))
	var near_oven: bool = p != null and p.world != null and p.world.near_structure("oven", p.global_position)
	var err := Game.craft(id, near, near_oven)
	Game.notify(err if err != "" else "Hergestellt: " + Game.BLUEPRINTS[id].name)
	_refresh_build()


## Eine Kachel im Baumenü: nur das Symbol. Name und Kosten beim Drüberfahren.
func _build_tile(id: String, bp: Dictionary, info: RichTextLabel) -> Button:
	var ok := Game.has_items(bp.cost)
	var is_item: bool = bp.has("item")
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(84, 84)
	b.add_theme_stylebox_override("normal", _style(Color(0.2, 0.16, 0.11), Color(0.5, 0.4, 0.25) if ok else Color(0.55, 0.2, 0.15)))
	b.add_theme_stylebox_override("hover", _style(Color(0.3, 0.24, 0.15), Color(0.95, 0.8, 0.45)))
	b.add_theme_stylebox_override("pressed", _style(Color(0.35, 0.28, 0.18), Color(1, 0.9, 0.5)))
	var lines := ["[b]%s[/b]" % bp.name]
	var plain := [bp.name]
	for res in bp.cost:
		var have := Game.count(res)
		var need: int = bp.cost[res]
		lines.append("[color=%s]%d %s  (du hast %d)[/color]" % ["#9fe08a" if have >= need else "#ff7a6a", need, Game.item_name(res), have])
		plain.append("%d %s (du hast %d)" % [need, Game.item_name(res), have])
	if bp.get("bench", false):
		lines.append("[color=#f2cc73]Nur an der Werkbank[/color]")
		plain.append("Nur an der Werkbank")
	if bp.get("oven", false):
		lines.append("[color=#f2cc73]Nur am Ofen[/color]")
		plain.append("Nur am Ofen")
	lines.append("[color=#bbbbbb]Klick: %s[/color]" % ("herstellen" if is_item else "in die Hotbar legen, dann bauen"))
	b.tooltip_text = "
".join(PackedStringArray(plain))
	var rich := "
".join(PackedStringArray(lines))
	b.mouse_entered.connect(func(): info.text = rich; info.modulate.a = 1.0)
	var icon := Control.new()
	_place(icon, Control.PRESET_CENTER, -24, -24, 24, 24)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.modulate = Color.WHITE if ok else Color(1, 1, 1, 0.45)
	icon.draw.connect(_draw_icon.bind(icon, bp.get("item", id)))
	b.add_child(icon)
	if bp.has("amount"):
		var n := Label.new()
		n.text = "×%d" % bp.amount
		n.add_theme_font_size_override("font_size", 13)
		_place(n, Control.PRESET_BOTTOM_RIGHT, -30, -22, -4, -2)
		b.add_child(n)
	if bp.get("bench", false):
		var w := Label.new()
		w.text = "⚒"
		w.add_theme_font_size_override("font_size", 14)
		w.modulate = Color(0.95, 0.8, 0.45)
		_place(w, Control.PRESET_TOP_LEFT, 5, 2, 25, 22)
		b.add_child(w)
	if is_item:
		b.pressed.connect(func(): _craft(id))
	else:
		# Baupläne kommen nicht von selbst in die Hotbar: man zieht sie auf einen Platz unten
		b.set_drag_forwarding(func(_p): return _drag_data(b, id, -1), Callable(), Callable())
		# Klick: kommt sichtbar in die Hotbar (schon dort: nur auswählen), damit man nie etwas
		# „ausgerüstet“ hat, das unten nicht zu sehen ist
		b.pressed.connect(func():
			var idx := Game.hotbar.find(id)
			if idx == -1:
				idx = Game.selected if Game.hotbar[Game.selected] == "" else Game.hotbar.find("")
				if idx == -1:
					idx = Game.selected
				Game.set_hotbar_slot(idx, id)
			Game.select_slot(idx)
			build_hint.text = "%s liegt auf Platz %d der Hotbar. Menü schließen, dann damit bauen." % [bp.name, idx + 1]
			build_hint.modulate.a = 1.0)
	return b


func _refresh_build() -> void:
	# Reiter nur für Kategorien, in denen man schon etwas bauen kann
	var known := []
	for c in Game.CATEGORIES:
		for id in Game.blueprints:
			if Game.BLUEPRINTS[id].cat == c and _in_menu(Game.BLUEPRINTS[id]):
				known.append(c)
				break
	if not known.has(build_cat) and not known.is_empty():
		build_cat = known[0]
	for c in cats_box.get_children():
		c.queue_free()
	for c in known:
		var b := Button.new()
		b.text = c
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.button_pressed = c == build_cat
		b.custom_minimum_size.y = 40
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func(): build_cat = c; _refresh_build())
		cats_box.add_child(b)
	for c in build_list.get_children():
		c.queue_free()
	var found := 0
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	build_list.add_child(grid)
	var info := RichTextLabel.new()
	info.bbcode_enabled = true
	info.fit_content = true
	info.scroll_active = false
	info.add_theme_font_size_override("normal_font_size", 15)
	info.add_theme_font_size_override("bold_font_size", 18)
	info.custom_minimum_size.y = 110
	info.text = "Fahre mit der Maus über ein Symbol, um Name und Kosten zu sehen."
	info.modulate.a = 0.7
	for id in Game.blueprints:
		var bp: Dictionary = Game.BLUEPRINTS[id]
		if bp.cat != build_cat or not _in_menu(bp):
			continue
		found += 1
		grid.add_child(_build_tile(id, bp, info))
	build_list.add_child(info)
	if found == 0:
		var l := _label("Noch keine Rezepte." if bench_mode else "Noch keine Baupläne.", 16, build_list)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.modulate.a = 0.75


# ------------------------------------------------------------ Laufende Anzeige
func set_prompt(text: String) -> void:
	prompt.text = text


func _refresh() -> void:
	gold.text = "Gold: %d" % Game.money
	var q := []
	for giver in Game.quests:
		var need: Dictionary = Game.quests[giver]
		q.append("Auftrag – " + giver)
		for id in need:
			q.append("%s %d / %d" % [Game.item_name(id), mini(Game.count(id), need[id]), need[id]])
		q.append("")
	quest.text = "\n".join(PackedStringArray(q))
	status.text = Game.wave_text
	for i in hotbar_slots.size():
		var slot := hotbar_slots[i]
		var id: String = Game.hotbar[i]
		var sel := i == Game.selected
		slot.add_theme_stylebox_override("panel", _style(Color(0.12, 0.1, 0.08, 0.8), Color(1, 0.85, 0.4) if sel else Color(0.3, 0.25, 0.18)))
		var inner: Control = slot.get_child(0)
		var cnt: Label = inner.get_node("Count")
		cnt.text = "" if id == "" or id == "axe" or id in Game.TOOLS or Game.BLUEPRINTS.has(id) else str(Game.count(id))
		slot.tooltip_text = "" if id == "" else Game.slot_name(id).replace("\n", " ")
		inner.get_node("Icon").queue_redraw()
	if inv_panel.visible:
		_refresh_inventory()
	if build_panel.visible:
		_refresh_build()


func _on_message(text: String) -> void:
	msg.text = text
	msg_panel.show()
	msg_timer = 3.0 + text.length() * 0.05


func _on_notify(text: String) -> void:
	var l := _label(text, 17, feed)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # lange Meldungen umbrechen statt abschneiden
	var tw := create_tween()
	tw.tween_interval(2.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)
	while feed.get_child_count() > 6:
		feed.get_child(0).free()


func _on_alert(text: String) -> void:
	alert.text = text
	alert.modulate.a = 1.0
	alert_timer = 4.0


func _on_announce(text: String) -> void:
	banner.text = text
	banner.modulate.a = 1.0
	banner_timer = 4.0


# ------------------------------------------------------------ Leben, Ausdauer, Treffer
func _make_hurt_overlay() -> void:
	hurt = ColorRect.new()
	hurt.set_anchors_preset(Control.PRESET_FULL_RECT)
	hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = HURT_SHADER
	sm.shader = sh
	hurt.material = sm
	add_child(hurt)


var needs: Control


## Ein Wandregal über der Lebenskugel: links ein Weidenkorb mit fünf Broten (je 20 % Hunger),
## rechts eine Glasflasche, deren Wasserstand den Durst zeigt. Wird es knapp, glüht es rot dahinter.
func _make_needs() -> void:
	needs = Control.new()
	_place(needs, Control.PRESET_BOTTOM_LEFT, 18, -270, 178, -170)
	needs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	needs.draw.connect(_draw_needs)
	add_child(needs)


const IRON := Color(0.23, 0.22, 0.21)
const IRON_HI := Color(0.52, 0.5, 0.46)
const WOOD := Color(0.36, 0.24, 0.13)


## Niete: dunkler Kopf mit hellem Glanzpunkt.
func _rivet(cv: CanvasItem, p: Vector2, r := 2.6) -> void:
	cv.draw_circle(p, r, IRON.darkened(0.3))
	cv.draw_circle(p - Vector2(r, r) * 0.3, r * 0.45, IRON_HI)


## Brett mit Maserung (Rechteck r).
func _plank(cv: CanvasItem, r: Rect2, seed_v: float) -> void:
	cv.draw_rect(r, WOOD)
	cv.draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), WOOD.lightened(0.18))
	cv.draw_rect(Rect2(r.position + Vector2(0, r.size.y - 2), Vector2(r.size.x, 2)), WOOD.darkened(0.35))
	for g in 3:
		var y := r.position.y + 4.0 + g * (r.size.y - 8.0) / 2.0
		var pts := PackedVector2Array()
		for i in 9:
			var x := r.position.x + r.size.x * i / 8.0
			pts.append(Vector2(x, y + sin(i * 1.7 + seed_v + g * 2.3) * 1.2))
		cv.draw_polyline(pts, WOOD.darkened(0.25), 1.0)


func _draw_needs() -> void:
	var shelf_y := 84.0
	# Warnglühen hinter dem, was knapp wird
	for pair in [[Game.hunger, Vector2(46, 58)], [Game.thirst, Vector2(118, 52)]]:
		if pair[0] < 25.0:
			var gl := 0.25 + 0.2 * sin(time * 6.0)
			needs.draw_circle(pair[1], 34, Color(0.9, 0.15, 0.08, gl * 0.5))
			needs.draw_circle(pair[1], 24, Color(1, 0.25, 0.1, gl * 0.6))
	_draw_bread_basket(Vector2(46, shelf_y), Game.hunger)
	_draw_water_bottle(Vector2(118, shelf_y), Game.thirst)
	# Regalbrett mit zwei Eisenwinkeln
	var plank := Rect2(0, shelf_y, 160, 10)
	_plank(needs, plank, 3.0)
	for bx in [18.0, 132.0]:
		needs.draw_colored_polygon(PackedVector2Array([Vector2(bx, shelf_y + 10), Vector2(bx + 10, shelf_y + 10), Vector2(bx, shelf_y + 18)]), IRON)
		_rivet(needs, Vector2(bx + 3, shelf_y + 5), 1.8)


## Weidenkorb (Boden bei p) mit bis zu fünf Broten, das angebrochene ist kleiner.
func _draw_bread_basket(p: Vector2, val: float) -> void:
	var weave := Color(0.55, 0.38, 0.18)
	var top := p.y - 26.0
	# Rückwand
	needs.draw_colored_polygon(PackedVector2Array([Vector2(p.x - 34, top), Vector2(p.x + 34, top), Vector2(p.x + 28, p.y), Vector2(p.x - 28, p.y)]), weave.darkened(0.45))
	# Brote: unten drei, oben zwei
	var spots := [Vector2(-18, -14), Vector2(0, -15), Vector2(18, -14), Vector2(-9, -27), Vector2(9, -27)]
	for i in 5:
		var f := clampf(val / 20.0 - i, 0.0, 1.0)
		if f <= 0.0:
			continue
		var c: Vector2 = p + spots[i]
		var sc := 0.55 + 0.45 * f
		var pts := PackedVector2Array()
		for k in 20:
			var a := TAU * k / 20.0
			pts.append(c + Vector2(cos(a) * 11.0, sin(a) * 6.5 - (2.5 if sin(a) < 0 else 0.0)) * sc)
		needs.draw_colored_polygon(pts, Color(0.72, 0.45, 0.18))
		needs.draw_arc(c + Vector2(0, 1) * sc, 9.0 * sc, PI * 1.1, PI * 1.9, 10, Color(0.88, 0.64, 0.3), 3.0 * sc)
		for k in 3:   # Einschnitte
			var x := (k - 1) * 5.0 * sc
			needs.draw_line(c + Vector2(x - 2, -6) * Vector2(1, sc), c + Vector2(x + 2, -1) * Vector2(1, sc), Color(0.95, 0.82, 0.55), 1.4)
	# Vorderseite: geflochten, deckt die unteren Brote halb
	var front := PackedVector2Array([Vector2(p.x - 32, p.y - 14), Vector2(p.x + 32, p.y - 14), Vector2(p.x + 28, p.y), Vector2(p.x - 28, p.y)])
	needs.draw_colored_polygon(front, weave)
	for row in 2:
		var y := p.y - 11.0 + row * 6.0
		for k in 11:
			var x := p.x - 29.0 + k * 5.8 + (2.9 if row == 1 else 0.0)
			needs.draw_line(Vector2(x, y - 2), Vector2(x + 3, y + 2), weave.darkened(0.35), 1.6)
	needs.draw_line(Vector2(p.x - 33, p.y - 14), Vector2(p.x + 33, p.y - 14), weave.lightened(0.25), 3.0)
	# Henkel
	needs.draw_arc(Vector2(p.x, top + 4), 30, PI * 1.08, PI * 1.92, 20, weave.darkened(0.2), 3.0)
	_need_number(Vector2(p.x, p.y - 2), val)


## Glasflasche mit Korken (Boden bei p), Wasserstand = Durst, die Oberfläche schwappt.
func _draw_water_bottle(p: Vector2, val: float) -> void:
	var bc := p + Vector2(0, -22)   # Mitte des Bauchs
	var br := 21.0
	var glass := PackedVector2Array()   # Umriss: Hals rechts, Bauch rundherum, Hals links
	glass.append(bc + Vector2(6, -br - 12))
	for k in 28:
		var a := lerpf(-PI / 2 + 0.38, 3 * PI / 2 - 0.38, k / 27.0)
		glass.append(bc + Vector2(cos(a), sin(a)) * br)
	glass.append(bc + Vector2(-6, -br - 12))
	needs.draw_colored_polygon(glass, Color(0.6, 0.75, 0.8, 0.18))
	# Wasser bis zur Höhe des Werts (Hals zählt mit)
	var full_top := bc.y - br - 8.0
	var level := lerpf(p.y - 1.0, full_top, clampf(val / 100.0, 0.0, 1.0))
	if val > 0.5:
		var surf := PackedVector2Array()
		for k in 13:
			var x := bc.x - 30.0 + k * 5.0
			surf.append(Vector2(x, level + sin(time * 2.6 + k * 0.9) * 1.3))
		surf.append(Vector2(bc.x + 30, p.y + 4))
		surf.append(Vector2(bc.x - 30, p.y + 4))
		for poly in Geometry2D.intersect_polygons(glass, surf):
			needs.draw_colored_polygon(poly, Color(0.2, 0.45, 0.85, 0.9))
	# Glaskante, Lichtreflex, Korken
	var outline := glass.duplicate()
	outline.append(glass[0])
	needs.draw_polyline(outline, Color(0.75, 0.88, 0.92, 0.75), 2.0)
	needs.draw_arc(bc, br - 5.0, PI * 1.05, PI * 1.4, 10, Color(1, 1, 1, 0.45), 2.5)
	needs.draw_rect(Rect2(bc + Vector2(-7, -br - 20), Vector2(14, 9)), Color(0.6, 0.42, 0.24))
	needs.draw_rect(Rect2(bc + Vector2(-7, -br - 20), Vector2(14, 2)), Color(0.75, 0.56, 0.34))
	needs.draw_line(bc + Vector2(-7, -br - 11), bc + Vector2(7, -br - 11), Color(0.4, 0.3, 0.2), 2.0)   # Schnur
	_need_number(bc + Vector2(0, 6), val)


## Genaue Prozentzahl, hell mit dunklem Rand (auf Korb und Flasche gut lesbar).
func _need_number(bottom_center: Vector2, val: float) -> void:
	var font := UiStyle.body_font()
	var txt := "%d %%" % ceili(val)
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var at := bottom_center + Vector2(-w / 2, 0)
	needs.draw_string_outline(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0.1, 0.05, 0.02, 0.95))
	needs.draw_string(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 0.92, 0.72) if val >= 25.0 else Color(1, 0.55, 0.45))


func _make_orb() -> void:
	_make_needs()
	orb = Control.new()
	_place(orb, Control.PRESET_BOTTOM_LEFT, 18, -168, 168, -18)
	orb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	orb.draw.connect(_draw_orb)
	add_child(orb)


# ------------------------------------------------------------ Kompass
const COMPASS_W := 560
const COMPASS_SPAN := 180.0   # sichtbarer Bereich in Grad (±90°)
var compass: Control


## Peilung einer Richtung in Grad: 0 = Norden (-Z), 90 = Osten (+X).
func _bearing(d: Vector3) -> float:
	return rad_to_deg(atan2(d.x, -d.z))


func _draw_compass() -> void:
	var p = get_tree().get_first_node_in_group("player")
	if p == null:
		return
	var c := compass
	var w := float(COMPASS_W)
	var mid := w / 2.0
	var y := 22.0
	c.draw_rect(Rect2(0, 6, w, 32), Color(0.08, 0.06, 0.04, 0.55))
	c.draw_rect(Rect2(0, 6, w, 32), Color(0.6, 0.48, 0.3, 0.8), false, 2.0)
	var fwd: Vector3 = -p.global_transform.basis.z
	var heading := _bearing(fwd)
	var px_per_deg := w / COMPASS_SPAN
	var font := ThemeDB.fallback_font
	# Striche alle 15°, Himmelsrichtungen alle 90°
	var names := {0: "N", 90: "O", 180: "S", 270: "W", 45: "NO", 135: "SO", 225: "SW", 315: "NW"}
	for deg in range(0, 360, 15):
		var rel := wrapf(deg - heading, -180.0, 180.0)
		if absf(rel) > COMPASS_SPAN / 2.0 - 2.0:
			continue
		var x := mid + rel * px_per_deg
		var fade := 1.0 - absf(rel) / (COMPASS_SPAN / 2.0) * 0.6
		if names.has(deg):
			var big: bool = deg % 90 == 0
			var txt: String = names[deg]
			var fs := 20 if big else 14
			var col := (Color(1, 0.35, 0.3) if deg == 0 else Color(1, 0.95, 0.85)) if big else Color(0.85, 0.8, 0.7)
			col.a = fade
			var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			c.draw_string_outline(font, Vector2(x - tw / 2.0, y + fs * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, fade * 0.8))
			c.draw_string(font, Vector2(x - tw / 2.0, y + fs * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		else:
			c.draw_line(Vector2(x, 12), Vector2(x, 20), Color(1, 1, 1, 0.45 * fade), 2)
	# Lagerfeuer-Symbol: am Rand festhalten, wenn es hinter einem liegt
	var to_camp: Vector3 = Vector3(0, 0, 0) - p.global_position
	to_camp.y = 0
	if to_camp.length() > 1.5:
		var rel := clampf(wrapf(_bearing(to_camp) - heading, -180.0, 180.0), -COMPASS_SPAN / 2.0 + 4.0, COMPASS_SPAN / 2.0 - 4.0)
		var x := mid + rel * px_per_deg
		var base := Vector2(x, 40)
		c.draw_colored_polygon(PackedVector2Array([base + Vector2(-7, -4), base + Vector2(7, -4), base + Vector2(0, 4)]), Color(1, 0.85, 0.5))
		var f := Vector2(x, 54)
		c.draw_line(f + Vector2(-8, 6), f + Vector2(8, 2), Color(0.45, 0.28, 0.12), 3)
		c.draw_line(f + Vector2(-8, 2), f + Vector2(8, 6), Color(0.38, 0.23, 0.1), 3)
		var flick := sin(time * 9.0) * 1.2
		c.draw_colored_polygon(PackedVector2Array([f + Vector2(-6, 2), f + Vector2(-3, -6), f + Vector2(0, -11 - flick), f + Vector2(3, -6), f + Vector2(6, 2)]), Color(1, 0.45, 0.1))
		c.draw_colored_polygon(PackedVector2Array([f + Vector2(-3, 2), f + Vector2(0, -6 - flick), f + Vector2(3, 2)]), Color(1, 0.9, 0.4))
		var dist := "%d m" % roundi(to_camp.length())
		c.draw_string_outline(font, Vector2(x + 12, f.y + 6), dist, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0, 0, 0, 0.8))
		c.draw_string(font, Vector2(x + 12, f.y + 6), dist, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.9, 0.7))
	# Entdeckte, noch nicht bezwungene Dungeons: kleine Raute mit Entfernung (nur wenn sie im Blickfeld liegen)
	var wd = get_parent()
	if wd and "dungeons" in wd:
		for dg in wd.dungeons:
			if dg.get("cleared", false):
				continue
			var de: Vector2i = dg.origin - dg.fwd * 10
			if not wd.is_explored(de.x, de.y):
				continue
			var to_d := Vector3(de.x + 0.5, 0, de.y + 0.5) - Vector3(p.global_position.x, 0, p.global_position.z)
			if to_d.length() < 8.0 or to_d.length() > 400.0:
				continue
			var rel_d := wrapf(_bearing(to_d) - heading, -180.0, 180.0)
			if absf(rel_d) > COMPASS_SPAN / 2.0 - 4.0:
				continue
			var xd := mid + rel_d * px_per_deg
			var dcol := Color(0.8, 0.45, 1.0) if dg.kind == "temple" else Color(1.0, 0.62, 0.25)
			var dc := Vector2(xd, 22)
			c.draw_colored_polygon(PackedVector2Array([dc + Vector2(0, -8), dc + Vector2(6, 0), dc + Vector2(0, 8), dc + Vector2(-6, 0)]), dcol)
			c.draw_polyline(PackedVector2Array([dc + Vector2(0, -8), dc + Vector2(6, 0), dc + Vector2(0, 8), dc + Vector2(-6, 0), dc + Vector2(0, -8)]), Color(0.1, 0.06, 0.04), 1.5)
			var dtxt := "%s %d m" % [dg.name, roundi(to_d.length())]
			var dtw := font.get_string_size(dtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			c.draw_string_outline(font, Vector2(xd - dtw / 2.0, 52), dtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.8))
			c.draw_string(font, Vector2(xd - dtw / 2.0, 52), dtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, dcol.lightened(0.3))
	# Wachturm-Warnung: rote Glocke in Richtung der nächsten Welle
	if Game.wave_dir != Vector3.INF:
		var to_w: Vector3 = Game.wave_dir - p.global_position
		var rel_w := clampf(wrapf(_bearing(to_w) - heading, -180.0, 180.0), -COMPASS_SPAN / 2.0 + 4.0, COMPASS_SPAN / 2.0 - 4.0)
		var xw := mid + rel_w * px_per_deg
		var pulse := 0.6 + 0.4 * sin(time * 6.0)
		var b := Vector2(xw, 22)
		c.draw_colored_polygon(PackedVector2Array([b + Vector2(-7, 6), b + Vector2(-5, -4), b + Vector2(0, -8), b + Vector2(5, -4), b + Vector2(7, 6)]), Color(0.95, 0.2, 0.15, pulse))
		c.draw_circle(b + Vector2(0, 8), 2.5, Color(0.95, 0.2, 0.15, pulse))
		c.draw_string_outline(font, Vector2(xw - 20, 50), "Welle!", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0, 0, 0, 0.8))
		c.draw_string(font, Vector2(xw - 20, 50), "Welle!", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.4, 0.3))
	# Mittelmarke
	c.draw_colored_polygon(PackedVector2Array([Vector2(mid - 6, 2), Vector2(mid + 6, 2), Vector2(mid, 10)]), Color(1, 0.85, 0.4))


var boss_bar: Control


## Lebensbalken des Ork-Häuptlings, solange er lebt.
func _draw_boss_bar() -> void:
	var pl = get_parent().get("player")
	# Burg-Häuptling nur zeigen, wenn man ihm nahe kommt oder er einen jagt
	var bosses := []
	for b in get_tree().get_nodes_in_group("bosses"):
		if not b.guard or b.alerted or (pl and b.global_position.distance_to(pl.global_position) < 30.0):
			bosses.append(b)
	if bosses.is_empty():
		return
	var b = bosses[0]
	if pl:   # mehrere Bosse: der nächste
		for o in bosses:
			if o.global_position.distance_to(pl.global_position) < b.global_position.distance_to(pl.global_position):
				b = o
	var frac := clampf(b.hp / float(b.get_meta("max_hp", b.hp)), 0.0, 1.0)
	var w := boss_bar.size.x
	boss_bar.draw_rect(Rect2(0, 14, w, 18), Color(0.08, 0.04, 0.03, 0.85))
	boss_bar.draw_rect(Rect2(2, 16, (w - 4) * frac, 14), Color(0.75, 0.1, 0.08))
	boss_bar.draw_rect(Rect2(0, 14, w, 18), Color(0.7, 0.55, 0.3), false, 2.0)
	var font := ThemeDB.fallback_font
	var txt: String = b.get_meta("boss_name", b.STATS[b.kind].name) + ("  · Phase %d" % b.boss_phase if b.boss_phase > 1 else "")
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	boss_bar.draw_string_outline(font, Vector2((w - tw) / 2, 11), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, 0.9))
	boss_bar.draw_string(font, Vector2((w - tw) / 2, 11), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 0.8, 0.55))


func _on_player_hit(amount: float) -> void:
	hurt_flash = clampf(hurt_flash + 0.45 + amount / 25.0, 0.0, 1.0)


## Rote Lebenskugel, darum ein Ring für die Ausdauer.
func _draw_orb() -> void:
	var c := orb.size / 2
	var r := 52.0
	var hp := clampf(Game.player_hp / 100.0, 0.0, 1.0)
	var st := clampf(Game.player_stamina / Game.STAMINA_MAX, 0.0, 1.0)
	# Ausdauer: Lederband mit geschmiedetem Messing, in 16 Glieder geteilt, außen ein Eisenreif mit Nieten
	var sr := r + 13.0
	orb.draw_arc(c, sr, 0, TAU, 72, Color(0.2, 0.12, 0.07, 0.92), 13)
	if st > 0.001:
		# voll: frisches Grün, halb: Messing, fast leer: blinkendes Orange
		var brass := Color(0.82, 0.62, 0.24).lerp(Color(0.35, 0.78, 0.25), smoothstep(0.55, 0.85, st)) if st > 0.25 				else Color(0.85, 0.35, 0.12).lerp(Color(1, 0.5, 0.2), 0.5 + 0.5 * sin(time * 7.0))
		var a_end := -PI / 2 + TAU * st
		orb.draw_arc(c, sr, -PI / 2, a_end, 72, brass.darkened(0.25), 9)
		orb.draw_arc(c, sr + 2.5, -PI / 2, a_end, 72, brass.lightened(0.3), 2)
	for k in 16:   # Glieder
		var a := -PI / 2 + TAU * k / 16.0
		orb.draw_line(c + Vector2.from_angle(a) * (sr - 6), c + Vector2.from_angle(a) * (sr + 6), Color(0.12, 0.07, 0.04, 0.9), 2.0)
	orb.draw_arc(c, sr + 7.5, 0, TAU, 72, IRON, 3.5)
	orb.draw_arc(c, sr + 8.5, PI * 1.05, PI * 1.6, 16, IRON_HI, 1.2)
	for k in 8:
		_rivet(orb, c + Vector2.from_angle(TAU * k / 8.0 + PI / 8.0) * (sr + 7.5), 2.4)
	# Glasflasche mit Blut
	orb.draw_circle(c, r, Color(0.09, 0.02, 0.02, 0.95))
	if hp > 0.02:   # darunter ist die Fläche zu klein zum Zeichnen
		var level := r - 2.0 * r * hp   # Höhe der Oberfläche (y nach unten)
		var pts := PackedVector2Array()
		if hp >= 0.999:
			for i in 48:
				pts.append(c + Vector2.from_angle(TAU * i / 48.0) * r)
		else:
			var a0 := asin(clampf(level / r, -1.0, 1.0))
			for i in 33:   # Bogen unten herum, von rechts nach links
				var a := lerpf(a0, PI - a0, i / 32.0)
				pts.append(c + Vector2(cos(a), sin(a)) * r)
			var half := sqrt(maxf(0.0, r * r - level * level))
			for i in range(1, 12):   # wellige Oberfläche, von links nach rechts
				var x := lerpf(-half, half, i / 12.0)
				var wave := sin(time * 3.0 + x * 0.12) * minf(2.0, half * 0.08) * sin(PI * i / 12.0)
				pts.append(c + Vector2(x, level + wave))
		var red := Color(0.62, 0.03, 0.04)
		if Game.player_hp < 30:
			red = red.lerp(Color(0.95, 0.15, 0.1), 0.5 + 0.5 * sin(time * 8.0))
		orb.draw_colored_polygon(pts, red)
	orb.draw_arc(c, r - 3.0, 0, TAU, 64, Color(0, 0, 0, 0.35), 6)   # Glasrand innen
	orb.draw_arc(c, r * 0.72, PI * 1.12, PI * 1.42, 16, Color(1, 1, 1, 0.22), 5)   # Lichtreflex
	orb.draw_circle(c + Vector2(r * 0.38, -r * 0.48), 3.0, Color(1, 1, 1, 0.25))
	# Eisenfassung mit vier Klammern
	orb.draw_arc(c, r + 1.5, 0, TAU, 64, IRON, 5)
	orb.draw_arc(c, r - 0.5, PI * 1.05, PI * 1.55, 16, IRON_HI, 1.2)
	for k in 4:
		var a := PI / 4 + k * PI / 2
		var p := c + Vector2.from_angle(a) * (r + 4)
		var t := Vector2.from_angle(a + PI / 2) * 6.0
		var n := Vector2.from_angle(a) * 7.0
		orb.draw_colored_polygon(PackedVector2Array([p - t - n, p + t - n, p + t + n, p - t + n]), IRON)
		orb.draw_line(p - t - n, p + t - n, IRON_HI, 1.0)
		_rivet(orb, p, 2.2)
	# Zahl in Buchschrift, goldbraun
	var font := UiStyle.body_font()
	var txt := str(ceili(Game.player_hp))
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	orb.draw_string_outline(font, c + Vector2(-w / 2, 10), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, 7, Color(0.1, 0.05, 0.02, 0.9))
	orb.draw_string(font, c + Vector2(-w / 2, 10), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(1, 0.88, 0.62))


var cd_ring: Control


func _draw_cd_ring() -> void:
	var pl = get_parent().player if get_parent() and "player" in get_parent() else null
	if pl == null or not is_instance_valid(pl):
		return
	var r := 17.0
	var cdf: float = pl.cooldown_frac()
	var draw: float = pl.draw_frac()
	if draw > 0.0:   # Bogen spannen: füllt sich, voll = golden
		cd_ring.draw_arc(Vector2.ZERO, r, 0, TAU, 40, Color(0, 0, 0, 0.35), 4.0, true)
		cd_ring.draw_arc(Vector2.ZERO, r, -PI / 2, -PI / 2 + TAU * draw, 40, Color(1, 0.85, 0.3) if draw >= 1.0 else Color(1, 1, 1, 0.85), 3.0, true)
	elif cdf > 0.0:   # Nachladen: leert sich im Uhrzeigersinn
		cd_ring.draw_arc(Vector2.ZERO, r, 0, TAU, 40, Color(0, 0, 0, 0.35), 4.0, true)
		cd_ring.draw_arc(Vector2.ZERO, r, -PI / 2, -PI / 2 + TAU * cdf, 40, Color(1, 0.45, 0.3, 0.9), 3.0, true)


func _process(delta: float) -> void:
	time += delta
	if cd_ring:
		cd_ring.queue_redraw()
	if map_panel and map_panel.visible:
		map_tick -= delta
		if map_tick <= 0:
			map_tick = 0.25
			map_view.queue_redraw()
			_map_update_info()
	if store_panel and store_panel.visible:
		store_tick -= delta
		if store_tick <= 0:
			store_tick = 0.4
			if store_sel == null or not is_instance_valid(store_sel):
				close_menus()
			elif str(store_sel.inv.slots) != store_hash:
				_build_store()   # Arbeiter haben etwas gebracht oder geholt
	if workers_panel and workers_panel.visible:
		workers_tick -= delta
		if workers_tick <= 0:
			workers_tick = 0.5
			_update_worker_rows()
	clock.text = Game.clock_text + ("
" + Game.camp_name if Game.camp_name != "" else "")
	orb.queue_redraw()
	needs.queue_redraw()
	compass.queue_redraw()
	boss_bar.queue_redraw()
	if research_panel and research_panel.visible and Game.research_active != "":
		_research_t -= get_process_delta_time()
		if _research_t <= 0.0:
			_research_t = 1.0
			_refresh_research()
	hurt_flash = maxf(0.0, hurt_flash - delta * 2.2)
	var low := pow(clampf(1.0 - Game.player_hp / 100.0, 0.0, 1.0), 1.3) * 1.1
	if Game.player_hp < 30:
		low *= 1.0 + 0.15 * sin(time * 6.0)
	hurt.material.set_shader_parameter("vignette", low)
	hurt.material.set_shader_parameter("flash", hurt_flash)
	if msg_timer > 0:
		msg_timer -= delta
		if msg_timer <= 0:
			msg_panel.hide()
	if banner_timer > 0:
		banner_timer -= delta
		banner.modulate.a = clampf(banner_timer, 0.0, 1.0)
	if alert_timer > 0:
		alert_timer -= delta
		alert.modulate.a = clampf(alert_timer, 0.0, 1.0) * (0.75 + 0.25 * sin(alert_timer * 12.0))
