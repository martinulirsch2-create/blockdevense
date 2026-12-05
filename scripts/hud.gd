extends CanvasLayer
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
	var cross := _label("+", 28)
	_place(cross, Control.PRESET_CENTER, -20, -20, 20, 20)
	cross.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cross.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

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

	status = _label("", 20)
	_place(status, Control.PRESET_CENTER_TOP, -250, 60, 250, 110)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	banner = _label("", 34)
	_place(banner, Control.PRESET_CENTER_TOP, -450, 130, 450, 230)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_color_override("font_color", Color(1, 0.85, 0.5))

	alert = _label("", 22)
	_place(alert, Control.PRESET_CENTER_TOP, -400, 100, 400, 132)
	alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	alert.add_theme_color_override("font_color", Color(1, 0.35, 0.3))
	alert.modulate.a = 0.0

	feed = VBoxContainer.new()
	_place(feed, Control.PRESET_BOTTOM_RIGHT, -320, -330, -16, -100)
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
	sb.set_corner_radius_all(6)
	if border.a > 0:
		sb.border_color = border
		sb.set_border_width_all(3)
	return sb


func _panel(w: float, h: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(Color(0.1, 0.08, 0.06, 0.94), Color(0.45, 0.35, 0.2)))
	_place(p, Control.PRESET_CENTER, -w / 2, -h / 2, w / 2, h / 2)
	add_child(p)
	p.hide()
	return p


func _make_dialog() -> void:
	msg_panel = PanelContainer.new()
	var sb := _style(Color(0.08, 0.06, 0.04, 0.78))
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	msg_panel.add_theme_stylebox_override("panel", sb)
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
	box.add_theme_constant_override("separation", 6)
	var w := Game.HOTBAR_SIZE * 84
	_place(box, Control.PRESET_CENTER_BOTTOM, -w / 2, -96, w / 2, -36)
	add_child(box)
	for i in Game.HOTBAR_SIZE:
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(78, 60)
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 12)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.custom_minimum_size.x = 70
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot.add_child(l)
		box.add_child(slot)
		hotbar_slots.append(slot)
		var idx := i
		slot.gui_input.connect(func(ev):
			# Shift+Linksklick: zurück ins Inventar
			if Game.ui_open and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and ev.shift_pressed:
				Game.clear_hotbar_slot(idx))
		slot.set_drag_forwarding(
			func(_p): return _drag_data(slot, Game.hotbar[idx], idx) if Game.ui_open else null,
			func(_p, d): return d is Dictionary and d.has("id"),
			func(_p, d): _drop_on_slot(idx, d))


func _make_inventory() -> void:
	inv_panel = _panel(660, 430)
	inv_panel.offset_top -= 55   # oberhalb der Hotbar, damit man hineinziehen kann
	inv_panel.offset_bottom -= 55
	# Aus der Hotbar zurück ins Inventar ziehen = Platz leeren
	inv_panel.set_drag_forwarding(Callable(),
		func(_p, d): return d is Dictionary and d.has("from"),
		func(_p, d): Game.clear_hotbar_slot(d.from))
	var v := VBoxContainer.new()
	inv_panel.add_child(v)
	var title := _label("Inventar", 26, v)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	inv_grid = GridContainer.new()
	inv_grid.columns = 6
	inv_grid.add_theme_constant_override("h_separation", 8)
	inv_grid.add_theme_constant_override("v_separation", 8)
	var center := CenterContainer.new()
	center.add_child(inv_grid)
	v.add_child(center)
	inv_info = _label("", 16, v)
	inv_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label("Ziehen oder Shift+Klick: zwischen Inventar und Hotbar verschieben · Tab / Esc: schließen", 14, v).modulate.a = 0.6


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
	h.add_child(cats_box)
	var sep := VSeparator.new()
	h.add_child(sep)
	build_list = VBoxContainer.new()
	build_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(build_list)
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


## Werkbank (E): zeigt nur, was man an der Werkbank herstellen kann.
func open_workbench() -> void:
	close_menus()
	_open_build(true)


