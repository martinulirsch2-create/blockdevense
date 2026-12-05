extends CanvasLayer
## HUD: Fadenkreuz, Hotbar, Status, Aufträge, Interaktionshinweis,
## Dialogfeld (nur wenn jemand spricht), Randmeldungen, Ansagen,
## Inventar (Tab) und Baumenü (F), Lebenskugel mit Ausdauerring,
## roter Bildschirmrand bei Treffern und wenig Leben.

const ICON_COLORS := {
	"stick": Color(0.6, 0.42, 0.22), "pebble": Color(0.62, 0.62, 0.6), "wood": Color(0.5, 0.31, 0.14),
	"stone": Color(0.47, 0.47, 0.5), "iron": Color(0.78, 0.8, 0.85), "axe": Color(0.55, 0.38, 0.2),
	"pickaxe": Color(0.5, 0.5, 0.52), "bow": Color(0.5, 0.33, 0.15), "sword": Color(0.62, 0.46, 0.26), "wood_block": Color(0.55, 0.38, 0.2), "stone_block": Color(0.5, 0.5, 0.52), "palisade": Color(0.5, 0.34, 0.17), "spikes": Color(0.55, 0.4, 0.22), "workbench": Color(0.55, 0.37, 0.19), "arrow": Color(0.6, 0.45, 0.25),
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


func _make_build_menu() -> void:
	build_panel = _panel(640, 460)
	var v := VBoxContainer.new()
	build_panel.add_child(v)
	var title := _label("Baumenü", 26, v)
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
	_label("⚒ = nur an der Werkbank · R dreht beim Bauen · F / Esc: schließen", 14, v).modulate.a = 0.6


# ------------------------------------------------------------ Menüs
func toggle_inventory() -> void:
	var show := not inv_panel.visible
	close_menus()
	if show:
		inv_panel.show()
		_refresh_inventory()
		Game.set_ui_open(true)


func toggle_build_menu() -> void:
	var show := not build_panel.visible
	close_menus()
	if show:
		build_panel.show()
		_refresh_build()
		Game.set_ui_open(true)


func close_menus() -> void:
	inv_panel.hide()
	build_panel.hide()
	if shop_panel:
		shop_panel.hide()
	Game.set_ui_open(false)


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
		"armor":
			var pl := PackedVector2Array([Vector2(10, 8), Vector2(18, 4), Vector2(24, 9), Vector2(30, 4), Vector2(38, 8), Vector2(42, 18), Vector2(36, 20), Vector2(36, 42), Vector2(12, 42), Vector2(12, 20), Vector2(6, 18)])
			c.draw_colored_polygon(pl, Color(0.68, 0.7, 0.75))
			c.draw_polyline(pl + PackedVector2Array([pl[0]]), Color(0.35, 0.36, 0.4), 2)
			c.draw_line(Vector2(24, 12), Vector2(24, 40), Color(0.5, 0.52, 0.56), 2)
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
		"wood_block", "stone_block":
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
	var near: bool = p != null and p.world != null and p.world.near_workbench(p.global_position)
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
			if Game.BLUEPRINTS[id].cat == c:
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
		if bp.cat != build_cat:
			continue
		found += 1
		grid.add_child(_build_tile(id, bp, info))
	build_list.add_child(info)
	if found == 0:
		var l := _label("Du kennst noch keine Baupläne.\nErkunde Ruinen oder bring dem alten Mann, was er verlangt.", 16, build_list)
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