func _open_build(bench: bool) -> void:
	bench_mode = bench
	build_title.text = "Werkbank" if bench else "Baumenü"
	build_hint.text = "Werkzeuge, Waffen, Rüstung und Munition · E / Esc: schließen" if bench else "Werkbank-Rezepte siehst du mit E an der Werkbank · R dreht beim Bauen · F / Esc: schließen"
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
	if workers_panel:
		workers_panel.hide()
	if map_panel:
		map_panel.hide()
	Game.set_ui_open(false)


# ------------------------------------------------------------ Karte (M): Einsatzgebiete
const MAP_PX := 560.0
const JOB_COLORS := {"wood": Color(0.65, 0.42, 0.2), "stone": Color(0.75, 0.75, 0.8), "farm": Color(0.95, 0.85, 0.3), "ballista": Color(0.9, 0.3, 0.25)}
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
		b.add_theme_color_override("font_color", JOB_COLORS[w.job].lightened(0.3))
		var worker = w
		b.pressed.connect(func():
			map_sel = worker
			_map_worker_buttons())
		map_workers.add_child(b)
	_map_update_info()
	map_view.queue_redraw()


func _map_update_info() -> void:
	if map_sel == null or not is_instance_valid(map_sel):
		map_info.text = "Kaufe Arbeiter beim Gesindehändler am Lager."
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
				Game.notify("%s legt jetzt Felder am %s an%s" % [map_sel.worker_name, get_parent().lakes[li].name, "" if map_sel.gear.tool == "hoe" else " (braucht noch eine Hacke!)"])
			elif not _map_explored(e.position):
				Game.notify("Dieses Gebiet hast du noch nicht erkundet.")
			elif map_sel.job in ["wood", "stone"]:
				map_sel.set_area({"circle": _map_to_world(e.position), "r": map_radius})
				Game.notify("%s: neues Einsatzgebiet" % map_sel.worker_name)
			else:
				Game.notify("Kreise gibt es für Holzfäller und Steinhauer – oder klick auf eine Höhle oder einen Teich")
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
		if world.is_explored(c.center.x, c.center.y):
			var cp := _world_to_map(Vector2(c.center))
			_sym_cave(v, cp, Color(0.7, 0.45, 1.0), false)
			v.draw_string(font, cp + Vector2(12, 5), "Kristallhöhle", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.9, 0.8, 1.0))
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
		var col: Color = JOB_COLORS[w.job]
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
		v.draw_circle(wp, 5.0 if sel else 3.5, JOB_COLORS[w.job])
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
const JOB_BUTTONS := [["wood", "Holz"], ["stone", "Stein"], ["farm", "Bauer"], ["ballista", "Schütze"]]
var workers_panel: PanelContainer
var workers_list: VBoxContainer
var workers_summary: Label
var worker_rows := {}   # Arbeiter -> {"activity": Label, "buttons": {job: Button}, "hp": Label}
var workers_tick := 0.0


func toggle_workers() -> void:
	var show := workers_panel == null or not workers_panel.visible
	close_menus()
	if not show:
		return
	if workers_panel == null:
		workers_panel = _panel(860, 620)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		workers_panel.add_child(v)
		var title := _label("Deine Arbeiter", 24, v)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
		workers_summary = _label("", 15, v)
		workers_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		v.add_child(scroll)
		workers_list = VBoxContainer.new()
		workers_list.add_theme_constant_override("separation", 8)
		workers_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(workers_list)
		_label("Klick auf einen Beruf weist ihn zu · Ausrüstung: Hacke für Bauern, Axt/Spitzhacke schneller, Schwert wehrt Gegner ab, Rüstung schützt · G/Esc: schließen", 13, v).modulate.a = 0.6
	_build_worker_rows()
	workers_panel.show()
	Game.set_ui_open(true)


func _build_worker_rows() -> void:
	for c in workers_list.get_children():
		c.queue_free()
	worker_rows.clear()
	var workers := get_tree().get_nodes_in_group("workers")
	if workers.is_empty():
		_label("Du hast noch keine Arbeiter. Der Gesindehändler am Lager verkauft welche.", 17, workers_list)
	for w in workers:
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _style(Color(0.2, 0.14, 0.08, 0.9), Color(0.5, 0.38, 0.22)))
		workers_list.add_child(row)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		row.add_child(h)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 0)
		h.add_child(info)
		var top := HBoxContainer.new()
		info.add_child(top)
		_label(w.worker_name, 20, top).add_theme_color_override("font_color", Color(1, 0.92, 0.75))
		var hp_l := _label("", 15, top)
		hp_l.add_theme_color_override("font_color", Color(1, 0.55, 0.5))
		var s: Dictionary = w.stats
		_label("Genauigkeit %d · Tempo %d · Holz %d · Stein %d · Anbau %d" % [s.accuracy, s.speed, s.wood, s.stone, s.farm], 13, info).modulate.a = 0.75
		var act := _label("", 15, info)
		act.add_theme_color_override("font_color", Color(0.75, 0.9, 0.65))
		# Ausrüstung: Klick schaltet durch, was im Lager liegt
		var gear_row := HBoxContainer.new()
		gear_row.add_theme_constant_override("separation", 6)
		info.add_child(gear_row)
		var gear_btns := {}
		for slot in ["tool", "weapon", "armor"]:
			var gb := Button.new()
			gb.focus_mode = Control.FOCUS_NONE
			gb.custom_minimum_size = Vector2(150, 30)
			gb.add_theme_font_size_override("font_size", 13)
			gb.tooltip_text = "Klick: nächstes passendes Teil aus dem Lager anlegen (oder ablegen)"
			var wk = w
			var sl: String = slot
			gb.pressed.connect(func():
				if is_instance_valid(wk) and wk.is_alive():
					var got: String = wk.cycle_gear(sl)
					Game.notify("%s: %s %s" % [wk.worker_name, Game.GEAR_NAMES[sl], Game.item_name(got) if got != "" else "abgelegt"])
				_update_worker_rows())
			gear_row.add_child(gb)
			gear_btns[slot] = gb
		var btns := {}
		for jb in JOB_BUTTONS:
			var b := Button.new()
			b.text = jb[1]
			b.custom_minimum_size = Vector2(78, 44)
			b.focus_mode = Control.FOCUS_NONE
			b.toggle_mode = true
			var job_id: String = jb[0]
			var worker = w
			b.pressed.connect(func():
				if is_instance_valid(worker) and worker.is_alive():
					worker.set_job(job_id, true)
				_update_worker_rows())
			h.add_child(b)
			btns[job_id] = b
		worker_rows[w] = {"activity": act, "buttons": btns, "hp": hp_l, "gear": gear_btns}
	_update_worker_rows()


## Nur Texte und Knopfzustände auffrischen (Zeilen bleiben, damit Klicks nicht verloren gehen).
func _update_worker_rows() -> void:
	var counts := {}
	for w in worker_rows:
		if not is_instance_valid(w) or not w.is_alive():
			worker_rows[w].activity.text = "gefallen"
			for b in worker_rows[w].buttons.values():
				b.disabled = true
			continue
		counts[w.job] = counts.get(w.job, 0) + 1
		var r: Dictionary = worker_rows[w]
		r.activity.text = w.activity()
		r.hp.text = "  ♥ %d/%d" % [ceili(w.hp), int(w.MAX_HP)]
		for j in r.buttons:
			r.buttons[j].set_pressed_no_signal(j == w.job)
		for slot in r.gear:
			var it: String = w.gear[slot]
			r.gear[slot].text = "%s: %s" % [Game.GEAR_NAMES[slot], Game.item_name(it) if it != "" else "–"]
	var parts := []
	for jb in JOB_BUTTONS:
		parts.append("%s: %d" % [jb[1], counts.get(jb[0], 0)])
	workers_summary.text = "%s   ·   Lager gebaut: %d   ·   Pfeile: %d   ·   Steinkugeln: %d" % [
		"  ".join(PackedStringArray(parts)), get_tree().get_nodes_in_group("storages").size(),
		Game.count("arrow"), Game.count("stone_ball")]


# ------------------------------------------------------------ Händler
var shop_panel: PanelContainer
var shop_list: VBoxContainer
var shop_merchant: Node


func open_shop(m: Node) -> void:
	close_menus()
	shop_merchant = m
	if shop_panel == null:
		shop_panel = _panel(720, 600)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		shop_panel.add_child(v)
		var title := _label("Gesindehändler – Arbeiter & Baupläne", 24, v)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
		shop_list = VBoxContainer.new()
		shop_list.add_theme_constant_override("separation", 10)
		shop_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(shop_list)
		_label("Arbeiter: E zum Berufswechsel (Holzfäller, Steinhauer, Bauer, Schütze) · Esc: schließen", 13, v).modulate.a = 0.6
	_refresh_shop()
	shop_panel.show()
	Game.set_ui_open(true)


func _refresh_shop() -> void:
	for c in shop_list.get_children():
		c.queue_free()
	_label("Dein Gold: %d" % Game.money, 17, shop_list)
	for i in shop_merchant.offers.size():
		var o: Dictionary = shop_merchant.offers[i]
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _style(Color(0.2, 0.14, 0.08, 0.9), Color(0.5, 0.38, 0.22)))
		shop_list.add_child(row)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 16)
		row.add_child(h)
		var name_l := _label(o.name, 20, h)
		name_l.custom_minimum_size.x = 120
		var stats_box := GridContainer.new()
		stats_box.columns = 2
		stats_box.add_theme_constant_override("h_separation", 8)
		stats_box.add_theme_constant_override("v_separation", 1)
		stats_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(stats_box)
		for k in shop_merchant.STAT_KEYS:
			var sl := _label(shop_merchant.STAT_NAMES[k], 13, stats_box)
			sl.custom_minimum_size.x = 120
			var bar := Control.new()
			bar.custom_minimum_size = Vector2(150, 14)
			var val: int = o.stats[k]
			bar.draw.connect(func():
				bar.draw_rect(Rect2(0, 3, 150, 9), Color(0, 0, 0, 0.5))
				bar.draw_rect(Rect2(0, 3, 15 * val, 9), Color(0.4, 0.85, 0.5) if val >= 7 else Color(0.85, 0.75, 0.4) if val >= 4 else Color(0.85, 0.4, 0.35))
				bar.draw_string(ThemeDB.fallback_font, Vector2(154, 12), str(val), HORIZONTAL_ALIGNMENT_LEFT, -1, 12))
			stats_box.add_child(bar)
		var buy := Button.new()
		buy.text = "Kaufen
%d Gold" % o.price
		buy.custom_minimum_size = Vector2(110, 70)
		buy.focus_mode = Control.FOCUS_NONE
		buy.disabled = Game.money < o.price
		buy.pressed.connect(func():
			if shop_merchant.buy(i):
				_refresh_shop())
		h.add_child(buy)
	# Baupläne für Belagerungsgeschütze
	var plans: Array = shop_merchant.plan_offers()
	if not plans.is_empty():
		_label("Baupläne", 17, shop_list)
		var ph := HBoxContainer.new()
		ph.add_theme_constant_override("separation", 10)
		shop_list.add_child(ph)
		for pl in plans:
			var pb := Button.new()
			pb.text = "%s
%d Gold" % [Game.BLUEPRINTS[pl.id].name, pl.price]
			pb.custom_minimum_size = Vector2(160, 60)
			pb.focus_mode = Control.FOCUS_NONE
			pb.disabled = Game.money < pl.price
			var pid: String = pl.id
			pb.pressed.connect(func():
				if shop_merchant.buy_plan(pid):
					_refresh_shop())
			ph.add_child(pb)


func _refresh_inventory() -> void:
	for c in inv_grid.get_children():
		c.queue_free()
	var items := []
	if Game.has_axe:
		items.append(["axe", 1])
	for id in Game.inventory:
		if Game.inventory[id] > 0:
			items.append([id, Game.inventory[id]])
	items = items.filter(func(it): return not Game.hotbar.has(it[0]))   # liegt schon in der Hotbar
	for i in 18:
		inv_grid.add_child(_tile(items[i][0], items[i][1]) if i < items.size() else _tile("", 0))
	var info := []
	if items.is_empty():
		info.append("Noch nichts gesammelt.")
	info.append("Gold: %d" % Game.money)
	var names := []
	for b in Game.blueprints:
		names.append(Game.BLUEPRINTS[b].name)
	info.append("Baupläne: " + (", ".join(PackedStringArray(names)) if not names.is_empty() else "keine"))
	inv_info.text = "\n".join(PackedStringArray(info))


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
func _draw_icon(c: Control, id: String) -> void:
	var col: Color = ICON_COLORS.get(id, Color.GRAY)
	var dark := col.darkened(0.4)
	match id:
		"stick":
			c.draw_line(Vector2(8, 42), Vector2(40, 6), dark, 7)
			c.draw_line(Vector2(8, 42), Vector2(40, 6), col, 4)
			c.draw_line(Vector2(26, 22), Vector2(36, 26), col, 3)
		"pebble":
			c.draw_circle(Vector2(16, 32), 10, dark)
			c.draw_circle(Vector2(15, 31), 8, col)
			c.draw_circle(Vector2(32, 26), 8, dark)
			c.draw_circle(Vector2(31, 25), 6, col.lightened(0.1))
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
			for pt in [Vector2(16, 30), Vector2(24, 34), Vector2(32, 29), Vector2(20, 39), Vector2(29, 39)]:
				c.draw_circle(pt, 3, sc)
		"bread":
			c.draw_colored_polygon(PackedVector2Array([Vector2(6, 34), Vector2(10, 18), Vector2(24, 12), Vector2(38, 18), Vector2(42, 34)]), Color(0.78, 0.52, 0.22))
			for x in [16, 24, 32]:
				c.draw_line(Vector2(x - 3, 20), Vector2(x + 3, 28), Color(0.95, 0.8, 0.5), 2)
		"shovel":
			c.draw_line(Vector2(12, 44), Vector2(30, 14), Color(0.45, 0.3, 0.15), 4)
			c.draw_line(Vector2(8, 44), Vector2(16, 44), Color(0.45, 0.3, 0.15), 4)
			c.draw_colored_polygon(PackedVector2Array([Vector2(26, 14), Vector2(34, 2), Vector2(44, 8), Vector2(36, 20)]), Color(0.6, 0.6, 0.64))
		"dirt":
			c.draw_circle(Vector2(24, 30), 15, Color(0.36, 0.25, 0.15))
			c.draw_circle(Vector2(18, 24), 10, Color(0.45, 0.32, 0.2))
			c.draw_circle(Vector2(31, 26), 8, Color(0.42, 0.3, 0.18))
			c.draw_circle(Vector2(20, 22), 2, Color(0.3, 0.2, 0.12))
		"stone_ball":
			for pt in [Vector2(16, 34), Vector2(32, 34), Vector2(24, 20)]:
				c.draw_circle(pt, 9, Color(0.35, 0.35, 0.37))
				c.draw_circle(pt - Vector2(1, 1), 7, Color(0.58, 0.58, 0.6))
		"wood_block", "stone_block", "dirt_block", "stone_wall":
			var top := PackedVector2Array([Vector2(24, 4), Vector2(44, 14), Vector2(24, 24), Vector2(4, 14)])
			c.draw_colored_polygon(top, col.lightened(0.25))
			c.draw_colored_polygon(PackedVector2Array([Vector2(4, 14), Vector2(24, 24), Vector2(24, 46), Vector2(4, 36)]), col)
			c.draw_colored_polygon(PackedVector2Array([Vector2(24, 24), Vector2(44, 14), Vector2(44, 36), Vector2(24, 46)]), dark)
		"palisade":
			for x in [8, 20, 32]:
				c.draw_colored_polygon(PackedVector2Array([Vector2(x, 46), Vector2(x, 12), Vector2(x + 4, 4), Vector2(x + 8, 12), Vector2(x + 8, 46)]), col if x != 20 else dark)
			c.draw_line(Vector2(4, 30), Vector2(44, 30), Color(0.3, 0.2, 0.1), 3)
		"spikes":
			c.draw_line(Vector2(4, 44), Vector2(44, 44), Color(0.35, 0.25, 0.12), 4)
			for x in [8, 20, 32]:
				c.draw_colored_polygon(PackedVector2Array([Vector2(x, 44), Vector2(x + 4, 12), Vector2(x + 8, 44)]), col)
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
		_:
			c.draw_rect(Rect2(8, 8, 32, 32), col)


func _craft(id: String) -> void:
	var p = get_tree().get_first_node_in_group("player")
	var near: bool = bench_mode or (p != null and p.world != null and p.world.near_workbench(p.global_position))
	var err := Game.craft(id, near)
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
	lines.append("[color=#bbbbbb]Klick: %s[/color]" % ("herstellen" if is_item else "in die Hotbar, dann bauen"))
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
		b.pressed.connect(func(): Game.put_in_hotbar(id); close_menus())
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
		var l := _label("Du kennst noch keine Werkbank-Rezepte." if bench_mode else "Du kennst noch keine Baupläne.\nErkunde Ruinen oder bring dem alten Mann, was er verlangt.", 16, build_list)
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
		var l: Label = slot.get_child(0)
		var txt := "%d\n" % (i + 1)
		if id != "":
			txt += Game.slot_name(id)
		l.text = txt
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


func _make_orb() -> void:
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
	# Mittelmarke
	c.draw_colored_polygon(PackedVector2Array([Vector2(mid - 6, 2), Vector2(mid + 6, 2), Vector2(mid, 10)]), Color(1, 0.85, 0.4))


func _on_player_hit(amount: float) -> void:
	hurt_flash = clampf(hurt_flash + 0.45 + amount / 25.0, 0.0, 1.0)


## Rote Lebenskugel, darum ein Ring für die Ausdauer.
func _draw_orb() -> void:
	var c := orb.size / 2
	var r := 56.0
	var hp := clampf(Game.player_hp / 100.0, 0.0, 1.0)
	var st := clampf(Game.player_stamina / Game.STAMINA_MAX, 0.0, 1.0)
	# Ausdauerring
	orb.draw_arc(c, r + 11, 0, TAU, 64, Color(0.08, 0.06, 0.04, 0.85), 11)
	if st > 0.001:
		var ring_col := Color(0.95, 0.78, 0.25) if st > 0.25 else Color(0.95, 0.45, 0.15)
		orb.draw_arc(c, r + 11, -PI / 2, -PI / 2 + TAU * st, 64, ring_col, 7)
	# Glaskugel
	orb.draw_circle(c, r, Color(0.1, 0.02, 0.02, 0.9))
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
		var red := Color(0.75, 0.04, 0.04)
		if Game.player_hp < 30:
			red = red.lerp(Color(1, 0.2, 0.15), 0.5 + 0.5 * sin(time * 8.0))
		orb.draw_colored_polygon(pts, red)
	orb.draw_circle(c + Vector2(-r * 0.32, -r * 0.38), r * 0.26, Color(1, 1, 1, 0.13))
	orb.draw_arc(c, r, 0, TAU, 64, Color(0.4, 0.3, 0.18), 3)
	var font := orb.get_theme_default_font()
	var txt := str(ceili(Game.player_hp))
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	orb.draw_string_outline(font, c + Vector2(-w / 2, 9), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 6, Color(0, 0, 0, 0.8))
	orb.draw_string(font, c + Vector2(-w / 2, 9), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)


func _process(delta: float) -> void:
	time += delta
	if map_panel and map_panel.visible:
		map_tick -= delta
		if map_tick <= 0:
			map_tick = 0.25
			map_view.queue_redraw()
			_map_update_info()
	if workers_panel and workers_panel.visible:
		workers_tick -= delta
		if workers_tick <= 0:
			workers_tick = 0.5
			_update_worker_rows()
	clock.text = Game.clock_text
	orb.queue_redraw()
	compass.queue_redraw()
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
