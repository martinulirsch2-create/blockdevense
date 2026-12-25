extends CanvasLayer
const UiStyle := preload("res://scripts/ui_style.gd")
const Inv := preload("res://scripts/inv.gd")
const Piles := preload("res://scripts/piles.gd")
# HUD-Teile aus den Overlay-Bildern des Spielers (tools/cut_overlay.gd)
const UI_PARCHMENT := preload("res://assets/ui/ov_parchment.png")
const UI_COMPASS := preload("res://assets/ui/ov_compass.png")
const UI_LEFT := [preload("res://assets/ui/ov_left_ohne.png"), preload("res://assets/ui/ov_left_mit.png")]   # Regal, Lebenskugel, Thermometer: ohne/mit Erfahrungsflasche
const LIQUIDS := preload("res://assets/models/HUD_Voll.png")   # gemaltes Wasser und Erfahrung: Kugelbauch Mitte (634|933, 447), Halbmesser 130
const UI_ORB := preload("res://assets/ui/orb.png")              # gemaltes Blut (Halbmesser 76) und Runenring (90 bis 117), Mitte (127.5, 128)
const UI_SLOT := preload("res://assets/ui/ov_slot.png")
const UI_SLOT_SEL := preload("res://assets/ui/ov_slot_sel.png")
const UI_BREAD := preload("res://assets/ui/needs3_bread.png")   # nur die Brote
const UI_K := 1152.0 / 1329.0   # Bildpixel des Overlays -> Bildschirm
const INK := Color(0.2, 0.12, 0.06)   # Tinte auf dem Pergament
const BRASS := Color(0.84, 0.66, 0.36)
## HUD: Fadenkreuz, Hotbar, Status, Aufträge, Interaktionshinweis,
## Dialogfeld (nur wenn jemand spricht), Randmeldungen, Ansagen,
## Inventar (Tab) und Baumenü (F), Lebenskugel mit Ausdauerring,
## roter Bildschirmrand bei Treffern und wenig Leben.

const ICON_COLORS := {
	"stick": Color(0.6, 0.42, 0.22), "pebble": Color(0.62, 0.62, 0.6), "wood": Color(0.5, 0.31, 0.14),
	"coal": Color(0.16, 0.15, 0.15), "beam": Color(0.66, 0.48, 0.28), "stone_tip": Color(0.6, 0.6, 0.62), "cobble": Color(0.52, 0.5, 0.48),
	"stone": Color(0.47, 0.47, 0.5), "iron": Color(0.78, 0.8, 0.85), "axe": Color(0.55, 0.38, 0.2),
	"pickaxe": Color(0.5, 0.5, 0.52), "bow": Color(0.5, 0.33, 0.15), "crossbow": Color(0.48, 0.32, 0.16), "sword": Color(0.62, 0.46, 0.26), "wood_block": Color(0.55, 0.38, 0.2), "stone_block": Color(0.5, 0.5, 0.52), "palisade": Color(0.5, 0.34, 0.17), "spikes": Color(0.55, 0.4, 0.22), "workbench": Color(0.55, 0.37, 0.19), "arrow": Color(0.6, 0.45, 0.25),
	"dirt_block": Color(0.45, 0.32, 0.2), "stone_wall": Color(0.52, 0.52, 0.54), "rampart": Color(0.56, 0.56, 0.58), "ladder": Color(0.55, 0.38, 0.2),
}
const HURT_SHADER := """
shader_type canvas_item;
uniform float vignette = 0.0;
uniform float flash = 0.0;
void fragment() {
	vec2 uv = UV - 0.5;
	float d = length(uv * vec2(1.0, 0.75)) * 1.7;
	float edge = smoothstep(0.62, 1.15, d);   // nur der Rand: die Gegner bleiben zu sehen
	float a = clamp(edge * vignette * 0.75 + flash * (0.05 + 0.4 * edge), 0.0, 0.62);
	COLOR = vec4(0.5, 0.01, 0.0, a);
}
"""

## Unterwasseransicht (blaugrün getönt, Ränder dunkler) und Luftnot: von außen nach innen schwarz.
const CLIMATE_SHADER := """
shader_type canvas_item;
uniform float cold = 0.0;
uniform float heat = 0.0;
float h2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	float asp = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 p = UV * vec2(asp, 1.0);
	float b = min(min(UV.x, 1.0 - UV.x) * asp, min(UV.y, 1.0 - UV.y));   // Abstand zum Rand in Bildhöhen
	// Eisblumen: feine helle Adern, die mit der Kälte nach innen wachsen
	float n = vn(p * 7.0) * 0.5 + vn(p * 19.0) * 0.3 + vn(p * 47.0) * 0.2;
	float vein = pow(1.0 - abs(vn(p * 26.0 + n * 5.0) * 2.0 - 1.0), 6.0) + 0.6 * pow(1.0 - abs(vn(p * 60.0 - n * 7.0) * 2.0 - 1.0), 6.0);
	float r = cold * 0.24;
	float f = (1.0 - smoothstep(r * 0.15, r + 0.001, b + (n - 0.5) * 0.2 * cold)) * step(0.001, cold);
	float ca = clamp(f * (0.4 + 0.45 * vein) + f * f * 0.25, 0.0, 0.92);
	vec3 cc = mix(vec3(0.68, 0.84, 0.97), vec3(0.96, 0.99, 1.0), clamp(vein, 0.0, 1.0));
	// Hitze: glühender, flimmernder Rand
	float w = vn(vec2(p.x * 5.0, p.y * 5.0 + TIME * 0.7)) * 0.6 + vn(vec2(p.x * 12.0, p.y * 12.0 + TIME * 1.5)) * 0.4;
	float ha = (1.0 - smoothstep(0.0, heat * 0.28 + 0.001, b + (w - 0.5) * 0.12)) * 0.62 * step(0.001, heat);
	vec3 hc = mix(vec3(0.95, 0.25, 0.04), vec3(1.0, 0.66, 0.2), w);
	COLOR = cold > heat ? vec4(cc, ca) : vec4(hc, ha);
}
"""
var climate_fx: ColorRect

const SEA_SHADER := """
shader_type canvas_item;
uniform float water = 0.0;
uniform float dark = 0.0;
void fragment() {
	vec2 uv = UV - 0.5;
	float d = length(uv * vec2(1.0, 0.75)) * 1.7;
	vec4 c = vec4(0.04, 0.22, 0.3, water * 0.45 * smoothstep(0.45, 1.2, d));
	float r = mix(1.25, -0.15, dark);   // Rand des dunklen Rings wandert nach innen
	float black = smoothstep(r, r + 0.35, d);
	COLOR = vec4(c.rgb * (1.0 - black), clamp(c.a + black, 0.0, 1.0));
}
"""
var sea_fx: ColorRect

var prompt: Label
var gold: Label
var quest: Label
var tut: PanelContainer   # Erklärkasten der Einleitung (tutorial_tip.gd)
var fps_l: Label   # Bildrate oben rechts
var weather_icon: Control   # Wettersymbol oben rechts (Sonne/Mond, Wolke, Regen, Sturm, Schnee)
var fps_t := 0.0
var status: Label
var msg_panel: PanelContainer
var msg: Label
var msg_timer := 0.0
var feed: VBoxContainer
var hotbar_slots: Array[PanelContainer] = []
var hotbar_box: HBoxContainer
var inv_hotbar_spot: VBoxContainer   # hier sitzt die Hotbar, solange das Inventar offen ist
var inv_panel: PanelContainer
var inv_grid: GridContainer
var inv_info: Label
var build_panel: PanelContainer
var build_list: VBoxContainer
var build_cat := "Settlement"
var cats_box: HBoxContainer
var hurt: ColorRect
var hurt_flash := 0.0
var time := 0.0
var clock: Label


func _ready() -> void:
	_make_hurt_overlay()
	_make_arrow_wheel()
	_make_minimap()
	_make_chat()
	var cross := _label("+", 28)
	_place(cross, Control.PRESET_CENTER, -20, -20, 20, 20)
	demolish_ring = Control.new()   # Abriss-Fortschritt: Kreis ums Fadenkreuz füllt sich
	demolish_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(demolish_ring, Control.PRESET_CENTER, -30, -30, 30, 30)
	demolish_ring.draw.connect(func():
		if _demolish_k <= 0.0:
			return
		var c := Vector2(30, 30)
		demolish_ring.draw_arc(c, 22, 0, TAU, 48, Color(0, 0, 0, 0.45), 6, true)
		demolish_ring.draw_arc(c, 22, -PI / 2, -PI / 2 + TAU * _demolish_k, 48, Color(1, 0.35, 0.2, 0.95), 4, true))
	add_child(demolish_ring)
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

	# Pergament oben links: Gold, Tag und Uhrzeit, Lager
	var parch := TextureRect.new()
	parch.texture = UI_PARCHMENT
	parch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parch.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	parch.stretch_mode = TextureRect.STRETCH_SCALE
	parch.position = Vector2(10, 4)
	parch.size = Vector2(UI_PARCHMENT.get_size()) * UI_K
	add_child(parch)
	parch.visible = PARCH   # der Zettel oben links ist abgeschaltet: Gold, Tag und Dorf stehen im Inventar
	gold = _ink_label(14)
	gold.position = Vector2(23, 12)
	clock = _ink_label(14)
	clock.position = Vector2(23, 32)
	clock.add_theme_constant_override("line_spacing", 0)
	gold.visible = PARCH
	clock.visible = PARCH

	fps_l = _label("", 15)
	_place(fps_l, Control.PRESET_TOP_RIGHT, -120, 4, -12, 24)
	fps_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weather_icon = Control.new()
	_place(weather_icon, Control.PRESET_TOP_RIGHT, -150, 0, -118, 30)   # links neben der Bildrate, über der Aufgabenliste
	weather_icon.draw.connect(_draw_weather_icon)
	add_child(weather_icon)
	weather_icon.visible = false   # Jahreszeit steht schon links oben im Pergament
	quest = _label("", 18)
	_place(quest, Control.PRESET_TOP_RIGHT, -376, 28, -16, 416)
	quest.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tut = preload("res://scripts/tutorial_tip.gd").new()
	add_child(tut)
	_place(tut, Control.PRESET_TOP_RIGHT, -372, 92, -16, 92)
	get_tree().node_added.connect(func(n: Node):   # Tooltips: Text mittig wie im Erklärkasten
		if n is Label and n.theme_type_variation == &"TooltipLabel":
			n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER)

	compass = Control.new()
	_place(compass, Control.PRESET_CENTER_TOP, -COMPASS_W / 2, 8, COMPASS_W / 2, 80)
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass.draw.connect(_draw_compass)
	add_child(compass)

	boss_bar = Control.new()
	_place(boss_bar, Control.PRESET_CENTER_TOP, -270, 104, 270, 160)
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar.draw.connect(_draw_boss_bar)
	add_child(boss_bar)
	totem_bar = Control.new()   # eigenes Feld über den Fenstern: auch an der Werkbank sieht man, wie es dem Feuer geht
	totem_bar.z_index = 40
	_place(totem_bar, Control.PRESET_CENTER_TOP, -200, 104, 200, 150)
	totem_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	totem_bar.draw.connect(_draw_totem_bar)
	add_child(totem_bar)

	status = _label("", 20)
	_place(status, Control.PRESET_CENTER_TOP, -250, 76, 250, 126)   # unter den Kompass-Markierungen
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	bad_feed = VBoxContainer.new()   # schlechte Meldungen: kurz am linken Bildschirmrand
	_place(bad_feed, Control.PRESET_CENTER_LEFT, 16, -230, 456, -10)
	bad_feed.alignment = BoxContainer.ALIGNMENT_END
	bad_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bad_feed)
	letters = preload("res://scripts/letters.gd").new()
	letters.icon_at = Vector2(parch.position.x + 4, parch.position.y + parch.size.y + 10) if PARCH else Vector2(14, 12)
	add_child(letters)
	book = preload("res://scripts/torn_book.gd").new()
	add_child(book)
	book.icon.position = letters.icon_at + Vector2(86, -3)
	_make_news(parch)
	veil = ColorRect.new()   # offenes Menü: die Welt dahinter wird dunkler
	veil.color = Color(0.02, 0.015, 0.01, 0.0)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	move_child(veil, 0)
	_behind += [parch, gold, clock, news_icon, fps_l, quest, compass, boss_bar, letters.icon, book.icon, bad_feed]

	feed = VBoxContainer.new()
	_place(feed, Control.PRESET_BOTTOM_RIGHT, -440, -420, -16, -196)   # über der Minikarte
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
	Game.hotbar_changed.connect(_menus_changed)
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


## Dunkle Schrift fürs Pergament, ohne schweren Schatten.
func _ink_label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", INK)
	l.add_theme_color_override("font_shadow_color", Color(1, 0.95, 0.8, 0.3))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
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
		slot.custom_minimum_size = Vector2(76, 76)   # 5 % kleiner als vorher (80)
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
		num.add_theme_font_size_override("font_size", 14)
		num.add_theme_color_override("font_color", Color(0.95, 0.9, 0.8))
		num.add_theme_constant_override("outline_size", 3)
		num.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.03))
		num.position = Vector2(-1, -6)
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
				Game.clear_hotbar_slot(idx)
			elif inv_panel.visible and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
				Piles.split_main(Game.hotbar[idx])   # halber Stapel zurück in den Rucksack
				_refresh())
		slot.set_drag_forwarding(
			func(_p): return _drag_data(slot, Game.hotbar[idx], idx) if Game.ui_open else null,
			func(_p, d): return d is Dictionary and d.has("id"),
			func(_p, d): _drop_on_slot(idx, d))


## Hotbar am unteren Bildschirmrand.
func _place_hotbar_bottom() -> void:
	var w := Game.HOTBAR_SIZE * 82 - 6
	_place(hotbar_box, Control.PRESET_CENTER_BOTTOM, -w / 2, -108, w / 2, -32)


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


## Inventarfenster auf seinen Inhalt zuschneiden (ein PanelContainer wächst mit, schrumpft aber nicht von selbst,
## z. B. nach dem langen Reiter "Fähigkeiten"); mittig, höchstens so hoch wie der Schirm.
func _fit_inv_panel() -> void:
	if inv_panel == null:
		return
	await get_tree().process_frame
	var ms := inv_panel.get_combined_minimum_size()
	var w := maxf(ms.x, 820.0)   # so breit, dass die Hotbar ganz hineinpasst
	inv_panel.offset_top = -ms.y / 2
	inv_panel.offset_bottom = ms.y / 2
	inv_panel.offset_left = -w / 2
	inv_panel.offset_right = w / 2
	# bündig zum Bildschirm: mittig, auf kleinem Schirm als Ganzes verkleinert (nach der echten Inhaltshöhe)
	var vh := inv_panel.get_viewport_rect().size.y
	var sc := minf(1.0, (vh - 12.0) / maxf(1.0, ms.y))
	inv_panel.pivot_offset = Vector2(w, ms.y) / 2.0
	inv_panel.scale = Vector2(sc, sc)


func _make_inventory() -> void:
	# Fläche hinter dem Inventarfenster: Gegenstand dorthin ziehen = vor sich auf den Boden fallen lassen
	var drop_zone := Control.new()
	drop_zone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	drop_zone.mouse_filter = Control.MOUSE_FILTER_PASS
	drop_zone.hide()
	add_child(drop_zone)
	drop_zone.set_drag_forwarding(Callable(),
		func(_p, d): return d is Dictionary and d.has("id"),
		func(_p, d): _drop_to_ground(d))
	inv_panel = _panel(820, 600)
	inv_panel.visibility_changed.connect(func():
		_dock_hotbar(inv_panel.visible)
		drop_zone.visible = inv_panel.visible)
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
	for tab in [["items", "Inventory"], ["skills", "Skills"]]:
		var b := Button.new()
		b.visible = false   # Reiter ausgeblendet: nur noch das Inventar (Fähigkeiten-Reiter entfernt)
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
	# drei Striche: alle Tasten auf einen Blick
	var keys_b := Button.new()
	keys_b.custom_minimum_size = Vector2(44, 36)
	keys_b.focus_mode = Control.FOCUS_NONE
	keys_b.tooltip_text = "All Keys"
	keys_b.draw.connect(func():
		for k in 3:
			keys_b.draw_rect(Rect2(12, 10 + k * 7, 20, 3), Color(0.95, 0.88, 0.7)))
	keys_b.pressed.connect(_toggle_keys)
	tabs.add_child(keys_b)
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
	# höchstens 4 Reihen (Game.INV_SLOTS); scrollt nur, falls doch mehr hineinkommt
	var inv_scroll := ScrollContainer.new()
	inv_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inv_scroll.custom_minimum_size.y = 4 * 92 + 3 * 8 + 4
	inv_scroll.add_child(inv_grid)
	row.add_child(inv_scroll)
	inv_gear = VBoxContainer.new()
	inv_gear.add_theme_constant_override("separation", 4)
	row.add_child(inv_gear)
	Game.look_changed.connect(func():   # andere Kleidung: Vorschau neu
		var old := inv_char
		inv_char = preload("res://scripts/char_preview.gd").new()
		old.add_sibling(inv_char)
		old.queue_free())
	inv_char = preload("res://scripts/char_preview.gd").new()   # drehbare Figur mit Rüstung, darunter die Werte
	row.add_child(inv_char)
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
	sort_b.text = "Sort"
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
var inv_char: VBoxContainer


## Rüstungsplätze des Spielers: hineinziehen legt an, herausziehen oder Shift+Klick legt ab.
func _build_player_gear() -> void:
	for c in inv_gear.get_children():
		c.queue_free()
	for slot in ["head", "chest", "legs", "feet", "shield", "ring1", "ring2"]:
		var id: String = Game.player_gear[slot]
		var t := Panel.new()
		t.size_flags_horizontal = Control.SIZE_SHRINK_CENTER   # nicht auf die Breite der Lebens-/Ausdauerzeile ziehen
		t.custom_minimum_size = Vector2(70, 52)   # so hoch wie die 4 Inventarreihen, damit das Fenster auf den Schirm passt
		t.add_theme_stylebox_override("panel", _style(Color(0.16, 0.14, 0.12) if id != "" else Color(0.1, 0.09, 0.08, 0.8), Color(0.6, 0.5, 0.3) if id != "" else Color(0.3, 0.25, 0.18)))
		t.tooltip_text = (Game.item_name(id) + ("\n" + Game.RINGS[id].desc if id in Game.RINGS else "") + _armor_tip(id)) if id != "" else Game.GEAR_NAMES[slot]
		if slot.begins_with("ring"):   # Ringplätze: kleiner, golden umrandet
			t.custom_minimum_size = Vector2(70, 40)
			t.add_theme_stylebox_override("panel", _style(Color(0.16, 0.14, 0.12) if id != "" else Color(0.1, 0.09, 0.08, 0.8), Color(0.85, 0.7, 0.3) if id != "" else Color(0.45, 0.38, 0.2)))
		var sl: String = slot
		if id != "":
			var icon := Control.new()
			_place(icon, Control.PRESET_CENTER, -24, -24, 24, 24)
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.draw.connect(_draw_icon.bind(icon, id))
			icon.pivot_offset = Vector2(24, 24)
			icon.scale = Vector2.ONE * (0.6 if slot.begins_with("ring") else 0.84)   # Bild ist 56 hoch, der Platz 40 bzw. 52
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
	# Verteidigung: Rüstungswert (Summe der Teile), daneben das Schild mit dem Schutz in Prozent und die Wärme der Kleidung
	var def := HBoxContainer.new()
	def.alignment = BoxContainer.ALIGNMENT_CENTER
	def.tooltip_text = "Armor: sum of equipped pieces and rings (each point %.1f %% less damage)\nWarmth: clothing slows cooling down and stops it at a higher body temperature" % (Game.ARMOR_PER_POINT * 100.0)
	var ar := Control.new()   # Brustpanzer-Symbol
	ar.custom_minimum_size = Vector2(24, 26)
	ar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ar.draw.connect(func():
		var pts := PackedVector2Array([Vector2(1, 6), Vector2(7, 2), Vector2(12, 6), Vector2(17, 2), Vector2(23, 6), Vector2(20, 12), Vector2(19, 24), Vector2(5, 24), Vector2(4, 12)])
		ar.draw_colored_polygon(pts, Color(0.62, 0.48, 0.32))
		ar.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.85, 0.7, 0.3), 2.0)
		ar.draw_line(Vector2(12, 7), Vector2(12, 22), Color(0.85, 0.7, 0.3), 1.5))
	def.add_child(ar)
	var al := _label("%d  " % Game.player_armor_points(), 16, def)
	al.add_theme_color_override("font_color", Color(0.95, 0.85, 0.65))
	var sh := Control.new()   # Schutz in Prozent: ausgeblendet, Rüstung zählt nur noch als Zahl
	sh.visible = false
	sh.custom_minimum_size = Vector2(22, 26)
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh.draw.connect(func():
		var pts := PackedVector2Array([Vector2(2, 2), Vector2(20, 2), Vector2(20, 12), Vector2(11, 24), Vector2(2, 12)])
		sh.draw_colored_polygon(pts, Color(0.55, 0.6, 0.68))
		sh.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.85, 0.7, 0.3), 2.0)
		sh.draw_line(Vector2(11, 4), Vector2(11, 21), Color(0.85, 0.7, 0.3), 2.0))
	def.add_child(sh)
	var dl := _label("%d %%  " % roundi(Game.player_armor() * 100.0), 16, def)
	dl.visible = false
	dl.add_theme_color_override("font_color", Color(0.8, 0.85, 0.95))
	var th := Control.new()   # Thermometer
	th.custom_minimum_size = Vector2(14, 26)
	th.mouse_filter = Control.MOUSE_FILTER_IGNORE
	th.draw.connect(func(): _draw_thermo(th, Vector2(7, 2)))
	def.add_child(th)
	var wl := _label("+%d°" % roundi(Game.player_warmth()), 16, def)
	wl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.5))
	inv_gear.add_child(def)
	def.visible = false   # ausgeblendet: alle Werte stehen jetzt mit Symbol unter der Figur (char_preview.gd)
	# health and stamina (current / maximum, talent tree raises the maximum)
	var vit := _label("Health %d / %d   ·   Stamina %d / %d" % [ceili(Game.player_hp), roundi(Game.hp_max()), roundi(Game.player_stamina), roundi(Game.STAMINA_MAX * (1.0 + Game.ts("stam_max")))], 16, inv_gear)
	vit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vit.tooltip_text = "Health and stamina: current / maximum"
	vit.mouse_filter = Control.MOUSE_FILTER_PASS
	vit.add_theme_color_override("font_color", Color(1.0, 0.85, 0.7))
	vit.visible = false   # steht jetzt auch unter der Figur
var inv_items: VBoxContainer
var inv_skills: VBoxContainer
var inv_hint: Label


## Rüstungs- und Wärmewert eines Rüstungsteils für Tooltips ("" bei anderen Gegenständen).
func _armor_tip(id: String) -> String:
	if Game.WAND_DMG.has(id):
		return "\nBase damage %d · grade %d" % [Game.WAND_DMG[id], Game.WAND_TIER[id]]
	if not Game.ARMOR_POINTS.has(id):
		return ""
	return "\nArmor %d · warmth +%d°" % [Game.ARMOR_POINTS[id], Game.WARMTH.get(id, 0)]


var _air := INF   # angezeigte Außentemperatur, läuft der echten nach


## Außentemperatur für das Thermometer: -1 = eisig (-8 °C), 0 = mild (17 °C), 1 = glühend heiß (42 °C).
func _warm() -> float:
	return clampf((_air - 17.0) / 25.0, -1.0, 1.0) if _air != INF else 0.0


## Farbe dazu: am Strich blass, nach oben immer röter, nach unten immer blauer.
func _temp_col(k: float) -> Color:
	return Color(0.86, 0.8, 0.66).lerp(Color(0.95, 0.12, 0.05) if k > 0.0 else Color(0.1, 0.4, 1.0), pow(absf(k), 0.6))


## Kleines Thermometer (oben Mitte bei top): Strich in der Mitte = 17 °C.
func _draw_thermo(c: CanvasItem, top: Vector2) -> void:
	var col := _temp_col(_warm())
	var fill := 0.5 + 0.5 * _warm()
	c.draw_rect(Rect2(top + Vector2(-3, 0), Vector2(6, 17)), Color(0.9, 0.9, 0.88))
	c.draw_circle(top + Vector2(0, 19), 5.0, Color(0.9, 0.9, 0.88))
	var h := 13.0 * clampf(fill, 0.0, 1.0)
	c.draw_rect(Rect2(top + Vector2(-1.5, 16 - h), Vector2(3, h + 2)), col)
	c.draw_circle(top + Vector2(0, 19), 3.5, col)
	c.draw_line(top + Vector2(-4, 9.5), top + Vector2(4, 9.5), Color(0.1, 0.07, 0.05), 1.0)


## Mülleimer: Gegenstand hineinziehen = wegwerfen (der ganze Stapel).
func _make_trash() -> Control:
	var t := Panel.new()
	t.custom_minimum_size = Vector2(64, 64)
	t.tooltip_text = "Trash: drag an item here to throw it away"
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
	elif d.has("from"):   # Bauplan aus der Hotbar: nur den Platz leeren
		Game.clear_hotbar_slot(d.from)
	_refresh_inventory()


## Reiter "Fähigkeiten": jede Fähigkeit mit Stufe (1-100), Fortschritt und Wirkung.
func _build_skills() -> void:
	for c in inv_skills.get_children():
		c.queue_free()
	var head := _label("Level %d  ·  Experience %d / %d  ·  free talent points: %d\nEverything you do gives experience. You learn talents in the talent tree (key K)." % [Game.level, Game.xp, Game.xp_need(Game.level), Game.talent_points], 15, inv_skills)
	head.modulate.a = 0.85
	var ob := Button.new()
	ob.text = "Open Book of Knowledge"
	ob.focus_mode = Control.FOCUS_NONE
	ob.pressed.connect(toggle_book)
	inv_skills.add_child(ob)
	if Game.USE_TREE:   # Talentbaum: Liste aller Boni
		ob.text = "Open talent tree (K)"
		var nd := Game.tree_data()
		var sums := {}
		for id in Game.tree:
			if nd.has(id) and nd[id].stat != "":
				sums[nd[id].stat] = float(sums.get(nd[id].stat, 0.0)) + float(nd[id].val)
		var lines := []
		for st in Game.TreeData.STATS:
			if sums.has(st):
				lines.append("• " + Game.TreeData.effect_text(st, sums[st]))
		var bl := _label("\n".join(lines) if not lines.is_empty() else "No nodes learned in the talent tree yet.", 15, inv_skills)
		bl.add_theme_color_override("font_color", Color(1, 0.9, 0.7))
		return
	if not Game.LEARN_BY_DOING:   # je Fähigkeit: Symbol (aus dem Buch des Wissens), daneben "Rang x/10"; Name und Wirkung beim Darüberfahren
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 22)
		flow.add_theme_constant_override("v_separation", 10)
		inv_skills.add_child(flow)
		for sid in Game.SKILLS:
			var cell := HBoxContainer.new()
			cell.add_theme_constant_override("separation", 8)
			cell.tooltip_text = "%s – %s" % [Game.SKILLS[sid].name, Game.SKILLS[sid].info]
			cell.mouse_filter = Control.MOUSE_FILTER_STOP
			flow.add_child(cell)
			var slot: String = BOOK_TALENTS.get(sid, BOOK_MAGIC.get(sid, ""))
			var ic := TextureRect.new()
			ic.custom_minimum_size = Vector2(44, 44)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if slot != "":
				var at := AtlasTexture.new()
				at.atlas = BOOK_TEX
				at.region = Rect2(BOOK_SLOTS[0][slot] - Vector2(34, 34), Vector2(68, 68))
				ic.texture = at
			cell.add_child(ic)
			var rk: int = Game.talents.get(sid, 0)
			var l2 := _label("Rank %d/%d" % [rk, Game.TALENT_MAX], 16, cell)
			l2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			l2.add_theme_color_override("font_color", Color(1, 0.88, 0.55) if rk > 0 else Color(0.8, 0.75, 0.68))
		return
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
		bar.tooltip_text = "Progress to the next level"
		bar.draw.connect(func():
			bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Color(0.1, 0.08, 0.06))
			bar.draw_rect(Rect2(Vector2.ZERO, Vector2(bar.size.x * (lv - 1) / float(Game.SKILL_MAX - 1), bar.size.y * 0.35)), Color(0.95, 0.75, 0.3, 0.8))
			bar.draw_rect(Rect2(0, bar.size.y * 0.45, bar.size.x * frac, bar.size.y * 0.55), Color(0.45, 0.8, 0.45))
			bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Color(0.5, 0.4, 0.25), false, 1.0))
		row.add_child(bar)
		var il := _label(Game.SKILLS[sid].info, 13, row)
		il.modulate.a = 0.7


var bench_mode := false   # true: Werkbank-Menü (E an der Werkbank)
var oven_mode := false    # true: Ofen-Menü (E am Ofen)
var forge_mode := false   # true: Schmiede-Menü (E an der Schmiede)
var anvil_mode := false   # true: Amboss-Menü (E am Amboss)
var station_mode := ""    # Produktionsgebäude (Sägewerk, Steinmetz): nur seine Rezepte
var build_title: Label
var build_hint: Label


const USE := preload("res://scripts/uses.gd").USE
var build_info: VBoxContainer
var build_pick := ""   # zuletzt angesehener Bauplan


func _make_build_menu() -> void:
	build_panel = _panel(1010, 520)
	var v := VBoxContainer.new()
	build_panel.add_child(v)
	var title := _label("Build menu", 26, v)
	build_title = title
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cats_box = HBoxContainer.new()   # Reiter mit Bild
	cats_box.alignment = BoxContainer.ALIGNMENT_CENTER
	cats_box.add_theme_constant_override("separation", 0)
	v.add_child(cats_box)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	build_list = VBoxContainer.new()
	build_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var list_scroll := ScrollContainer.new()
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.add_child(build_list)
	h.add_child(list_scroll)
	build_info = VBoxContainer.new()   # rechts: worum es geht, was es kostet
	build_info.custom_minimum_size.x = 300
	build_info.add_theme_constant_override("separation", 6)
	h.add_child(build_info)
	build_hint = _label("", 14, v)
	build_hint.modulate.a = 0.6


# ------------------------------------------------------------ Menüs
func toggle_inventory() -> void:
	var show := not inv_panel.visible
	close_menus()
	if show:
		inv_panel.show()
		move_child(inv_panel, -1)   # vor Effektleiste und Regal
		_refresh_inventory()
		Game.set_ui_open(true)
		_fit_inv_panel.call_deferred()


## Zu hohes Fenster (kleiner Bildschirm): verkleinern, damit unten nichts abgeschnitten ist (Mülleimer, Sortieren).
func _fit_panel(p: Control) -> void:
	var vh := get_viewport().get_visible_rect().size.y
	var s := minf(1.0, (vh - 16.0) / maxf(1.0, p.size.y))
	p.pivot_offset = Vector2(p.size.x / 2.0, 0.0)
	p.scale = Vector2(s, s)
	p.position.y = 8.0 if s < 1.0 else (vh - p.size.y) / 2.0


func toggle_build_menu() -> void:
	var show := not build_panel.visible or bench_mode or oven_mode or forge_mode or anvil_mode or station_mode != ""
	close_menus()
	if show:
		_open_build(false)


## Ofen (E): Baumenü gleich bei der Nahrung.
func open_oven() -> void:
	close_menus()
	build_cat = "Food"
	_open_build(false, "oven")
	build_title.text = "Oven – Cooking"


## Schmiede (E): alles aus Eisen.
func open_forge() -> void:
	close_menus()
	_open_build(false, "forge")
	build_title.text = "Forge"


## Amboss (E): Eisenwaffen, Rüstungen, Eimer.
func open_anvil() -> void:
	close_menus()
	_open_build(false, "anvil")
	build_title.text = "Anvil"


## Produktionsgebäude (E): Sägewerk, Steinmetz – nur ihre Rezepte.
func open_station(sid: String) -> void:
	close_menus()
	_open_build(false, sid)
	build_title.text = Game.BLUEPRINTS[sid].name


## Werkbank (E): zeigt nur, was man an der Werkbank herstellen kann.
func open_workbench() -> void:
	close_menus()
	_open_build(true)


func _open_build(bench: bool, station := "") -> void:
	bench_mode = bench
	oven_mode = station == "oven"
	forge_mode = station == "forge"
	anvil_mode = station == "anvil"
	station_mode = station if station not in ["", "oven", "forge", "anvil"] else ""
	build_title.text = "Workbench" if bench else "Build menu"
	build_hint.text = ""
	build_panel.show()
	_refresh_build()
	_over_hotbar(build_panel, 1010, 400 if station != "" else 560)   # Ofen, Schmiede: nur ein paar Rezepte
	Game.set_ui_open(true)


## Gehört der Bauplan in das gerade offene Menü? Man sieht nur, was man dort auch herstellen kann:
## Baumenü: Bauwerke und Gegenstände, die überall gehen. Werkbank: ihre Rezepte und alles, was überall geht.
## Ofen: Kochrezepte. Schmiede: alles aus Eisen.
func _in_menu(bp: Dictionary, id := "") -> bool:
	if bp.get("hidden", false):
		return false
	if station_mode != "":
		return bp.get("station", "") == station_mode
	if bp.has("station"):
		return false
	var anywhere: bool = bp.has("item") and not (bp.get("bench", false) or bp.get("oven", false) or bp.get("forge", false) or bp.get("anvil", false))
	if forge_mode:
		return bp.has("item") and bp.get("forge", false)
	if anvil_mode:
		return bp.has("item") and (bp.get("anvil", false) or (bp.get("bench", false) and bp.cost.has("iron")))
	if oven_mode:
		return bp.get("oven", false)
	if bench_mode:
		return bp.get("bench", false) or anywhere
	return not (bp.get("bench", false) or bp.get("oven", false) or bp.get("forge", false) or bp.get("anvil", false)) and bp.cat != "Food"


## Ist irgendein Fenster offen, das close_menus schließt?
func any_menu() -> bool:
	return [inv_panel, build_panel, shop_panel, bld_panel, trade_panel, store_panel, workers_panel, map_panel, research_panel, book_panel, tree_panel, rtree_panel, altar_panel, pact_panel, village_panel, diplo_panel].any(func(p): return p != null and is_instance_valid(p) and p.visible)


func close_menus() -> void:
	inv_panel.hide()
	build_panel.hide()
	if shop_panel:
		shop_panel.hide()
	if bld_panel:
		bld_panel.hide()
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
	if book_panel:
		book_panel.hide()
	if tree_panel:
		tree_panel.close()
	if rtree_panel:
		rtree_panel.close()
	if altar_panel:
		altar_panel.hide()
	if pact_panel:
		pact_panel.hide()
	if village_panel:
		village_panel.queue_free()
		village_panel = null
	if diplo_panel:
		diplo_panel.queue_free()
		diplo_panel = null
	Game.set_ui_open(false)


# ------------------------------------------------------------ Tastenübersicht (Inventar, drei Striche)
## Links die Aktion (Game.BINDS) oder ein fester Text
const KEY_HELP := [["move_forward", "Forward"], ["move_left", "Left"], ["move_back", "Backward"], ["move_right", "Right"], ["jump", "jump"], ["sprint", "sprint"], ["interact", "use, talk, open"],
	["attack", "hit, mine, build"], ["demolish", "rotate building / empty bucket"], ["1 – 9, mouse wheel", "choose hotbar slot"], ["Press mouse wheel", "zoom minimap (3 steps)"],
	["inventory", "Inventory"], ["build_menu", "Build menu (look at troops: follow/stay)"], ["workers_menu", "Workers"], ["squad", "troops: follow / hold, hold key: attack"], ["map", "Map"], ["skill_book", "Talent tree"], ["dash", "Dash (learn in the talent tree)"],
	["production", "Production"], ["drop", "look at a worker: why they are idle"], ["wheel", "choose arrow type / spell (hold)"], ["tear_down", "demolish (hold)"],
	["news", "Latest news"], ["letter", "Open letter"], ["book", "Torn book"], ["diplomacy", "Diplomacy"], ["chat", "Chat (multiplayer)"], ["Esc", "Menu / close"], ["F11", "Fullscreen"]]
var keys_panel: PanelContainer


func _toggle_keys() -> void:
	var show := keys_panel == null or not keys_panel.visible
	if keys_panel:   # neu aufbauen: die Belegung kann sich geändert haben
		keys_panel.queue_free()
		keys_panel = null
	if show:
		keys_panel = _panel(520, 560)
		var v := VBoxContainer.new()
		keys_panel.add_child(v)
		_label("Keys", 20, v)
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 18)
		v.add_child(g)
		for k in KEY_HELP:
			_label(Game.key_text(k[0]) if InputMap.has_action(k[0]) else k[0], 15, g).add_theme_color_override("font_color", Color(1, 0.85, 0.5))
			_label(k[1], 15, g)
		var close := Button.new()
		close.text = "Close"
		close.focus_mode = Control.FOCUS_NONE
		close.pressed.connect(func(): keys_panel.hide())
		v.add_child(close)
		inv_panel.visibility_changed.connect(keys_panel.hide)
		keys_panel.show()
		move_child(keys_panel, -1)


# ------------------------------------------------------------ Produktion (H): was die Arbeiter je Tag ins Lager brachten
var village_panel: PanelContainer


var diplo_panel: PanelContainer


func toggle_diplomacy() -> void:
	var show := diplo_panel == null
	close_menus()
	if not show:
		return
	if not get_parent().diplo.d.met:
		Game.notify("Nobody out there knows you yet")
		return
	diplo_panel = preload("res://scripts/diplomacy_panel.gd").new()
	diplo_panel.hud = self
	diplo_panel.w = get_parent()
	add_child(diplo_panel)
	_place(diplo_panel, Control.PRESET_CENTER, -620, -322, 620, 322)
	Game.set_ui_open(true)


func toggle_production() -> void:
	_toggle_village(1)


## Dorfübersicht (Leute, Waren, Dorf): dieselbe Taste schließt, eine andere wechselt den Reiter.
func _toggle_village(tab: int) -> void:
	var here: int = village_panel.tab if village_panel else -1
	if here >= 0 and here != tab:
		village_panel.show_tab(tab)
		return
	close_menus()
	if here == tab:
		return
	village_panel = Village.new()
	village_panel.hud = self
	village_panel.w = get_parent()
	village_panel.tab = tab
	add_child(village_panel)
	_place(village_panel, Control.PRESET_CENTER, -600, -322, 600, 322)
	Game.set_ui_open(true)


# ------------------------------------------------------------ Karte (M): Einsatzgebiete
const MAP_PX := 560.0
const JOB_COLORS := {"wood": Color(0.65, 0.42, 0.2), "stone": Color(0.75, 0.75, 0.8), "farm": Color(0.95, 0.85, 0.3), "hunt": Color(0.45, 0.6, 0.3), "ballista": Color(0.9, 0.3, 0.25), "fish": Color(0.4, 0.7, 0.95), "cook": Color(0.95, 0.55, 0.3), "pitch": Color(0.35, 0.3, 0.25),
	"saw": Color(0.85, 0.62, 0.35), "mason": Color(0.62, 0.66, 0.74), "fletch": Color(0.55, 0.85, 0.45), "warrior": Color(0.8, 0.35, 0.6), "coal": Color(0.3, 0.28, 0.26), "smelt": Color(0.9, 0.45, 0.2), "craft": Color(0.8, 0.7, 0.55), "healer": Color(0.5, 0.85, 0.55), "archer": Color(0.95, 0.6, 0.3), "bake": Color(0.92, 0.78, 0.5), "smoke": Color(0.6, 0.45, 0.38), "bees": Color(1.0, 0.8, 0.2)}
var map_panel: PanelContainer
var map_view: Control
var map_ground: Control          # Gelände, Nebel und Bäche: nur neu gemalt, wenn sich der Ausschnitt ändert
var map_ground_key := []
var map_tex: ImageTexture
var map_base: Image   # Gelände, Straßen, altes Wasser: ändert sich nie
var map_img: Image    # dazu Bäume und lebendiges Wasser, wie es gerade ist
var map_wet := {}     # Vector2i -> true nass, false trockenes altes Bett (nur Abweichungen von map_base)
var map_live_t := 0.0
var fog_tex: ImageTexture
var map_workers: GridContainer
var map_info: Label
var map_sel: Node = null
var map_radius := 18.0
var map_mouse := Vector2(-1, -1)
var map_tick := 0.0
var map_zoom := 1.0              # 1 = ganze Welt; Mausrad zoomt zur Maus hin
var map_drag := Vector2(-1, -1)   # hier wurde die linke Taste gedrückt
var map_dragged := false
var map_center := Vector2.ZERO   # Weltpunkt in der Kartenmitte


func toggle_map() -> void:
	var show := map_panel == null or not map_panel.visible
	close_menus()
	if not show:
		return
	var world := get_parent()
	if map_panel == null:
		map_panel = _panel(MAP_PX + 350, MAP_PX + 70)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		map_panel.add_child(h)
		map_view = Control.new()
		map_view.custom_minimum_size = Vector2(MAP_PX, MAP_PX)
		map_view.mouse_filter = Control.MOUSE_FILTER_STOP
		map_view.clip_contents = true   # gezoomt: nichts über den Kartenrand hinaus malen
		map_view.draw.connect(_draw_map)
		map_ground = Control.new()
		map_ground.set_anchors_preset(Control.PRESET_FULL_RECT)
		map_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
		map_ground.show_behind_parent = true
		map_ground.draw.connect(_draw_map_ground)
		map_view.add_child(map_ground)
		map_view.gui_input.connect(_map_input)
		map_view.mouse_exited.connect(func():
			map_mouse = Vector2(-1, -1)
			map_view.queue_redraw())
		h.add_child(map_view)
		var side := VBoxContainer.new()
		side.custom_minimum_size.x = 312
		side.add_theme_constant_override("separation", 6)
		h.add_child(side)
		var title := _label("Map – work areas", 22, side)
		title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
		_label("Choose worker:", 14, side).modulate.a = 0.7
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size.y = 400
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		side.add_child(scroll)
		map_workers = GridContainer.new()
		map_workers.columns = 3
		map_workers.add_theme_constant_override("h_separation", -8)
		map_workers.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(map_workers)
		map_info = _label("", 14, side)
		map_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		map_info.custom_minimum_size.x = 280
	_map_refresh(world)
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


const MAP_WATER := Color(0.3, 0.5, 0.8)
const MAP_DRY := Color(0.5, 0.42, 0.3)


## Karte auf den Stand der Welt bringen: gefällte und neue Bäume, umgeleitete Flüsse. Malt nur geänderte Felder neu.
func _map_refresh(world: Node) -> void:
	var redo := {}
	if map_tex == null:
		map_base = _map_image(world)
		map_img = map_base.duplicate()
		world.map_trees.clear()
		for t in world.tree_cells:
			world.map_trees[t] = true
		world.map_dirty.assign(world.map_trees.keys())
		map_wood.clear()
		map_wood.resize(world.SIZE * world.SIZE)
		map_drawn.clear()
	if map_wood_w.is_empty():   # Gewichte um einen Baum: in der Mitte am dichtesten
		for dz in range(-MAP_WOOD_R, MAP_WOOD_R + 1):
			for dx in range(-MAP_WOOD_R, MAP_WOOD_R + 1):
				var w := int(40.0 * (1.0 - Vector2(dx, dz).length_squared() / pow(MAP_WOOD_R + 0.5, 2)))
				if w > 0:
					map_wood_w[Vector2i(dx, dz)] = w
	var n: int = world.SIZE
	for t: Vector2i in world.map_dirty:
		var there: bool = world.map_trees.has(t)
		if there == map_drawn.has(t):
			continue
		if there:
			map_drawn[t] = true
		else:
			map_drawn.erase(t)
		for d: Vector2i in map_wood_w:
			var c := t + d + Vector2i(world.HALF, world.HALF)
			if c.x >= 0 and c.y >= 0 and c.x < n and c.y < n:
				map_wood[c.x + c.y * n] += map_wood_w[d] if there else -map_wood_w[d]
				redo[t + d] = true
	world.map_dirty.clear()
	var wet: Dictionary = world.live_water.map_cells()
	if not wet.is_empty() or not map_wet.is_empty():
		for c in wet:
			if map_wet.get(c) != wet[c]:
				redo[c] = true
		for c in map_wet:
			if not wet.has(c):
				redo[c] = true
		map_wet = wet
	if redo.is_empty() and map_tex != null:
		return
	var half: int = world.HALF
	for c: Vector2i in redo:
		var x := c.x + half
		var z := c.y + half
		if x < 0 or z < 0 or x >= map_img.get_width() or z >= map_img.get_height():
			continue
		var col := map_base.get_pixel(x, z)
		if map_wet.has(c):
			col = MAP_WATER if map_wet[c] else MAP_DRY
		elif not world.stream_cells.has(c):
			col = _map_tree_col(world, c, map_wood[x + z * n], col)
		map_img.set_pixel(x, z, col)
	if map_tex == null:
		map_tex = ImageTexture.create_from_image(map_img)
	else:
		map_tex.update(map_img)
	map_ground_key = []   # große Karte neu malen, falls sie offen ist


const MAP_WOOD_R := 7      # so weit (Felder) wirkt ein Baum auf die Walddichte
const MAP_WOOD_MIN := 62   # ab dieser Dichte ist es Wald: ein Baum allein bringt höchstens 40
var map_wood := PackedInt32Array()   # Walddichte je Feld
var map_wood_w := {}
var map_drawn := {}                  # Bäume, die schon in map_wood stecken


## Farbe eines Feldes mit Bäumen: einzelne Kronen, dichte Gruppen als geschlossenes Kronendach mit dunklem Rand.
func _map_tree_col(world: Node, c: Vector2i, dens: int, col: Color) -> Color:
	var wood := dens + int(14.0 * world._hash01(floori(c.x / 2.0), 5, floori(c.y / 2.0))) - 7 - MAP_WOOD_MIN   # Rand etwas ausgefranst
	var green := col.lerp(Color(0.13, 0.3, 0.12), 0.8)   # Schnee und Sand scheinen leicht durch
	for d in MAP_CROWN:
		if world.map_trees.has(c - d):   # Krone: oben links im Licht, unten rechts im Schatten
			return green.lightened(0.1 - 0.05 * (d.x + d.y)) if d.x + d.y < 2 else green.darkened(0.28)
	if wood < 0:
		return col
	if wood < 9:
		return green.darkened(0.22)
	var g := Vector2i(floori(c.x / 4.0), floori(c.y / 4.0))   # dazwischen gedachte Kronen: ein Dach ohne Lücken
	var o := c - g * 4 - Vector2i(int(world._hash01(g.x, 1, g.y) * 4.0), int(world._hash01(g.x, 2, g.y) * 4.0))
	return green.lightened(0.05) if o.x + o.y < 0 else green.darkened(clampf(0.04 * (o.x + o.y), 0.0, 0.2))


const MAP_CROWN: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1),
	Vector2i(1, -1), Vector2i(-1, -1), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]


## Geländebild ohne Bäume (die malt _map_refresh): Höhe als Helligkeit, Seen blau, Höhlengänge grau.
func _map_image(world: Node) -> Image:
	var n: int = world.SIZE
	var half: int = world.HALF
	var rows := []
	rows.resize(n)
	world.biome(0, 0)
	world.bloom_at(0, 0)
	var surf: PackedInt32Array = world.map_surface()
	world._parallel(n, func(i): rows[i] = world.map_row(i, surf, world.bloom_noise.duplicate()))
	var data := PackedByteArray()
	for r in rows:
		data.append_array(r)
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RGB8, data)
	for l in world.lakes:
		var r := ceili(l.r * world.LAKE_WOB)
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var ld: float = world.lake_d(l, int(l.center.x) + dx + 0.5, int(l.center.y) + dz + 0.5)   # buchtiges Ufer wie im Gelände
				if ld < l.r:
					var px: int = int(l.center.x) + dx + half
					var pz: int = int(l.center.y) + dz + half
					if px >= 0 and pz >= 0 and px < n and pz < n:
						var wc := Color(0.72, 0.85, 0.95) if l.get("frozen", false) else Color(0.25, 0.45, 0.75)   # gefroren: Eis
						wc = wc.darkened(clampf((1.0 - ld / l.r) * 0.35, 0.0, 0.35))   # in der Mitte tiefer
						if ld > l.r - 1.2:
							wc = wc.lightened(0.35)   # heller Uferrand
						img.set_pixel(px, pz, wc)
	for q in world.quarries:   # Steinbruch: helle Terrassen, die zur Grube hin dunkler werden; Wände im Licht von Nordwest
		for dz in range(-19, 19):
			for dx in range(-19, 19):
				var px: int = q.center.x + dx + half
				var pz: int = q.center.y + dz + half
				if px < 0 or pz < 0 or px >= n or pz >= n:
					continue
				var o := Vector2(dx + 0.5, dz + 0.5)
				var d := o.length() + sin(o.angle() * 5.0 + q.center.x) * 0.7   # etwas unregelmäßig
				var qe: float = world.quarry_edge(q.center.x + dx, q.center.y + dz)
				if qe > 2.0:
					continue
				var cq := Color(0.8, 0.74, 0.62)
				if qe > 0.0:   # festgetretener Rand, geht ins Gras über
					cq = img.get_pixel(px, pz).lerp(Color(0.62, 0.53, 0.38), 0.6 / qe)
				else:
					var ring := 0 if d > 12.5 else (1 if d > 9.0 else (2 if d > 5.5 else 3))
					cq = cq.darkened([0.0, 0.14, 0.3, 0.46][ring])
					for wall: float in [12.5, 9.0, 5.5]:   # Stufenkanten: Nordwestwand im Schatten, Südostwand im Licht
						if absf(d - wall) < 0.6:
							var l := o.normalized().dot(Vector2(0.7, 0.7))
							cq = cq.lightened(l * 0.3) if l > 0.0 else cq.darkened(-l * 0.4)
					if ((px * 73856093) ^ (pz * 19349663)) & 15 == 0:
						cq = cq.lightened(0.18)   # helle Brocken
				img.set_pixel(px, pz, cq)
	for sc in world.stream_cells:   # Bäche: schmale blaue Linie
		var px: int = sc.x + half
		var pz: int = sc.y + half
		if px >= 0 and pz >= 0 and px < n and pz < n:
			img.set_pixel(px, pz, Color(0.3, 0.5, 0.8))
	for ps in world.pitch_spots:   # karger Boden um Pechquellen
		for dz in range(-16, 17):
			for dx in range(-16, 17):
				var wx: int = ps.center.x + dx
				var wz: int = ps.center.y + dz
				var lv: int = world.pitch_soil(wx, wz)
				if lv > 0 and wx + half >= 0 and wz + half >= 0 and wx + half < n and wz + half < n:
					var base := img.get_pixel(wx + half, wz + half)
					img.set_pixel(wx + half, wz + half, base.lerp([base, Color(0.5, 0.47, 0.25), Color(0.38, 0.33, 0.28), Color(0.1, 0.08, 0.07)][lv], 0.75))
	for pl in world.road_lines():   # Karawanenstraßen: ockerfarbene Linie
			for k in pl.size() - 1:
				var steps := ceili(pl[k].distance_to(pl[k + 1]))
				for s in steps + 1:
					var q: Vector2 = pl[k].lerp(pl[k + 1], float(s) / maxf(steps, 1))
					var px := floori(q.x) + half
					var pz := floori(q.y) + half
					if px >= 0 and pz >= 0 and px < n and pz < n:
						img.set_pixel(px, pz, Color(0.78, 0.6, 0.3))
	return img


func _map_k() -> float:   # Kartenpixel je Weltmeter
	return MAP_PX / get_parent().SIZE * map_zoom


func _world_to_map(p: Vector2) -> Vector2:
	return (p - map_center) * _map_k() + Vector2(MAP_PX, MAP_PX) * 0.5


func _map_to_world(m: Vector2) -> Vector2:
	return (m - Vector2(MAP_PX, MAP_PX) * 0.5) / _map_k() + map_center


## Zoomen, der Weltpunkt unter der Maus bleibt stehen; die Ansicht bleibt in der Welt.
func _map_zoom_at(mp: Vector2, z: float) -> void:
	var anchor := _map_to_world(mp)
	map_zoom = clampf(z, 1.0, 8.0)
	map_center = anchor - (mp - Vector2(MAP_PX, MAP_PX) * 0.5) / _map_k()
	var lim: float = get_parent().HALF * (1.0 - 1.0 / map_zoom)
	map_center = map_center.clamp(Vector2(-lim, -lim), Vector2(lim, lim))


## Werkstatt (Produktionsgebäude) unter dem Mauszeiger, sonst null.
func _map_site_at(mp: Vector2) -> Node3D:
	var best: Node3D = null
	var bd := _map_site_px() * 0.6
	for s in _map_sites():   # die nächste, Symbole können sich überlappen
		var d := (_world_to_map(Vector2(s.global_position.x, s.global_position.z)) + Vector2(0, -_map_site_px() * 0.35 if _map_assigning() else 0.0)).distance_to(mp)   # angehobenes Symbol
		if d < bd:
			best = s
			bd = d
	return best


func _map_site_px() -> float:   # dezent; größer, wenn ein Handwerker gewählt ist (dann wird zugewiesen)
	return clampf((14.0 if not _map_assigning() else 22.0) + 4.0 * map_zoom, 14.0, 44.0)


func _map_assigning() -> bool:
	return map_sel != null and is_instance_valid(map_sel) and (map_sel.job in ["craft", "ballista"] or map_sel.job in WorkerScript.PROD)


## Anklickbare Plätze auf der Karte: Werkstätten; ist ein Schütze gewählt, auch Türme und Geschütze.
func _map_sites() -> Array:
	var out: Array = get_tree().get_nodes_in_group("prod_sites")
	if map_sel != null and is_instance_valid(map_sel) and map_sel.job == "ballista":
		out += get_tree().get_nodes_in_group("ballistas").filter(func(b): return "cells" in b and not b.cells.is_empty())
	return out


func _map_worker_buttons() -> void:
	for c in map_workers.get_children():
		c.queue_free()
	var workers: Array = get_parent().crew()
	if workers.is_empty():
		_label("No workers yet.", 15, map_workers)
		map_sel = null
	elif map_sel == null or not is_instance_valid(map_sel) or map_sel not in workers:
		map_sel = workers[0]
	for w in workers:
		var worker = w
		var b := _person(w, w.worker_name, func():
			map_sel = worker
			_map_worker_buttons(), w == map_sel)
		b.tooltip_text = tr(w.JOB_NAMES[w.job])
		map_workers.add_child(b)
	_map_update_info()
	map_view.queue_redraw()


func _map_update_info() -> void:
	if map_sel == null or not is_instance_valid(map_sel):
		map_info.text = "Buy workers from the worker trader on the market square."
		return
	var a: Dictionary = map_sel.area
	var where := "free around the camp"
	if a.has("circle"):
		where = "circle (%d m)" % int(a.r)
	elif a.has("mine"):
		where = get_parent().mines[a.mine].name
	elif a.has("quarry"):
		where = _quarry_name(a.quarry)
	elif a.has("lake"):
		where = get_parent().lakes[a.lake].name
	elif map_sel.job in WorkerScript.PROD and map_sel._prod_site():
		where = Game.BLUEPRINTS[map_sel._prod_site().id].name
	elif map_sel.job == "farm":
		where = "fields at the farmhouse"
	elif map_sel.job == "craft":
		where = "no workshop – click a workshop symbol"
	map_info.text = "%s (%s)\nArea: %s\n%s" % [map_sel.worker_name, map_sel.JOB_NAMES[map_sel.job], where, map_sel.activity()]


# Kartensymbole: wie gemalt – Schatten am Boden, Licht von links oben, keine dicken Umrisse
## Burg: Mauer mit Zinnen und zwei Ecktürmen, dunkles Tor; Königsburg größer, mit Bergfried, Spitzdächern und goldener Fahne.
func _sym_castle(v, p: Vector2, royal: bool) -> void:
	var k := 1.45 if royal else 1.0
	var stone := Color(0.74, 0.72, 0.68)
	var dark := stone.darkened(0.3)
	_shadow(v, p + Vector2(1, 8) * k, 14 * k, 3 * k)
	var wall := Rect2(p + Vector2(-9, -2) * k, Vector2(18, 10) * k)
	v.draw_rect(wall, stone)
	v.draw_rect(Rect2(wall.position + Vector2(wall.size.x * 0.62, 0), Vector2(wall.size.x * 0.38, wall.size.y)), Color(dark, 0.5))   # Schattenseite
	for i in 4:   # Zinnen
		v.draw_rect(Rect2(p + Vector2(-8 + i * 4.6, -4) * k, Vector2(2.2, 2) * k), stone)
	for tx in [-12.0, 8.0]:   # Ecktürme
		var t := Rect2(p + Vector2(tx, -8) * k, Vector2(4, 16) * k)
		v.draw_rect(t, stone if tx < 0 else dark)
		if royal:   # Spitzdach
			v.draw_colored_polygon(PackedVector2Array([t.position + Vector2(-1, 0) * k, t.position + Vector2(2, -5) * k, t.position + Vector2(5, 0) * k]), Color(0.55, 0.18, 0.15))
		else:
			for j in 2:
				v.draw_rect(Rect2(t.position + Vector2(j * 2.4, -1.6) * k, Vector2(1.6, 1.6) * k), stone if tx < 0 else dark)
	if royal:   # Bergfried in der Mitte mit goldener Fahne
		var kp := Rect2(p + Vector2(-3, -12) * k, Vector2(6, 10) * k)
		v.draw_rect(kp, stone.lightened(0.08))
		v.draw_rect(Rect2(kp.position + Vector2(3.5, 0) * k, Vector2(2.5, 10) * k), Color(dark, 0.6))
		v.draw_colored_polygon(PackedVector2Array([kp.position + Vector2(-1, 0) * k, kp.position + Vector2(3, -6) * k, kp.position + Vector2(7, 0) * k]), Color(0.6, 0.2, 0.16))
		v.draw_line(kp.position + Vector2(3, -6) * k, kp.position + Vector2(3, -10) * k, Color(0.25, 0.18, 0.1), 1.0)
		v.draw_colored_polygon(PackedVector2Array([kp.position + Vector2(3, -10) * k, kp.position + Vector2(8, -9) * k, kp.position + Vector2(3, -8) * k]), Color(1.0, 0.82, 0.2))
		v.draw_circle(kp.position + Vector2(3, 4) * k, 1.0 * k, Color(0.15, 0.1, 0.08))   # Fenster
	var gate := PackedVector2Array()   # Tor mit Rundbogen
	for i in 7:
		var a := PI + i * PI / 6.0
		gate.append(p + Vector2(cos(a) * 2.5, 4 + sin(a) * 2.5) * k)
	gate.append(p + Vector2(2.5, 8) * k)
	gate.append(p + Vector2(-2.5, 8) * k)
	v.draw_colored_polygon(gate, Color(0.12, 0.08, 0.06))


## Planwagen der Karawane: Plane hell gewölbt, Holzkasten, zwei Räder.
func _sym_wagon(v: Control, p: Vector2) -> void:
	_shadow(v, p + Vector2(0, 5), 8, 2)
	v.draw_rect(Rect2(p + Vector2(-6, 0), Vector2(12, 3.5)), Color(0.55, 0.36, 0.17))
	var cover := PackedVector2Array()
	for i in 9:
		var a := PI + i * PI / 8.0
		cover.append(p + Vector2(cos(a) * 5.5, sin(a) * 5.0))
	v.draw_colored_polygon(cover, Color(0.95, 0.9, 0.75))
	v.draw_arc(p, 5.5, PI * 1.5, TAU, 6, Color(0.7, 0.62, 0.48), 1.0)
	for wx in [-3.5, 3.5]:
		v.draw_circle(p + Vector2(wx, 4.5), 2.0, Color(0.3, 0.2, 0.1))
		v.draw_circle(p + Vector2(wx, 4.5), 0.7, Color(0.7, 0.55, 0.35))


func _shadow(v, p: Vector2, w: float, h: float) -> void:
	var pts := PackedVector2Array()
	for i in 14:
		var a := i * TAU / 14.0
		pts.append(p + Vector2(cos(a) * w, sin(a) * h))
	v.draw_colored_polygon(pts, Color(0, 0, 0, 0.28))


func _sym_camp(v: Control, p: Vector2) -> void:
	_shadow(v, p + Vector2(1, 7), 12, 3)
	var top := p + Vector2(0, -9)
	v.draw_colored_polygon(PackedVector2Array([p + Vector2(-10, 6), top, p + Vector2(0, 6)]), Color(0.9, 0.8, 0.6))     # Lichtseite
	v.draw_colored_polygon(PackedVector2Array([p + Vector2(0, 6), top, p + Vector2(10, 6)]), Color(0.68, 0.57, 0.4))   # Schattenseite
	v.draw_colored_polygon(PackedVector2Array([p + Vector2(-3, 6), p + Vector2(0, -1), p + Vector2(3, 6)]), Color(0.22, 0.14, 0.07))   # Eingang
	v.draw_line(top, top + Vector2(0, -3), Color(0.35, 0.22, 0.1), 1.0)   # Zeltstange
	v.draw_circle(p + Vector2(12, 5), 4.5, Color(1, 0.5, 0.1, 0.25))   # Feuer mit Schein
	v.draw_colored_polygon(PackedVector2Array([p + Vector2(10, 6), p + Vector2(12, 0), p + Vector2(14, 6)]), Color(1, 0.5, 0.1))
	v.draw_colored_polygon(PackedVector2Array([p + Vector2(11, 6), p + Vector2(12, 2.5), p + Vector2(13, 6)]), Color(1, 0.88, 0.4))


func _sym_storage(v: Control, p: Vector2) -> void:
	_shadow(v, p + Vector2(1, 5), 7, 2)
	v.draw_colored_polygon(PackedVector2Array([p + Vector2(-5, -3), p + Vector2(-1, -6), p + Vector2(6, -6), p + Vector2(2, -3)]), Color(0.78, 0.58, 0.32))   # Deckel
	v.draw_rect(Rect2(p + Vector2(-5, -3), Vector2(7, 8)), Color(0.62, 0.42, 0.2))   # Vorderseite
	v.draw_colored_polygon(PackedVector2Array([p + Vector2(2, -3), p + Vector2(6, -6), p + Vector2(6, 2), p + Vector2(2, 5)]), Color(0.45, 0.3, 0.14))   # Seite
	for y in [-0.5, 2.0]:
		v.draw_line(p + Vector2(-5, y), p + Vector2(2, y), Color(0.38, 0.24, 0.1, 0.7), 0.8)   # Bretterfugen


func _sym_ruin(v, p: Vector2) -> void:
	_shadow(v, p + Vector2(1, 8), 11, 2.5)
	var stone := Color(0.76, 0.75, 0.7)
	v.draw_rect(Rect2(p + Vector2(-10, 6), Vector2(20, 3)), stone.darkened(0.35))   # Sockel
	for col in [[-8, 12], [-2, 7], [4, 10]]:
		var r := Rect2(p + Vector2(col[0], 6 - col[1]), Vector2(4, col[1]))
		v.draw_rect(r, stone)
		v.draw_rect(Rect2(r.position + Vector2(2.6, 0), Vector2(1.4, r.size.y)), stone.darkened(0.3))   # Schattenkante
		v.draw_rect(Rect2(r.position, Vector2(4, 1.2)), stone.lightened(0.25))   # Licht oben
	v.draw_rect(Rect2(p + Vector2(7, 4), Vector2(3, 2)), stone.darkened(0.15))   # Bruchstück


var _places: Array = []      # entdeckte Orte (kurz gemerkt, die Minimap malt 20x je Sekunde)
var _places_ms := -10000
const GrayPen := preload("res://scripts/gray_pen.gd")


## Alle entdeckten Orte für große Karte und Minimap: {kind, at, name, col, done, dir}.
func _map_places() -> Array:
	if Time.get_ticks_msec() - _places_ms < 500:
		return _places
	_places_ms = Time.get_ticks_msec()
	_places = []
	var world := get_parent()
	var seen := func(c: Vector2i) -> bool:   # auch wer nur den Rand gesehen hat, kennt den Ort
		for o in [Vector2i.ZERO, Vector2i(5, 0), Vector2i(-5, 0), Vector2i(0, 5), Vector2i(0, -5)]:
			if world.is_explored(c.x + o.x, c.y + o.y):
				return true
		return false
	var add := func(kind: String, at: Vector2, title: String, col: Color, done := false) -> void:
		_places.append({"kind": kind, "at": at, "name": title, "col": col, "done": done})
	var scout: bool = Game.has_research("scouting")
	for q in world.quarries:
		if seen.call(q.center):
			add.call("quarry", Vector2(q.center), "Quarry", Color(0.95, 0.95, 1.0))
	for rt in world.caravan_routes:
		if world.is_explored(floori(rt.rest.x), floori(rt.rest.y)):
			add.call("rest", rt.rest, "Rest Stop", Color(1.0, 0.88, 0.6))
	for ps in world.pitch_spots:
		if ps.found or seen.call(ps.center):
			add.call("pitch", Vector2(ps.center), "Pitch Spring", Color(1, 0.8, 0.55))
	for bc in world.bigcave.sites:
		if seen.call(Vector2i(floori(bc.at.x), floori(bc.at.z))):
			add.call("mine", Vector2(bc.at.x, bc.at.z), "Deep Cave", Color(0.6, 0.85, 1.0), bc.dead)
	for lm in world.landmarks:
		if seen.call(lm.center):
			add.call(lm.kind if lm.kind != "rival" else "rival%d" % world.rivals.number(lm.center), Vector2(lm.center), {"circle": "Stone Circle", "pyramid": "Pyramid", "tomb": "Desert Tomb", "rival": world.rivals.title(lm.center)}.get(lm.kind, "Old Well"), Color(0.95, 0.9, 0.75) if lm.kind != "rival" else world.rivals.color(lm.center).lightened(0.55), world.place_done(lm))
	for r in world.ruins:
		if seen.call(r.center):
			add.call("ruin", Vector2(r.center), "Ruin", Color(0.95, 0.9, 0.8), world.place_done(r))
	for i in world.caves.size():
		var c: Dictionary = world.caves[i]
		if seen.call(c.center) or c.get("found", false) and (scout or world.is_explored(c.center.x, c.center.y)):
			var royal: bool = c.get("style", "") in ["royal", "citadel"]
			add.call("royal" if royal else "castle", Vector2(c.center), world.castle_style(c).name, Color(1.0, 0.85, 0.3) if royal else Color(1.0, 0.75, 0.7),
				world.castles_won.any(func(cw): return cw.i == i))
	for c in world.camps:
		if seen.call(c.center) or c.get("found", false) and scout:
			add.call("camp", Vector2(c.center), "Enemy Camp", Color(1.0, 0.75, 0.6), world.place_done(c))
	for dg in world.dungeons:
		var de: Vector2i = dg.origin - dg.fwd * 10   # Eingang
		if seen.call(de):
			add.call(dg.kind, Vector2(de), dg.name, Color(0.88, 0.7, 1.0) if dg.kind == "temple" else Color(1.0, 0.8, 0.55), dg.get("cleared", false))
	return _places


## Zeichen eines Ortes; Erledigtes grau und blasser.
func _sym_place(to: Control, p: Vector2, o: Dictionary) -> void:
	var v = GrayPen.new(to) if o.done else to
	match o.kind:
		"ruin":
			_sym_ruin(v, p)
		"castle", "royal":
			_sym_castle(v, p, o.kind == "royal")
		"camp":   # dunkles Zelt mit roter Fahne
			_shadow(v, p + Vector2(1, 6), 10, 2.5)
			v.draw_colored_polygon(PackedVector2Array([p + Vector2(-8, 6), p + Vector2(0, -6), p + Vector2(0, 6)]), Color(0.42, 0.3, 0.2))
			v.draw_colored_polygon(PackedVector2Array([p + Vector2(0, 6), p + Vector2(0, -6), p + Vector2(8, 6)]), Color(0.28, 0.19, 0.12))
			v.draw_line(p + Vector2(0, -6), p + Vector2(0, -12), Color(0.2, 0.13, 0.07), 1.0)
			v.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -12), p + Vector2(6, -10.5), p + Vector2(0, -9)]), Color(0.85, 0.15, 0.1))
		"rival0", "rival1", "rival2", "rival3":   # Palisade mit Krone in der Farbe des Lagers
			var rc: Color = [Color(0.85, 0.12, 0.1), Color(0.2, 0.4, 0.95), Color(0.95, 0.6, 0.12), Color(0.8, 0.9, 1.0)][int(o.kind.right(1))]
			_shadow(v, p + Vector2(0, 5), 11, 4)
			for k in 5:
				v.draw_rect(Rect2(p + Vector2(-9 + k * 3.7, -1 - (k % 2)), Vector2(3.0, 7)), rc.darkened(0.12 * (k % 2)))
			v.draw_colored_polygon(PackedVector2Array([p + Vector2(-6, -3), p + Vector2(-7, -11), p + Vector2(-3, -7), p + Vector2(0, -12), p + Vector2(3, -7), p + Vector2(7, -11), p + Vector2(6, -3)]), Color(1.0, 0.8, 0.25))
		"temple":
			_sym_cave(v, p, Color(0.75, 0.35, 1.0), false)
		"dwarf":
			_sym_cave(v, p, Color(1.0, 0.6, 0.25), false)
		"quarry":   # ohne Zeichen (Wunsch), der Name erscheint beim Darüberfahren
			pass
		"pitch":   # glänzende Pechlache
			_shadow(v, p, 8, 4.5)
			_shadow(v, p, 6.5, 3.6)
			v.draw_arc(p + Vector2(-1.5, -1), 3.0, PI * 1.1, PI * 1.7, 6, Color(1, 0.6, 0.25, 0.7), 1.0)
			v.draw_circle(p + Vector2(2.5, 0.5), 0.9, Color(1, 0.7, 0.3, 0.8))
		"rest":   # Rastplatz: Feuerstelle aus Steinen
			_shadow(v, p + Vector2(0, 2), 7, 3)
			for i in 6:
				v.draw_circle(p + Vector2.from_angle(i * TAU / 6.0) * Vector2(4.5, 2.6), 1.3, Color(0.62, 0.6, 0.55))
			v.draw_circle(p, 1.8, Color(1, 0.55, 0.15))
		"circle":   # Steinkreis: aufrechte Steine im Oval
			_shadow(v, p + Vector2(0, 2), 10, 5)
			for i in 7:
				var q: Vector2 = p + Vector2.from_angle(i * TAU / 7.0 - PI / 2) * Vector2(8, 4.5)
				v.draw_rect(Rect2(q + Vector2(-1.3, -4), Vector2(2.6, 5)), Color(0.72, 0.71, 0.68))
				v.draw_rect(Rect2(q + Vector2(0.3, -4), Vector2(1.0, 5)), Color(0.48, 0.47, 0.45))
		"pyramid", "tomb":
			var h := 1.0 if o.kind == "pyramid" else 0.65
			_shadow(v, p + Vector2(1, 7), 12 * h, 2.5)
			v.draw_colored_polygon(PackedVector2Array([p + Vector2(-11, 7) * h, p + Vector2(-1, -9) * h, p + Vector2(2, 7) * h]), Color(0.93, 0.8, 0.52))
			v.draw_colored_polygon(PackedVector2Array([p + Vector2(2, 7) * h, p + Vector2(-1, -9) * h, p + Vector2(11, 7) * h]), Color(0.68, 0.54, 0.31))
			v.draw_rect(Rect2(p + Vector2(-4.5, 3) * h, Vector2(2.6, 4) * h), Color(0.2, 0.13, 0.07))
		_:   # alter Brunnen: Steinring mit Wasser und Dach
			_shadow(v, p + Vector2(1, 6), 7, 2.2)
			v.draw_rect(Rect2(p + Vector2(-5, 1), Vector2(10, 5)), Color(0.66, 0.64, 0.6))
			v.draw_rect(Rect2(p + Vector2(2, 1), Vector2(3, 5)), Color(0.46, 0.45, 0.42))
			v.draw_rect(Rect2(p + Vector2(-4, 0), Vector2(8, 1.6)), Color(0.25, 0.45, 0.68))
			for x in [-4.5, 4.0]:
				v.draw_line(p + Vector2(x, 1), p + Vector2(x, -6), Color(0.4, 0.27, 0.14), 1.0)
			v.draw_colored_polygon(PackedVector2Array([p + Vector2(-7, -5), p + Vector2(0, -10), p + Vector2(7, -5)]), Color(0.58, 0.28, 0.18))


## Steinbruch: abgetreppte Grube (Licht von Nordwest), Quader am Rand und eine Spitzhacke.
func _sym_quarry(v, p: Vector2, hover: bool) -> void:
	var s := 1.25 if hover else 1.0
	_shadow(v, p + Vector2(1, 3) * s, 14 * s, 8.5 * s)
	for k in 4:   # vom hellen Rand zum dunklen Grund, jede Stufe etwas tiefer gerückt
		var pts := PackedVector2Array()
		var f: float = [1.0, 0.76, 0.53, 0.3][k]
		for i in 16:
			var a := i * TAU / 16.0
			pts.append(p + (Vector2(cos(a) * 13.0, sin(a) * 8.0) * f * (1.0 + 0.07 * sin(i * 2.3)) + Vector2(0, k * 0.7)) * s)
		v.draw_colored_polygon(pts, [Color(0.86, 0.8, 0.68), Color(0.7, 0.64, 0.54), Color(0.53, 0.48, 0.41), Color(0.36, 0.33, 0.29)][k])
		v.draw_polyline(pts.slice(8, 16), Color(0.22, 0.18, 0.14, 0.55), 1.0)   # Wand im Schatten (oben)
		v.draw_polyline(pts.slice(0, 8), Color(1, 0.97, 0.88, 0.6), 1.0)        # Kante im Licht (unten)
	for b: Vector2 in [Vector2(-12, 3.5), Vector2(-8, 5.5)]:   # behauene Quader
		v.draw_rect(Rect2(p + b * s, Vector2(4.4, 3.4) * s), Color(0.8, 0.79, 0.75))
		v.draw_rect(Rect2(p + (b + Vector2(0, -1.2)) * s, Vector2(4.4, 1.2) * s), Color(0.95, 0.94, 0.9))
		v.draw_rect(Rect2(p + (b + Vector2(3.1, 0)) * s, Vector2(1.3, 3.4) * s), Color(0.55, 0.54, 0.51))
	v.draw_line(p + Vector2(2, 6) * s, p + Vector2(9, -6) * s, Color(0.45, 0.29, 0.14), 1.8 * s)   # Spitzhacke
	v.draw_polyline(PackedVector2Array([p + Vector2(3.5, -7) * s, p + Vector2(8.8, -6.6) * s, p + Vector2(12.5, -2) * s]), Color(0.28, 0.29, 0.32), 2.2 * s)


## Teich: Wasser, zur Mitte tiefer, Lichtglanz und Schilf am Rand.
func _sym_pond(v: Control, p: Vector2, hover: bool) -> void:
	var s := 1.25 if hover else 1.0
	for k in 3:   # Ufer hell -> Mitte tief
		var pts := PackedVector2Array()
		var f := 1.0 - k * 0.28
		for i in 14:
			var a := i * TAU / 14.0
			pts.append(p + Vector2(cos(a) * 11.0, sin(a) * 7.0 + (0.8 if i % 3 == 0 else 0.0)) * s * f)
		v.draw_colored_polygon(pts, [Color(0.55, 0.72, 0.85), Color(0.3, 0.52, 0.78), Color(0.2, 0.4, 0.66)][k])
	v.draw_arc(p + Vector2(-3, -2) * s, 4.0 * s, PI * 1.1, PI * 1.6, 6, Color(1, 1, 1, 0.6), 1.0)   # Glanz
	for rx in [7.5, 9.5, 11.0]:   # Schilf am Rand
		v.draw_line(p + Vector2(rx, 5) * s, p + Vector2(rx + 0.8, -4 + (rx - 7.5)) * s, Color(0.3, 0.55, 0.22), 1.0)
		v.draw_circle(p + Vector2(rx + 0.8, -4 + (rx - 7.5)) * s, 0.9 * s, Color(0.45, 0.3, 0.15))


## Teich unter dem Mauszeiger (nur erkundete), sonst -1.
func _map_lake_at(mp: Vector2) -> int:
	var lakes: Array = get_parent().lakes
	for i in lakes.size():
		var l: Dictionary = lakes[i]
		if get_parent().is_explored(floori(l.center.x), floori(l.center.y)) and _world_to_map(Vector2(l.center)).distance_to(mp) < maxf(10.0, l.r * get_parent().LAKE_WOB * _map_k()):
			return i
	return -1


## Felshügel mit dunklem Höhleneingang; accent färbt den Grat (hell = Steinquelle, lila = Kristallhöhle).
func _sym_cave(v, p: Vector2, accent: Color, hover: bool) -> void:
	var s := 1.25 if hover else 1.0
	_shadow(v, p + Vector2(1, 7) * s, 12 * s, 2.5 * s)
	var peak := p + Vector2(-2, -8) * s
	v.draw_colored_polygon(PackedVector2Array([p + Vector2(-11, 7) * s, p + Vector2(-7, -3) * s, peak, p + Vector2(0, 7) * s]), Color(0.6, 0.57, 0.52))   # Lichtseite
	v.draw_colored_polygon(PackedVector2Array([p + Vector2(0, 7) * s, peak, p + Vector2(4, -7) * s, p + Vector2(9, -1) * s, p + Vector2(11, 7) * s]), Color(0.4, 0.38, 0.35))   # Schattenseite
	v.draw_polyline(PackedVector2Array([p + Vector2(-7, -3) * s, peak, p + Vector2(4, -7) * s]), Color(accent, 0.8), 1.0)   # Grat
	var mouth := PackedVector2Array()
	for i in 9:
		var a := PI + i * PI / 8.0
		mouth.append(p + Vector2(cos(a) * 4.0, 7 + sin(a) * 5.5) * s)
	v.draw_colored_polygon(mouth, Color(0.06, 0.05, 0.07))


## Pfeil für Spieler/Mitspieler: zwei Hälften (Licht/Schatten) mit Mittelgrat, feiner dunkler Rand.
## Beschädigte eigene Bauwerke: kleine Risse, damit man sie zum Flicken findet.
func _draw_damage(v: Control, at: Callable, k: float) -> void:
	var r := clampf(k * 0.7, 2.5, 6.0)
	for s in get_tree().get_nodes_in_group("structures"):
		if s.hp <= 0 or s.hp > s.max_hp * 0.95 or s.has_meta("rival"):
			continue
		var p: Vector2 = at.call(Vector2(s.global_position.x, s.global_position.z))
		var crack := PackedVector2Array([p + Vector2(-0.3, -1.0) * r, p + Vector2(0.35, -0.3) * r, p + Vector2(-0.35, 0.2) * r, p + Vector2(0.3, 1.0) * r])
		v.draw_circle(p, r * 1.15, Color(0.12, 0.06, 0.03, 0.75))
		v.draw_polyline(crack, Color(1.0, 0.35, 0.15) if s.hp < s.max_hp * 0.5 else Color(1.0, 0.72, 0.3), maxf(1.2, r * 0.35))


## Was der Wachturm für heute Nacht gesehen hat: je Trupp ein Pfeil auf das Dorf mit Namen und Ziel; die Kerben sagen, als wievielter er kommt.
const PLAN_COL := [Color(0.95, 0.72, 0.32), Color(0.95, 0.5, 0.2), Color(0.92, 0.22, 0.14)]   # schwach, mittel, stark

func _draw_wave_plan(v: Control, world: Node, camp: Vector2) -> void:
	for i in world.raid.shown.size():
		var t: Dictionary = world.raid.shown[i]
		var dir := Vector2(cos(t.a), sin(t.a))
		var side := Vector2(-dir.y, dir.x)
		var col: Color = PLAN_COL[t.tier - 1]
		var far := clampf(95.0 * _map_k(), 90.0, MAP_PX * 0.34)
		var near := far * 0.42
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for j in 13:   # geschwungener Schweif, wird zum Dorf hin breiter
			var u := j / 12.0
			var c: Vector2 = camp + dir * lerpf(far, near, u) + side * sin(u * PI) * far * 0.09
			left.append(c + side * lerpf(1.5, 6.5, u))
			right.append(c - side * lerpf(1.5, 6.5, u))
		right.reverse()
		var body := left + right
		var tip: Vector2 = camp + dir * (near - 17.0)
		var head := PackedVector2Array([camp + dir * near + side * 14.0, tip, camp + dir * near - side * 14.0])
		for o in [Vector2(2, 2.5), Vector2.ZERO]:   # erst der Schatten
			var paint := Color(0, 0, 0, 0.4) if o != Vector2.ZERO else Color(col, 0.92)
			v.draw_colored_polygon(Transform2D(0.0, o) * body, paint)
			v.draw_colored_polygon(Transform2D(0.0, o) * head, paint)
		for n in i + 1:
			var c: Vector2 = camp + dir * (near + 9.0 + n * 6.0) + side * sin((1.0 - (9.0 + n * 6.0) / (far - near)) * PI) * far * 0.09
			v.draw_line(c + side * 4.5, c - side * 4.5, Color(0.14, 0.05, 0.02, 0.9), 2.0)
		var what: String = tr(world.raid.TEXT[t.want])
		var wide := maxf(UiStyle.body_font().get_string_size(tr(t.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x, UiStyle.body_font().get_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
		var at: Vector2 = camp + dir * (far + 10.0) + Vector2(dir.x * wide * 0.5, dir.y * 14.0)   # neben den Schweif, nicht darauf
		_plan_text(v, at, tr(t.name), 15, col.lightened(0.45))
		_plan_text(v, at + Vector2(0, 15), what, 12, Color(0.96, 0.9, 0.78))


func _plan_text(v: Control, at: Vector2, text: String, size: int, col: Color) -> void:
	var font := UiStyle.body_font()
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := Vector2(clampf(at.x - tw / 2.0, 6.0, MAP_PX - tw - 6.0), clampf(at.y, size + 4.0, MAP_PX - 22.0))
	v.draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0.08, 0.04, 0.02, 0.9))
	v.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _sym_arrow(v: Control, p: Vector2, f: Vector2, col: Color, sz := 1.0) -> void:
	var r := Vector2(-f.y, f.x)
	var tip := p + f * 9.0 * sz
	var tail := p - f * 2.5 * sz
	var lw := p - f * 6.0 * sz + r * 6.0 * sz
	var rw := p - f * 6.0 * sz - r * 6.0 * sz
	_shadow(v, p + Vector2(1.5, 2), 5.5 * sz, 5.5 * sz)
	v.draw_colored_polygon(PackedVector2Array([tip, lw, tail]), col.lightened(0.25))
	v.draw_colored_polygon(PackedVector2Array([tip, tail, rw]), col.darkened(0.25))
	v.draw_polyline(PackedVector2Array([tip, lw, tail, rw, tip]), Color(0.1, 0.07, 0.04, 0.85), 1.0)
	v.draw_line(tip, tail, Color(1, 1, 1, 0.5), 1.0)


## Höhle unter dem Mauszeiger (nur entdeckte), sonst -1.
func _map_mine_at(mp: Vector2) -> int:
	var mines: Array = get_parent().mines
	for i in mines.size():
		if mines[i].discovered and _world_to_map(_mine_flat(mines[i])).distance_to(mp) < 11.0:
			return i
	return -1


## Steinbruch unter dem Mauszeiger (nur erkundete), sonst -1. Die ganze Grube zählt.
func _map_quarry_at(mp: Vector2) -> int:
	var world := get_parent()
	for i in world.quarries.size():
		var c: Vector2i = world.quarries[i].center
		if _quarry_seen(i) and _world_to_map(Vector2(c)).distance_to(mp) < maxf(12.0, world.QUARRY_S * _map_k()):
			return i
	return -1


func _quarry_seen(i: int) -> bool:
	var at := Vector2(get_parent().quarries[i].center)
	return _map_places().any(func(o): return o.kind == "quarry" and o.at == at)


func _quarry_name(i: int) -> String:
	return "Quarry" if get_parent().quarries.size() < 2 else "Quarry %d" % (i + 1)


func _mine_flat(m: Dictionary) -> Vector2:
	var d: Vector3 = get_parent().mine_door(m)
	return Vector2(d.x, d.z)


func _map_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		map_mouse = e.position
		if map_drag.x >= 0.0 and e.button_mask & MOUSE_BUTTON_MASK_LEFT:   # Karte mit gedrückter linker Taste ziehen
			if map_dragged or e.position.distance_to(map_drag) > 5.0:
				map_dragged = true
				var lim: float = get_parent().HALF * (1.0 - 0.5 / map_zoom)
				map_center = (map_center - e.relative / _map_k()).clamp(Vector2(-lim, -lim), Vector2(lim, lim))
		map_view.queue_redraw()
		return
	if not e is InputEventMouseButton:
		return
	if e.button_index == MOUSE_BUTTON_LEFT:   # zugewiesen wird erst beim Loslassen, wenn nicht gezogen wurde
		map_view.accept_event()
		if e.pressed:
			map_drag = e.position
			map_dragged = false
			return
		var click := map_drag.x >= 0.0 and not map_dragged
		map_drag = Vector2(-1, -1)
		if not click:
			return
	elif not e.pressed:
		return
	map_view.accept_event()
	if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and not e.ctrl_pressed:
		_map_zoom_at(e.position, map_zoom * (1.25 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8))
	elif e.button_index == MOUSE_BUTTON_WHEEL_UP:
		map_radius = minf(60.0, map_radius + 2.0)
	elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		map_radius = maxf(6.0, map_radius - 2.0)
	elif map_sel and is_instance_valid(map_sel):
		if e.button_index == MOUSE_BUTTON_RIGHT:
			map_sel.set_area({})
		elif e.button_index == MOUSE_BUTTON_LEFT and _map_site_at(e.position):
			var site := _map_site_at(e.position)
			var pj = WorkerScript.job_for(site.id)
			if site.is_in_group("ballistas"):   # Schütze an diesen Turm / dieses Geschütz
				var gc: Vector3i = site.cells[0]
				map_sel.set_area({"gun": [gc.x, gc.y, gc.z]})
			elif map_sel.job != "craft" and map_sel.job not in WorkerScript.PROD:
				Game.notify("Only craftsmen work in workshops (choose the job “Craftsman”)")
			elif map_sel.job == pj or map_sel.set_job(pj, true, true):
				var c: Vector3i = site.cells[0]
				map_sel.set_area({"site": [c.x, c.y, c.z]})
		elif e.button_index == MOUSE_BUTTON_LEFT:
			var mi := _map_mine_at(e.position)
			var li := _map_lake_at(e.position)
			var qi := _map_quarry_at(e.position)
			if (mi >= 0 or qi >= 0) and map_sel.job != "stone" and not map_sel.set_job("stone", true, true):
				pass   # Beruf noch gesperrt, er sagt es selbst
			elif mi >= 0:
				map_sel.set_area({"mine": mi})
			elif qi >= 0:
				map_sel.set_area({"quarry": qi})
			elif li >= 0:
				map_sel.set_area({"lake": li})
				Game.notify("%s: %s%s" % [map_sel.worker_name, get_parent().lakes[li].name, "" if map_sel.gear.tool == "fishing_rod" else " (fishing rod missing)"])
			elif not _map_explored(e.position):
				pass   # keine Meldung mehr (Wunsch)
			elif map_sel.job in ["wood", "stone", "hunt"]:
				map_sel.set_area({"circle": _map_to_world(e.position), "r": map_radius})
			else:
				Game.notify("Only cave, quarry or pond")
		_map_worker_buttons()
	map_view.queue_redraw()


func _map_explored(mp: Vector2) -> bool:
	var w := _map_to_world(mp)
	return get_parent().is_explored(floori(w.x), floori(w.y))


const MATE_COLORS := [Color(0.35, 0.75, 1.0), Color(1.0, 0.55, 0.25), Color(0.75, 0.45, 1.0), Color(0.45, 1.0, 0.5)]   # Mitspieler auf der Karte


## Beschriftung auf der Karte nur, wenn die Maus nah am Zeichen ist (sonst bleibt die Karte ruhig).
func _map_label(v: Control, at: Vector2, off: Vector2, text: String, _align: int, _w: float, size: int, col: Color) -> void:
	if map_mouse.distance_to(at) > 16.0:
		return
	_map_text(v, at, off, text, size, col)


## Name rechts neben dem Zeichen; passt er dort nicht mehr auf die Karte, klappt er nach links.
func _map_text(v: Control, at: Vector2, off: Vector2, text: String, size: int, col: Color) -> void:
	var font := ThemeDB.fallback_font
	text = tr(text)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := at + off
	if p.x + w > MAP_PX - 4.0:
		p.x = at.x - absf(off.x) - w
	p = Vector2(maxf(p.x, 4.0), clampf(p.y, size + 3.0, MAP_PX - 6.0))
	v.draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.85))
	v.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## Untergrund der Karte. Die Bäche sind über tausend Stücke: bei jeder Mausbewegung neu gemalt ruckelte die Karte stark.
func _draw_map_ground() -> void:
	var world := get_parent()
	var v := map_ground
	var full := Rect2(Vector2.ZERO, Vector2(MAP_PX, MAP_PX))
	var span: float = world.SIZE / map_zoom   # sichtbarer Ausschnitt in Weltmetern
	var src := Rect2(map_center + Vector2(world.HALF, world.HALF) - Vector2(span, span) * 0.5, Vector2(span, span))
	v.draw_texture_rect_region(map_tex, full, src)
	v.draw_texture_rect_region(fog_tex, full, src)
	# Bäche als glatte Linien (skaliert mit dem Zoom): dunkler Rand, blaues Wasser, heller Glanz in der Mitte
	var sw := maxf(1.6, _map_k() * 1.8)
	var smap := {}
	for sc: Vector2i in world.stream_cells:
		if world.is_explored(sc.x, sc.y):
			var a := _world_to_map(Vector2(sc) + Vector2(0.5, 0.5))
			if a.x > -20 and a.y > -20 and a.x < MAP_PX + 20 and a.y < MAP_PX + 20:
				smap[sc] = a
	var segs := PackedVector2Array()
	for sc: Vector2i in smap:
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
			if not smap.has(sc + d):
				continue
			if d.x != 0 and d.y != 0 and (smap.has(sc + Vector2i(d.x, 0)) or smap.has(sc + Vector2i(0, d.y))):
				continue   # Ecke schon über die Nachbarn verbunden: keine Dreiecke
			segs.append(smap[sc])
			segs.append(smap[sc + d])
	for pass_i in 3:   # deckende Farben: Überlappungen bilden sonst Perlen
		var col: Color = [Color(0.2, 0.36, 0.55), Color(0.27, 0.48, 0.77), Color(0.42, 0.62, 0.88)][pass_i]
		var wd: float = [sw + 1.6, sw, maxf(0.7, sw * 0.35)][pass_i]
		if not segs.is_empty():
			v.draw_multiline(segs, col, wd, true)
		if wd > 2.5:   # runde Gelenke sieht man erst vergrößert
			for a: Vector2 in smap.values():
				v.draw_circle(a, wd * 0.5, col)


## Pulsierende rote Punkte: hier sind die letzten Wellengegner. rad > 0 (Minimap): außerhalb am Rand festhalten.
func _draw_wave_left(v: Control, pts: PackedVector2Array, at: Callable, size: float, mid := Vector2.ZERO, rad := 0.0) -> void:
	var t := fmod(Time.get_ticks_msec() / 1000.0, 1.2) / 1.2
	for p in pts:
		var m: Vector2 = at.call(p)
		if rad > 0.0 and m.distance_to(mid) > rad:
			m = mid + (m - mid).normalized() * rad
		v.draw_circle(m, (4.0 + 12.0 * t) * size, Color(1, 0.15, 0.08, 0.45 * (1.0 - t)))
		v.draw_arc(m, (4.0 + 12.0 * t) * size, 0, TAU, 24, Color(1, 0.3, 0.15, 1.0 - t), 1.5)
		v.draw_circle(m, 4.0 * size, Color(0.95, 0.1, 0.05))
		v.draw_arc(m, 4.0 * size, 0, TAU, 12, Color(0.15, 0, 0, 0.9), 1.0)


func _draw_map() -> void:
	var world := get_parent()
	var v := map_view
	var k := _map_k()
	var gk := [map_zoom, map_center, world.fog_ver]
	if gk != map_ground_key:
		map_ground_key = gk
		map_ground.queue_redraw()
	var font := ThemeDB.fallback_font
	# Lager mit Schutzzone
	var camp := _world_to_map(Vector2.ZERO)
	var zone: float = world.SAFE_ZONE * k
	v.draw_rect(Rect2(camp - Vector2(zone, zone), Vector2(zone, zone) * 2), Color(1, 0.9, 0.4, 0.8), false, 1.0)
	_sym_camp(v, camp)
	var mc: Vector3 = world.market_center()
	if mc != Vector3.INF:   # Marktplatz
		var mp := _world_to_map(Vector2(mc.x, mc.z))
		v.draw_rect(Rect2(mp - Vector2.ONE * world.MARKET_R * k, Vector2.ONE * world.MARKET_R * k * 2.0), Color(1.0, 0.75, 0.35, 0.8), false, 1.0)
		_map_label(v, mp, Vector2(6, 4), "Market", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.85, 0.55))
	for s in get_tree().get_nodes_in_group("storages"):
		_sym_storage(v, _world_to_map(Vector2(s.global_position.x, s.global_position.z)))
	# Ruinen, Burgen, Lager, Dungeons, Wahrzeichen ..., sobald entdeckt; Erledigtes ist ausgegraut
	for o in _map_places():
		if o.kind == "quarry":
			continue   # eigene Zeichnung weiter unten (anklickbar)
		var op := _world_to_map(o.at)
		_sym_place(v, op, o)
		_map_label(v, op, Vector2(12, 5), o.name + (" ✔" if o.done else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.72, 0.72, 0.72) if o.done else o.col)
	var car = null   # world.get_node_or_null("Caravan") – Wunsch: die Karawane steht nicht auf der Karte
	if car:
		var cpm := _world_to_map(Vector2(car.global_position.x, car.global_position.z))
		_sym_wagon(v, cpm)
		_map_label(v, cpm, Vector2(9, -6), car.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.9, 0.55))
	# Teiche (erkundet): kein Symbol mehr, der Name erscheint beim Darüberfahren
	var hl := _map_lake_at(map_mouse) if map_mouse.x >= 0 else -1
	if hl >= 0:
		var l: Dictionary = world.lakes[hl]
		_map_label(v, map_mouse, Vector2(12, -8), l.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.85, 0.95, 1.0))
	# Höhlen mit Steinquelle (nur entdeckte): anklickbar
	for i in world.mines.size():
		var m: Dictionary = world.mines[i]
		if not m.discovered:
			continue
		var mp := _world_to_map(_mine_flat(m))
		_sym_cave(v, mp, Color(0.85, 0.85, 0.95), mp.distance_to(map_mouse) < 11.0)
		_map_label(v, mp, Vector2(12, 5), m.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.95, 1.0))
	# Steinbrüche (erkundet): anklickbar, beim Darüberfahren umrandet
	for i in world.quarries.size():
		var qc: Vector2i = world.quarries[i].center
		if not _quarry_seen(i):
			continue
		var qp := _world_to_map(Vector2(qc))
		var hot: bool = map_mouse.x >= 0 and _map_quarry_at(map_mouse) == i
		if hot:
			v.draw_arc(qp, maxf(14.0, world.QUARRY_S * k), 0, TAU, 40, Color(1, 0.9, 0.6, 0.9), 1.5)
			_map_label(v, map_mouse, Vector2(12, -8), _quarry_name(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.95, 1.0))
	# Werkstätten mit ihrem Symbol (anklickbar: Handwerker dort einsetzen)
	var sz := _map_site_px()
	for s in _map_sites():
		var sp := _world_to_map(Vector2(s.global_position.x, s.global_position.z))
		var hov: bool = _map_site_at(map_mouse) == s
		var ss := sz * (1.2 if hov else 1.0)
		var ic := model_icon(s.id)
		if _map_assigning():   # Zuweisen: Symbol angehoben, mit Schatten und Rahmen
			var lift := Vector2(0, -ss * 0.35)
			v.draw_circle(sp + Vector2(0, ss * 0.1), ss * 0.42, Color(0, 0, 0, 0.35))
			v.draw_line(sp, sp + lift, Color(0.9, 0.8, 0.55, 0.7), 1.5)
			sp += lift
			v.draw_rect(Rect2(sp - Vector2(ss, ss) * 0.55, Vector2(ss, ss) * 1.1), Color(0.15, 0.11, 0.07, 0.85))
			v.draw_rect(Rect2(sp - Vector2(ss, ss) * 0.55, Vector2(ss, ss) * 1.1), Color(1, 0.85, 0.45) if hov else Color(0.6, 0.48, 0.3), false, 1.5)
			if ic:
				v.draw_texture_rect(ic, Rect2(sp - Vector2(ss, ss) * 0.5, Vector2(ss, ss)), false)
			else:   # ohne eigenes Symbol (z. B. Geschütz): Zielkreuz
				v.draw_arc(sp, ss * 0.3, 0, TAU, 20, Color(1, 0.85, 0.5), 2.0)
				v.draw_line(sp - Vector2(ss * 0.4, 0), sp + Vector2(ss * 0.4, 0), Color(1, 0.85, 0.5), 1.5)
				v.draw_line(sp - Vector2(0, ss * 0.4), sp + Vector2(0, ss * 0.4), Color(1, 0.85, 0.5), 1.5)
		elif ic:   # sonst dezent: kleines, halb durchsichtiges Symbol ohne Rahmen
			v.draw_texture_rect(ic, Rect2(sp - Vector2(ss, ss) * 0.5, Vector2(ss, ss)), false, Color(1, 1, 1, 1.0 if hov else 0.6))
		if hov:   # Name nur beim Drüberfahren
			var nw := get_tree().get_nodes_in_group("workers").filter(func(w): return (w.job in WorkerScript.PROD and w._prod_site() == s) or (w.job == "ballista" and (w.manning == s or w._assigned_gun() == s))).size()
			_map_text(v, sp, Vector2(ss * 0.6 + 2, 5), "%s (%d)" % [Game.BLUEPRINTS[s.id].name, nw], 13, Color(1, 0.92, 0.75))
	# Einsatzkreise und Höhlenzuweisungen
	for w in get_tree().get_nodes_in_group("workers"):
		var sel: bool = w == map_sel
		var col: Color = JOB_COLORS.get(w.job, Color(0.7, 0.7, 0.7))
		var wp := _world_to_map(Vector2(w.global_position.x, w.global_position.z))
		if w.area.has("circle"):
			var cp := _world_to_map(w.area.circle)
			v.draw_circle(cp, w.area.r * k, Color(col, 0.18 if sel else 0.08))
			v.draw_arc(cp, w.area.r * k, 0, TAU, 48, Color(col, 0.95 if sel else 0.45), 2.0 if sel else 1.0)
		elif w.area.has("patrol"):   # Streifenweg
			var line := PackedVector2Array()
			for q in w.area.patrol:
				line.append(_world_to_map(Vector2(q.x, q.z)))
			if line.size() > 1:
				v.draw_polyline(line, Color(col, 0.95 if sel else 0.5), 2.5 if sel else 1.5)
		elif w.area.has("mine") and sel:
			v.draw_dashed_line(wp, _world_to_map(_mine_flat(world.mines[w.area.mine])), Color(col, 0.9), 2.0, 5.0)
		elif w.area.has("quarry") and sel:
			v.draw_dashed_line(wp, _world_to_map(Vector2(world.quarries[w.area.quarry].center)), Color(col, 0.9), 2.0, 5.0)
		elif w.job in WorkerScript.PROD and sel and w._prod_site():
			var ps: Node3D = w._prod_site()
			v.draw_dashed_line(wp, _world_to_map(Vector2(ps.global_position.x, ps.global_position.z)), Color(col, 0.9), 2.0, 5.0)
		elif w.area.has("lake") and sel:
			v.draw_dashed_line(wp, _world_to_map(Vector2(world.lakes[w.area.lake].center)), Color(col, 0.9), 2.0, 5.0)
	for w in get_tree().get_nodes_in_group("workers"):
		var wp := _world_to_map(Vector2(w.global_position.x, w.global_position.z))
		var sel: bool = w == map_sel
		v.draw_circle(wp, 5.0 if sel else 3.5, JOB_COLORS.get(w.job, Color(0.7, 0.7, 0.7)))
		v.draw_arc(wp, 5.0 if sel else 3.5, 0, TAU, 12, Color.WHITE if sel else Color.BLACK, 1.5)
		if sel:
			_map_label(v, wp, Vector2(7, -6), w.worker_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	_draw_damage(v, _world_to_map, k)
	_draw_wave_plan(v, world, camp)
	_draw_wave_left(v, world.wave_left, _world_to_map, 1.0)
	# Spieler als Pfeil in Blickrichtung
	var pl = world.player
	if pl:
		var pp := _world_to_map(Vector2(pl.world.bigcave.top_pos(pl.global_position).x, pl.world.bigcave.top_pos(pl.global_position).z))
		var fwd: Vector3 = -pl.global_transform.basis.z
		var f := Vector2(fwd.x, fwd.z).normalized()
		_sym_arrow(v, pp, f, Color(0.96, 0.94, 0.88), 1.1)
		if Net.active and not Net.remotes.is_empty():
			_map_label(v, pp, Vector2(-26, -7), "Du", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	# Mitspieler: farbiger Pfeil mit Namen (jeder Spieler immer in derselben Farbe)
	for id in Net.remotes:
		var rp_node = Net.remotes[id]
		if not is_instance_valid(rp_node) or not rp_node.is_inside_tree():
			continue
		var mp := _world_to_map(Vector2(rp_node.global_position.x, rp_node.global_position.z))
		var rf: Vector3 = rp_node.global_transform.basis.z   # die Figur schaut nach +Z (net.gd dreht sie um)
		var f2 := Vector2(rf.x, rf.z)
		f2 = f2.normalized() if f2.length() > 0.01 else Vector2.UP
		var pc: Color = MATE_COLORS[absi(int(id)) % MATE_COLORS.size()]
		_sym_arrow(v, mp, f2, pc)
		var nm: String = Net.names.get(id, "Teammate")
		_map_label(v, mp, Vector2(10, -7), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, pc.lightened(0.35))
	for m in world.road.marks():   # Ereignisse unterwegs
		var ep := _world_to_map(Vector2(m.origin))
		v.draw_line(ep - Vector2(6, 6), ep + Vector2(6, 6), Color(0.85, 0.15, 0.1), 3.0)
		v.draw_line(ep - Vector2(6, -6), ep + Vector2(6, -6), Color(0.85, 0.15, 0.1), 3.0)
		_map_label(v, ep, Vector2(9, 4), m.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.8, 0.55))
	# Vorschau des Kreises am Mauszeiger
	if map_mouse.x >= 0 and map_sel and is_instance_valid(map_sel) and map_sel.job in ["wood", "stone", "hunt"] and _map_mine_at(map_mouse) < 0 and _map_quarry_at(map_mouse) < 0 and _map_lake_at(map_mouse) < 0 and _map_site_at(map_mouse) == null:
		v.draw_arc(map_mouse, map_radius * k, 0, TAU, 48, Color(1, 1, 1, 0.7), 1.5)


# ------------------------------------------------------------ Arbeiterübersicht (G)
## Werkstattberufe (Schreiner, Steinmetz, Pfeilmacher, Köhler, Gießer) gibt es hier nicht mehr: man wählt "Handwerker"
## und weist ihn auf der Karte einer Werkstatt zu, dort bekommt er seinen Beruf.
# const JOB_BUTTONS := [..., ["saw", "Schreiner"], ["mason", "Steinmetz"], ["fletch", "Pfeilmacher"], ["coal", "Köhler"], ["smelt", "Gießer"]]
const JOB_BUTTONS := [["", "None"], ["wood", "Wood"], ["stone", "Miner"], ["farm", "Farmer"], ["hunt", "Hunter"], ["fish", "Fisher"], ["cook", "Cook"], ["ballista", "Marksman"], ["warrior", "Warrior"], ["archer", "Archer"], ["healer", "Healer"], ["craft", "Craftsman"]]
const Village := preload("res://scripts/village_panel.gd")
const JOB_STAT := {"wood": "wood", "stone": "stone", "farm": "farm", "hunt": "accuracy", "fish": "fish", "cook": "cook", "ballista": "accuracy", "warrior": "fight", "archer": "accuracy", "craft": "craft"}   # welche Fertigkeit der Beruf braucht
const STAT_LONG := {"accuracy": "Accuracy", "speed": "Speed", "wood": "Wood", "stone": "Stone", "farm": "Farming", "fish": "Fishing", "cook": "Cooking", "fight": "Combat", "craft": "Crafting (carpenter, stonemason, fletcher)"}
var workers_panel: PanelContainer
var workers_list: VBoxContainer
var worker_rows := {}   # Arbeiter -> {"activity": Label, "bars": [Control], "carry": Label}
var workers_tick := 0.0
var worker_sel: Node = null   # Detailansicht dieses Arbeiters (null = Übersicht)


func toggle_workers() -> void:
	_toggle_village(0)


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
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		v.add_child(scroll)
		workers_list = VBoxContainer.new()
		workers_list.add_theme_constant_override("separation", 4)
		workers_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(workers_list)
	worker_sel = w
	_build_worker_view()
	workers_panel.show()
	_over_hotbar(workers_panel, 1050, 640)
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
		_update_worker_rows()
	else:
		_toggle_village.call_deferred(0)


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
			"fight":   # Schwert
				c.draw_line(Vector2(4, 16), Vector2(16, 4), Color(0.8, 0.84, 0.9), 2.5, true)
				c.draw_line(Vector2(4, 11), Vector2(9, 16), Color(0.75, 0.55, 0.25), 2.0, true)
				c.draw_line(Vector2(3, 17), Vector2(6, 14), Color(0.45, 0.3, 0.16), 2.5, true)
			"craft":   # Hammer
				c.draw_line(Vector2(5, 18), Vector2(13, 7), Color(0.6, 0.42, 0.22), 2.5)
				c.draw_colored_polygon(PackedVector2Array([Vector2(8, 3), Vector2(17, 9), Vector2(15, 12), Vector2(6, 6)]), Color(0.62, 0.64, 0.7))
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
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	workers_list.add_child(top)
	var back := Button.new()
	back.text = "←"
	back.flat = true
	back.tooltip_text = "All workers"
	back.focus_mode = Control.FOCUS_NONE
	back.add_theme_font_size_override("font_size", 30)
	back.pressed.connect(toggle_workers)
	top.add_child(back)
	top.add_child(Village.portrait(w.job, 84, w.worker_name))
	var who := VBoxContainer.new()
	who.custom_minimum_size.x = 330
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	who.add_theme_constant_override("separation", 0)
	top.add_child(who)
	_label(w.worker_name, 24, who).add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	_label(w.JOB_NAMES[w.job], 16, who)
	var act := _label("", 15, who)
	act.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Befinden als vier Balken, Tempo und Rüstung daneben
	var bars := GridContainer.new()
	bars.columns = 2
	bars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bars.add_theme_constant_override("h_separation", 22)
	bars.add_theme_constant_override("v_separation", 6)
	top.add_child(bars)
	var needs_c := []
	for q in [["Health", func(): return 100.0 * w.hp / w.MAX_HP], ["Food", func(): return w.hunger], ["Happiness", func(): return w.mood], ["Water", func(): return w.thirst]]:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 8)
		bars.add_child(cell)
		_label(q[0], 14, cell).custom_minimum_size.x = 84
		var bar := Control.new()
		bar.custom_minimum_size = Vector2(130, 18)
		bar.draw.connect(func():
			if not is_instance_valid(w):
				return
			var v: float = clampf(q[1].call() / 100.0, 0.0, 1.0)
			var col: Color = Village.tone(v).lightened(0.18)
			bar.draw_line(Vector2(5, 11), Vector2(125, 11), Color(1, 1, 1, 0.13), 10.0)
			if v > 0.0:
				bar.draw_circle(Vector2(5, 11), 5.0, col)
				bar.draw_line(Vector2(5, 11), Vector2(5 + 120 * v, 11), col, 10.0))
		cell.add_child(bar)
		needs_c.append(bar)
	for q in [["Speed", str(w.stats.get("speed", 1))], ["Armor", str(Game.armor_points_of(w.gear))]]:
		var cell := HBoxContainer.new()
		bars.add_child(cell)
		_label(q[0], 14, cell).custom_minimum_size.x = 92
		if q[0] == "Speed":
			cell.add_child(_dots(int(q[1]), 4.5))
		else:
			_label(q[1], 14, cell)
	# Beruf: Bildnisse nebeneinander, darunter, wie gut er dafür taugt
	var jh := HBoxContainer.new()
	jh.alignment = BoxContainer.ALIGNMENT_CENTER
	jh.add_theme_constant_override("separation", 0)
	workers_list.add_child(jh)
	var locked: bool = w.job_lock_h() > 0.0
	for jb in JOB_BUTTONS:
		var on: bool = w.job == jb[0] or (jb[0] == "craft" and w.job in w.PROD)
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(83, 104)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var pic := Village.portrait(w.job if on else jb[0], 54, w.worker_name)
		pic.position = Vector2(14, 6)
		b.add_child(pic)
		var skill: String = JOB_STAT.get(jb[0], "")
		if skill != "":
			var dots := _dots(int(w.stats.get(skill, 1)), 2.0)
			dots.position = Vector2(6, 90)
			b.add_child(dots)
			b.tooltip_text = "%s: %d / 10" % [tr(STAT_LONG[skill]), w.stats.get(skill, 1)]
		var jl := _label(w.JOB_NAMES[w.job] if on and w.job != "" else jb[1], 13, b)
		_place(jl, Control.PRESET_TOP_WIDE, 0, 66, 0, 86)
		jl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.draw.connect(func():
			if on or b.is_hovered():
				b.draw_circle(Vector2(41, 33), 31, Color(1.0, 0.78, 0.32) if on else Color(1, 1, 1, 0.3)))
		if jb[0] == "healer":
			b.tooltip_text = "Follows you behind the warriors and heals you, troops and workers from a distance. Needs a staff (Healer's Staff from the workbench)."
		if jb[0] == "archer":
			b.tooltip_text += "\nFollows you with a bow and shoots from behind the warriors. Put arrows into the bag."
		if jb[0] == "craft":
			b.tooltip_text += "\nAssign to a workshop on the map (M): there they become carpenter, stonemason, charcoal burner, baker, smoker, beekeeper ..."
		if locked and not on:
			b.disabled = true
			b.modulate = Color(1, 1, 1, 0.45)
			b.tooltip_text += "\nJob locked for %s more" % w._lock_text()
		var jid: String = jb[0]
		b.pressed.connect(func():
			if is_instance_valid(w) and w.is_alive() and not (jid == "craft" and w.job in w.PROD):   # hat schon seine Werkstatt
				w.set_job(jid, true, true)
			_build_worker_view())
		jh.add_child(b)
	if locked:
		var ll := _label("New job at the earliest in %s (3 days after each job choice)." % w._lock_text(), 13, workers_list)
		ll.add_theme_color_override("font_color", Color(0.95, 0.75, 0.45))
	if w.job == "ballista":   # Schütze: Streife über die Mauern
		var ph := HBoxContainer.new()
		ph.add_theme_constant_override("separation", 10)
		workers_list.add_child(ph)
		var pb := Button.new()
		pb.text = "New patrol route ..." if w.area.has("patrol") else "Set a patrol route ..."
		pb.focus_mode = Control.FOCUS_NONE
		pb.tooltip_text = "Walk the route yourself once, over walls and stairs. He then walks it and shoots with the bow at what he sees."
		pb.pressed.connect(func():
			close_menus()
			get_parent().start_route(w))
		ph.add_child(pb)
		if w.area.has("patrol"):
			var ps := Button.new()
			ps.text = "Stop the patrol"
			ps.focus_mode = Control.FOCUS_NONE
			ps.pressed.connect(func():
				w.set_area({})
				_build_worker_view())
			ph.add_child(ps)
	# Ausrüstung und Tasche: anklicken oder aus Rucksack und Hotbar hineinziehen
	var give := func(d: Dictionary, n: int):
		var id: String = d.id
		if not is_instance_valid(w) or not w.is_alive() or n <= 0:
			return
		if Game.is_gear(id):
			if not w.can_equip(id):
				Game.notify("%s does not suit the job %s." % [Game.item_name(id), w.JOB_NAMES[w.job]])
			else:
				if d.has("slot"):
					Piles.take(d.slot, 1)
				w.equip(id)
		else:
			n = mini(n, 64)
			if d.has("slot"):
				Piles.take(d.slot, n)
			if w.bag_put(id, n) == n:
				Game.notify("The bag is full.")
		_menus_changed()
	var can_give := func(_p, d): return d is Dictionary and d.has("id") and _drag_amount(d) > 0
	var do_give := func(_p, d): give.call(d, _drag_amount(d))
	var eh := HBoxContainer.new()
	eh.set_drag_forwarding(Callable(), can_give, do_give)
	eh.add_theme_constant_override("separation", 30)
	workers_list.add_child(eh)
	var gv := VBoxContainer.new()
	eh.add_child(gv)
	_label("Equipment", 16, gv)
	var gg := GridContainer.new()
	gg.columns = 6
	gg.add_theme_constant_override("h_separation", 6)
	gg.add_theme_constant_override("v_separation", 6)
	gv.add_child(gg)
	for slot in w.gear_slots():
		var it: String = w.gear[slot]
		var sl: String = slot
		var gt := _slot(it, 1 if it != "" else 0, Game.GEAR_NAMES[slot], func(_b):
			w.unequip(sl)
			_build_worker_view())
		gt.set_drag_forwarding(Callable(), can_give, do_give)
		gg.add_child(gt)
	var bv := VBoxContainer.new()
	eh.add_child(bv)
	_label("Bag (seeds, saplings, ammo …)", 16, bv)
	var bg := GridContainer.new()
	bg.columns = 6
	bg.add_theme_constant_override("h_separation", 6)
	bg.add_theme_constant_override("v_separation", 6)
	bv.add_child(bg)
	for i in w.bag.size():
		var s: Dictionary = w.bag.slots[i]
		var idx: int = i
		var bt := _slot(s.get("id", ""), s.get("n", 0), "", func(btn):
			var cur: Dictionary = w.bag.slots[idx]
			if cur.is_empty():
				return
			var n: int = 1 if btn == MOUSE_BUTTON_RIGHT else cur.n
			w.bag_take(cur.id, n)
			_build_worker_view())
		bt.set_drag_forwarding(Callable(), can_give, do_give)
		bg.add_child(bt)
	_label("Carrying (brings it to the storage)", 16, bv)
	var carry_l := _label("", 14, bv)
	carry_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	carry_l.custom_minimum_size.x = 220
	# Vorrat des Spielers
	_label("Your backpack – things from the hotbar below: drag them onto the equipment or the bag", 16, workers_list)
	workers_list.add_child(_player_grid(give))
	worker_rows[w] = {"activity": act, "bars": needs_c, "carry": carry_l}


# ------------------------------------------------------------ Hotbar bei offenem Lager, Arbeiter- und Altarfenster
var _menus_due := false


## Hotbar geändert, während so ein Fenster offen ist: "Your supplies" neu aufbauen (höchstens einmal je Bild).
func _menus_changed() -> void:
	if not _menus_due:
		_menus_due = true
		_menus_rebuild.call_deferred()


func _menus_rebuild() -> void:
	_menus_due = false
	if store_panel and store_panel.visible:
		_build_store()
	elif workers_panel and workers_panel.visible and worker_sel != null:
		_build_worker_view()
	elif altar_panel and altar_panel.visible:
		_refresh_altar()


## Fenster so hinsetzen (und notfalls verkleinern), dass die Hotbar darunter frei bleibt: aus ihr zieht man Sachen hinein.
func _over_hotbar(p: Control, w: float, want: float) -> void:
	p.move_to_front()   # auch über das Regal
	hotbar_box.move_to_front()
	for pass_i in 2:   # sofort und noch einmal, wenn alles angeordnet ist
		var vh := get_viewport().get_visible_rect().size.y
		var room := vh - 122.0
		var h := maxf(p.get_combined_minimum_size().y, minf(want, room))
		var mid := 6.0 + room / 2.0 - vh / 2.0   # Mitte des freien Platzes, von der Bildschirmmitte aus
		p.offset_left = -w / 2
		p.offset_right = w / 2
		p.offset_top = mid - h / 2
		p.offset_bottom = mid + h / 2
		p.pivot_offset = Vector2(w, h) / 2.0
		p.scale = Vector2.ONE * minf(1.0, room / h)
		if pass_i == 0:
			await get_tree().process_frame
			if not is_instance_valid(p) or not p.visible:
				return


## Wie viel zieht man da? Stapel aus dem Rucksack (slot) oder aus der Hotbar (from); Baupläne: nichts.
func _drag_amount(d: Dictionary) -> int:
	if d.has("slot"):
		return Piles.amount(d.slot) if Game.inv_order[d.slot] == d.id else 0
	return Piles.main_amount(d.id) if d.has("from") else 0


## n Stück dieses Stapels verlassen den Rucksack.
func _pack_take(d: Dictionary, n: int) -> void:
	if n <= 0:
		return
	var all: bool = n >= _drag_amount(d)
	if d.has("slot"):
		Piles.take(d.slot, n)
	Game.remove_items({d.id: n})
	if d.has("from") and all and Game.hotbar[d.from] == d.id:
		Game.clear_hotbar_slot(d.from)


## Gitter mit allem, was der Spieler im Rucksack hat (ohne die Hotbar, die steht ja darunter);
## on_click(Stapel wie beim Ziehen, Anzahl). Aus der Hotbar hierher gezogen = zurück in den Rucksack.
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
	Piles.sync()
	var can := func(_p, d): return d is Dictionary and d.has("id")
	var drop := func(_p, d):
		if d.has("from"):
			Game.clear_hotbar_slot(d.from)
		elif d.has("store"):
			_store_take(d.store, -1)
	sc.set_drag_forwarding(Callable(), can, drop)
	for i in Game.inv_order.size():
		var id: String = Game.inv_order[i]
		var n := Piles.amount(i)
		if id == "" or n <= 0:
			continue
		var d := {"id": id, "inv": true, "slot": i}
		var t := _slot(id, n, "", func(btn): on_click.call(d, 1 if btn == MOUSE_BUTTON_RIGHT else n), true)
		t.set_drag_forwarding(_slot_drag.bind(t, d), can, drop)
		g.add_child(t)
	if g.get_child_count() == 0:
		_label("(empty)", 14, g)
	return sc


func _slot_drag(_p: Vector2, t: Control, d: Dictionary) -> Variant:
	var out = _drag_data(t, d.id, -1)
	if out:
		out.merge(d, true)
	return out


## Ein Platz wie in einer Minecraft-Truhe: Symbol, Anzahl, Beschriftung; on_click(Maustaste).
## drag: man kann ihn auch ziehen, der Linksklick zählt dann erst beim Loslassen.
func _slot(id: String, n: int, caption: String, on_click: Callable, drag := false) -> Panel:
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
			nl.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.04))   # auch auf Kiesel und Mehl lesbar
			nl.add_theme_constant_override("outline_size", 6)
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			_place(nl, Control.PRESET_BOTTOM_RIGHT, -44, -22, -4, -2)
			nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.gui_input.connect(func(ev):
		if not (ev is InputEventMouseButton and ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]):
			return
		if drag and ev.button_index == MOUSE_BUTTON_LEFT:
			if not ev.pressed and Rect2(Vector2.ZERO, t.size).has_point(ev.position):
				on_click.call(ev.button_index)
		elif ev.pressed:
			on_click.call(ev.button_index))
	return t


# ------------------------------------------------------------ Übersicht am Spielende
var end_panel: PanelContainer
var end_rows: GridContainer


func show_end(title: String, ws: Dictionary, on_continue: Callable, button := "Next") -> void:
	close_menus()
	if end_panel:
		end_panel.queue_free()
	end_panel = PanelContainer.new()
	end_panel.add_theme_stylebox_override("panel", UiStyle.frame(Color(0.17, 0.12, 0.08), 0.96, 18))
	_place(end_panel, Control.PRESET_CENTER, -330, -260, 330, 260)
	end_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH   # die Kette der Feuer ist breiter
	end_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(end_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	end_panel.add_child(v)
	var t := _title(title, 44, v)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_color", Color(1, 0.6, 0.45))
	var g := GridContainer.new()
	g.columns = 6
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	g.add_theme_constant_override("h_separation", 26)
	v.add_child(g)
	for k in ws:
		_label(k, 19, g)
		_label(str(ws[k]), 19, g).add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	_label("Players", 22, v).add_theme_color_override("font_color", Color(0.95, 0.8, 0.6))
	end_rows = GridContainer.new()
	end_rows.columns = 1 + Game.STAT_NAMES.size()
	end_rows.add_theme_constant_override("h_separation", 18)
	v.add_child(end_rows)
	_label("", 15, end_rows)
	for k in Game.STAT_NAMES:
		_label(Game.STAT_NAMES[k], 15, end_rows).modulate.a = 0.75
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 20)
	v.add_child(btns)
	var b := Button.new()
	b.text = button
	b.add_theme_font_size_override("font_size", 22)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_continue)
	btns.add_child(b)
	var watch := Button.new()
	watch.text = "Spectate"
	watch.add_theme_font_size_override("font_size", 22)
	watch.focus_mode = Control.FOCUS_NONE
	watch.tooltip_text = "Press Enter to bring back the overview"
	watch.pressed.connect(toggle_end)
	btns.add_child(watch)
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


## Text zum Ausgang unter der Überschrift.
func end_note(text: String, col: Color) -> void:
	var v := end_panel.get_child(0)
	var l := _label(text, 18, v)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 620
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", col)
	v.move_child(l, 1)


## Was dieses Spiel für künftige Welten gebracht hat.
func end_echoes(fresh: Array) -> void:
	var v := end_panel.get_child(0)
	if not fresh.is_empty():
		var l := _label(tr("Unlocked for new worlds: %s") % ", ".join(fresh.map(func(u): return tr(u[3]))), 18, v)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color", Color(0.6, 1.0, 0.65))
		v.move_child(l, 2)
	var P := Game.Profile
	var c: Control = preload("res://scripts/keeper_log.gd").chain(maxi(0, P.echoes() - P.world_echoes(get_tree().current_scene.world_seed)), P.echoes())
	v.add_child(c)
	v.move_child(c, 2)


## Die Wahl am Ende: füttern, zerbrechen oder wachen.
func open_choice(tot: Node) -> void:
	close_menus()
	if pact_panel:
		pact_panel.queue_free()
	pact_panel = _panel(620, 380)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pact_panel.add_child(v)
	var st: Node = tot.world.story
	for r in [["What becomes of the fire?", 24, Color(0.6, 1.0, 0.65)], ["Fire stoked on %d of %d evenings" % [st.given, st.seen], 16, Color.WHITE]]:
		var l := _label(r[0], r[1], v)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color", r[2])
	for id in st.ENDINGS:
		var why: String = st.why_not(id)
		var b := Button.new()
		b.text = st.ENDINGS[id].choice
		b.disabled = why != ""
		b.custom_minimum_size.y = 44
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_color_override("font_color", st.ENDINGS[id].color)
		b.pressed.connect(func():
			close_menus()
			st.choose(id))
		v.add_child(b)
		var w := _label(why if why != "" else ("Ends the story at once" if id == "watch" else "One last, terrible night"), 14, v)
		w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		w.modulate.a = 0.75
	var later := Button.new()
	later.text = "Not yet"
	later.focus_mode = Control.FOCUS_NONE
	later.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	later.pressed.connect(close_menus)
	v.add_child(later)
	move_child(pact_panel, -1)
	pact_panel.show()
	Game.set_ui_open(true)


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
	chat_edit.placeholder_text = "Message to all … (Enter to send, Esc to cancel)"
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


## Nur Texte und Balken auffrischen (das Fenster bleibt, damit Klicks nicht verloren gehen).
func _update_worker_rows() -> void:
	for w in worker_rows:
		var r: Dictionary = worker_rows[w]
		if not is_instance_valid(w) or not w.is_alive():
			r.activity.text = "fallen"
			continue
		var stuck: Array = Village.trouble(w)
		r.activity.text = stuck[0] if stuck[0] != "" else w.activity()
		r.activity.add_theme_color_override("font_color", Color(1.0, 0.6, 0.45) if stuck[1] == Village.BAD else (Color(1.0, 0.8, 0.4) if stuck[0] != "" else Color(0.7, 0.92, 0.6)))
		for b in r.bars:
			b.queue_redraw()
			b.tooltip_text = w.mood_lines() + "\n" + tr("Below 50 % they work slower, above 80 % faster.")
		var cp := []
		for k in w.carry:
			if w.carry[k] > 0:
				cp.append("%d %s" % [w.carry[k], Game.item_name(k)])
		r.carry.text = "%d / %d%s" % [w._carried(), w.CARRY_MAX, (": " + ", ".join(PackedStringArray(cp))) if not cp.is_empty() else " – nothing"]


# ------------------------------------------------------------ Lager (wie eine Truhe)
var store_panel: PanelContainer
var store_box: VBoxContainer
var store_sel: Node = null
var store_hash := ""
var store_tick := 0.0


func open_store(s: Node) -> void:
	close_menus()
	store_sel = s
	store_scroll = 0
	store_find = ""
	store_want = false
	if store_panel == null:
		store_panel = _panel(780, 600)
		store_box = VBoxContainer.new()
		store_box.add_theme_constant_override("separation", 8)
		store_panel.add_child(store_box)
	_build_store()
	store_panel.show()
	_over_hotbar(store_panel, 780, 600)
	Game.set_ui_open(true)


## Aus dem Rucksack oder der Hotbar ins offene Lager; n < 0: der ganze Stapel.
func _store_put(d: Dictionary, n := -1) -> void:
	var s := store_sel
	if s == null or not is_instance_valid(s):
		return
	var box = _store_inv(s)
	var have := _drag_amount(d)
	n = have if n < 0 else mini(n, have)
	if n <= 0:
		return
	if not box.accepts(d.id):
		Game.notify("That does not belong in here.")
		return
	var left: int = box.add(d.id, n)
	_pack_take(d, n - left)
	if left > 0:
		Game.notify("Storage full")
	_store_sync(s)
	_menus_changed()


## Platz idx des offenen Lagers in den Rucksack; n < 0: alles.
func _store_take(idx: int, n := -1) -> void:
	var s := store_sel
	if s == null or not is_instance_valid(s):
		return
	var box = _store_inv(s)
	if idx >= box.size() or box.slots[idx].is_empty():
		return
	var cur: Dictionary = box.slots[idx]
	var id: String = cur.id
	if n < 0 or n >= cur.n:
		n = cur.n
		box.take_slot(idx)
	else:
		cur.n -= n
		box.changed.emit()
	Game.add_item(id, n)
	_store_sync(s)
	_menus_changed()


## Inhalt des geöffneten Lagers: die eigene Truhe zeigt jedem Spieler seine Sachen.
func _store_inv(s: Node):
	return Game.chest_inv() if s.id == "personal_chest" else s.inv


var store_scroll := 0
var store_find := ""          # Suche: passt nicht -> Platz ausgeblendet
var store_edit: LineEdit
var store_want := false       # Munitionslager: Seite "Mindestvorrat" offen


## Suchtext auf die Plätze anwenden (ohne das Fenster neu zu bauen: der Cursor bleibt im Suchfeld).
func _store_filter(g: GridContainer, box) -> void:
	var f := store_find.strip_edges().to_lower()
	for i in g.get_child_count():
		var id: String = box.slots[i].get("id", "") if i < box.size() else ""
		g.get_child(i).visible = f == "" or id != "" and (f in Game.item_name(id).to_lower() or f in tr(Game.item_name(id)).to_lower() or f in id)


## Munitionslager: wie viele Werkzeuge immer da sein sollen. Ein Handwerker ohne Werkstatt stellt sie her.
func _store_wants(s: Node) -> void:
	_label("Keep in stock – a craftsman without a workshop makes what is missing", 15, store_box).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label("He takes the material from the storage and works at the workbench or anvil.", 13, store_box).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var g := GridContainer.new()
	g.columns = 9
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	var cc := CenterContainer.new()
	cc.add_child(g)
	store_box.add_child(cc)
	for id in preload("res://scripts/worker.gd").stock_tools():
		var i := g.get_child_count()
		var t := _slot(id, s.inv.count(id), "", func(_btn): _store_lock(g.get_child(i), s, id), true)
		t.tooltip_text = "%s: %s" % [Game.item_name(id), Game.cost_text(Game.BLUEPRINTS[id].cost)]
		_lock_mark(t, s, id)
		g.add_child(t)
	_label("Click: set the minimum stock with the lock", 13, store_box).modulate.a = 0.6


const LOCK := preload("res://assets/icons/lock.png")
const LOCKABLE := ["storage", "food_storage", "ammo_depot"]


## Kleines Schloss mit Zahl auf einem Platz, für den ein Mindestbestand gilt (orange = zu wenig da).
func _lock_mark(t: Control, s: Node, id: String) -> void:
	var n := int(s.get_meta("want", {}).get(id, 0))
	if n <= 0:
		return
	var ic := TextureRect.new()
	ic.texture = LOCK
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(ic, Control.PRESET_TOP_LEFT, 2, 2, 20, 20)
	t.add_child(ic)
	var l := _label(str(n), 13, t)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5) if s.inv.count(id) >= n else Color(1.0, 0.55, 0.3))
	_place(l, Control.PRESET_TOP_LEFT, 21, 1, 60, 19)


## Regler neben dem Platz: das Schloss rauf oder runter schieben legt den Mindestbestand fest.
func _store_lock(t: Control, s: Node, id: String) -> void:
	var tool: bool = s.id == "ammo_depot" and id in Game.GEAR.tool
	var old := int(s.get_meta("want", {}).get(id, 0))
	var pop := PopupPanel.new()
	pop.add_theme_stylebox_override("panel", _style(Color(0.16, 0.12, 0.08, 0.98), Color(0.75, 0.58, 0.32)))
	var im: Image = LOCK.get_image()
	im.resize(40, 40, Image.INTERPOLATE_LANCZOS)
	var knob := ImageTexture.create_from_image(im)
	var v := VBoxContainer.new()
	pop.add_child(v)
	var nl := _label(str(old), 22, v)
	nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sl := VSlider.new()
	sl.max_value = 9 if tool else maxi(200, old)
	sl.value = old
	sl.custom_minimum_size = Vector2(40, 200)
	sl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for k in ["grabber", "grabber_highlight", "grabber_disabled"]:
		sl.add_theme_icon_override(k, knob)
	sl.add_theme_stylebox_override("slider", _style(Color(0.08, 0.06, 0.04), Color(0.45, 0.35, 0.22)))
	sl.value_changed.connect(func(x): nl.text = str(int(x)))
	v.add_child(sl)
	var hl := _label("Craftsmen refill up to here" if tool else "Workers leave this much here", 13, v)
	hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pop.popup_hide.connect(func():
		pop.queue_free()
		if not is_instance_valid(s) or int(sl.value) == old:
			return
		var w: Dictionary = s.get_meta("want", {}).duplicate()
		w[id] = int(sl.value)
		if w[id] == 0:
			w.erase(id)
		s.set_meta("want", w)
		Net.send("meta", [s.cells[0], "want", w])
		Sfx.ui("ui_click")
		if store_panel.visible and store_sel == s:
			_build_store())
	add_child(pop)
	var at := t.get_global_rect()
	pop.popup(Rect2i(Vector2i(at.end.x + 6, maxf(8.0, at.position.y - 110)), Vector2i(0, 0)))
	sl.grab_focus()


func _restore_scroll(sc: ScrollContainer, v: int) -> void:
	await get_tree().process_frame   # erst nach dem Anordnen ist die Liste hoch genug
	if is_instance_valid(sc):
		sc.scroll_vertical = v


func _build_store() -> void:
	for c in store_box.get_children():
		store_box.remove_child(c)
		c.queue_free()
	var s := store_sel
	if s == null or not is_instance_valid(s):
		close_menus()
		return
	var box = _store_inv(s)
	store_hash = str(box.slots)
	var nm: String = Game.BLUEPRINTS[s.id].name.get_slice(" (", 0)
	var title := _label("%s%s – %d %% full" % [nm, ("  (level %d)" % s.level) if s.id in ["storage", "food_storage"] else "", int(box.fill() * 100.0)], 24, store_box)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, 8)
	var f: float = box.fill()
	bar.draw.connect(func():
		bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Color(0, 0, 0, 0.5))
		bar.draw_rect(Rect2(Vector2.ZERO, Vector2(bar.size.x * f, bar.size.y)), Color(0.85, 0.4, 0.3) if f > 0.85 else Color(0.5, 0.8, 0.45)))
	store_box.add_child(bar)
	var workshop: bool = s.is_in_group("prod_sites")
	if workshop:
		_workshop_head(s)
	var head := HBoxContainer.new()   # Suche, Sortieren, beim Munitionslager der Mindestvorrat
	head.add_theme_constant_override("separation", 10)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	store_box.add_child(head)
	var find_focus := store_edit != null and is_instance_valid(store_edit) and store_edit.has_focus()
	var caret: int = store_edit.caret_column if find_focus else 0
	store_edit = null
	if box.size() > 9 and not store_want:
		store_edit = LineEdit.new()
		store_edit.placeholder_text = "Search ..."
		store_edit.custom_minimum_size = Vector2(190, 30)
		store_edit.text = store_find
		store_edit.clear_button_enabled = true
		head.add_child(store_edit)
	if not store_want:
		var so := Button.new()
		so.text = "Sort"
		so.focus_mode = Control.FOCUS_NONE
		so.tooltip_text = "Merges half stacks and sorts by kind and name"
		so.pressed.connect(func():
			box.sort_slots()
			Sfx.ui("ui_click")
			_store_sync(s)
			_build_store())
		head.add_child(so)
	if s.id == "ammo_depot":
		var wb := Button.new()
		wb.text = "Back to the contents" if store_want else "Keep in stock ..."
		wb.focus_mode = Control.FOCUS_NONE
		wb.pressed.connect(func():
			store_want = not store_want
			Sfx.ui("ui_click")
			_build_store())
		head.add_child(wb)
		if store_want:
			_store_wants(s)
			_label("E / Esc: close", 13, store_box).modulate.a = 0.6
			return
	var can_put := func(_p, d): return d is Dictionary and d.has("id") and not d.has("store") and _drag_amount(d) > 0
	var do_put := func(_p, d): _store_put(d)
	store_panel.set_drag_forwarding(Callable(), can_put, do_put)
	var g := GridContainer.new()
	g.columns = 9
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	var cc := CenterContainer.new()
	cc.add_child(g)
	var rows := ceili(box.size() / 9.0)
	if rows > 3:   # große Lager: mit dem Mausrad scrollen, die Stelle bleibt beim Umräumen erhalten
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(0, 212)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		cc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(cc)
		store_box.add_child(sc)
		sc.get_v_scroll_bar().value_changed.connect(func(v): store_scroll = int(v))
		_restore_scroll.call_deferred(sc, store_scroll)
	else:
		store_box.add_child(cc)
	for i in box.size():
		var sl: Dictionary = box.slots[i]
		var idx: int = i
		var sid: String = sl.get("id", "")
		var tl := _slot(sid, sl.get("n", 0), "", func(btn):
			if btn == MOUSE_BUTTON_LEFT and s.id in LOCKABLE and sid != "" and not Input.is_key_pressed(KEY_SHIFT):
				_store_lock(g.get_child(idx), s, sid)
			else:
				_store_take(idx, 1 if btn == MOUSE_BUTTON_RIGHT else -1), true)
		if s.id in LOCKABLE and sid != "":
			_lock_mark(tl, s, sid)
		tl.set_drag_forwarding(_slot_drag.bind(tl, {"id": sid, "store": idx}), can_put, do_put)
		g.add_child(tl)
	if s.id in LOCKABLE:   # gesperrt, aber gerade nichts davon da: blasser Platz am Ende, damit man es sieht und ändern kann
		for id in s.get_meta("want", {}):
			if box.count(id) == 0:
				var gi := g.get_child_count()
				var gt := _slot(id, 0, "", func(_btn): _store_lock(g.get_child(gi), s, id), true)
				gt.modulate.a = 0.55
				_lock_mark(gt, s, id)
				g.add_child(gt)
	if store_edit:
		_store_filter(g, box)
		store_edit.text_changed.connect(func(tx):
			store_find = tx
			_store_filter(g, box))
		if find_focus:
			store_edit.grab_focus.call_deferred()
			store_edit.set_deferred("caret_column", caret)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 10)
	bh.alignment = BoxContainer.ALIGNMENT_CENTER
	store_box.add_child(bh)
	var all := Button.new()
	all.text = "Take all"
	all.focus_mode = Control.FOCUS_NONE
	all.pressed.connect(func():
		var c: Dictionary = box.contents()
		for k in c:
			box.take(k, c[k])
			Game.add_item(k, c[k])
		_store_sync(s)
		_build_store())
	bh.add_child(all)
	var put := Button.new()
	put.text = "Store all"
	put.tooltip_text = "Puts in everything that fits here – except tools and things in the hotbar"
	put.focus_mode = Control.FOCUS_NONE
	put.pressed.connect(func():
		var moved := 0
		var full := false
		for id in Game.inventory.keys():
			var have: int = Game.count(id)
			if have <= 0 or id in Game.TOOLS or id in Game.hotbar or not box.accepts(id):
				continue
			var left: int = box.add(id, have)
			if have - left > 0:
				Game.remove_items({id: have - left})
				moved += have - left
			if left > 0:
				full = true
		if full:
			Game.notify("Storage full")
		_store_sync(s)
		_build_store())
	bh.add_child(put)
	if s.id == "brazier" or s.id in s.FIRES:
		var fb := Button.new()
		var burns: bool = s.is_lit()
		fb.text = "Put out the fire" if burns else "Light the fire"
		fb.focus_mode = Control.FOCUS_NONE
		fb.disabled = not burns and not s.can_burn()
		fb.pressed.connect(func():
			s.set_out(burns)
			_build_store())
		bh.add_child(fb)
	if s.id in ["storage", "food_storage"]:
		var w: Node = s.get_parent()
		var lv: Array = w.LEVELS[s.id]
		var up := Button.new()
		up.focus_mode = Control.FOCUS_NONE
		if s.level >= lv.size():
			up.text = "Fully upgraded (%d slots)" % box.size()
			up.disabled = true
		else:
			var cost: Dictionary = w.UPGRADES[s.id][s.level - 1]
			up.text = "Upgrade to level %d (%d slots): %s" % [s.level + 1, lv[s.level], Game.cost_text(cost)]
			up.disabled = not Game.has_items(cost)
			up.pressed.connect(func():
				var err: String = w.upgrade_storage(s)
				if err != "":
					Game.notify(err)
					_build_store()
				else:
					close_menus())   # Menü zu: man sieht den Ausbau am Lager
		bh.add_child(up)
	elif box.allowed.size() > 0 and not workshop:
		_label("Ammo and worker tools" if s.id == "ammo_depot" else tr("Fits in here:") + " " + ", ".join(PackedStringArray(box.allowed.map(func(a): return Game.item_name(a)))), 14, bh).modulate.a = 0.7
	if s.id == "personal_chest":
		_label("Only you can see and use what is in here.", 14, bh).modulate.a = 0.7
	store_box.add_child(HSeparator.new())
	_label("Your backpack – drag things from the hotbar below into the storage, too", 16, store_box)
	var mine := _player_grid(func(d, n): _store_put(d, n if Input.is_key_pressed(KEY_SHIFT) else mini(n, Inv.stack_max(d.id))))
	mine.custom_minimum_size.y = 138
	store_box.add_child(mine)
	_label("Click: set the minimum stock with the lock · Drag or Shift+click: move a stack · Right click: 1 piece · E / Esc: close" if s.id in LOCKABLE else "Click or drag: move a stack · Right click: 1 piece · Shift+click: the whole pile · E / Esc: close", 13, store_box).modulate.a = 0.6
	if store_panel.visible:
		_over_hotbar(store_panel, 780, 600)


## Mehrspieler: Lagerinhalt an die Mitspieler (Lager gehören allen).
func _store_sync(s: Node) -> void:
	var w := Net.world()
	if w and s.id != "personal_chest":
		w.net_store(s)


# ------------------------------------------------------------ Rohstoffhändler (Burg)
var trade_panel: PanelContainer
var trade_list: VBoxContainer
var trade_npc: Node


var pact_panel: PanelContainer
var book: Control   # zerrissenes Buch (torn_book.gd)


## Opfer fürs Totem: drei Segen und ein Fluch, einer je Nacht.
func open_pact(tot: Node) -> void:
	close_menus()
	if pact_panel:
		pact_panel.queue_free()
	pact_panel = _panel(560, 250)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pact_panel.add_child(v)
	var id: String = tot.offer()
	var need: Dictionary = tot.price(id)
	var rows := [["Fuel for the night", 24, Color(0.6, 1.0, 0.65)], [tot.PACTS[id].name, 20, Color(1.0, 0.5, 0.4) if id == "greed" else Color(1.0, 0.85, 0.45)],
		[tot.PACTS[id].text, 16, Color.WHITE], ["Lasts until morning. The price rises every night.", 14, Color(1, 1, 1, 0.65)]]
	if tot.stage >= tot.quests.size() and tot.get_node("Look").level() < 4:
		rows.append(["Keep the fire well fed, evening after evening, and the old stone tower will rise again.", 15, Color(1.0, 0.8, 0.55)])
	for r in rows:
		var l := _label(r[0], r[1], v)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_color_override("font_color", r[2])
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	var give := func(): get_parent().ask_pact(id)
	for o in [["Give " + Game.cost_text(need), give, not Game.has_items(need)], ["Leave it", func(): pass, false]]:
		var b := Button.new()
		b.text = o[0]
		b.disabled = o[2]
		b.tooltip_text = "You do not have enough" if b.disabled else ""
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(150, 44)
		b.pressed.connect(func():
			close_menus()
			o[1].call())
		row.add_child(b)
	move_child(pact_panel, -1)
	pact_panel.show()
	Game.set_ui_open(true)


## Der Steuereintreiber spricht: Forderung mit dem, was da ist, dazu zahlen, Aufschub oder Weigerung; nach dem Zahlen vielleicht ein Angebot.
func open_tax(tx: Node) -> void:
	close_menus()
	if pact_panel:
		pact_panel.queue_free()
	var deal: bool = tx.d.offer >= 0 and tx.d.state == "paid"
	pact_panel = _panel(680, 350)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pact_panel.add_child(v)
	var o: Dictionary = tx.OFFERS[tx.d.offer] if deal else {}
	var say := "The king asks nothing for this and forgets nothing. Will you take it?" if deal else (
		"A fifth more, as agreed. I will not come a third time." if tx.d.late else ("Always a pleasure to visit honest people." if tx.d.streak >= 3 else "In the name of the crown. I have a long way home, so let us be quick."))
	for r in [["The king's offer" if deal else "The King's Tax Collector", 26, Color(0.88, 0.7, 0.97)], [say, 17, Color(1, 0.95, 0.85)]]:
		var l := _label(r[0], r[1], v)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_color_override("font_color", r[2])
	var tiles := HBoxContainer.new()
	tiles.alignment = BoxContainer.ALIGNMENT_CENTER
	tiles.add_theme_constant_override("separation", 14)
	v.add_child(tiles)
	var goods: Dictionary = (o.goods.merged({"gold": o.gold}) if o.has("gold") else o.goods) if deal else tx.d.owed
	for id in goods:
		var box := VBoxContainer.new()
		box.custom_minimum_size = Vector2(110, 0)
		tiles.add_child(box)
		var pic: Control = _coin(48)
		if id != "gold":
			pic = Control.new()
			pic.custom_minimum_size = Vector2(48, 48)
			pic.draw.connect(_draw_icon.bind(pic, id))
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(pic)
		var enough: bool = deal or tx.have(id) >= goods[id]
		for r in [["Gold" if id == "gold" else Game.item_name(id), 15, Color.WHITE], ["%d" % goods[id] if deal else "%d / %d" % [tx.have(id), goods[id]], 19, Color(0.7, 1.0, 0.6) if enough else Color(1.0, 0.5, 0.42)]]:
			var l := _label(r[0], r[1], box)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.add_theme_color_override("font_color", r[2])
	var note := _label("Troops: %d soldiers for %d days. They follow your troop orders (C)." % [o.men, o.days] if deal else "Taken from your storages and your pack.", 15, v)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.modulate.a = 0.8
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var opts := [["Take the soldiers", "troops", false], ["Take the goods", "goods", false], ["Decline politely", "decline", false]] if deal else [
		["Pay", "pay", not tx.can_pay()], ["Ask for one day", "late", tx.d.late], ["Refuse", "refuse", false]]
	for q in opts:
		var b := Button.new()
		b.text = q[0]
		b.disabled = q[2]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(170, 46)
		b.tooltip_text = {"late": "He returns tomorrow and wants a fifth more", "decline": "The king respects those who need no help"}.get(q[1], "")
		b.pressed.connect(func():
			if q[1] == "refuse" and not b.has_meta("sure"):   # erst warnen, dann gilt es
				b.set_meta("sure", true)
				b.text = "Really refuse?"
				b.add_theme_color_override("font_color", Color(1.0, 0.45, 0.38))
				note.text = "Tomorrow morning %d of the king's soldiers will stand at your walls." % (tx.army_next())
				return
			close_menus()
			tx.choose(q[1])
			if q[1] == "pay" and tx.d.offer >= 0:
				open_tax(tx))
		row.add_child(b)
	var later := Button.new()
	later.text = "Not yet"
	later.focus_mode = Control.FOCUS_NONE
	later.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	later.pressed.connect(close_menus)
	v.add_child(later)
	move_child(pact_panel, -1)
	pact_panel.show()
	Game.set_ui_open(true)


func open_trade(t: Node) -> void:
	close_menus()
	trade_npc = t
	if trade_panel == null:
		trade_panel = _panel(880, 600)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		trade_panel.add_child(v)
		var title := _label("Resource Trader", 24, v)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_color_override("font_color", Color(0.7, 1.0, 0.6))
		title.name = "Title"
		var sc := ScrollContainer.new()   # lange Listen: mit dem Mausrad scrollen
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		v.add_child(sc)
		trade_list = VBoxContainer.new()
		trade_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		trade_list.add_theme_constant_override("separation", 6)
		sc.add_child(trade_list)
	trade_panel.find_child("Title", true, false).text = t.get("title") if t.get("title") else "Resource Trader"
	var th := minf(600.0, get_viewport().get_visible_rect().size.y - 40.0)   # nie höher als der Schirm, Rest scrollt
	trade_panel.offset_top = -th / 2
	trade_panel.offset_bottom = th / 2
	_refresh_trade()
	trade_panel.show()
	Game.set_ui_open(true)


func _refresh_trade() -> void:
	for c in trade_list.get_children():
		trade_list.remove_child(c)
		c.queue_free()
	var gold_row := HBoxContainer.new()
	gold_row.add_child(_coin(22))
	_label("%d" % Game.money, 19, gold_row).add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	trade_list.add_child(gold_row)
	if trade_npc.has_method("wares"):   # Karawane: verkauft auch Waren ihrer Heimat
		_label("Buy", 18, trade_list).add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
		var flow := HFlowContainer.new()
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		trade_list.add_child(flow)
		var wares: Dictionary = trade_npc.wares()
		for id in wares:
			var btns := []
			for amt in ([1] if id in Game.TOOLS or wares[id] >= 15.0 else [1, 10]):
				var k: String = id
				var a: int = amt
				btns.append(["+%d" % amt, func(): trade_npc.buy(k, a); _refresh_trade(), Game.money < ceili(wares[id] * amt)])
			flow.add_child(_trade_tile(id, wares[id], 0, btns))
		_label("Sell", 18, trade_list).add_theme_color_override("font_color", Color(0.7, 1.0, 0.6))
	var sflow := HFlowContainer.new()
	sflow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trade_list.add_child(sflow)
	var any := false
	for id in trade_npc.BASE:
		var n := Game.count(id)
		if n <= 0:
			continue
		any = true
		var amts := [1]
		if n >= 10:
			amts.append(10)
		if n > 1 and n != 10:
			amts.append(n)
		var btns := []
		for amt in amts:
			var k: String = id
			var a: int = amt
			btns.append(["All" if amt == n and amt > 1 else "-%d" % amt, func(): trade_npc.sell(k, a); _refresh_trade(), false])
		sflow.add_child(_trade_tile(id, trade_npc.price(id), n, btns))
	if not any:
		_label("Nothing to sell", 16, trade_list).modulate.a = 0.6


## Goldmünze (gezeichnet).
func _coin(sz: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(sz, sz)
	c.draw.connect(func():
		c.draw_circle(Vector2(sz, sz) / 2, sz * 0.45, Color(0.55, 0.38, 0.08))
		c.draw_circle(Vector2(sz, sz) / 2, sz * 0.36, Color(0.98, 0.8, 0.3))
		c.draw_circle(Vector2(sz, sz) / 2, sz * 0.18, Color(0.85, 0.62, 0.15)))
	return c


## Handelskachel: Symbol (Name beim Drüberfahren), Anzahl, Preis mit Münze, Knöpfe.
func _trade_tile(id: String, price: float, have: int, btns: Array) -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(132, 0)
	v.add_theme_constant_override("separation", 2)
	var pic := _round(id, Game.item_name(id), "", str(have) if have > 0 else "")
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(pic)
	var pr := HBoxContainer.new()
	pr.alignment = BoxContainer.ALIGNMENT_CENTER
	pr.add_child(_coin(16))
	_label(("%.1f" % price).trim_suffix(".0"), 15, pr)
	v.add_child(pr)
	var bx := HBoxContainer.new()
	bx.alignment = BoxContainer.ALIGNMENT_CENTER
	for b in btns:
		var bt := Button.new()
		bt.text = b[0]
		bt.focus_mode = Control.FOCUS_NONE
		bt.custom_minimum_size = Vector2(36, 26)
		bt.add_theme_font_size_override("font_size", 13)
		bt.disabled = b[2]
		bt.pressed.connect(b[1])
		bx.add_child(bt)
	v.add_child(bx)
	return v


# ------------------------------------------------------------ Gelehrter: Forschung
var research_panel: PanelContainer
var research_list: VBoxContainer
var _research_t := 0.0


func open_research(_npc: Node) -> void:
	if USE_WORKSHOP_TREE:   # Forschungstisch: Werkstättenbaum im Fenster des Talentbaums
		close_menus()
		if rtree_panel == null:
			rtree_panel = Control.new()
			rtree_panel.set_script(preload("res://scripts/skill_tree.gd"))
			rtree_panel.research = true
			rtree_panel.icon_fn = model_icon
			add_child(rtree_panel)
		rtree_panel.refresh()
		move_child(rtree_panel, -1)
		rtree_panel.show()
		Game.set_ui_open(true)
		return
	if not SHOW_RESEARCH_TABLE:   # Forschung steht jetzt im Buch des Wissens
		toggle_book()
		return
	close_menus()
	if research_panel == null:
		research_panel = _panel(860, 640)
		var rsc := ScrollContainer.new()   # mehr Forschungen als Platz: scrollen
		rsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		research_panel.add_child(rsc)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 6)
		rsc.add_child(v)
		var title := _title("Research", 30, v)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_color_override("font_color", Color(0.7, 0.8, 1.0))
		research_list = VBoxContainer.new()
		research_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		research_list.add_theme_constant_override("separation", 6)
		v.add_child(research_list)
	_refresh_research()
	research_panel.show()
	Game.set_ui_open(true)


## Je Kategorie ein schmaler Block: nur die nächste Stufe, darunter die Rohstoffe zum Einzahlen.
func _refresh_research() -> void:
	for c in research_list.get_children():
		research_list.remove_child(c)
		c.queue_free()
	for cat in Game.RESEARCH_TREE:
		_research_block(cat, research_list)


## Eine Forschungs-Kategorie: nächste Stufe, Knopf und Rohstoffe zum Einzahlen.
func _research_block(cat: String, parent: Control) -> void:
	var chain: Array = Game.RESEARCH_TREE[cat]
	var id: String = Game.research_next(cat)
	var known := chain.filter(func(x): return Game.research_known(x)).size()
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.22)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(7)
	box.add_theme_stylebox_override("panel", sb)
	parent.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	box.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	var cl := _label("%s · %s" % [cat, "done" if id == "" else "Level %d/%d" % [mini(known + 1, chain.size()), chain.size()]], 15, top)
	cl.add_theme_color_override("font_color", Color(0.7, 0.8, 1.0))
	cl.custom_minimum_size.x = 190
	if id == "":
		_label("✓ Everything researched", 17, top).add_theme_color_override("font_color", Color(0.6, 1, 0.6))
		return
	var r: Dictionary = Game.RESEARCH[id]
	var head := _label(r.name, 18, top)
	head.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var owed := Game.research_owed(id)
	if Game.research_active == id:
		_label("researching ... %d s" % ceili(Game.research_left), 16, top).add_theme_color_override("font_color", Color(0.7, 0.85, 1))
	else:
		var b := Button.new()
		b.text = "Research"
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 15)
		b.disabled = Game.research_active != "" or not owed.is_empty()
		b.tooltip_text = "The scholar is already researching something else" if Game.research_active != "" else ("Pay in all resources first" if not owed.is_empty() else "")
		var k: String = id
		b.pressed.connect(func(): _do_research(k))
		top.add_child(b)
	var d := _label(r.desc, 13, v)
	d.modulate.a = 0.8
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if Game.research_active == id:
		return
	var res := HBoxContainer.new()
	res.add_theme_constant_override("separation", 6)
	v.add_child(res)
	for item in Game.research_cost(id):
		var need: int = Game.research_cost(id)[item]
		var paid: int = need - int(owed.get(item, 0))
		var nm := "Gold" if item == "gold" else Game.item_name(item)
		var have: int = Game.money if item == "gold" else Game.count(item)
		var rb := Button.new()
		rb.focus_mode = Control.FOCUS_NONE
		rb.add_theme_font_size_override("font_size", 13)
		if paid >= need:
			rb.text = "✓ %s %d/%d" % [nm, need, need]
			rb.disabled = true
		else:
			rb.text = "+ %s %d/%d" % [nm, paid, need]
			rb.disabled = have <= 0
			rb.tooltip_text = "You have %d – pay in %d" % [have, mini(have, need - paid)]
		var kk: String = id
		var it: String = item
		rb.pressed.connect(func(): _pay_research(kk, it))
		res.add_child(rb)


func _pay_research(id: String, item: String) -> void:
	if Game.pay_research(id, item) > 0:
		Sfx.ui("coin", -6.0)
		Game.inventory_changed.emit()
	_refresh_research_views()


func _do_research(id: String) -> void:
	if Game.research_active != "" or not Game.research_owed(id).is_empty():
		return
	var w := get_tree().current_scene
	if w and not w.has_method("start_research"):
		w = Net.world()
	if w:
		w.start_research(id)
	_refresh_research_views()


func _refresh_research_views() -> void:
	if research_panel and research_panel.visible:
		_refresh_research()
	if book_panel and book_panel.visible:
		_refresh_book()


# ------------------------------------------------------------ Wirtschaftsgebäude (E): Produktionsart und Inventar
var bld_panel: PanelContainer
var bld_list: VBoxContainer
var bld_site: Node
var bld_tick := 0.0
const WorkerScript := preload("res://scripts/worker.gd")


## Name unter einem Bild: lange Namen kleiner und auf zwei Zeilen statt abgeschnitten.
func _caption(text: String, y: float, b: Control) -> Label:
	var l := _label(text, 13 if tr(text).length() < 14 else 11, b)
	_place(l, Control.PRESET_TOP_WIDE, -2, y, 2, y + 28)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("line_spacing", -4)
	l.max_lines_visible = 2
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Runder Platz mit Bild, wie im Baumenü. state: "on" (gewählt), "" (da) oder "off" (fehlt).
func _round(id: String, caption: String, state := "", count := "", on_click := Callable()) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(104, 96)
	Village.glow(b)
	b.draw.connect(func():
		b.draw_circle(Vector2(52, 36), 33, Color(0.42, 0.31, 0.17) if state == "on" else (Color(0.33, 0.25, 0.16) if state == "" else Color(0.19, 0.145, 0.105)))
		b.draw_arc(Vector2(52, 36), 33, 0, TAU, 48, Color(1.0, 0.8, 0.4) if state == "on" else (Color(0.62, 0.48, 0.28) if state == "" else Color(0.34, 0.27, 0.19)), 3.0 if state == "on" else 1.5, true))
	if id != "":
		var ic := Control.new()
		ic.position = Vector2(30, 14)
		ic.scale = Vector2(0.92, 0.92)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.modulate.a = 0.38 if state == "off" else 1.0
		ic.draw.connect(_draw_icon.bind(ic, id))
		b.add_child(ic)
	if count != "":
		var nl := _label(count, 15, b)
		_place(nl, Control.PRESET_TOP_LEFT, 62, 46, 100, 70)
		nl.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.04))
		nl.add_theme_constant_override("outline_size", 6)
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cl := _caption(caption, 72, b)
	cl.modulate.a = 0.55 if state == "off" else 1.0
	cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.disabled = not on_click.is_valid()
	if on_click.is_valid():
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(on_click)
	return b


## Waren als kleine Bilder mit Menge; have: dahinter, wie viel davon da ist (rot, wenn es nicht reicht).
func _icons(parent: Node, d: Dictionary, have := false) -> void:
	for k in d:
		var ic := Control.new()
		ic.custom_minimum_size = Vector2(32, 30)
		ic.tooltip_text = Game.item_name(k)
		ic.draw.connect(func():
			ic.draw_set_transform(Vector2(2, 1), 0.0, Vector2(0.6, 0.6))
			_draw_icon(ic, k))
		parent.add_child(ic)
		var n := Game.count(k)
		var l := _label("%d / %d" % [n, d[k]] if have else str(d[k]), 16, parent)
		if have:
			l.add_theme_color_override("font_color", Color(0.62, 0.88, 0.54) if n >= d[k] else Color(1.0, 0.48, 0.4))


## Person als kleines Bildnis mit Namen; leer = freier Platz.
func _person(w: Node, caption: String, on_click := Callable(), on := false) -> Button:
	var b := _round("", caption, "on" if on else ("" if w else "off"), "", on_click)
	if w:
		var pic := Village.portrait(w.job, 62, w.worker_name)
		pic.position = Vector2(21, 5)
		b.add_child(pic)
	return b


func _bar(parent: Node, v: float, wide: float) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(wide, 18)
	c.draw.connect(func():
		c.draw_line(Vector2(5, 11), Vector2(wide - 5, 11), Color(1, 1, 1, 0.13), 10.0)
		if v > 0.0:
			c.draw_line(Vector2(5, 11), Vector2(5 + (wide - 10) * clampf(v, 0.0, 1.0), 11), Village.tone(v).lightened(0.18), 10.0))
	parent.add_child(c)


func _centered(text: String, size: int, col := Color(0.98, 0.92, 0.8)) -> void:
	var l := _label(text, size, bld_list)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", col)


func _bld_items(d: Dictionary) -> String:
	var parts := []
	for k in d:
		parts.append("%d %s" % [d[k], Game.item_name(k)])
	return ", ".join(PackedStringArray(parts))


## Arbeiter, die gerade in diesem Gebäude arbeiten (Beruf passt, nächstes Gebäude seiner Art).
func _bld_workers(s: Node) -> Array:
	return get_tree().get_nodes_in_group("workers").filter(func(w):
		return w.job in WorkerScript.PROD and WorkerScript.job_for(s.id) == w.job and w.is_alive() and w._prod_site() == s)


func open_building(s: Node) -> void:
	if s.inv:   # Werkstätten: Fenster mit Fächern
		open_store(s)
		return
	close_menus()
	bld_site = s
	if bld_panel == null:
		bld_panel = _panel(1000, 640)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		bld_panel.add_child(v)
		bld_list = VBoxContainer.new()
		bld_list.add_theme_constant_override("separation", 8)
		bld_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sc := ScrollContainer.new()
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.add_child(bld_list)
		v.add_child(sc)
		_label("Esc: close", 13, v).modulate.a = 0.6
	_refresh_building()
	bld_panel.show()
	_over_hotbar(bld_panel, 1130 if s.id == "big_house" else 1000, 470 if s.id in Game.HOUSE_BEDS else 640)
	Game.set_ui_open(true)


## Der Bestand hat sich geändert (Host, Mitspieler): offenes Fenster auffrischen.
func herd_changed(s: Node) -> void:
	if bld_panel and bld_panel.visible and bld_site == s:
		_refresh_building()


## Bauernhof-Fenster: Hühner und Schafe füttern, schlachten, Eier und Wolle holen.
func _stock_page(s: Node) -> void:
	var st: Node = s.get_node("Stock")
	st.survey()
	if st.area > 0:
		_centered("Pasture: %d m², %d m² free" % [st.area, maxi(0, floori(st.free_area()))], 16, Color(1, 0.75, 0.45) if st.free_area() < 0.0 else Color(0.98, 0.92, 0.8))
	else:
		_centered("No pasture yet. Build a closed ring of Animal Fence near the farmhouse; the bigger the area, the more animals fit in.", 16, Color(1, 0.75, 0.45))
	var both := HBoxContainer.new()
	both.alignment = BoxContainer.ALIGNMENT_CENTER
	both.add_theme_constant_override("separation", 50)
	bld_list.add_child(both)
	for k in st.KINDS:   # je Tierart: Bild, wie voll die Weide ist, was bereitliegt
		var d: Dictionary = st.KINDS[k]
		var kind: String = k
		var n: int = st.count(k)
		var full: int = n + st.room_for(k)
		var v := VBoxContainer.new()
		v.custom_minimum_size.x = 300
		v.add_theme_constant_override("separation", 6)
		both.add_child(v)
		var pic := TextureRect.new()
		pic.texture = load("res://assets/ui/faces/%s.png" % k)
		pic.custom_minimum_size = Vector2(300, 120)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.modulate = Color.WHITE if n > 0 else Color(0.35, 0.3, 0.27)
		v.add_child(pic)
		var nl := _label("%s  %d / %d" % [tr(d.name), n, full], 18, v)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(row)
		var good := int(st.herd().get(d.good, 0))
		row.add_child(_round(d.good, "Collect" if good > 0 else Game.item_name(d.good), "on" if good > 0 else "off", str(good) if good > 0 else "", func():
			var got: Dictionary = st.collect()
			for x in got:
				Game.add_item(x, got[x])
			_refresh_building()))
		var m := _round("meat", "Slaughter", "" if n > 0 else "off", "", func():
			if st.change(kind, -1):
				for it in d.meat:
					Game.add_item(it, d.meat[it])
			_refresh_building())
		m.tooltip_text = _bld_items(d.meat)
		m.disabled = n <= 0
		row.add_child(m)
	var fh := HBoxContainer.new()   # Futter: Balken und Nachfüllen
	fh.alignment = BoxContainer.ALIGNMENT_CENTER
	fh.add_theme_constant_override("separation", 12)
	bld_list.add_child(fh)
	_label("Feed", 17, fh)
	_bar(fh, st.feed() / st.FEED_MAX, 240)
	var fb := Button.new()
	fb.text = "Add wheat (you have %d)" % Game.count("wheat")
	fb.focus_mode = Control.FOCUS_NONE
	fb.disabled = Game.count("wheat") <= 0 or st.feed() > st.FEED_MAX - 1.0
	fb.pressed.connect(func():
		var n: int = st.add_feed(mini(10, Game.count("wheat")))
		Game.remove_items({"wheat": n})
		_refresh_building())
	fh.add_child(fb)
	_centered("Catch wild chickens and sheep with a throwing net, pick them up with [E] and set them down on the pasture.", 14, Color(0.78, 0.72, 0.62))
	_centered("A chicken needs 1.5 m² of pasture, a sheep 4 m². Fed animals give eggs and wool; two or more of a kind have young. A farmer brings wheat from the food storage and collects.", 14, Color(0.78, 0.72, 0.62))


## Hausfenster: Bewohner, Möbel (einfache Häuser nur einfache Stücke) und Ausbau.
func _house_page(s: Node) -> void:
	var top: int = Game.FURN_TIER[s.id]
	var cozy: int = s.furn_mood()
	_centered(s.get_parent().hood.words(s.global_position), 15)
	var page := bld_list   # links die Leute und der Ausbau, rechts die Möbel
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 24)
	page.add_child(split)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 340
	left.add_theme_constant_override("separation", 8)
	split.add_child(left)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(right)
	_house_left(s, left)
	bld_list = right
	_house_furniture(s, top, cozy)
	bld_list = page


func _house_left(s: Node, left: VBoxContainer) -> void:
	var page := bld_list
	bld_list = left
	var w: Node = s.get_parent()
	var to: String = w.HOUSE_NEXT.get(s.id, "")
	var chain := HBoxContainer.new()   # die drei Hausstufen, verbunden bis zur jetzigen
	chain.alignment = BoxContainer.ALIGNMENT_CENTER
	chain.add_theme_constant_override("separation", 0)
	bld_list.add_child(chain)
	var here: int = Game.FURN_TIER[s.id]
	for id: String in Game.HOUSE_BEDS:
		var step: int = Game.FURN_TIER[id]
		if step > 1:
			var line := Control.new()
			line.custom_minimum_size = Vector2(8, 96)
			line.draw.connect(func(): line.draw_line(Vector2(-19, 36), Vector2(27, 36), Color(1.0, 0.8, 0.4) if step <= here else Color(0.4, 0.31, 0.2), 4.0, true))
			chain.add_child(line)
		var r := _round(id, Game.BLUEPRINTS[id].name, "on" if step == here else ("" if step < here else "off"))
		r.tooltip_text = tr("Beds: %d") % Game.HOUSE_BEDS[id]
		chain.add_child(r)
	var row := GridContainer.new()   # Bewohner: je Bett ein Platz
	row.columns = mini(int(Game.HOUSE_BEDS[s.id]), 2)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bld_list.add_child(row)
	var folk: Array = s.hut_residents()
	for i in maxi(folk.size(), int(Game.HOUSE_BEDS[s.id])):
		var who: Node = folk[i] if i < folk.size() else null
		row.add_child(_person(who, who.worker_name if who else "free bed", open_worker.bind(who) if who else Callable()))
	if to == "":
		bld_list = page
		return
	if not to in Game.blueprints:
		_centered("You cannot build the next stage yet.", 14, Color(0.78, 0.72, 0.62))
		bld_list = page
		return
	var uh := HBoxContainer.new()   # Ausbau: Kosten, Knopf
	uh.alignment = BoxContainer.ALIGNMENT_CENTER
	uh.add_theme_constant_override("separation", 14)
	bld_list.add_child(uh)
	var cg := GridContainer.new()
	cg.columns = 4
	cg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icons(cg, w.house_upgrade_cost(s), true)
	uh.add_child(cg)
	var up := Button.new()
	up.focus_mode = Control.FOCUS_NONE
	up.text = "Upgrade"
	up.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var block: String = w.upgrade_blocker(s)
	up.disabled = block != ""
	up.pressed.connect(func():
		var err: String = w.upgrade_house(s)
		if err != "":
			Game.notify(err)
		else:
			close_menus())
	uh.add_child(up)
	if block != "":
		_centered(block, 15, Color(1, 0.6, 0.45))
	bld_list = page


## Möbel: je Art eine Reihe von einfach bis fein.
func _house_furniture(s: Node, top: int, cozy: int) -> void:
	_centered("Furniture: %+d happiness (at most +%d)" % [cozy, top * Game.FURNITURE.size()], 17, Color(1, 0.6, 0.45) if cozy < 0 else Color(0.7, 0.92, 0.6))
	if cozy < 0:
		_centered("Too little furniture – the residents expect at least half of what fits in here.", 14, Color(0.78, 0.72, 0.62))
	var cols := HBoxContainer.new()   # je Art eine Reihe: einfach bis fein
	cols.alignment = BoxContainer.ALIGNMENT_CENTER
	cols.add_theme_constant_override("separation", 26)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 34)
	cols.add_child(grid)
	bld_list.add_child(cols)
	for kind: String in Game.FURNITURE:
		var now: String = s.furn().get(kind, "")
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		grid.add_child(v)
		_label(kind, 15, v).add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 0)
		v.add_child(h)
		for i in top:
			var it: String = Game.FURNITURE[kind][i]
			var on: bool = it == now
			var n := Game.count(it)
			var b := _round(it, Game.item_name(it), "on" if on else ("" if n > 0 else "off"), "✓" if on else ("" if n == 0 else "×%d" % n), func():
				if not is_instance_valid(s):
					return
				if on:
					s.set_furn(kind, "")
				elif Game.count(it) > 0:
					s.set_furn(kind, it)
					Sfx.play("hit_wood", s.global_position + Vector3.UP, -6.0)
				_refresh_building())
			b.disabled = not on and n <= 0
			b.tooltip_text = "%s\n%s" % [tr(Game.item_name(it)), tr("Click: take it out" if on else ("Click: put it up" if n > 0 else "Make it at the workbench"))]
			h.add_child(b)
	_centered("Furniture is made at the workbench. " + ("Better pieces only fit into a bigger house." if top < 3 else "Only the finest is good enough for a town house."), 14, Color(0.78, 0.72, 0.62))


func _refresh_building() -> void:
	if bld_list == null or not is_instance_valid(bld_site):
		return
	for c in bld_list.get_children():
		bld_list.remove_child(c)
		c.queue_free()
	var s := bld_site
	var title := _label(Game.BLUEPRINTS[s.id].name, 24, bld_list)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	if s.id == "farmhouse":
		_stock_page(s)
		return
	if s.id in Game.HOUSE_BEDS:
		_house_page(s)
		return


## Werkstatt-Fenster über den Fächern: was sie macht, wer hier arbeitet, freie Leute gleich einteilen.
func _workshop_head(s: Node) -> void:
	if s.has_node("Works"):
		var st := _label(s.get_node("Works").state(), 16, store_box)
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if s.id == "smokehouse" or s.id.ends_with("mill"):
			_label("2 raw pieces → 1 smoked, 1 wood lasts for 4" if s.id == "smokehouse" else "1 wheat → 1 flour (flour gives three times as much bread)", 14, store_box).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:   # Produktionsarten: anklicken stellt um
		var cur: String = WorkerScript.recipe_of(s)[0]
		var rr := HBoxContainer.new()
		rr.alignment = BoxContainer.ALIGNMENT_CENTER
		rr.add_theme_constant_override("separation", 24)
		store_box.add_child(rr)
		for m in WorkerScript.recipes_for(s.id):
			var key: String = m[0]
			var v := VBoxContainer.new()
			v.add_theme_constant_override("separation", 0)
			rr.add_child(v)
			var pick := _round(m[3].keys()[0], m[1], "on" if key == cur else "", "×%d" % m[3].values()[0], func():
				s.set_mode(key)
				Sfx.ui("ui_click")
				_build_store())
			pick.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			v.add_child(pick)
			var from := HBoxContainer.new()
			from.alignment = BoxContainer.ALIGNMENT_CENTER
			v.add_child(from)
			_label("from", 13, from).modulate.a = 0.6
			_icons(from, m[2])
	var job: String = WorkerScript.job_for(s.id)
	var ws := _bld_workers(s)
	var row := HBoxContainer.new()   # wer hier arbeitet, daneben freie Leute zum Einteilen
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	store_box.add_child(row)
	for w in ws:
		var p := _person(w, w.worker_name, open_worker.bind(w))
		p.tooltip_text = "%s – %s" % [tr(WorkerScript.JOB_NAMES[job]), tr(w.activity())]
		row.add_child(p)
	if ws.is_empty():
		row.add_child(_person(null, "nobody"))
	for w in get_tree().get_nodes_in_group("workers").filter(func(x): return x.is_alive() and (x.job == "craft" or x.job == "" and x.job_lock_h() <= 0.0)).slice(0, 4):
		var b := _person(w, "+ " + w.worker_name, func():
			if is_instance_valid(w) and is_instance_valid(s) and w.set_job(job, true, true):
				w.set_area({"site": [s.cells[0].x, s.cells[0].y, s.cells[0].z]})
				Sfx.ui("ui_click")
			_build_store())
		b.tooltip_text = "Works here from now on"
		b.modulate = Color(1, 1, 1, 0.6)
		row.add_child(b)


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
		var title := _label("Worker Trader", 24, v)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
		shop_list = VBoxContainer.new()
		shop_list.add_theme_constant_override("separation", 10)
		shop_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sc := ScrollContainer.new()   # viele Angebote: scrollen statt unter die Leiste zu rutschen
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.add_child(shop_list)
		v.add_child(sc)
		_label("New workers wait at the campfire · Job and equipment: E on the worker or G · Esc: close", 13, v).modulate.a = 0.6
	_refresh_shop()
	var vh := get_viewport().get_visible_rect().size.y
	var h := minf(660.0, vh - 150.0)   # Platz für die Leiste unten lassen
	shop_panel.offset_top = -h / 2 - 40
	shop_panel.offset_bottom = h / 2 - 40
	shop_panel.move_to_front()   # über Leiste und Anzeigen, sonst schlucken sie die Klicks
	shop_panel.show()
	Game.set_ui_open(true)


func _refresh_shop() -> void:
	for c in shop_list.get_children():
		shop_list.remove_child(c)
		c.queue_free()
	var purse := HBoxContainer.new()
	purse.add_child(_coin(22))
	_label("%d" % Game.money, 19, purse).add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	shop_list.add_child(purse)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	shop_list.add_child(grid)
	for i in shop_merchant.offers.size():
		var o: Dictionary = shop_merchant.offers[i]
		var tile := PanelContainer.new()
		tile.custom_minimum_size = Vector2(250, 0)
		tile.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		grid.add_child(tile)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 3)
		tile.add_child(v)
		var top := HBoxContainer.new()
		v.add_child(top)
		top.add_theme_constant_override("separation", 8)
		top.add_child(Village.portrait("", 58, o.name))
		var nl := _label(o.name, 19, top)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.add_theme_color_override("font_color", Color(1, 0.92, 0.75))
		var coin := _coin(18)
		coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(coin)
		var pl := _label(str(o.price), 18, top)
		pl.add_theme_color_override("font_color", Color(1, 0.82, 0.3))
		for k in shop_merchant.STAT_KEYS:
			var r := HBoxContainer.new()
			r.add_theme_constant_override("separation", 6)
			v.add_child(r)
			r.add_child(_stat_icon(k))
			var sl := _label(String(STAT_LONG.get(k, k)).get_slice(" (", 0), 13, r)   # kurz: Kacheln passen nebeneinander
			sl.tooltip_text = STAT_LONG.get(k, k)
			sl.mouse_filter = Control.MOUSE_FILTER_PASS
			sl.custom_minimum_size.x = 106
			sl.modulate.a = 0.85
			var dots := _dots(o.stats[k], 4.6)
			dots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			r.add_child(dots)
		var buy := Button.new()
		buy.text = "Buy"
		buy.custom_minimum_size = Vector2(0, 32)
		buy.focus_mode = Control.FOCUS_NONE
		var no_hut: bool = shop_merchant.get_parent().free_huts() <= 0
		buy.disabled = Game.money < o.price or no_hut
		if no_hut:
			buy.text = "No free house"
			buy.tooltip_text = "Every worker needs their own hut. Build one first."
		buy.pressed.connect(func():
			if shop_merchant.buy(i):
				_refresh_shop())
		v.add_child(buy)
	# Baupläne für Belagerungsgeschütze
	var plans: Array = shop_merchant.plan_offers()
	if not plans.is_empty():
		_label("Blueprints", 17, shop_list)
		var ph := HBoxContainer.new()
		ph.add_theme_constant_override("separation", 10)
		shop_list.add_child(ph)
		for p in plans:
			var pid: String = p.id
			var pb := _round(p.id, Game.BLUEPRINTS[p.id].name, "" if Game.money >= p.price else "off", "", func():
				if shop_merchant.buy_plan(pid):
					_refresh_shop())
			pb.disabled = Game.money < p.price
			var pv := VBoxContainer.new()
			pv.add_child(pb)
			var pp := HBoxContainer.new()
			pp.alignment = BoxContainer.ALIGNMENT_CENTER
			pp.add_child(_coin(16))
			_label(str(p.price), 15, pp)
			pv.add_child(pp)
			ph.add_child(pv)


func _refresh_inventory() -> void:
	_fit_inv_panel.call_deferred()
	for c in inv_grid.get_children():
		c.queue_free()
	# feste Plätze (scripts/piles.gd): neue Sachen auf den ersten freien Platz, weg ist weg; per Ziehen tauschen
	Piles.sync()
	for i in Game.inv_order.size():
		var id: String = Game.inv_order[i]
		var t := _tile(id, Piles.amount(i), false, i)
		t.set_drag_forwarding(
			_inv_drag.bind(t, id, i) if id != "" else Callable(),
			func(_p, d): return d is Dictionary and d.has("id") and (d.has("inv") or d.has("from") or d.has("gear")),
			func(_p, d): _drop_on_inv(i, d))
		inv_grid.add_child(t)
	var cw := Game.carried_weight()
	inv_info.tooltip_text = Game.clock_text
	inv_info.mouse_filter = Control.MOUSE_FILTER_PASS
	var today := "    " + clock.text.replace("\n", "  ·  ")
	inv_info.text = "Gold: %d    Weight: %.1f kg (no limit)" % [Game.money, cw] if Game.cheat_carry else "Gold: %d    Weight: %.1f / %.0f kg%s" % [Game.money, cw, Game.carry_max(), "  (too heavy – slower)" if cw > Game.carry_max() else ""]
	inv_info.text = tr(inv_info.text) + today
	_build_player_gear()
	inv_char.refresh()
	inv_items.visible = inv_tab == "items"
	inv_skills.visible = inv_tab == "skills"
	if inv_tab == "skills":
		_build_skills()
		inv_hint.text = ""
	else:
		inv_hint.text = ""
	inv_hint.visible = inv_hint.text != ""   # leere Zeile nimmt sonst Platz weg


func _inv_drag(_p: Vector2, t: Control, id: String, slot: int) -> Variant:
	var d = _drag_data(t, id, -1)
	if d:
		d["inv"] = true
		d["slot"] = slot
	return d


## Auf einen Inventarplatz gezogen: Plätze tauschen, gleiche Sorte vereinen (aus der Hotbar: dorthin zurücklegen).
func _drop_on_inv(i: int, d: Dictionary) -> void:
	var id: String = d.id
	if d.has("gear"):
		Game.unequip_player(d.gear)
	elif d.has("from"):
		Game.clear_hotbar_slot(d.from)
	Piles.sync()
	var from: int = d.get("slot", Piles.main_slot(id))
	if from >= 0 and i < Game.inv_order.size():   # -1: Bauplan aus der Hotbar, nur der Platz wurde geleert
		Piles.move(from, i)
	_refresh_inventory()


var demolish_ring: Control
var _demolish_k := 0.0


func set_demolish(k: float) -> void:
	if is_equal_approx(k, _demolish_k):
		return
	_demolish_k = k
	if demolish_ring:
		demolish_ring.queue_redraw()


## Eine Inventarkachel: Symbol, Name, Anzahl oben rechts.
## small: kleine Kachel ohne Namen (Name im Tooltip), z. B. im Opferaltar.
func _tile(id: String, amount: int, small := false, slot := -1) -> Panel:
	var t := Panel.new()
	t.custom_minimum_size = Vector2(66, 66) if small else Vector2(92, 92)
	var filled := id != ""
	t.add_theme_stylebox_override("panel", _style(Color(0.2, 0.16, 0.11) if filled else Color(0.13, 0.11, 0.08, 0.8), Color(0.5, 0.4, 0.25) if filled else Color(0.25, 0.2, 0.14)))
	if not filled:
		return t
	t.tooltip_text = Game.item_name(id) + _armor_tip(id) + _wand_tip(id)
	if slot >= 0:
		t.tooltip_text += "\nQ: drop one" + ("  ·  Right click: halve the stack" if amount > 1 else "")
		t.set_meta("slot", slot)
		t.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
				Piles.split(slot)
				_refresh_inventory())
	t.set_drag_forwarding(func(_p): return _drag_data(t, id, -1), Callable(), Callable())
	t.gui_input.connect(func(ev):
		# Shift+Linksklick: auf den ersten freien Hotbarplatz
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and ev.shift_pressed:
			if Game.player_gear.has(Game.gear_slot(id)) or id in Game.RINGS:   # Rüstung und Ringe: gleich anlegen
				Game.equip_player(id)
				_refresh_inventory()
			else:
				if slot >= 0 and (id in Game.hotbar or "" in Game.hotbar):
					Piles.to_hotbar(slot)
				Game.quick_to_hotbar(id)
				_refresh())
	var icon := Control.new()
	_place(icon, Control.PRESET_CENTER_TOP, -24, 10, 24, 58)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(func():
		_draw_icon(icon, id)
		_draw_wear(icon, id))
	t.add_child(icon)
	if small:
		_place(icon, Control.PRESET_CENTER, -24, -22, 24, 26)
		if id not in Game.TOOLS:
			var sn := _label(str(amount), 14, t)
			sn.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			_place(sn, Control.PRESET_TOP_RIGHT, -40, 0, -4, 20)
		return t
	var name_l := Label.new()
	name_l.text = Game.item_name(id)
	var fs := 12
	while fs > 8 and UiStyle.body_font().get_string_size(tr(name_l.text), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > 86.0:
		fs -= 1   # lange Namen kleiner statt abgeschnitten
	name_l.add_theme_font_size_override("font_size", fs)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(name_l, Control.PRESET_BOTTOM_WIDE, 2, -24, -2, -4)
	t.add_child(name_l)
	if id not in Game.TOOLS or amount > 1:
		var n := _label(str(amount), 18, t)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_place(n, Control.PRESET_TOP_RIGHT, -50, 2, -6, 26)
	return t


## Q im Inventar: ein Stück von dem, worauf die Maus zeigt (Rucksack oder Hotbar), fallen lassen.
func drop_one(m := get_viewport().get_mouse_position()) -> void:
	for t in inv_grid.get_children():
		if t.has_meta("slot") and not t.is_queued_for_deletion() and t.get_global_rect().has_point(m):
			var i: int = t.get_meta("slot")
			_drop_to_ground({"id": Game.inv_order[i], "slot": i, "n": 1})
			return
	for i in hotbar_slots.size():
		if Game.count(Game.hotbar[i]) > 0 and hotbar_slots[i].get_global_rect().has_point(m):
			_drop_to_ground({"id": Game.hotbar[i], "from": i, "n": 1})
			return


## Aus dem Inventar (oder der Hotbar) neben das Fenster gezogen: der Stapel (oder d.n Stück) fällt vor den Spieler.
func _drop_to_ground(d: Dictionary) -> void:
	var id: String = d.id
	if d.has("from") and id != "beam" and (Game.BLUEPRINTS.has(id) and not Game.BLUEPRINTS[id].has("item")):
		Game.clear_hotbar_slot(d.from)   # Bauplan in der Hotbar: nur den Platz leeren
		_refresh_inventory()
		return
	var pile := Piles.amount(d.slot) if d.has("slot") else (Piles.main_amount(id) if d.has("from") else Game.count(id))
	var n := mini(d.get("n", pile), pile)
	if n <= 0 or id == "gold":
		return
	var w = get_tree().current_scene
	if w == null or not w.has_method("drop_items"):
		w = Net.world()
	if w == null or w.player == null:
		return
	var wr := 0.0
	if n >= Game.count(id):   # das letzte Stück fällt: seine Abnutzung geht mit
		wr = Game.pack_wear(id)
		Game.wear.erase(id)
		Game.wand_wear.erase(id)
	if d.has("slot"):
		Piles.take(d.slot, n)
	Game.remove_items({id: n})
	if d.has("from") and n >= pile:
		Game.clear_hotbar_slot(d.from)
	var pl: Node3D = w.player
	var fwd: Vector3 = -pl.global_transform.basis.z
	fwd.y = 0
	w.drop_items(pl.global_position + fwd.normalized() * 1.2 + Vector3.UP * 0.8, {id: n}, true, wr)
	_refresh_inventory()


## Startet das Ziehen eines Gegenstands (from = Hotbarplatz oder -1 fürs Inventar).
func _drag_data(src: Control, id: String, from: int) -> Variant:
	if id == "":
		return null
	var prev: Control
	if Game.BLUEPRINTS.has(id) and id != "beam":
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
	if d.has("store"):   # aus dem offenen Lager gleich in die Hotbar
		_store_take(d.store, -1)
		if Game.count(d.id) > 0:
			Game.set_hotbar_slot(idx, d.id)
		return
	if d.has("from"):
		Game.swap_hotbar(d.from, idx)
	else:
		if d.has("slot"):
			Piles.to_hotbar(d.slot)
		Game.set_hotbar_slot(idx, d.id)


## Einfache gezeichnete Symbole für die Rohstoffe.
## Werkzeuge, Waffen und Bauwerke mit eigenem Modell: gerenderte Bilder der Modelle
## (tests/make_icons.tscn rendert sie nach assets/icons).
const MODEL_ICONS := ["fence", "nail", "sapling", "pitch_nose", "pitch_bucket", "ring_strength", "ring_guard", "ring_archer", "ring_swift", "ring_life", "ring_stamina", "ring_gold", "ring_king", "ring_frost", "ring_hearth", "ring_oasis",
	"key_t1", "key_t2", "key_t3", "key_d1", "key_d2", "key_d3", "iron_helmet", "armor", "iron_legs", "iron_boots", "chief_helmet", "egg", "fried_egg", "mushroom_soup", "cooked_fish", "wool", "dirt", "feather", "path", "fishing_rod", "fine_rod", "throw_net", "treasure_map", "shield", "heal_staff", "stable", "campfire", "heal_potion", "mana_potion", "bucket", "water_bucket", "pitch_bucket_full", "hoe", "shovel", "crossbow", "stone_gate", "farmhouse", "brazier", "railing", "stairs", "rope_bridge", "hoarding", "stone_pile", "round_tower", "platform", "beam", "bracket", "wall_step", "stone_ball", "wheat", "seed_wheat", "carrot", "seed_carrot", "potato", "seed_potato", "nail", "fire_arrow", "fur_helmet", "fur_vest", "fur_legs", "fur_boots", "copper_helmet", "copper_armor", "copper_legs", "copper_boots", "meat", "cooked_meat", "bridge", "sawmill", "stonemason", "arrow_workshop", "ammo_depot", "ak47", "hand_axe", "wood_axe", "wood_pickaxe", "forge", "research_table", "axe", "iron_axe", "pickaxe", "iron_pickaxe", "sword", "iron_sword", "bow",
	"windmill", "watermill", "pit_trap", "net_trap", "log_trap", "crystal", "crystal_lamp", "smokehouse", "beehives", "drawbridge", "flour", "smoked_meat", "smoked_fish", "honey", "wax", "candle", "straw_bed", "wood_bed", "canopy_bed", "stump_table", "dining_table", "feast_table", "stick_shelf", "clothes_chest", "wardrobe", "hide_rug", "wool_carpet", "chandelier",
	"hut", "house", "big_house", "workbench", "oven", "watchtower", "catapult", "cannon", "wall_crossbow", "crossbow_tower", "archer_tower", "ballista", "ladder",
	"market_post", "worker_stall", "resource_stall", "arms_stall", "palisade", "well", "storage", "personal_chest", "stone_wall", "rampart", "fish", "stick", "pebble", "wood_block", "dirt_block", "arrow", "feather_arrow",
	"stone_block", "plank", "stone_brick", "bread", "baked_potato", "food_storage", "ammo_box", "gate", "stone", "iron", "copper_bar", "iron_ore", "copper_ore", "torch", "mushroom", "wood", "silver_ore", "silver_bar", "silver_sword", "silver_arrow", "spikes", "wand_arcane", "wand_fire", "wand_frost", "altar", "hide", "pitch", "magic_table", "charcoal_kiln", "foundry", "coal", "cobble", "stone_tip", "anvil"]
static var _model_icon_cache := {}


static func model_icon(id: String) -> Texture2D:
	if not id in MODEL_ICONS:
		return null
	if not _model_icon_cache.has(id):
		var path := "res://assets/icons/%s.png" % id
		_model_icon_cache[id] = load(path) if ResourceLoader.exists(path) else null
		if ICON_DARKEN.has(id) and _model_icon_cache[id] != null:   # zu hell im Inventar: etwas abdunkeln
			var img: Image = _model_icon_cache[id].get_image()
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			for y in img.get_height():
				for x in img.get_width():
					var col := img.get_pixel(x, y)
					img.set_pixel(x, y, Color(col.r * ICON_DARKEN[id], col.g * ICON_DARKEN[id], col.b * ICON_DARKEN[id], col.a))
			_model_icon_cache[id] = ImageTexture.create_from_image(img)
	return _model_icon_cache[id]


const ICON_DARKEN := {"stone": 0.78}


## Zauberstab: Mana und Haltbarkeit als Text für den Tooltip.
static func _wand_tip(id: String) -> String:
	if Game.EDIBLE.has(id):
		return "\nHunger +%d · Health +%d" % [Game.NUTRITION.get(id, 5.0), Game.EDIBLE[id]]
	if Game.POTIONS.has(id):
		return "\nRestores %d health" % Game.POTIONS[id] if id == "heal_potion" else "\nGives every staff you carry %d %% of its mana back" % (Game.POTIONS[id] * 100.0)
	if id not in Game.WANDS or Game.count(id) <= 0:
		return ""
	return "\nMana: %d / %d  (refill it in the sacrificial altar)\nDurability: %d %%" % [roundi(Game.wand_mana(id) * Game.max_wear(id)), Game.max_wear(id), ceili(Game.durability(id) * 100.0)]


## Haltbarkeitsbalken unter einem Werkzeug (nur wenn schon abgenutzt). Zauberstäbe: immer, darunter das Mana in Blau.
func _draw_wear(c: Control, id: String) -> void:
	var f := Game.durability(id)
	if id in Game.WANDS and Game.count(id) > 0:
		c.draw_rect(Rect2(2, 44, 44, 11), Color(0, 0, 0, 0.75))
		c.draw_rect(Rect2(3, 45, 42 * f, 4), Color(1.0 - f, 0.2 + 0.7 * f, 0.15))
		c.draw_rect(Rect2(3, 50, 42 * Game.wand_mana(id), 4), Color(0.3, 0.6, 1.0))
		return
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
	"ring_gold": Color(1.0, 0.95, 0.5), "ring_king": Color(0.6, 0.2, 0.85),
	"ring_frost": Color(0.75, 0.95, 1.0), "ring_hearth": Color(0.95, 0.4, 0.1), "ring_oasis": Color(0.1, 0.75, 0.7)}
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
		"coal":   # schwarze, kantige Brocken mit Glanzkante
			for pb in [[Vector2(16, 32), 1.0], [Vector2(32, 30), 0.9], [Vector2(24, 17), 0.8]]:
				var q: Vector2 = pb[0]
				var k: float = pb[1]
				var poly := PackedVector2Array([q + Vector2(-11, 3) * k, q + Vector2(-6, -8) * k, q + Vector2(7, -7) * k, q + Vector2(11, 2) * k, q + Vector2(3, 8) * k, q + Vector2(-8, 7) * k])
				c.draw_colored_polygon(poly, col)
				c.draw_line(q + Vector2(-6, -8) * k, q + Vector2(7, -7) * k, Color(0.45, 0.45, 0.5), 2)
		"beam":   # langer, vierkantiger Balken
			c.draw_colored_polygon(PackedVector2Array([Vector2(4, 34), Vector2(36, 8), Vector2(44, 14), Vector2(12, 40)]), col)
			c.draw_colored_polygon(PackedVector2Array([Vector2(12, 40), Vector2(44, 14), Vector2(44, 20), Vector2(12, 46)]), dark)
			c.draw_line(Vector2(10, 33), Vector2(36, 12), dark, 1.5)
		"stone_tip":   # drei Pfeilspitzen aus Stein
			for i in 3:
				var o := Vector2(9 + i * 13, 10 + (i % 2) * 8)
				c.draw_colored_polygon(PackedVector2Array([o, o + Vector2(7, 24), o + Vector2(-7, 24)]), col if i != 1 else col.lightened(0.15))
				c.draw_polyline(PackedVector2Array([o, o + Vector2(7, 24), o + Vector2(-7, 24), o]), dark, 1.5)
		"cobble":   # vier flache Pflastersteine
			for i in 4:
				var r := Rect2(6 + (i % 2) * 19, 8 + (i / 2) * 18, 16, 14)
				c.draw_rect(r, dark)
				c.draw_rect(r.grow(-2), col.lightened(0.06 * i))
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
		"iron_ore":
			var ipts := PackedVector2Array([Vector2(6, 38), Vector2(12, 14), Vector2(28, 6), Vector2(42, 18), Vector2(40, 40)])
			c.draw_colored_polygon(ipts, Color(0.47, 0.47, 0.5))
			c.draw_polyline(ipts + PackedVector2Array([ipts[0]]), Color(0.28, 0.28, 0.3), 2)
			for pt in [Vector2(18, 20), Vector2(30, 16), Vector2(24, 30), Vector2(34, 32), Vector2(15, 32)]:
				c.draw_circle(pt, 4, Color(0.62, 0.36, 0.26))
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
			c.draw_rect(Rect2(3, 6, 42, 6), Color(0.62, 0.62, 0.64))   # flache Deckplatte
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
		"hut", "house", "big_house":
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
		"crossbow":   # Schaft schräg, Bogen quer, Sehne
			c.draw_line(Vector2(8, 42), Vector2(38, 10), Color(0.48, 0.32, 0.16), 6)
			c.draw_line(Vector2(14, 14), Vector2(40, 34), Color(0.4, 0.4, 0.43), 4)
			c.draw_line(Vector2(14, 14), Vector2(24, 26), Color(0.9, 0.88, 0.8), 1.5)
			c.draw_line(Vector2(40, 34), Vector2(24, 26), Color(0.9, 0.88, 0.8), 1.5)
			c.draw_rect(Rect2(8, 36, 8, 8), Color(0.3, 0.2, 0.1))
		"bow":
			c.draw_arc(Vector2(14, 24), 22, -PI / 2.4, PI / 2.4, 16, col, 5)
			c.draw_line(Vector2(14 + 22 * cos(PI / 2.4), 24 - 22 * sin(PI / 2.4)), Vector2(14 + 22 * cos(PI / 2.4), 24 + 22 * sin(PI / 2.4)), Color(0.9, 0.88, 0.8), 1.5)
		"arrow":
			c.draw_line(Vector2(6, 42), Vector2(40, 8), col, 3)
			c.draw_colored_polygon(PackedVector2Array([Vector2(42, 4), Vector2(34, 8), Vector2(40, 14)]), Color(0.55, 0.55, 0.57))
			c.draw_line(Vector2(6, 42), Vector2(12, 42), Color(0.9, 0.9, 0.9), 3)
			c.draw_line(Vector2(6, 42), Vector2(6, 36), Color(0.9, 0.9, 0.9), 3)
		"feather":   # zwei weiße Hühnerfedern mit Kiel
			for q in [[Vector2(12, 42), Vector2(34, 6), 1.0], [Vector2(20, 44), Vector2(42, 14), 0.85]]:
				var a: Vector2 = q[0]
				var b: Vector2 = q[1]
				var n := (b - a).orthogonal().normalized()
				var m := a.lerp(b, 0.55)
				c.draw_colored_polygon(PackedVector2Array([a.lerp(b, 0.15), m + n * 6, b, m - n * 5]), Color(0.96, 0.94, 0.88) * q[2])
				c.draw_line(a, b, Color(0.75, 0.7, 0.6), 1.5)
		"feather_arrow":   # Pfeil mit Eisenspitze und weißer Befiederung
			c.draw_line(Vector2(6, 42), Vector2(40, 8), Color(0.62, 0.46, 0.26), 3)
			c.draw_colored_polygon(PackedVector2Array([Vector2(44, 4), Vector2(33, 8), Vector2(40, 15)]), Color(0.7, 0.72, 0.76))
			for k in 2:
				var o := Vector2(k * 4, -k * 4)
				c.draw_colored_polygon(PackedVector2Array([Vector2(6, 42) + o, Vector2(2, 34) + o, Vector2(9, 37) + o]), Color(0.97, 0.95, 0.9))
				c.draw_colored_polygon(PackedVector2Array([Vector2(6, 42) + o, Vector2(14, 46) + o, Vector2(11, 39) + o]), Color(0.9, 0.87, 0.8))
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
		"egg":
			for q in [[Vector2(17, 28), 0.95], [Vector2(31, 27), 1.0], [Vector2(24, 33), 1.05]]:
				var ep := PackedVector2Array()
				for i in 20:
					var ea := TAU * i / 20.0
					ep.append(q[0] + Vector2(cos(ea) * 8.0, sin(ea) * (10.0 if sin(ea) > 0.0 else 13.0)) * q[1])
				c.draw_colored_polygon(ep, Color(0.93, 0.84, 0.72) if q[1] < 1.02 else Color(0.97, 0.92, 0.83))
				ep.append(ep[0])
				c.draw_polyline(ep, Color(0.6, 0.48, 0.36), 1.2)
				c.draw_circle(q[0] + Vector2(-3, -5), 2.0, Color(1, 1, 1, 0.7))
		"fried_egg":
			c.draw_circle(Vector2(24, 27), 19, Color(0.22, 0.2, 0.2))
			c.draw_line(Vector2(36, 14), Vector2(46, 3), Color(0.45, 0.3, 0.17), 5)
			for q in [[Vector2(20, 24), 9.0], [Vector2(28, 31), 9.0], [Vector2(21, 32), 7.0], [Vector2(29, 23), 7.0]]:
				c.draw_circle(q[0], q[1], Color(0.98, 0.97, 0.92))
			for q in [Vector2(20, 24), Vector2(28, 31)]:
				c.draw_circle(q, 4.5, Color(0.97, 0.7, 0.16))
				c.draw_circle(q + Vector2(-1.3, -1.3), 1.4, Color(1, 0.9, 0.55))
		"wool":
			for q in [[Vector2(15, 30), 9.0], [Vector2(33, 30), 9.0], [Vector2(24, 33), 10.0], [Vector2(18, 20), 9.0], [Vector2(30, 20), 9.0], [Vector2(24, 25), 10.0]]:
				c.draw_circle(q[0], q[1] + 1.2, Color(0.66, 0.6, 0.52))
			for q in [[Vector2(15, 30), 9.0], [Vector2(33, 30), 9.0], [Vector2(24, 33), 10.0], [Vector2(18, 20), 9.0], [Vector2(30, 20), 9.0], [Vector2(24, 25), 10.0]]:
				c.draw_circle(q[0], q[1], Color(0.94, 0.91, 0.84))
				c.draw_arc(q[0], q[1] * 0.55, 0.5, 4.2, 12, Color(0.78, 0.72, 0.63), 1.4)
		"hide":
			c.draw_colored_polygon(PackedVector2Array([Vector2(8, 12), Vector2(18, 8), Vector2(30, 8), Vector2(40, 12), Vector2(36, 26), Vector2(42, 40), Vector2(24, 36), Vector2(6, 40), Vector2(12, 26)]), Color(0.6, 0.42, 0.25))
			c.draw_circle(Vector2(24, 22), 6, Color(0.7, 0.52, 0.32))
		"path":   # Platzhalter: vier Pflastersteine von schräg oben
			for k in 4:
				var o := Vector2(6 + (k % 2) * 18, 10 + (k / 2) * 16)
				c.draw_colored_polygon(PackedVector2Array([o + Vector2(4, 0), o + Vector2(18, 0), o + Vector2(14, 13), o + Vector2(0, 13)]), Color(0.62, 0.6, 0.55).darkened(0.08 * (k % 3)))
				c.draw_polyline(PackedVector2Array([o + Vector2(4, 0), o + Vector2(18, 0), o + Vector2(14, 13), o + Vector2(0, 13), o + Vector2(4, 0)]), Color(0.35, 0.33, 0.3), 1.0)
		"fence":   # Platzhalter: zwei Pfosten, zwei Latten
			for x in [10, 36]:
				c.draw_rect(Rect2(x, 8, 5, 34), Color(0.5, 0.35, 0.18))
				c.draw_rect(Rect2(x - 1, 6, 7, 3), Color(0.38, 0.26, 0.13))
			for y in [16, 30]:
				c.draw_rect(Rect2(6, y, 36, 4), Color(0.66, 0.48, 0.27))
		"plank":   # drei gestapelte, gesägte Bretter mit Maserung
			for k in 3:
				var y := 30.0 - k * 9.0
				var x0 := 4.0 + k * 3.0
				c.draw_colored_polygon(PackedVector2Array([Vector2(x0, y), Vector2(x0 + 8, y - 6), Vector2(x0 + 40, y - 6), Vector2(x0 + 32, y)]), Color(0.86, 0.7, 0.46))
				c.draw_rect(Rect2(x0, y, 32, 6), Color(0.7, 0.52, 0.3))
				c.draw_colored_polygon(PackedVector2Array([Vector2(x0 + 32, y), Vector2(x0 + 40, y - 6), Vector2(x0 + 40, y), Vector2(x0 + 32, y + 6)]), Color(0.6, 0.43, 0.24))
				c.draw_line(Vector2(x0 + 6, y - 3), Vector2(x0 + 30, y - 3), Color(0.72, 0.56, 0.34), 1.0)
		"stone_brick":   # zwei sauber behauene Quader
			for q in [[Vector2(6, 22), 1.0], [Vector2(20, 12), 0.85]]:
				var o: Vector2 = q[0]
				var k: float = q[1]
				c.draw_colored_polygon(PackedVector2Array([o, o + Vector2(10, -7) * k, o + Vector2(34, -7) * k, o + Vector2(24, 0) * k]), Color(0.78, 0.78, 0.8))
				c.draw_rect(Rect2(o, Vector2(24, 16) * k), Color(0.6, 0.6, 0.63))
				c.draw_colored_polygon(PackedVector2Array([o + Vector2(24, 0) * k, o + Vector2(34, -7) * k, o + Vector2(34, 9) * k, o + Vector2(24, 16) * k]), Color(0.46, 0.46, 0.49))
		"nail":   # drei geschmiedete Nägel mit Kopf
			for k in 3:
				var x := 12.0 + k * 11.0
				var tip := Vector2(x + 4, 42)
				c.draw_colored_polygon(PackedVector2Array([Vector2(x - 2, 12), Vector2(x + 2, 12), tip]), Color(0.55, 0.56, 0.6))
				c.draw_line(Vector2(x - 1, 12), tip, Color(0.82, 0.84, 0.88), 1.0)
				c.draw_rect(Rect2(x - 4, 8, 8, 4), Color(0.4, 0.4, 0.44))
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
		"fishing_rod", "fine_rod":
			c.draw_line(Vector2(8, 44), Vector2(38, 4), Color(0.5, 0.36, 0.2) if id == "fishing_rod" else Color(0.55, 0.58, 0.62), 3)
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
		"storage", "personal_chest", "ammo_depot", "ammo_box":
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
		"mushroom_soup":   # Holzschale mit dampfender Pilzsuppe
			c.draw_colored_polygon(PackedVector2Array([Vector2(4, 26), Vector2(44, 26), Vector2(38, 40), Vector2(30, 44), Vector2(18, 44), Vector2(10, 40)]), Color(0.55, 0.36, 0.18))
			c.draw_line(Vector2(8, 34), Vector2(40, 34), Color(0.45, 0.29, 0.14), 1.5)
			c.draw_colored_polygon(PackedVector2Array([Vector2(5, 26), Vector2(14, 22), Vector2(34, 22), Vector2(43, 26), Vector2(34, 29), Vector2(14, 29)]), Color(0.72, 0.55, 0.32))
			for q in [[Vector2(18, 25), 4.0], [Vector2(29, 24), 3.5]]:
				c.draw_circle(q[0], q[1], Color(0.62, 0.42, 0.28))
				c.draw_circle(q[0] + Vector2(-1, -1), q[1] * 0.4, Color(0.85, 0.75, 0.6))
			for k in 3:   # Dampf
				var sx := 15.0 + k * 9.0
				c.draw_arc(Vector2(sx, 14), 3, PI * 0.5, PI * 1.5, 6, Color(0.95, 0.95, 0.95, 0.7), 1.5)
				c.draw_arc(Vector2(sx + 1, 8), 3, -PI * 0.5, PI * 0.5, 6, Color(0.95, 0.95, 0.95, 0.5), 1.5)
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
	var near_oven: bool = oven_mode or (p != null and p.world != null and p.world.near_structure("oven", p.global_position))
	var near_forge: bool = forge_mode or (p != null and p.world != null and p.world.near_structure("forge", p.global_position))
	var near_anvil: bool = anvil_mode or (p != null and p.world != null and p.world.near_structure("anvil", p.global_position))
	var st: String = Game.BLUEPRINTS[id].get("station", "")
	var near_st: bool = st != "" and (station_mode == st or (p != null and p.world != null and p.world.near_structure(st, p.global_position)))
	var err := Game.craft(id, near, near_oven, near_forge, near_st, near_anvil)
	if err != "":
		Game.notify(err)
	_refresh_build()


## Eine Kachel im Baumenü: Bild und Name; blass mit rotem Punkt, wenn etwas fehlt. Näheres rechts daneben.
func _build_tile(id: String, bp: Dictionary) -> Button:
	var ok := Game.has_items(bp.cost)
	var is_item: bool = bp.has("item")
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(106, 104)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Village.glow(b)
	b.set_meta("bp", id)
	b.mouse_entered.connect(_show_blueprint.bind(id))
	b.draw.connect(func():
		var o := Vector2(53, 40)
		b.draw_circle(o, 36, Color(0.33, 0.25, 0.16) if ok else Color(0.2, 0.15, 0.11))
		b.draw_arc(o, 36, 0, TAU, 48, Color(1.0, 0.8, 0.4) if build_pick == id else (Color(0.62, 0.48, 0.28) if ok else Color(0.36, 0.28, 0.2)), 3.0 if build_pick == id else 1.5, true)
		if not ok:
			b.draw_circle(o + Vector2(26, 24), 6.0, Color(0.85, 0.25, 0.18)))
	var icon := Control.new()
	_place(icon, Control.PRESET_TOP_LEFT, 29, 16, 77, 64)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.modulate = Color.WHITE if ok else Color(1, 1, 1, 0.5)
	icon.draw.connect(_draw_icon.bind(icon, bp.get("item", id)))
	b.add_child(icon)
	var nl := _caption(bp.name, 78, b)
	nl.modulate.a = 1.0 if ok else 0.65
	if bp.has("amount"):
		var n := Label.new()
		n.text = "×%d" % bp.amount
		n.add_theme_font_size_override("font_size", 13)
		_place(n, Control.PRESET_TOP_LEFT, 78, 4, 104, 22)
		b.add_child(n)
	if is_item:
		b.pressed.connect(func(): _craft(id))
	else:
		# Baupläne kommen nicht von selbst in die Hotbar: man zieht sie auf einen Platz unten
		b.set_drag_forwarding(func(_p): return _drag_data(b, id, -1), Callable(), Callable())
		# Klick: Menü zu, Bauplan in der Hand, sofort bauen (liegt er schon in der Hotbar: diesen Platz wählen)
		b.pressed.connect(func():
			var idx := Game.hotbar.find(id)
			if idx != -1:
				Game.select_slot(idx)
			else:
				Game.hold_blueprint(id)
			close_menus())
	return b


func _refresh_build() -> void:
	# Reiter nur für Kategorien, in denen man schon etwas bauen kann
	var known := []
	for c in Game.CATEGORIES:
		for id in Game.blueprints:
			if Game.BLUEPRINTS[id].cat == c and _in_menu(Game.BLUEPRINTS[id], id):
				known.append(c)
				break
	if not known.has(build_cat) and not known.is_empty():
		build_cat = known[0]
	for c in cats_box.get_children():
		c.queue_free()
	cats_box.visible = known.size() > 1
	for c in known:
		var on: bool = c == build_cat
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(112, 74)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		Village.glow(b)
		b.draw.connect(func():
			b.draw_circle(Vector2(56, 26), 24, Color(0.42, 0.31, 0.17) if on else Color(0.24, 0.18, 0.12))
			b.draw_arc(Vector2(56, 26), 24, 0, TAU, 40, Color(1.0, 0.8, 0.4) if on else Color(0.45, 0.35, 0.22), 2.5 if on else 1.2, true))
		var ic := Control.new()
		ic.position = Vector2(40, 10)
		ic.scale = Vector2(0.68, 0.68)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.draw.connect(_draw_icon.bind(ic, CAT_ICON.get(c, "wood")))
		b.add_child(ic)
		var cl := _label(c, 13, b)
		_place(cl, Control.PRESET_TOP_WIDE, 0, 52, 0, 72)
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.modulate.a = 1.0 if on else 0.7
		b.pressed.connect(func(): build_cat = c; build_pick = ""; _refresh_build())
		cats_box.add_child(b)
	for c in build_list.get_children():
		c.hide()   # sonst meldet eine alte Kachel unter der Maus noch ihr Rezept
		c.queue_free()
	var ids := []
	for id in Game.blueprints:
		var bp: Dictionary = Game.BLUEPRINTS[id]
		if bp.cat == build_cat and _in_menu(bp, id):
			ids.append(id)
	if ids.is_empty():
		var l := _label("No recipes yet." if (bench_mode or oven_mode or forge_mode or anvil_mode or station_mode != "") else "No blueprints yet.", 16, build_list)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.modulate.a = 0.75
		_show_blueprint("")
		return
	var grid := HFlowContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	build_list.add_child(grid)
	for id in ids:
		grid.add_child(_build_tile(id, Game.BLUEPRINTS[id]))
	_show_blueprint(build_pick if build_pick in ids else ids[0])


const CAT_ICON := {"Settlement": "hut", "Workshops": "workbench", "Walls & Gates": "stone_wall", "Traps & Pitch": "spikes", "Siege Weapons": "ballista", "Furniture": "wood_bed", "Material": "plank", "Tool": "axe", "Weapons": "sword", "Ammunition": "arrow", "Armor": "armor", "Food": "bread"}


## Rechte Seite des Baumenüs: großes Bild, wozu es gut ist, was es kostet und was davon da ist.
func _show_blueprint(id: String) -> void:
	build_pick = id
	for b in build_list.find_children("*", "Button", true, false):
		b.queue_redraw()
	for c in build_info.get_children():
		build_info.remove_child(c)
		c.queue_free()
	if id == "":
		return
	var bp: Dictionary = Game.BLUEPRINTS[id]
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(300, 104)
	var big := Control.new()
	big.position = Vector2(107, 12)
	big.scale = Vector2(1.8, 1.8)
	big.draw.connect(_draw_icon.bind(big, bp.get("item", id)))
	pic.add_child(big)
	build_info.add_child(pic)
	var t := _label(bp.name, 21, build_info)
	t.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if USE.has(id):
		var u := _label(USE[id], 15, build_info)
		u.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		u.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if bp.cat == "Walls & Gates":   # Festigkeit im Vergleich
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 10)
		build_info.add_child(row)
		_label("Sturdiness", 14, row)
		row.add_child(_dots(clampi(roundi(sqrt(bp.hp / 3200.0) * 10.0), 1, 10), 4.0))
	var cost := VBoxContainer.new()
	cost.add_theme_constant_override("separation", 0)
	build_info.add_child(cost)
	_label(tr("You need") + ("  (%s)" % tr(bp.per_m) if bp.has("per_m") else ""), 14, cost).modulate.a = 0.7
	for res in bp.cost:
		var have := Game.count(res)
		var need: int = bp.cost[res]
		var r := HBoxContainer.new()
		cost.add_child(r)
		var ic := Control.new()
		ic.custom_minimum_size = Vector2(34, 32)
		ic.draw.connect(func():
			ic.draw_set_transform(Vector2(1, 1), 0.0, Vector2(0.62, 0.62))
			_draw_icon(ic, res))
		r.add_child(ic)
		var nl := _label(Game.item_name(res), 15, r)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label("%d / %d" % [have, need], 16, r).add_theme_color_override("font_color", Color(0.62, 0.88, 0.54) if have >= need else Color(1.0, 0.48, 0.4))
	for q in [["bench", "Workbench only"], ["oven", "Oven only"], ["forge", "Forge only"], ["anvil", "Anvil only"]]:
		if bp.get(q[0], false) and not (bench_mode or oven_mode or forge_mode or anvil_mode):
			_label(q[1], 14, build_info).add_theme_color_override("font_color", Color(0.95, 0.8, 0.45))
	var ok := Game.has_items(bp.cost)
	var hint := _label("Something is missing" if not ok else ("Click: make it" if bp.has("item") else "Click: place it right away"), 14, build_info)
	hint.add_theme_color_override("font_color", Color(1.0, 0.6, 0.45) if not ok else Color(0.7, 0.92, 0.6))
	if not bp.has("item"):
		var h2 := _label("Drag it onto the bar to keep it at hand", 13, build_info)
		h2.modulate.a = 0.6
		h2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


# ------------------------------------------------------------ Laufende Anzeige
func set_prompt(text: String) -> void:
	prompt.text = Game.fit_keys(tr(text))


var _slot_boxes := []


## Hotbar-Feld aus dem Bild: dunkles Eisen, das gewählte mit Goldrahmen.
func _slot_style(sel: bool) -> StyleBoxTexture:
	if _slot_boxes.is_empty():
		for t in [UI_SLOT, UI_SLOT_SEL]:
			var sb := StyleBoxTexture.new()
			sb.texture = t
			sb.set_content_margin_all(10)
			_slot_boxes.append(sb)
	return _slot_boxes[1 if sel else 0]


## Gold und durchschnittliche Zufriedenheit der Arbeiter (Ø) fürs Pergament.
func _gold_text() -> String:
	var sum := 0.0
	var n := 0
	for w in get_parent().crew():
		if w.has_method("is_alive") and w.is_alive():
			sum += w.mood
			n += 1
	if n == 0:
		return "Gold: %d" % Game.money
	return "Gold: %d · Ø ☺ %d%%" % [Game.money, roundi(sum / n)]


func _refresh() -> void:
	Piles.sync()
	gold.text = _gold_text()
	var q := []
	var reading: bool = Game.has_book and book != null and book.known() < book.plans().size()
	tut.show_steps(self, reading)   # Einleitung und Buch
	var tx: Node = get_parent().tax if get_parent().get("tax") else null
	if tx and tx.d.on and tx.d.state in ["", "here"] and get_parent().day_count >= tx.d.next - 1:
		q.append("The king's taxes, today" if get_parent().day_count == tx.d.next else "The king's taxes, tomorrow")
		for id in tx.d.owed:
			q.append("%s %d / %d" % ["Gold" if id == "gold" else Game.item_name(id), mini(tx.have(id), tx.d.owed[id]), tx.d.owed[id]])
		q.append("")
	for giver in Game.quests:
		var need: Dictionary = Game.quests[giver]
		q.append("To build up the fire" if giver == "Totem" else "Quest – " + giver)
		for id in need:
			q.append("%s %d / %d" % [Game.item_name(id), mini(Game.count(id), need[id]), need[id]])
		q.append("")
	quest.text = "\n".join(PackedStringArray(q))
	_under_tut()
	status.text = Game.wave_text
	for i in hotbar_slots.size():
		var slot := hotbar_slots[i]
		var id: String = Game.hotbar[i]
		var sel := i == Game.selected and Game.held_bp == ""
		slot.add_theme_stylebox_override("panel", _slot_style(sel))
		var inner: Control = slot.get_child(0)
		var cnt: Label = inner.get_node("Count")
		var tool: bool = id == "axe" or id in Game.TOOLS
		cnt.text = "" if id == "" or (tool and Game.count(id) < 2) or (not tool and Game.BLUEPRINTS.has(id) and Game.count(id) == 0) else str(Piles.main_amount(id))   # mehrere gleiche Werkzeuge: Anzahl zeigen
		slot.tooltip_text = "" if id == "" else Game.slot_name(id).replace("\n", " ") + _wand_tip(id)
		inner.get_node("Icon").queue_redraw()
	if inv_panel.visible:
		_refresh_inventory()
	if build_panel.visible:
		_refresh_build()


## Die Aufgabenliste rückt unter den Erklärkasten der Einleitung.
func _under_tut() -> void:
	quest.position.y = tut.position.y + tut.size.y + 12.0 if tut.visible else 28.0


func _on_message(text: String) -> void:
	msg.text = text
	msg_panel.show()
	msg_timer = 3.0 + text.length() * 0.05


## Schlechte Meldung? (fehlt, geht nicht, kaputt, voll ...) – die erscheinen links.
const BAD_WORDS := ["not enough", "missing", "needs", "need ", "can't", "cannot", "only ", "too ", "no ", "empty", "locked", "broke", "full",
	"ouch", "lost", "failed", "under attack", "has fallen", "dying", "starving", "freezing", "drowned", "knocked", "poisoned", "got away", "in the way", "not ", "first"]


func _is_bad(text: String) -> bool:
	var t := text.to_lower()
	for w in BAD_WORDS:
		if t.begins_with(w) or t.contains(" " + w) or t.contains(w + "!"):
			return true
	return false


## Nachrichten-Protokoll: Zeitungssymbol am Pergament, beim Drüberfahren klappt die Liste darunter auf.
var news_log: Array = []
var letters: Control   # Briefe (letters.gd)
var news_icon: Control
var news_panel: PanelContainer
var news_label: Label
var bad_feed: VBoxContainer


## Nur was hier passt, steht in der Zeitung (Z): Angriffe, Verluste, Händler, Funde, Wetterwarnungen. Alles andere blitzt nur links auf.
const NEWS := ["comes at midnight", "bell tolls", "repelled", "still alive", "under attack", "has fallen", "leaves the camp", "wants to leave",
	"camp is now a", "stall is gone", "found! On the map", "takes revenge", "scout of the", "Warriors of the", "warriors are coming", "defeated",
	"freezing!", " full! ", "crate empty", "Winter is coming", "storm is coming", "A scholar has come", "moves into the castle", "left the game"]


func _in_text(text: String, parts: Array) -> bool:
	return parts.any(func(p): return text.contains(p))


func _log_news(text: String) -> void:
	for i in range(news_log.size() - 1, -1, -1):   # dieselbe Meldung nochmal (Angriff alle paar Sekunden): nur die neueste behalten
		if news_log[i][1] == text.replace("\n", " "):
			news_log.remove_at(i)
	news_log.append([Game.clock_text.get_slice("\n", 0).rsplit("·")[-1].strip_edges(), text.replace("\n", " ")])
	while news_log.size() > 8:
		news_log.pop_front()
	if news_panel and news_panel.visible:
		_fill_news()


func _make_news(parch: Control) -> void:
	news_icon = Control.new()
	news_icon.position = parch.position + Vector2(parch.size.x - 34, parch.size.y - 46)
	news_icon.size = Vector2(26, 22)
	news_icon.tooltip_text = ""
	news_icon.mouse_filter = Control.MOUSE_FILTER_STOP
	news_icon.draw.connect(func():   # gefaltete Zeitung
		var c := Color(0.25, 0.18, 0.1)
		news_icon.draw_rect(Rect2(2, 2, 20, 17), Color(0.93, 0.89, 0.78))
		news_icon.draw_rect(Rect2(2, 2, 20, 17), c, false, 1.5)
		news_icon.draw_rect(Rect2(5, 5, 7, 6), c)
		for y in [6, 9, 13, 16]:
			news_icon.draw_line(Vector2(14 if y < 12 else 5, y), Vector2(19, y), c, 1.0)
		news_icon.draw_rect(Rect2(20, 6, 4, 13), Color(0.85, 0.8, 0.68)))
	add_child(news_icon)
	var key := _label("Z", 13)   # Taste zum Auf- und Zuklappen
	_behind.append(key)
	key.position = news_icon.position + Vector2(-1, 20)
	key.size = Vector2(26, 14)
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key.add_theme_color_override("font_color", Color(0.25, 0.18, 0.1))
	key.add_theme_constant_override("outline_size", 0)
	key.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	news_panel = PanelContainer.new()
	news_panel.add_theme_stylebox_override("panel", _style(Color(0.1, 0.07, 0.05, 0.92), Color(0.5, 0.4, 0.25)))
	news_panel.position = parch.position + Vector2(0, parch.size.y + 2)
	news_icon.visible = PARCH
	key.visible = PARCH
	news_panel.custom_minimum_size = Vector2(420, 0)
	news_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	news_panel.hide()
	add_child(news_panel)
	news_label = _label("", 14, news_panel)
	news_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS   # ohne Umbruch: Umbruch rechnete das Feld riesig hoch
	news_label.custom_minimum_size.x = 520
	news_icon.mouse_entered.connect(func():
		_fill_news()
		news_panel.show())
	news_icon.mouse_exited.connect(func(): news_panel.hide())


func toggle_news() -> void:
	if not news_panel.visible:
		_fill_news()
	news_panel.visible = not news_panel.visible


func _fill_news() -> void:
	var lines := []
	for i in range(news_log.size() - 1, -1, -1):
		var t: String = news_log[i][1]
		lines.append("%s  %s" % [news_log[i][0], t if t.length() <= 64 else t.left(62) + "…"])
	news_label.text = "Latest news" + ("\n\n" + "\n".join(lines) if not lines.is_empty() else "\n\n(nothing yet)")
	news_panel.size = Vector2.ZERO   # auf den Inhalt schrumpfen


func _on_notify(text: String) -> void:
	_note(text)
	if _is_bad(text) and not text.begins_with("🏆"):   # schlechte Meldung: kurz links am Rand, rötlich
		_left(text, 17, Color(1.0, 0.55, 0.45), 1.8)
		return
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
	_note(text)
	_left(text, 19, Color(1.0, 0.38, 0.32), 4.0)


func _note(text: String) -> void:
	if _in_text(text, NEWS):
		_log_news(text)


func _on_announce(text: String) -> void:
	_note(text)
	_left(text, 20, Color(1.0, 0.85, 0.5), 5.0)


## Meldung am linken Rand (Ansagen, Warnungen, Fehlschläge); wichtige landen auch in der Zeitung.
func _left(text: String, size: int, col: Color, secs: float) -> void:
	for o in bad_feed.get_children():   # dieselbe Meldung nochmal: nur die neue zeigen
		if o.text == text:
			o.free()
	var b := _label(text, size, bad_feed)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_color_override("font_color", col)
	var tb := b.create_tween()
	tb.tween_interval(secs)
	tb.tween_property(b, "modulate:a", 0.0, 0.5)
	tb.tween_callback(b.queue_free)
	while bad_feed.get_child_count() > 6:
		bad_feed.get_child(0).free()


# ------------------------------------------------------------ Leben, Ausdauer, Treffer
# ------------------------------------------------------------ Pfeilwahl (R halten, Maus in eine Richtung, R loslassen)
## Richtung -> Pfeilart: rechts, unten, links. Mitte (Maus kaum bewegt) = automatisch.
const ARROW_WHEEL := [["silver_arrow", Vector2(1, 0)], ["feather_arrow", Vector2(0, 1)], ["arrow", Vector2(-1, 0)]]
const WHEEL_R := 105.0
var arrow_wheel: Control
var wheel_aim := Vector2.ZERO   # aufsummierte Mausbewegung, solange R gehalten wird


func _make_arrow_wheel() -> void:
	arrow_wheel = Control.new()
	arrow_wheel.set_anchors_preset(Control.PRESET_CENTER)
	arrow_wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow_wheel.visible = false
	arrow_wheel.draw.connect(_draw_arrow_wheel)
	add_child(arrow_wheel)


var wheel_items: Array = ARROW_WHEEL   # [id, Richtung]; Pfeile oder Zauber
var wheel_spell := ""                  # Stab, wenn das Rad Zauber zeigt


func open_arrow_wheel() -> void:
	wheel_items = ARROW_WHEEL
	wheel_spell = ""
	wheel_aim = Vector2.ZERO
	arrow_wheel.visible = true
	arrow_wheel.queue_redraw()


## Zauberrad (R halten mit Stab): nur Zauber, die dieser Stab wirken kann.
func open_spell_wheel(wand: String) -> void:
	var ids := []
	for sid in Game.SPELL_ORDER:
		if Game.spell_lock(sid, wand) == "":
			ids.append(sid)
	wheel_items = []
	for i in ids.size():
		wheel_items.append([ids[i], Vector2.from_angle(-PI / 2 + TAU * i / ids.size())])
	wheel_spell = wand
	wheel_aim = Vector2.ZERO
	arrow_wheel.visible = true
	arrow_wheel.queue_redraw()


func aim_arrow_wheel(rel: Vector2) -> void:
	wheel_aim = (wheel_aim + rel).limit_length(WHEEL_R)
	arrow_wheel.queue_redraw()


## Welche Pfeilart zeigt die Maus gerade an? ("auto" in der Mitte)
func wheel_choice() -> String:
	if wheel_aim.length() < 28.0:
		return "" if wheel_spell != "" else "auto"
	var best := ""
	var bd := -2.0
	for w in wheel_items:
		var d: float = wheel_aim.normalized().dot(w[1])
		if d > bd:
			bd = d
			best = w[0]
	return best


func close_arrow_wheel() -> String:
	arrow_wheel.visible = false
	return wheel_choice()


func _draw_arrow_wheel() -> void:
	var c := arrow_wheel
	var font := UiStyle.body_font()
	var pick := wheel_choice()
	c.draw_circle(Vector2.ZERO, WHEEL_R + 44.0, Color(0.08, 0.06, 0.04, 0.55))
	c.draw_arc(Vector2.ZERO, WHEEL_R + 44.0, 0, TAU, 64, Color(BRASS, 0.8), 2.0)
	if wheel_spell != "":   # Zauber: Stab-Symbol, darunter der Name
		for w in wheel_items:
			var sid: String = w[0]
			var sat: Vector2 = w[1] * WHEEL_R
			var ssel := sid == pick or (pick == "" and sid == Game.spell_pick)
			c.draw_circle(sat, 34.0, Color(0.6, 0.4, 1.0, 0.4) if ssel else Color(0, 0, 0, 0.35))
			c.draw_arc(sat, 34.0, 0, TAU, 32, BRASS if ssel else Color(BRASS, 0.4), 3.0 if ssel else 1.5)
			c.draw_set_transform(sat - Vector2(24, 24))
			_draw_icon(c, wheel_spell)
			c.draw_set_transform(Vector2.ZERO)
			var sn := tr(Game.SPELL_DEFS[sid].name)
			var sw := font.get_string_size(sn, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			c.draw_string_outline(font, sat + Vector2(-sw / 2.0, 50), sn, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 3, Color(0, 0, 0, 0.9))
			c.draw_string(font, sat + Vector2(-sw / 2.0, 50), sn, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.9, 0.6) if ssel else Color.WHITE)
		var cur := tr(Game.SPELL_DEFS[pick if pick != "" else Game.spell_pick].name)
		var cw := font.get_string_size(cur, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		c.draw_string_outline(font, Vector2(-cw / 2.0, 6), cur, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0, 0, 0, 0.9))
		c.draw_string(font, Vector2(-cw / 2.0, 6), cur, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.85, 0.7, 1.0))
		c.draw_circle(wheel_aim * 0.55, 5.0, BRASS)
		return
	for w in ARROW_WHEEL:
		var id: String = w[0]
		var at: Vector2 = w[1] * WHEEL_R
		var sel := id == pick
		var n: int = Game.count(id)
		c.draw_circle(at, 34.0, Color(0.95, 0.8, 0.4, 0.35) if sel else Color(0, 0, 0, 0.35))
		c.draw_arc(at, 34.0, 0, TAU, 32, BRASS if sel else Color(BRASS, 0.4), 3.0 if sel else 1.5)
		c.draw_set_transform(at - Vector2(24, 24))
		_draw_icon(c, id)
		c.draw_set_transform(Vector2.ZERO)
		if n <= 0:
			c.draw_circle(at, 34.0, Color(0, 0, 0, 0.5))   # keine da: abgedunkelt
		var txt := str(n)
		c.draw_string_outline(font, at + Vector2(10, 30), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 3, Color(0, 0, 0, 0.9))
		c.draw_string(font, at + Vector2(10, 30), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE if n > 0 else Color(1, 0.5, 0.4))
	# Mitte: Name der Wahl, darunter ein Punkt in Mausrichtung
	var name := tr("Automatic" if pick == "auto" else Game.item_name(pick))
	var tw := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	c.draw_string_outline(font, Vector2(-tw / 2.0, 6), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0, 0, 0, 0.9))
	c.draw_string(font, Vector2(-tw / 2.0, 6), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.9, 0.6))
	c.draw_circle(wheel_aim * 0.55, 5.0, BRASS)


# ------------------------------------------------------------ Minikarte unten rechts (Norden oben, Spieler in der Mitte)
const MINI_PX := 152.0   # Karte 6 px größer als die Rahmenöffnung: ragt unter den Rahmen (keine Kante sichtbar)
const MINI_UNDER := 6.0
const MINI_ZOOMS := [40.0, 70.0, 130.0]   # so viele Meter vom Spieler bis zum Rand (Mausrad-Klick schaltet um)
var mini_zoom := 1
var MINI_R: float:
	get: return MINI_ZOOMS[mini_zoom]


func cycle_mini_zoom() -> void:
	mini_zoom = (mini_zoom + 1) % MINI_ZOOMS.size()
	if minimap:
		minimap.queue_redraw()
var minimap: Control
const MINI_FRAME := preload("res://assets/ui/ov_minimap.png")
const MINI_HOLE_C := Vector2(106.5, 105.5)   # Mitte und Radius der Öffnung im Bild
const MINI_HOLE_R := Vector2(84.0, 84.0)
const MINI_MARGIN := 32.0   # Platz für den Rahmen bis zum Bildrand (und neben der Hotbar)
var mini_t := 0.0
var mini_fog_t := 0.0
var mini_fog_ver := -1


func _make_minimap() -> void:
	minimap = Control.new()
	minimap.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	minimap.offset_left = -MINI_PX - MINI_MARGIN
	minimap.offset_top = -MINI_PX - MINI_MARGIN
	minimap.offset_right = -MINI_MARGIN
	minimap.offset_bottom = -MINI_MARGIN
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.draw.connect(_draw_minimap)
	add_child(minimap)


func _tick_minimap(delta: float) -> void:
	mini_t -= delta
	if mini_t > 0.0:
		return
	mini_t = 0.05   # flüssiger mitdrehen
	var world := get_parent()
	minimap.visible = not (map_panel and map_panel.visible) and world and world.get("player") != null
	if not minimap.visible:
		return
	map_live_t -= 0.05
	if map_tex == null or map_live_t <= 0.0:   # Geländebild (wie für die große Karte): Bäume und Wasser nachführen
		map_live_t = 2.0
		_map_refresh(world)
	mini_fog_t -= 0.05
	if fog_tex == null or (mini_fog_t <= 0.0 and world.get("fog_ver") != mini_fog_ver):   # neu aufgedecktes Gebiet gleich zeigen (höchstens 4x je s)
		mini_fog_t = 0.25
		mini_fog_ver = world.get("fog_ver")
		var fog_img := Image.create_from_data(world.SIZE, world.SIZE, false, Image.FORMAT_LA8, world.fog) if not world.fog.is_empty() else null
		if fog_img:
			if fog_tex == null:
				fog_tex = ImageTexture.create_from_image(fog_img)
			else:
				fog_tex.update(fog_img)
	minimap.queue_redraw()


func _draw_minimap() -> void:
	var world := get_parent()
	var pl = world.player
	if pl == null or map_tex == null:
		return
	var v := minimap
	var sz := Vector2(MINI_PX, MINI_PX)
	var c := sz * 0.5
	var rad := MINI_PX * 0.5
	var top: Vector3 = pl.world.bigcave.top_pos(pl.global_position)
	var pp := Vector2(top.x, top.z)
	var k: float = rad / MINI_R   # Bildpunkte je Meter
	# rund: Kreis als Vieleck, die Karte als Textur darauf (UV = Weltpunkt in der Kartentextur)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 48:
		var a := TAU * i / 48.0
		var o := Vector2(cos(a), sin(a))
		pts.append(c + o * rad)
		uvs.append((pp + o * MINI_R + Vector2(world.HALF, world.HALF)) / float(world.SIZE))
	v.draw_circle(c, rad + 4.0, Color(0.1, 0.07, 0.04, 0.85))
	v.draw_colored_polygon(pts, Color.WHITE, uvs, map_tex)
	if fog_tex:
		v.draw_colored_polygon(pts, Color.WHITE, uvs, fog_tex)
	var to_mini := func(w: Vector2) -> Vector2: return (w - pp) * k + c
	var inside := func(m: Vector2) -> bool: return m.distance_to(c) < rad - 5.0
	var camp: Vector2 = to_mini.call(Vector2.ZERO)
	if inside.call(camp):
		_sym_camp(v, camp)
	for o in _map_places():   # dieselben Orte wie auf der großen Karte, etwas kleiner
		var om: Vector2 = to_mini.call(o.at)
		if om.distance_to(c) < rad - 8.0:
			v.draw_set_transform(om, 0.0, Vector2(0.8, 0.8))
			_sym_place(v, Vector2.ZERO, o)
			v.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for m in world.mines:   # entdeckte Höhlen: nur der Eingang als Zeichen
		var mp: Vector2 = to_mini.call(_mine_flat(m))
		if m.discovered and inside.call(mp):
			_sym_cave(v, mp, Color(0.85, 0.85, 0.95), false)
	var car = null   # world.get_node_or_null("Caravan") – Wunsch: die Karawane steht nicht auf der Karte
	if car:
		var cm: Vector2 = to_mini.call(Vector2(car.global_position.x, car.global_position.z))
		if inside.call(cm):
			_sym_wagon(v, cm)
	_draw_wave_left(v, world.wave_left, to_mini, 0.8, c, rad - 6.0)
	var font := UiStyle.body_font()
	# Mitspieler: Pfeile in der Farbe der großen Karte; außerhalb am Rand festgehalten
	for id in Net.remotes:
		var r = Net.remotes[id]
		if not is_instance_valid(r):
			continue
		var rm: Vector2 = to_mini.call(Vector2(r.global_position.x, r.global_position.z))
		if not inside.call(rm):
			rm = c + (rm - c).normalized() * (rad - 6.0)
		var pc: Color = MATE_COLORS[absi(int(id)) % MATE_COLORS.size()]
		var rz: Vector3 = r.global_transform.basis.z
		var to_dir: Vector2 = to_mini.call(Vector2(r.global_position.x + rz.x, r.global_position.z + rz.z)) - to_mini.call(Vector2(r.global_position.x, r.global_position.z))
		_sym_arrow(v, rm, to_dir.normalized() if to_dir.length() > 0.001 else Vector2.UP, pc, 0.95)
		var nm: String = r.label.text.substr(0, 1) if r.label else ""
		v.draw_string_outline(font, rm + Vector2(6, -4), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.9))
		v.draw_string(font, rm + Vector2(6, -4), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, pc.lightened(0.4))
	# Spieler: Pfeil in Blickrichtung
	var f: Vector3 = -pl.global_transform.basis.z
	var d := Vector2(f.x, f.z).normalized()
	if d == Vector2.ZERO:
		d = Vector2(0, -1)
	_sym_arrow(v, c, d, Color(1.0, 0.92, 0.6))
	# Rahmen mit Norden-Schild: Öffnung genau auf den Kartenkreis (2 px Überlappung gegen Lücken)
	var fs := Vector2(rad - MINI_UNDER + 2.0, rad - MINI_UNDER + 2.0) / MINI_HOLE_R   # Rahmen bleibt so groß wie vorher
	v.draw_texture_rect(MINI_FRAME, Rect2(c - MINI_HOLE_C * fs, Vector2(MINI_FRAME.get_size()) * fs), false)


func _make_hurt_overlay() -> void:
	hurt = ColorRect.new()
	hurt.set_anchors_preset(Control.PRESET_FULL_RECT)
	hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = HURT_SHADER
	sm.shader = sh
	hurt.material = sm
	sea_fx = ColorRect.new()
	sea_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	sea_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm2 := ShaderMaterial.new()
	var sh2 := Shader.new()
	sh2.code = SEA_SHADER
	sm2.shader = sh2
	sea_fx.material = sm2
	sea_fx.visible = false
	climate_fx = ColorRect.new()   # Frost- oder Hitzerand
	climate_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	climate_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cs := Shader.new()
	cs.code = CLIMATE_SHADER   # erst der Text, dann zuweisen: andersherum blieb die Fläche weiß
	var cm := ShaderMaterial.new()
	cm.shader = cs
	climate_fx.material = cm
	climate_fx.visible = false
	add_child(climate_fx)
	add_child(sea_fx)
	add_child(hurt)


var needs: Control


## Regal über der Lebenskugel: links der Brotkorb (Hunger, die Brote sinken in den Korb),
## rechts die Wasserflasche (Durst, sie leert sich). Wird es knapp, glüht es rot dahinter.
func _make_needs() -> void:
	needs = Control.new()
	needs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	needs.draw.connect(_draw_needs)
	Game.xp_gained.connect(_on_xp_gained)
	add_child(needs)


# Lage der Teile in UI_LEFT (Bildpixel); Korb und Flasche stehen ohne Erfahrungsflasche weiter rechts
const LEFT_SIZE := Vector2(275, 275)
const ORB_C := Vector2(134, 194.3)
var _xp_shown := -1.0      # angezeigte Füllung der Erfahrungsflasche (0..100), läuft dem Wert nach
var _xp_lv_shown := 0


func _basket_c() -> Vector2:
	return Vector2(56 if Game.xp_unlocked else 90.5, 51)


func _flask_c(k: int) -> Vector2:
	return Vector2(148.7 + k * 74.8 if Game.xp_unlocked else 184.0, 72)


## Alles unten links: erst die Füllungen (Leben, Ausdauer, Wasser, Erfahrung, Temperatur), dann das Bild mit dem Glas darüber.
func _draw_needs() -> void:
	needs.draw_set_transform(Vector2.ZERO, 0.0, Vector2(UI_K, UI_K))
	var tex: Texture2D = UI_LEFT[1 if Game.xp_unlocked else 0]
	var warn := Color(0.9, 0.15, 0.08, 0.12 + 0.1 * sin(time * 6.0))
	if Game.hunger < 25.0:
		needs.draw_circle(_basket_c() + Vector2(0, 10), 44.0, warn)
	if Game.thirst < 25.0:
		needs.draw_circle(_flask_c(0), 44.0, warn)
	_draw_orb()
	_flask(_flask_c(0), Game.thirst, 634.0)
	if Game.xp_unlocked:
		_flask(_flask_c(1), _xp_shown, 933.0)
	var tf := _warm()
	var tc := _temp_col(tf)
	var ty := lerpf(181.0, 141.0 if tf > 0.0 else 236.0, absf(tf))   # der gemalte Strich bei 181 ist mildes Wetter
	needs.draw_circle(Vector2(30.2, 246), 12.0, tc)
	needs.draw_rect(Rect2(24, ty, 13, 242 - ty), tc)
	needs.draw_texture(tex, Vector2.ZERO)
	# Brote: sinken hinter den vorderen Korbrand, je hungriger man ist
	if Game.hunger > 0.0:
		var bc := _basket_c()
		var sink := (1.0 - clampf(Game.hunger / 100.0, 0.0, 1.0)) * 34.0
		needs.draw_texture_rect_region(UI_BREAD, Rect2(bc.x - 43, 24 + sink, 86, 41), Rect2(16, 38, 264, 124))
		var front := PackedVector2Array()
		var uv := PackedVector2Array()
		for i in 17:
			var a := PI * i / 16.0
			front.append(bc + Vector2(cos(a) * 45.0, sin(a) * 11.5))
		front.append(bc + Vector2(-37, 51))
		front.append(bc + Vector2(37, 51))
		for q in front:
			uv.append(q / LEFT_SIZE)
		needs.draw_colored_polygon(front, Color.WHITE, uv, tex)
	needs.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_need_number(Vector2(_basket_c().x, 114) * UI_K, Game.hunger)
	_need_number(Vector2(_flask_c(0).x, 114) * UI_K, Game.thirst)
	var font := UiStyle.body_font()
	var hp := str(ceili(Game.player_hp))
	var at := ORB_C * UI_K + Vector2(-font.get_string_size(hp, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x / 2, 9)
	needs.draw_string_outline(font, at, hp, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, 4, Color(0.2, 0.02, 0.02, 0.8))
	needs.draw_string(font, at, hp, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color(0.98, 0.94, 0.88))
	var tt := "%d°" % roundi(_air) if _air != INF else ""
	at = Vector2(30.2 * UI_K - font.get_string_size(tt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x / 2, 274 * UI_K)
	needs.draw_string_outline(font, at, tt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0, 0, 0, 0.85))
	needs.draw_string(font, at, tt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, _temp_col(tf).lightened(0.35))
	if not Game.xp_unlocked:
		return
	_need_number(Vector2(_flask_c(1).x, 114) * UI_K, int(_xp_shown), Color(0.75, 1, 0.6))   # Erfahrung bis zur nächsten Stufe
	var txt := tr("Level %d") % _xp_lv_shown + (" (+%d)" % Game.talent_points if Game.talent_points > 0 else "")
	at = Vector2(_flask_c(1).x * UI_K - font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x / 2, 0)
	if Game.CLASS_BADGES.has(Game.player_class):   # eigenes Klassenabzeichen vor der Stufe
		at.x += 10
		needs.draw_texture_rect(Game.CLASS_BADGES[Game.player_class], Rect2(at + Vector2(-23, -15), Vector2(20, 20)), false)
	needs.draw_string_outline(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0.1, 0.05, 0.02, 0.95))
	needs.draw_string(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.7, 1, 0.6) if Game.talent_points > 0 else Color(1, 0.92, 0.76))


## Flüssigkeit in einer Flasche mit Mitte c: Kugelbauch bis pct Prozent des Volumens, der Spiegel schwappt leicht.
func _flask(c: Vector2, pct: float, src_x: float) -> void:
	if pct <= 0.0:
		return
	const R := 32.0
	var v := clampf(pct / 100.0, 0.0, 1.0)
	var h := v
	for i in 4:   # Kugelvolumen 3h² - 2h³ nach der Höhe auflösen
		h = clampf(h - (h * h * (3.0 - 2.0 * h) - v) / maxf(0.15, 6.0 * h * (1.0 - h)), 0.0, 1.0)
	var y := R - 2.0 * R * h
	if h < 0.01:
		return
	if h > 0.985:   # voll: bis in den Hals
		needs.draw_texture_rect_region(LIQUIDS, Rect2(c + Vector2(-11, -40), Vector2(22, 14)), Rect2(src_x - 45, 440, 90, 40))
		y = -R * 0.985
	var a0 := asin(clampf(y / R, -1.0, 1.0))
	var pts := PackedVector2Array()
	for i in 33:
		pts.append(c + Vector2.from_angle(lerpf(a0, PI - a0, i / 32.0)) * R)
	var tilt := Vector2(0, sin(time * 2.6) * minf(0.8, cos(a0) * (PI - 2.0 * a0) * 0.6))   # fast leer oder voll nur wenig, sonst überschneidet sich die Fläche
	pts[0] += tilt
	pts[32] -= tilt
	needs.draw_colored_polygon(pts, Color(0.06, 0.36, 0.66) if src_x < 800.0 else Color(0.1, 0.62, 0.14))   # das Bild ist oben stellenweise durchsichtig
	_painted(pts, LIQUIDS, c, Vector2(src_x, 447), 126.0 / R)
	if h <= 0.985:   # heller Flüssigkeitsspiegel
		needs.draw_line(pts[32], pts[0], Color(1, 1, 1, 0.4), 1.5)


## Fläche mit einem Stück aus einem gemalten Bild füllen: Mitte c liegt auf src, k Bildpixel je Pixel.
func _painted(pts: PackedVector2Array, tex: Texture2D, c: Vector2, src: Vector2, k: float) -> void:
	var uv := PackedVector2Array()
	for q in pts:
		uv.append((src + (q - c) * k) / tex.get_size())
	needs.draw_colored_polygon(pts, Color.WHITE, uv, tex)


## Aufsteigende "+XP"-Zahlen über der grünen Flasche (kleine Gewinne werden kurz gesammelt).
var _xp_pop := 0.0
var _xp_pop_t := 0.0


func _on_xp_gained(amount: float) -> void:
	if _xp_pop <= 0.0:
		_xp_pop_t = 0.25
	_xp_pop += amount


func _xp_pop_tick(delta: float) -> void:
	if _xp_pop <= 0.0:
		return
	_xp_pop_t -= delta
	if _xp_pop_t > 0.0:
		return
	var l := Label.new()
	l.text = ("+%d XP" % roundi(_xp_pop)) if _xp_pop >= 1.0 else ("+%.1f XP" % _xp_pop)
	_xp_pop = 0.0
	l.add_theme_font_size_override("font_size", 15 if l.text.length() < 8 else 17)
	l.add_theme_color_override("font_color", Color(0.7, 1, 0.55))
	l.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.02))
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	needs.add_child(l)
	l.position = _flask_c(1) * UI_K + Vector2(-20 + randf_range(-6, 6), 0)
	var tw := l.create_tween().set_parallel()
	tw.tween_property(l, "position:y", l.position.y - 46, 1.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 1.3).set_delay(0.35)
	tw.chain().tween_callback(l.queue_free)


## Erfahrungsflasche läuft Prozent für Prozent nach; beim Stufenaufstieg erst voll, dann leer.
func _update_xp_anim(delta: float) -> void:
	var target := floorf(100.0 * Game.xp / Game.xp_need(Game.level))
	if _xp_shown < 0.0 or Game.level < _xp_lv_shown:   # Start oder Spielstand geladen
		_xp_shown = target
		_xp_lv_shown = Game.level
		return
	var speed := 60.0 * delta
	if Game.level > _xp_lv_shown + 1:   # viele Stufen auf einmal (z. B. "Alles bekommen"): nur die letzte Füllung zeigen
		_xp_lv_shown = Game.level - 1
	if Game.level > _xp_lv_shown:
		_xp_shown = minf(100.0, _xp_shown + speed * 1.5)
		if _xp_shown >= 100.0:
			_xp_lv_shown += 1
			_xp_shown = 0.0
	elif _xp_shown < target:
		_xp_shown = minf(target, _xp_shown + speed)
	else:
		_xp_shown = target


func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		a += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(a) / 2.0


## Genaue Prozentzahl (Mitte unten bei bottom_center), hell mit dunklem Rand.
func _need_number(bottom_center: Vector2, val: float, col := Color(1, 0.92, 0.76)) -> void:
	var font := UiStyle.body_font()
	var txt := "%d %%" % ceili(val)
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var at := bottom_center + Vector2(-w / 2, 0)
	needs.draw_string_outline(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0.1, 0.05, 0.02, 0.95))
	needs.draw_string(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col if val >= 25.0 or col != Color(1, 0.92, 0.76) else Color(1, 0.55, 0.45))


## Aktive Effekte als kleine Kacheln rechts neben dem Regal. Das Lagerfeuer steht immer ganz links.
var effects: Control


func _make_effects() -> void:
	effects = Control.new()
	effects.mouse_filter = Control.MOUSE_FILTER_IGNORE
	effects.draw.connect(_draw_effects)
	add_child(effects)
	_place(needs, Control.PRESET_BOTTOM_LEFT, 0, -286 * UI_K, LEFT_SIZE.x * UI_K, -11 * UI_K)
	_place(effects, Control.PRESET_BOTTOM_LEFT, 250, -200, 614, -140)


const FX_GOOD := preload("res://assets/icons/fx_gut.png")
const FX_BAD := preload("res://assets/icons/fx_schlecht.png")
const FX_ICONS := {"heart": preload("res://assets/icons/fx_herz.png"), "warm": preload("res://assets/icons/fx_warm.png"), "burn": preload("res://assets/icons/fx_burn.png"), "drink": preload("res://assets/icons/fx_water.png"),
	"eat": preload("res://assets/icons/cooked_meat.png"), "poison": preload("res://assets/icons/fx_poison.png"), "chill": preload("res://assets/icons/fx_ice.png"),
	"tar": preload("res://assets/icons/pitch.png"), "dash": preload("res://assets/icons/fur_boots.png"), "bless": preload("res://assets/icons/fx_bless.png"), "curse": preload("res://assets/icons/fx_curse.png")}


## [Symbol, tut es gut?, Zahl im Symbol] Frieren und Hitze zeigt nur der Bildschirmrand.
func _active_effects() -> Array:
	var out := []
	var p = get_tree().get_first_node_in_group("player")
	if p == null:
		return out
	var now := Time.get_ticks_msec() / 1000.0
	if p.has_method("_near_heat") and (p._near_campfire() or p._near_heat()):
		out.append(["warm", true])   # Wärme zuerst = ganz links
	var pact: String = get_parent().pact if "pact" in get_parent() else ""
	if pact != "":   # Segen oder Fluch dieser Nacht
		out.append(["curse", false] if pact == "greed" else ["bless", true])
	var tended: bool = float(p.get_meta("tended_until", 0.0)) > now
	if p.hp > 0.0 and p.hp < Game.hp_max() and (p.food_heal > 0.0 or tended or p.heal_per_min() >= 0.5):   # Leben: aus dem Essen, von der Heilerin, am Feuer
		out.append(["heart", true, "+%d" % ceili(p.food_heal) if p.food_heal > 0.0 and not tended else "+%d/min" % roundi(p.heal_per_min() + (WorkerScript.HEAL_PLAYER * 60.0 if tended else 0.0))])
	if p.dash_cd > 0.0:   # Sprint-Stoß lädt nach
		out.append(["dash", false])
	if p.has_node("Burning"):
		out.append(["burn", false])
	if float(p.get_meta("poison_until", 0.0)) > now:
		out.append(["poison", false])
	if float(p.get_meta("chill_until", 0.0)) > now:
		out.append(["chill", false])
	if p.get("tar_slow") and p.tar_slow > 0.0:
		out.append(["tar", false])
	return out


## Je Effekt ein Medaillon: grün = hilft, blutrot = schadet.
func _draw_effects() -> void:
	var x := 0.0
	for e in _active_effects():
		effects.draw_texture_rect(FX_GOOD if e[1] else FX_BAD, Rect2(x, 0, 56, 56), false)   # Medaillon: grünes oder blutrotes Email
		effects.draw_texture_rect(FX_ICONS[e[0]], Rect2(x + 11, 11, 33, 33), false, Color(0.9, 0.87, 0.82))
		if e.size() > 2:
			var f := UiStyle.body_font()
			var fs := 17 if e[2].length() < 5 else 13
			var at := Vector2(x + 28 - f.get_string_size(e[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / 2.0, 58)
			effects.draw_string_outline(f, at, e[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.9))
			effects.draw_string(f, at, e[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		x += 62.0


func _make_orb() -> void:
	_make_needs()
	_make_effects()


# ------------------------------------------------------------ Kompass
const COMPASS_W := 629        # Breite des Kompass-Bilds (912 Bildpixel * UI_S)
const COMPASS_HALF := 272.0   # halbe Breite des Bereichs mit Buchstaben
const COMPASS_SPAN := 170.0   # sichtbarer Bereich in Grad (±85°)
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
	var y := 23.0   # Mitte des dunklen Bands
	c.draw_texture_rect(UI_COMPASS, Rect2(0, 0, w, 45), false)
	var fwd: Vector3 = -p.global_transform.basis.z
	var heading := _bearing(fwd)
	var px_per_deg := COMPASS_HALF * 2.0 / COMPASS_SPAN
	var font := UiStyle.body_font()
	# Striche alle 15°, Himmelsrichtungen alle 90°
	var names := {0: "N", 90: "E", 180: "S", 270: "W", 45: "NE", 135: "SE", 225: "SW", 315: "NW"}
	for deg in range(0, 360, 15):
		var rel := wrapf(deg - heading, -180.0, 180.0)
		if absf(rel) > COMPASS_SPAN / 2.0 - 2.0:
			continue
		var x := mid + rel * px_per_deg
		var fade := 1.0 - smoothstep(0.7, 1.0, absf(rel) / (COMPASS_SPAN / 2.0))
		if names.has(deg):
			var big: bool = deg % 90 == 0
			var txt := tr(names[deg], "compass")
			var fs := 20 if big else 14
			var col := Color(0.88, 0.36, 0.26) if deg == 0 else Color(0.88, 0.78, 0.58)
			col.a = fade
			var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			c.draw_string_outline(font, Vector2(x - tw / 2.0, y + fs * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0, 0, 0, fade * 0.7))
			c.draw_string(font, Vector2(x - tw / 2.0, y + fs * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		else:
			c.draw_line(Vector2(x, 12), Vector2(x, 18), Color(0.85, 0.8, 0.7, 0.55 * fade), 1.5)
	# Lagerfeuer-Symbol: am Rand festhalten, wenn es hinter einem liegt
	var to_camp: Vector3 = -(p.world.bigcave.top_pos(p.global_position) as Vector3)
	to_camp.y = 0
	if to_camp.length() > 1.5:
		var rel := clampf(wrapf(_bearing(to_camp) - heading, -180.0, 180.0), -COMPASS_SPAN / 2.0 + 4.0, COMPASS_SPAN / 2.0 - 4.0)
		var x := mid + rel * px_per_deg
		# altes Lagerfeuer-Symbol (Holzscheite mit flackernder Flamme); _hourglass bleibt als Alternative
		var f := Vector2(x, 62)
		c.draw_line(f + Vector2(-8, 6), f + Vector2(8, 2), Color(0.45, 0.28, 0.12), 3)
		c.draw_line(f + Vector2(-8, 2), f + Vector2(8, 6), Color(0.38, 0.23, 0.1), 3)
		var flick := sin(time * 9.0) * 1.2
		c.draw_colored_polygon(PackedVector2Array([f + Vector2(-6, 2), f + Vector2(-3, -6), f + Vector2(0, -11 - flick), f + Vector2(3, -6), f + Vector2(6, 2)]), Color(1, 0.45, 0.1))
		c.draw_colored_polygon(PackedVector2Array([f + Vector2(-3, 2), f + Vector2(0, -6 - flick), f + Vector2(3, 2)]), Color(1, 0.9, 0.4))
		var dist := "%d m" % roundi(to_camp.length())
		c.draw_string_outline(font, Vector2(x + 12, f.y + 6), dist, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0, 0, 0, 0.8))
		c.draw_string(font, Vector2(x + 12, f.y + 6), dist, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.86, 0.66))
	# Entdeckte, noch nicht bezwungene Dungeons: kleine Raute mit Entfernung (nur wenn sie im Blickfeld liegen)
	var wd = get_parent()
	if wd and "dungeons" in wd:
		for dg in wd.dungeons + wd.road.marks():
			if dg.get("cleared", false):
				continue
			var de: Vector2i = dg.origin - dg.fwd * 10
			if not wd.is_explored(de.x, de.y):
				continue
			var to_d := Vector3(de.x + 0.5, 0, de.y + 0.5) - Vector3(p.global_position.x, 0, p.global_position.z)
			if to_d.length() < 8.0 or to_d.length() > 100.0:   # Orte erst unter 100 m im Kompass
				continue
			var rel_d := wrapf(_bearing(to_d) - heading, -180.0, 180.0)
			if absf(rel_d) > COMPASS_SPAN / 2.0 - 4.0:
				continue
			var xd := mid + rel_d * px_per_deg
			var dcol := Color(0.8, 0.45, 1.0) if dg.kind == "temple" else Color(1.0, 0.62, 0.25)
			var dc := Vector2(xd, y)
			c.draw_colored_polygon(PackedVector2Array([dc + Vector2(0, -8), dc + Vector2(6, 0), dc + Vector2(0, 8), dc + Vector2(-6, 0)]), dcol)
			c.draw_polyline(PackedVector2Array([dc + Vector2(0, -8), dc + Vector2(6, 0), dc + Vector2(0, 8), dc + Vector2(-6, 0), dc + Vector2(0, -8)]), Color(0.1, 0.06, 0.04), 1.5)
			var dtxt := "%s %d m" % [tr(dg.name), roundi(to_d.length())]
			var dtw := font.get_string_size(dtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			c.draw_string_outline(font, Vector2(xd - dtw / 2.0, 70), dtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.8))
			c.draw_string(font, Vector2(xd - dtw / 2.0, 70), dtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, dcol.lightened(0.3))
	# Karawane: goldener Wagen mit Entfernung – ausgeblendet (Wunsch: nicht mehr im Kompass)
	var car = null   # wd.get_node_or_null("Karawane") if wd else null
	if car:
		var to_c := Vector3(car.global_position.x, 0, car.global_position.z) - Vector3(p.global_position.x, 0, p.global_position.z)
		var rel_c := wrapf(_bearing(to_c) - heading, -180.0, 180.0)
		if to_c.length() > 6.0 and absf(rel_c) < COMPASS_SPAN / 2.0 - 4.0:
			var cc := Vector2(mid + rel_c * px_per_deg, y)
			var gold := Color(1.0, 0.82, 0.35)
			c.draw_rect(Rect2(cc + Vector2(-7, -6), Vector2(14, 8)), gold)
			c.draw_rect(Rect2(cc + Vector2(-7, -6), Vector2(14, 8)), Color(0.15, 0.09, 0.03), false, 1.5)
			c.draw_circle(cc + Vector2(-4, 4), 2.5, Color(0.15, 0.09, 0.03))
			c.draw_circle(cc + Vector2(4, 4), 2.5, Color(0.15, 0.09, 0.03))
			var ctxt := "Caravan %d m" % roundi(to_c.length())
			var ctw := font.get_string_size(ctxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			c.draw_string_outline(font, Vector2(cc.x - ctw / 2.0, 70), ctxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.8))
			c.draw_string(font, Vector2(cc.x - ctw / 2.0, 70), ctxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, gold.lightened(0.3))
	# Wachturm-Warnung: rote Glocke in Richtung der nächsten Welle
	if Game.wave_dir != Vector3.INF:
		var to_w: Vector3 = Game.wave_dir - p.global_position
		var rel_w := clampf(wrapf(_bearing(to_w) - heading, -180.0, 180.0), -COMPASS_SPAN / 2.0 + 4.0, COMPASS_SPAN / 2.0 - 4.0)
		var xw := mid + rel_w * px_per_deg
		var pulse := 0.6 + 0.4 * sin(time * 6.0)
		var b := Vector2(xw, y)
		c.draw_colored_polygon(PackedVector2Array([b + Vector2(-7, 6), b + Vector2(-5, -4), b + Vector2(0, -8), b + Vector2(5, -4), b + Vector2(7, 6)]), Color(0.95, 0.2, 0.15, pulse))
		c.draw_circle(b + Vector2(0, 8), 2.5, Color(0.95, 0.2, 0.15, pulse))
		c.draw_string_outline(font, Vector2(xw - 20, 70), tr("Wave!"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0, 0, 0, 0.8))
		c.draw_string(font, Vector2(xw - 20, 70), tr("Wave!"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.4, 0.3))
	# Mittelmarke: kleines Messing-Dreieck oben
	var tri := PackedVector2Array([Vector2(mid - 7, 0), Vector2(mid + 7, 0), Vector2(mid, 10)])
	c.draw_colored_polygon(tri, BRASS)
	tri.append(tri[0])
	c.draw_polyline(tri, BRASS.darkened(0.6), 1.0)


## Sanduhr aus Messing unter dem Kompass: zeigt zum Lager.
func _hourglass(c: Control, at: Vector2) -> void:
	var dark := BRASS.darkened(0.6)
	for t in [PackedVector2Array([at + Vector2(-5, -8), at + Vector2(5, -8), at]), PackedVector2Array([at + Vector2(-5, 8), at + Vector2(5, 8), at])]:
		c.draw_colored_polygon(t, BRASS)
		var o: PackedVector2Array = t.duplicate()
		o.append(t[0])
		c.draw_polyline(o, dark, 1.0)
	for yy in [-10.0, 8.0]:
		c.draw_rect(Rect2(at + Vector2(-6.5, yy), Vector2(13, 2.5)), BRASS.lerp(Color(0.5, 0.35, 0.15), 0.4))
		c.draw_rect(Rect2(at + Vector2(-6.5, yy), Vector2(13, 2.5)), dark, false, 1.0)


var boss_bar: Control
var totem_bar: Control
const PARCH := false   # Zettel oben links zeigen


## Lebensbalken des Ork-Häuptlings, solange er lebt.
var _boss_lag := 1.0      # nachlaufender heller Balken (zeigt den gerade erlittenen Schaden)
var _boss_shown: Node = null


func _draw_boss_bar() -> void:
	var pl = get_parent().get("player")
	# Nur Bosse auf derselben Ebene wie der Spieler (Höhlentroll unter der Erde nicht von oben),
	# Burg-Häuptlinge erst, wenn man ihnen nahe kommt oder sie einen jagen.
	var bosses := []
	for b in get_tree().get_nodes_in_group("bosses") + get_tree().get_nodes_in_group("leaders"):
		if b.hp <= 0:
			continue
		if pl:
			var dy := absf(b.global_position.y - pl.global_position.y)
			var flat := Vector2(b.global_position.x - pl.global_position.x, b.global_position.z - pl.global_position.z).length()
			if dy > 8.0:
				continue
			if b.guard and not b.alerted and flat > 30.0:
				continue
			if flat > (60.0 if b.alerted else 40.0):
				continue
		bosses.append(b)
	if bosses.is_empty():
		_boss_shown = null
		return
	var b = bosses[0]
	if pl:   # mehrere Bosse: der nächste
		for o in bosses:
			if o.global_position.distance_to(pl.global_position) < b.global_position.distance_to(pl.global_position):
				b = o
	var frac := clampf(b.hp / float(b.get_meta("max_hp", b.hp)), 0.0, 1.0)
	if b != _boss_shown:
		_boss_shown = b
		_boss_lag = frac
	_boss_lag = maxf(frac, move_toward(_boss_lag, frac, get_process_delta_time() * 0.35))
	var w := boss_bar.size.x
	var bar := Rect2(24, 18, w - 48, 16)
	_life_bar(bar, frac, _boss_lag, Color(0.85, 0.12, 0.08))
	# Name in der Schrift des HUD, darunter klein die Phase
	var font := UiStyle.body_font()
	var txt := tr(b.get_meta("boss_name", b.STATS[b.kind].name))
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	boss_bar.draw_string_outline(font, Vector2((w - tw) / 2, 12), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(0, 0, 0, 0.9))
	boss_bar.draw_string(font, Vector2((w - tw) / 2, 12), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.85, 0.6))
	if b.boss_phase > 1:
		var ph := "Phase %d" % b.boss_phase
		var pw := font.get_string_size(ph, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		boss_bar.draw_string_outline(font, Vector2((w - pw) / 2, bar.end.y + 18), ph, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0, 0, 0, 0.9))
		boss_bar.draw_string(font, Vector2((w - pw) / 2, bar.end.y + 18), ph, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.55, 0.4))


var _tot_hp := -1.0
var _tot_until := 0.0   # bis dahin ist der Balken zu sehen
var _tot_lag := 1.0


var _tot_phase := -1
var _tot_call := -1e9   # letzte Warnung (Zeit)


## Signalfeuer im Blick behalten: bei Treffern Glocke und Meldung, bei jeder neuen Phase ein Horn.
func _watch_totem() -> void:
	var tot = get_parent().get_node_or_null("Camp/Totem")
	if tot == null:
		return
	if tot.hp < _tot_hp - 0.01:
		_tot_until = time + 10.0
		if time - _tot_call > 20.0 and tot.hp > 0.0:
			Sfx.ui("bell", -6.0)
			Game.notify("The signal fire is under attack!")
		_tot_call = time
	var ph: int = tot.phase()
	if ph > _tot_phase and _tot_phase >= 0 and tot.hp > 0.0:
		Sfx.ui("horn", -9.0)
		Game.notify(tot.PHASE_NAMES[ph])
	_tot_phase = ph
	_tot_hp = tot.hp
	var frac := clampf(tot.hp / tot.max_hp, 0.0, 1.0)
	_tot_lag = maxf(frac, move_toward(_tot_lag, frac, get_process_delta_time() * 0.35))
	totem_bar.visible = tot.hp > 0.0 and (time < _tot_until or get_parent().is_night and frac < 0.99) and not (map_panel and map_panel.visible)
	if totem_bar.visible:
		totem_bar.position.y = get_viewport().get_visible_rect().size.y - 44.0 if Game.ui_open else (160.0 if _boss_shown and is_instance_valid(_boss_shown) else 104.0)
		totem_bar.queue_redraw()


## Lebensbalken des Signalfeuers: sobald es getroffen wird, und nachts, solange es angeschlagen ist. Jedes Viertel hat seine Farbe.
func _draw_totem_bar() -> void:
	var tot = get_parent().get_node_or_null("Camp/Totem")
	if tot == null:
		return
	var bar := Rect2(20, 22, totem_bar.size.x - 40, 12)
	_life_bar(bar, clampf(tot.hp / tot.max_hp, 0.0, 1.0), _tot_lag, tot.PHASE_COLORS[tot.phase()], totem_bar)
	var f := UiStyle.body_font()
	var s := tr("Signal fire  %d / %d") % [ceili(tot.hp), tot.max_hp]
	var at := Vector2(bar.get_center().x - f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x / 2, bar.position.y - 8)
	totem_bar.draw_string_outline(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0, 0, 0, 0.85))
	totem_bar.draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 0.85, 0.6))


func _life_bar(bar: Rect2, frac: float, lag: float, blood: Color, on: Control = boss_bar) -> void:
	var dark := Color(0.06, 0.03, 0.02, 0.92)
	# Rahmen: dunkles Eisen mit Messingkante, an den Enden spitze Zierkappen
	on.draw_rect(bar.grow(4), dark)
	for side in [-1.0, 1.0]:
		var x := bar.position.x - 4.0 if side < 0 else bar.end.x + 4.0
		var cy := bar.get_center().y
		var cap := PackedVector2Array([Vector2(x, cy - 12), Vector2(x - side * 14, cy), Vector2(x, cy + 12)])
		on.draw_colored_polygon(cap, dark)
		var capl := cap.duplicate()
		capl.append(cap[0])
		on.draw_polyline(capl, BRASS, 1.5)
		on.draw_circle(Vector2(x - side * 5, cy), 2.5, BRASS)
	# nachlaufender Schaden, dann das Blut mit Verlauf und Glanz
	on.draw_rect(Rect2(bar.position, Vector2(bar.size.x * lag, bar.size.y)), Color(0.95, 0.75, 0.45, 0.75))
	var fw := bar.size.x * frac
	if fw > 0.5:
		var steps := 12
		for i in steps:
			var t := float(i) / steps
			var col := blood.darkened(0.5).lerp(blood, sin(t * PI))
			on.draw_rect(Rect2(bar.position.x, bar.position.y + bar.size.y * t, fw, bar.size.y / steps + 0.5), col)
		on.draw_rect(Rect2(bar.position.x, bar.position.y + 2, fw, 2), Color(1, 0.55, 0.45, 0.45))
		if frac < 0.3:   # wenig Leben: pulsiert
			on.draw_rect(Rect2(bar.position, Vector2(fw, bar.size.y)), Color(1, 0.3, 0.2, 0.15 + 0.15 * sin(time * 8.0)))
	for k in range(1, 4):   # Viertelmarken
		var mx := bar.position.x + bar.size.x * k / 4.0
		on.draw_line(Vector2(mx, bar.position.y), Vector2(mx, bar.end.y), Color(0, 0, 0, 0.45), 1.0)
	on.draw_rect(bar.grow(4), BRASS.darkened(0.25), false, 2.0)
	on.draw_rect(bar.grow(1), Color(0, 0, 0, 0.6), false, 1.0)


func _on_player_hit(amount: float) -> void:
	hurt_flash = clampf(hurt_flash + 0.45 + amount / 25.0, 0.0, 1.0)


## Lebenskugel: Blut im runden Glas, im Ring darum die blaue Ausdauer (gezeichnet unter dem Bild, in Bildpixeln).
func _draw_orb() -> void:
	const R := 50.0
	var hp := clampf(Game.player_hp / Game.hp_max(), 0.0, 1.0)
	var st := clampf(Game.player_stamina / (Game.STAMINA_MAX * (1.0 + Game.ts("stam_max"))), 0.0, 1.0)
	needs.draw_circle(ORB_C, 70.0, Color(0.05, 0.05, 0.07, 0.85))
	if st > 0.0:
		var glow := Color.WHITE if st > 0.25 else Color.WHITE.lerp(Color(1.6, 0.7, 0.5), 0.4 + 0.3 * sin(time * 7.0))
		var n := ceili(64 * st)
		for i in n:   # Runenring, Stück für Stück bis zum Rest der Ausdauer
			var d0 := Vector2.from_angle(-PI / 2 + TAU * st * i / n)
			var d1 := Vector2.from_angle(-PI / 2 + TAU * st * (i + 1) / n)
			var uv := PackedVector2Array()
			for q in [d0 * 91.0, d1 * 91.0, d1 * 116.0, d0 * 116.0]:
				uv.append((Vector2(127.5, 128) + q) / UI_ORB.get_size())
			needs.draw_primitive(PackedVector2Array([ORB_C + d0 * 54.0, ORB_C + d1 * 54.0, ORB_C + d1 * 68.0, ORB_C + d0 * 68.0]), PackedColorArray([glow, glow, glow, glow]), uv, UI_ORB)
	needs.draw_circle(ORB_C, R, Color(0.1, 0.02, 0.02))
	if hp > 0.0:
		var circle := PackedVector2Array()
		for k in 64:
			circle.append(ORB_C + Vector2.from_angle(TAU * k / 64.0) * R)
		var level := ORB_C.y + R - 2.0 * R * hp
		var blood := PackedVector2Array([ORB_C + Vector2(R + 2, R + 2), ORB_C + Vector2(-R - 2, R + 2)])
		for i in 17:   # wellige Oberfläche
			var x := lerpf(-R - 2, R + 2, i / 16.0)
			blood.append(Vector2(ORB_C.x + x, level + (sin(time * 3.0 + x * 0.12) * 1.2 if hp < 0.999 else -3.0)))
		for poly in Geometry2D.intersect_polygons(circle, blood):
			if _area(poly) > 1.0:   # winzige Reste lassen sich nicht zeichnen
				_painted(poly, UI_ORB, ORB_C, Vector2(127.5, 128), 74.0 / R)
	if Game.player_hp < 30:
		needs.draw_circle(ORB_C, R, Color(1, 0.2, 0.12, 0.12 + 0.12 * sin(time * 8.0)))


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


## Wetter als Symbol: Sonne (nachts Mond), bei Regen eine Wolke mit Tropfen, bei Sturm dunkle Wolke mit Blitz,
## im Schneegebiet Flocken. Tooltip sagt es in Worten.
## Jahreszeit als Symbol: Frühling Blüte, Sommer Sonne, Herbst Ahornblatt, Winter Schneeflocke.
func _draw_season_icon(si: int) -> void:
	var ic := weather_icon
	ic.draw_set_transform(ic.size / 2.0 * (1.0 - 0.68), 0.0, Vector2(0.68, 0.68))
	var c := ic.size / 2.0
	var ink := Color(0.1, 0.06, 0.03, 0.85)
	ic.tooltip_text = ["Spring", "Summer", "Autumn", "Winter"][si]
	match si:
		0:   # Blüte: fünf rosa Blätter, gelbe Mitte
			for k in 5:
				ic.draw_circle(c + Vector2.from_angle(TAU * k / 5.0 - PI / 2.0) * 9.0, 8.0, ink)
			for k in 5:
				ic.draw_circle(c + Vector2.from_angle(TAU * k / 5.0 - PI / 2.0) * 9.0, 6.5, Color(1.0, 0.72, 0.82))
			ic.draw_circle(c, 5.0, ink)
			ic.draw_circle(c, 4.0, Color(1.0, 0.85, 0.25))
		1:   # Sonne
			for k in 8:
				var a := TAU * k / 8.0 + time * 0.3
				ic.draw_line(c + Vector2.from_angle(a) * 12.0, c + Vector2.from_angle(a) * 18.0, Color(1, 0.8, 0.25), 3.0)
			ic.draw_circle(c, 11.0, ink)
			ic.draw_circle(c, 9.5, Color(1, 0.85, 0.3))
		2:   # Ahornblatt (orange) mit Stiel
			var pts := PackedVector2Array()
			for k in 10:
				pts.append(c + Vector2.from_angle(-PI / 2.0 + TAU * k / 10.0) * (15.0 if k % 2 == 0 else 7.0))
			ic.draw_line(c, c + Vector2(0, 17), Color(0.45, 0.22, 0.08), 2.5)
			ic.draw_colored_polygon(pts, Color(0.85, 0.35, 0.08))
			ic.draw_polyline(pts + PackedVector2Array([pts[0]]), ink, 1.5)
		3:   # Schneeflocke
			for k in 6:
				ic.draw_line(c, c + Vector2.from_angle(TAU * k / 6.0 - PI / 2.0) * 15.0, ink, 4.0)
			for k in 6:
				var d := Vector2.from_angle(TAU * k / 6.0 - PI / 2.0)
				var snow := Color(0.85, 0.95, 1.0)
				ic.draw_line(c, c + d * 15.0, snow, 2.0)
				ic.draw_line(c + d * 9.0, c + d * 9.0 + d.rotated(0.8) * 5.0, snow, 1.5)
				ic.draw_line(c + d * 9.0, c + d * 9.0 + d.rotated(-0.8) * 5.0, snow, 1.5)


const USE_SEASON_ICON := true   # oben rechts Jahreszeit statt Wetter (Wettersymbol bleibt erhalten)


func _draw_weather_icon() -> void:
	var w := Net.world()
	if w == null or not ("weather" in w):
		return
	if USE_SEASON_ICON and w.has_method("season_index"):
		_draw_season_icon(w.season_index())
		return
	weather_icon.draw_set_transform(weather_icon.size / 2.0 * (1.0 - 0.68), 0.0, Vector2(0.68, 0.68))   # Symbol auf 2/3 verkleinert
	var c := weather_icon.size / 2.0
	var wx: String = w.weather
	var snow: bool = w.get("_snowing") == true
	var night: bool = w.get("hour") != null and (w.hour < 6.0 or w.hour >= 20.0)
	weather_icon.tooltip_text = {"clear": "Clear", "rain": "Snow" if snow else "Rain", "storm": "Blizzard" if snow else "Storm"}.get(wx, "")
	var ink := Color(0.1, 0.06, 0.03, 0.85)
	if wx == "clear" or wx == "rain":   # Himmelskörper (bei Regen halb hinter der Wolke)
		var sc := c + (Vector2(-7, -7) if wx == "rain" else Vector2.ZERO)
		if night:
			weather_icon.draw_circle(sc, 11.0, ink)
			weather_icon.draw_circle(sc, 9.5, Color(0.95, 0.93, 0.8))
			weather_icon.draw_circle(sc + Vector2(5, -3), 8.5, Color(0.12, 0.14, 0.25))   # Sichel
		else:
			for k in 8:
				var a := TAU * k / 8.0 + time * 0.3
				weather_icon.draw_line(sc + Vector2.from_angle(a) * 12.0, sc + Vector2.from_angle(a) * 18.0, Color(1, 0.8, 0.25), 3.0)
			weather_icon.draw_circle(sc, 11.0, ink)
			weather_icon.draw_circle(sc, 9.5, Color(1, 0.85, 0.3))
	if wx == "clear":
		return
	var cloud := Color(0.85, 0.87, 0.9) if wx == "rain" else Color(0.42, 0.44, 0.5)
	var cc := c + Vector2(3, 0)
	for b in [[Vector2(-9, 2), 8.0], [Vector2(0, -4), 10.0], [Vector2(9, 2), 8.0], [Vector2(0, 4), 8.0]]:
		weather_icon.draw_circle(cc + b[0], b[1] + 1.5, ink)
	for b in [[Vector2(-9, 2), 8.0], [Vector2(0, -4), 10.0], [Vector2(9, 2), 8.0], [Vector2(0, 4), 8.0]]:
		weather_icon.draw_circle(cc + b[0], b[1], cloud)
	for k in 3:   # Tropfen oder Flocken fallen unter der Wolke
		var x := cc.x - 8.0 + k * 8.0
		var y := cc.y + 13.0 + fmod(time * (10.0 if snow else 26.0) + k * 4.0, 9.0)
		if snow:
			weather_icon.draw_circle(Vector2(x, y), 2.2, Color(1, 1, 1))
		else:
			weather_icon.draw_line(Vector2(x, y), Vector2(x - 1.5, y + 5.0), Color(0.45, 0.7, 1.0), 2.0)
	if wx == "storm" and fmod(time, 2.4) < 1.2:   # Blitz blinkt
		var bolt := PackedVector2Array([cc + Vector2(2, 4), cc + Vector2(-4, 14), cc + Vector2(1, 14), cc + Vector2(-3, 24), cc + Vector2(7, 10), cc + Vector2(2, 10), cc + Vector2(6, 4)])
		weather_icon.draw_colored_polygon(bolt, Color(1, 0.9, 0.3))


var _hud_redraw_t := 0.0   # Leistung: Lebenskugel, Bedürfnisse, Effekte und Wetter nur ~25-mal je Sekunde neu zeichnen


## Offenes Menü: Anzeigen, die sonst durchscheinen oder darüber liegen, treten zurück.
var veil: ColorRect
var _behind: Array = []
var _hush := 1.0


func _quiet(delta: float) -> void:
	var want := 0.0 if Game.ui_open else 1.0
	if _hush == want:
		return
	_hush = move_toward(_hush, want, delta * 7.0)
	veil.color.a = 0.45 * (1.0 - _hush)
	for n in _behind + [minimap]:
		if n:
			n.modulate.a = _hush


func _process(delta: float) -> void:
	_quiet(delta)
	if altar_panel and altar_panel.visible:   # Ladung im Altar-Menü live nachführen
		_altar_t -= delta
		if _altar_t <= 0.0:
			_altar_t = 0.1
			_update_altar_live()
	time += delta
	_hud_redraw_t -= delta
	var redraw := _hud_redraw_t <= 0.0
	if redraw:
		_hud_redraw_t = 0.04
	if weather_icon and redraw:
		weather_icon.queue_redraw()
	_tick_minimap(delta)
	_update_xp_anim(delta)
	_xp_pop_tick(delta)
	if class_needed() and not Game.ui_open:
		open_class_select()
	fps_t -= delta
	if fps_t <= 0.0:
		fps_t = 0.5
		var f := Engine.get_frames_per_second()
		fps_l.text = "%d FPS" % f
		fps_l.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6) if f >= 55 else (Color(1.0, 0.9, 0.45) if f >= 30 else Color(1.0, 0.5, 0.45)))
	if cd_ring:
		cd_ring.queue_redraw()
	if effects and redraw:
		effects.queue_redraw()
	if bld_panel and bld_panel.visible:
		bld_tick -= delta
		if bld_tick <= 0.0:   # Inventar läuft mit
			bld_tick = 1.0
			_refresh_building()
	if map_panel and map_panel.visible:
		map_tick -= delta
		if map_tick <= 0:
			map_tick = 0.25 if get_parent().wave_left.is_empty() else 0.04   # Punkte pulsieren flüssig
			map_view.queue_redraw()
			_map_update_info()
	if store_panel and store_panel.visible:
		store_tick -= delta
		if store_tick <= 0:
			store_tick = 0.4
			if store_sel == null or not is_instance_valid(store_sel):
				close_menus()
			elif str(_store_inv(store_sel).slots) != store_hash:
				_build_store()   # Arbeiter haben etwas gebracht oder geholt
	if workers_panel and workers_panel.visible:
		workers_tick -= delta
		if workers_tick <= 0:
			workers_tick = 0.5
			_update_worker_rows()
	gold.text = _gold_text()
	clock.text = Game.clock_text + ("
" + Game.camp_name if Game.camp_name != "" else "")
	if redraw:
		needs.queue_redraw()
	compass.queue_redraw()
	if redraw:
		boss_bar.queue_redraw()
		_watch_totem()
	if research_panel and research_panel.visible:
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
	var me = get_parent().get("player")
	if me and is_instance_valid(me) and me.has_method("air_temp"):
		var a: float = me.air_temp(false)
		_air = a if _air == INF else move_toward(_air, a, delta * 2.0)
		# Auskühlen und Überhitzen sieht man nur am Rand: voll, sobald es Leben kostet
		var on := 1.0 if Game.rule("cold") > 0.0 else 0.0
		var cold := on * clampf((36.6 - Game.body_temp) / (36.6 - me.FREEZE_TEMP), 0.0, 1.0)
		var heat := on * clampf((Game.body_temp - 37.4) / (me.HEAT_TEMP - 37.4), 0.0, 1.0)
		climate_fx.visible = cold > 0.0 or heat > 0.0
		climate_fx.material.set_shader_parameter("cold", cold)
		climate_fx.material.set_shader_parameter("heat", heat)
	if me and is_instance_valid(me) and sea_fx and me.get("air") != null:
		var dark := clampf(-me.air / me.FAINT_TIME, 0.0, 1.0)
		sea_fx.visible = me.underwater or dark > 0.0
		sea_fx.material.set_shader_parameter("water", 1.0 if me.underwater else 0.0)
		sea_fx.material.set_shader_parameter("dark", dark)
	if msg_timer > 0:
		msg_timer -= delta
		if msg_timer <= 0:
			msg_panel.hide()



# ------------------------------------------------------------ Buch des Wissens (K)
# Zwei Lesezeichen:
#  "Talente":   linke Seite = Talentbaum (unten Handwerk, nach oben drei Äste), rechte Seite = Klasse und Stufe
#  "Forschung": linke Seite = Kriegshandwerk (Werkzeug, Rüstung, Waffen), rechte Seite = Siedlung (Leben, Bauen, Verteidigung)
# Gelesen wird von unten nach oben: unten liegt, was man zuerst kann; Linien führen zum Nächsten.
const SHOW_RESEARCH_TABLE := true   # Forschung wieder im eigenen Fenster (die Bücher sind ausgeblendet)
const USE_BOOK := false   # Buch des Wissens ausgeblendet: Talente im Baum, Forschung im Fenster, Magie am Opferaltar
const BOOK_TEX := preload("res://assets/models/Skilltree_Buch.png")
const BOOK_SRC := Rect2(40, 190, 950, 690)   # Ausschnitt des Bildes (nur das Buch)
const BOOK_K := 0.66
const BOOK_R := 38.0 * BOOK_K   # Knotenradius auf dem Schirm
# Knotenmitten im Bild, linke Seite; die rechte Seite ist dieselbe Anordnung um 395 px verschoben
# genau vermessen (Mitte der Knotenrahmen); je Seite eigene Tabelle, die rechte Seite ist nicht exakt verschoben
const BOOK_SLOTS := [
	{"top": Vector2(313, 303), "ul": Vector2(207, 372), "ur": Vector2(418, 372), "c1": Vector2(313, 408), "ml": Vector2(186, 511), "c2": Vector2(312, 512),
		"mr": Vector2(438, 510), "c3": Vector2(313, 615), "ll": Vector2(208, 656), "lr": Vector2(417, 649), "bottom": Vector2(313, 720)},
	{"top": Vector2(710, 303), "ul": Vector2(604, 373), "ur": Vector2(814, 371), "c1": Vector2(711, 408), "ml": Vector2(585, 511), "c2": Vector2(710, 513),
		"mr": Vector2(835, 511), "c3": Vector2(710, 615), "ll": Vector2(607, 650), "lr": Vector2(815, 654), "bottom": Vector2(710, 720)}]
const BOOK_RIGHT_DX := 397.0
# Talente (linke Seite): Mitte = Körper & Kampf, links = Rohstoffe, rechts = Versorgung & Jagd
const BOOK_TALENTS := {"crafting": "bottom", "vitality": "c3", "cooking": "c2", "endurance": "c1", "combat": "top",
	"wood": "ll", "mining": "ml", "digging": "ul", "farming": "lr", "fishing": "mr", "archery": "ur"}
# Forschung: [Seite 0/1, Platz]
const BOOK_RESEARCH := {
	"arrow_workshop": [0, "bottom"], "iron_tools": [0, "ll"], "tools": [0, "ml"], "whetstone": [0, "ul"],
	"copper": [0, "c3"], "iron_armor": [0, "c2"], "warcraft": [0, "top"], "fire_arrows": [0, "lr"], "iron_weapons": [0, "mr"],
	"farming": [1, "bottom"], "medicine": [1, "ll"], "scouting": [1, "ml"], "sawmill": [1, "c3"], "stonemason": [1, "c2"],
	"fortification": [1, "c1"], "masonry": [1, "top"], "hardened_wood": [1, "lr"], "sharp_bolts": [1, "mr"], "altar": [1, "ul"]}
const BOOK_PAGE_TITLES := {"talents": ["Talents", ""], "magic": ["Magic", ""], "research": ["Warcraft", "Settlement"]}
# Magie (linke Seite) auf passenden Bildern: Arkan = Stab mit Wirbel (Mitte), Mana = Stern,
# Feuer = Flammenschwert, Frost = Stab mit Funken; die übrigen Bilder deckt Pergament ab
const BOOK_MAGIC := {}   # Magietalente jetzt im Talentbaum; vorher: {"arcane": "c2", "mana": "mr", "pyromancy": "ml", "cryomancy": "ul"}
const BOOK_MAGIC_OLD := ["c2", "mr", "ml", "ul"]   # deren Bilder werden mit Pergament abgedeckt
# Magie-Forschung (Game.MAGIC_RESEARCH) auf den übrigen Plätzen; eigene Bilder statt der Talentbilder
const BOOK_MAGIC_RESEARCH := {"spell_power": "c3", "mana_flow": "ll", "sacrifice": "lr",
	"wand_fire": "c1", "wand_frost": "ur", "spell_master": "top"}
var book_panel: Control
var book_nodes: Control
var book_info: VBoxContainer
var book_head: Label
var book_mode := "talents"
var book_sel := "crafting"   # gewählter Knoten: Talent- oder Forschungs-Id


## Buch gleich bei einem Reiter öffnen (Magietisch: Magie).
func open_book(mode: String) -> void:
	if not USE_BOOK:
		if mode == "research":
			open_research(null)
		elif mode == "magic":
			Game.notify("Magic research is at the sacrificial altar")
		else:
			_open_tree()
		return
	if mode == "magic" and not Game.magic_unlocked():
		Game.notify("Magic opens up to you from level %d" % Game.magic_level())
		mode = "research"
	book_mode = mode
	if mode == "magic":
		book_sel = "spell_power"
	elif mode == "research":
		book_sel = _first_open_research()
	if mode == "talents" and Game.USE_TREE:   # Talente: der große Talentbaum statt der Buchseite
		_open_tree()
		return
	if book_panel == null or not book_panel.visible:
		toggle_book()
	if book_panel != null and book_panel.visible:
		_refresh_book()


## Opferaltar-Menü: Mana des Altars, Fächer für Stäbe (laden), eigene Stäbe hineinlegen, Magie-Forschung.
var altar_panel: PanelContainer
var altar_box: VBoxContainer
var altar_node: Node
var _altar_t := 0.0


func open_altar(alt: Node) -> void:
	close_menus()
	altar_node = alt
	if altar_panel == null:
		altar_panel = _panel(860, 680)
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		altar_panel.add_child(sc)
		altar_box = VBoxContainer.new()
		altar_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		altar_box.add_theme_constant_override("separation", 8)
		sc.add_child(altar_box)
	_refresh_altar()
	move_child(altar_panel, -1)
	altar_panel.show()
	_over_hotbar(altar_panel, 860, 680)
	Game.set_ui_open(true)


const ALTAR_RESEARCH := false   # Magie-Forschung im Altar-Menü ausgeblendet
var altar_mana_l: Label
var altar_bar: ProgressBar
var altar_slot_l: Array = []


## Feld, auf das man Gegenstände zieht (ok: nimmt es an?, act: was passiert).
func _drop_field(text: String, size: Vector2, ok: Callable, act: Callable) -> Panel:
	var t := Panel.new()
	t.custom_minimum_size = size
	t.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	t.draw.connect(func():   # runder Platz mit Zauberschein
		var o := Vector2(size.x / 2, 42)
		for i in 4:
			t.draw_circle(o, 44.0 - i * 2.0, Color(0.5, 0.3, 0.8, 0.07))
		t.draw_circle(o, 36, Color(0.14, 0.1, 0.18))
		t.draw_arc(o, 36, 0, TAU, 48, Color(0.62, 0.46, 0.85), 2.0, true)
		if t.has_meta("charge"):
			t.draw_arc(o, 36, -PI / 2, -PI / 2 + TAU * clampf(t.get_meta("charge"), 0.0, 1.0), 48, Color(0.6, 0.85, 1.0), 4.0, true))
	t.set_drag_forwarding(Callable(), func(_p, d): return d is Dictionary and d.has("id") and ok.call(d.id), func(_p, d):
		act.call(d)
		_refresh_altar())
	var l := _label(text, 14, t)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_bottom = -6
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.modulate.a = 0.75
	return t


func _refresh_altar() -> void:
	if altar_box == null or not is_instance_valid(altar_node):
		return
	for c in altar_box.get_children():
		altar_box.remove_child(c)
		c.queue_free()
	var a = altar_node
	var t := _title("Sacrificial Altar", 30, altar_box)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_color", Color(0.75, 0.6, 1.0))
	altar_mana_l = _label("", 17, altar_box)
	altar_bar = ProgressBar.new()
	altar_bar.custom_minimum_size = Vector2(0, 14)
	altar_bar.show_percentage = false
	altar_bar.modulate = Color(0.6, 0.7, 1.0)
	altar_box.add_child(altar_bar)
	# eine Reihe: Fächer für Stäbe (hineinziehen, Klick nimmt heraus), Opferplatz, was daraus geworden ist
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	altar_box.add_child(row)
	altar_slot_l = []
	var ws: Array = a.altar_wands()
	for i in maxi(a.ALTAR_SLOTS, ws.size()):   # ältere Stände mit mehr Stäben: die übrigen lassen sich noch herausnehmen
		var f := _drop_field("Staff" if i >= ws.size() else "", Vector2(110, 118), func(id): return id in Game.WANDS and a.altar_wands().size() < a.ALTAR_SLOTS, func(d): a.altar_put(d.id))
		row.add_child(f)
		if i < ws.size():
			var wid: String = ws[i][0]
			var ic := Control.new()
			_place(ic, Control.PRESET_TOP_LEFT, 31, 18, 79, 66)
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ic.draw.connect(_draw_icon.bind(ic, wid))
			f.add_child(ic)
			var sl := _label("", 13, f)
			sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
			sl.offset_top = -36
			sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			altar_slot_l.append(sl)
			f.tooltip_text = "Click: take %s out" % Game.item_name(wid)
			f.gui_input.connect(func(ev):
				if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
					a.altar_take(i)
					_refresh_altar())
	row.add_child(VSeparator.new())
	row.add_child(_drop_field("Sacrifice", Vector2(130, 118), func(id): return id not in Game.WANDS and Game.count(id) > 0 and id != "gold", func(d):
		var n := _drag_amount(d)
		if n <= 0:
			return
		if d.has("slot"):
			Piles.take(d.slot, n)
		a.altar_sacrifice(d.id, n)))
	row.add_child(VSeparator.new())
	for e in Game.ELEMENTS:   # Elemente als farbige Kugeln
		var orb := Control.new()
		orb.custom_minimum_size = Vector2(74, 118)
		orb.draw.connect(func():
			var o := Vector2(37, 42)
			var col: Color = Game.ELEMENT_COLORS[e]
			var there := int(Game.elements.get(e, 0)) > 0
			orb.draw_circle(o, 27, col.darkened(0.45 if there else 0.75))
			orb.draw_circle(o + Vector2(-3, -4), 20, col.darkened(0.15 if there else 0.68))
			orb.draw_circle(o + Vector2(-9, -11), 6, Color(1, 1, 1, 0.45 if there else 0.08)))
		var ol := _label(str(int(Game.elements.get(e, 0))), 18, orb)
		_place(ol, Control.PRESET_TOP_WIDE, 0, 29, 0, 55)
		ol.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ol.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.04))
		ol.add_theme_constant_override("outline_size", 6)
		_caption(Game.ELEMENT_NAMES[e], 76, orb)
		row.add_child(orb)
	var how := _label("Drag a staff in and it slowly soaks up the altar's mana. Whatever you sacrifice turns into elements.", 14, altar_box)
	how.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	how.modulate.a = 0.75
	# dein Inventar zum Herausziehen
	var g := GridContainer.new()
	g.columns = 11   # kleine Kacheln: das ganze Inventar (samt Hotbar-Sachen) passt ins Fenster
	g.add_theme_constant_override("h_separation", 5)
	g.add_theme_constant_override("v_separation", 5)
	var gc := CenterContainer.new()
	gc.add_child(g)
	altar_box.add_child(gc)
	Piles.sync()
	for i in Game.inv_order.size():   # nur der Rucksack: die Hotbar steht darunter, auch aus ihr kann man ziehen
		var id: String = Game.inv_order[i]
		if id != "" and id != "gold" and Piles.amount(i) > 0:
			var tl := _tile(id, Piles.amount(i), true)
			tl.set_drag_forwarding(_inv_drag.bind(tl, id, i), Callable(), Callable())
			g.add_child(tl)
	if ALTAR_RESEARCH and Game.magic_unlocked():
		_title("Magic research", 22, altar_box)
		for id in Game.MAGIC_RESEARCH:
			var r: Dictionary = Game.MAGIC_RESEARCH[id]
			if r.get("hidden", false):
				continue
			var rr := HBoxContainer.new()
			altar_box.add_child(rr)
			var done: bool = Game.magic_known(id)
			var l := _label("%s%s" % [r.name, "" if done else "  ·  " + Game.magic_research_cost_text(id)], 15, rr)
			l.tooltip_text = r.desc
			l.mouse_filter = Control.MOUSE_FILTER_PASS
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			var lock := Game.magic_research_lock(id)
			b.text = "✓" if done else "Research"
			b.disabled = lock != ""
			b.tooltip_text = r.desc + ("" if lock == "" else "\n" + lock)
			b.pressed.connect(func():
				Game.learn_magic_research(id)
				_refresh_altar())
			rr.add_child(b)
	_update_altar_live()


## Mana und Ladung live (zwei Nachkommastellen).
func _update_altar_live() -> void:
	if not is_instance_valid(altar_node) or altar_mana_l == null:
		return
	var a = altar_node
	altar_mana_l.text = "Altar mana %d / %d  (+%.1f per minute)" % [int(a.altar_mana()), a.altar_cap(), a.ALTAR_REGEN * 60.0 * (1.0 + Game.ts("altar_charge"))]
	altar_bar.max_value = a.altar_cap()
	altar_bar.value = a.altar_mana()
	var ws: Array = a.altar_wands()
	for i in mini(ws.size(), altar_slot_l.size()):
		if is_instance_valid(altar_slot_l[i]):
			altar_slot_l[i].text = "%s\n%d %%" % [Game.item_name(ws[i][0]), int(a.slot_charge(i) * 100.0)]
			altar_slot_l[i].get_parent().set_meta("charge", a.slot_charge(i))
			altar_slot_l[i].get_parent().queue_redraw()


## Großer Talentbaum (scripts/skill_tree.gd) statt der Talentseite im Buch.
var tree_panel: Control
var rtree_panel: Control   # Werkstättenbaum am Forschungstisch
const USE_WORKSHOP_TREE := true   # false = alte Forschungsliste


func _open_tree() -> void:
	close_menus()
	if not Game.xp_unlocked:
		Game.notify("The talent tree opens only after the introduction")
		return
	if tree_panel == null:
		tree_panel = Control.new()
		tree_panel.set_script(preload("res://scripts/skill_tree.gd"))
		tree_panel.icon_fn = model_icon
		tree_panel.on_magic = func():
			tree_panel.close()
			open_book("magic" if Game.magic_unlocked() else "research")
		add_child(tree_panel)
	tree_panel.refresh()
	move_child(tree_panel, -1)
	tree_panel.show()
	Game.set_ui_open(true)


func toggle_book() -> void:
	if not USE_BOOK:   # K: nur noch der Talentbaum
		if tree_panel != null and tree_panel.visible:
			close_menus()
		else:
			_open_tree()
		return
	var show := (book_panel == null or not book_panel.visible) and (tree_panel == null or not tree_panel.visible)
	close_menus()
	if not show:
		return
	if not Game.xp_unlocked:   # Buch, Talente und Forschung erst nach der Einleitung
		Game.notify("The Book of Knowledge opens only after the introduction")
		return
	if Game.USE_TREE and book_mode == "talents":
		_open_tree()
		return
	if book_panel == null:
		_make_book()
	_refresh_book()
	move_child(book_panel, -1)   # vor die Hotbar (die nach dem Inventar wieder zuoberst eingehängt wird)
	book_panel.show()
	Game.set_ui_open(true)


func _book_pos(p: Vector2) -> Vector2:
	return (p - BOOK_SRC.position) * BOOK_K


func _make_book() -> void:
	var bw := BOOK_SRC.size.x * BOOK_K
	var bh := BOOK_SRC.size.y * BOOK_K
	book_panel = Control.new()
	_place(book_panel, Control.PRESET_CENTER, -bw / 2, -bh / 2 - 30, bw / 2, bh / 2 + 74)
	add_child(book_panel)
	book_panel.hide()
	var tabs := HBoxContainer.new()   # Lesezeichen, daneben Stufe und Punkte
	tabs.position = Vector2(40, 0)
	tabs.add_theme_constant_override("separation", 8)
	book_panel.add_child(tabs)
	for m in [["talents", "Talents"], ["magic", "Magic"], ["research", "Research"]]:
		var tb := Button.new()
		tb.name = m[0]
		tb.text = m[1]
		tb.toggle_mode = true
		tb.custom_minimum_size = Vector2(118, 0)
		tb.add_theme_font_size_override("font_size", 15)
		tb.focus_mode = Control.FOCUS_NONE
		var mm: String = m[0]
		tb.pressed.connect(func():
			if mm == "talents" and Game.USE_TREE:
				book_mode = mm
				_open_tree()
				return
			book_mode = mm
			book_sel = {"talents": "crafting", "magic": "spell_power"}.get(mm, "") if mm != "research" else _first_open_research()
			Sfx.ui("ui_click", -10.0)
			_refresh_book())
		tabs.add_child(tb)
	book_head = _label("", 15, tabs)
	book_head.add_theme_color_override("font_color", Color(1, 0.88, 0.6))
	var tex := AtlasTexture.new()
	tex.atlas = BOOK_TEX
	tex.region = BOOK_SRC
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.position = Vector2(0, 30)
	tr.size = Vector2(bw, bh)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	book_panel.add_child(tr)
	book_nodes = Control.new()
	book_nodes.position = Vector2(0, 30)
	book_nodes.size = Vector2(bw, bh)
	book_nodes.mouse_filter = Control.MOUSE_FILTER_PASS
	book_nodes.draw.connect(_draw_book_nodes)
	book_panel.add_child(book_nodes)
	var info := PanelContainer.new()
	info.add_theme_stylebox_override("panel", UiStyle.frame(Color(0.17, 0.12, 0.08), 0.95, 10))
	info.position = Vector2(20, 30 + bh - 22)
	info.size = Vector2(bw - 40, 96)
	book_panel.add_child(info)
	book_info = VBoxContainer.new()
	book_info.add_theme_constant_override("separation", 3)
	info.add_child(book_info)


## Erste Forschung, die man jetzt angehen kann (sonst die erste offene).
func _first_open_research() -> String:
	for id in BOOK_RESEARCH:
		if not Game.research_known(id) and Game.research_lock(id) == "":
			return id
	for id in BOOK_RESEARCH:
		if not Game.research_known(id):
			return id
	return "arrow_workshop"


## [Id, Mitte im Bild] aller Knoten der aktuellen Doppelseite.
func _book_targets() -> Array:
	var out := []
	if book_mode != "research":
		var slots: Dictionary = BOOK_TALENTS if book_mode == "talents" else BOOK_MAGIC
		for sid in slots:
			out.append([sid, BOOK_SLOTS[0][slots[sid]]])
		if book_mode == "magic":
			for rid in BOOK_MAGIC_RESEARCH:
				out.append([rid, BOOK_SLOTS[0][BOOK_MAGIC_RESEARCH[rid]]])
	else:
		for rid in BOOK_RESEARCH:
			var pl: Array = BOOK_RESEARCH[rid]
			out.append([rid, BOOK_SLOTS[pl[0]][pl[1]]])
	return out


## Zustand eines Knotens: "done" (gelernt/voll), "open" (jetzt möglich), "locked".
func _book_state(id: String) -> String:
	if id in Game.MAGIC_RESEARCH:
		if Game.magic_known(id):
			return "done"
		return "locked" if Game.magic_research_lock(id).begins_with("needs") else "open"
	if book_mode != "research":
		var r := int(Game.talents.get(id, 0))
		if r >= Game.TALENT_MAX:
			return "done"
		if Game.talent_lock(id) != "":
			return "locked"
		return "some" if r > 0 else "open"
	if Game.research_known(id):
		return "done"
	return "locked" if Game.research_lock(id) != "" else "open"


func _refresh_book() -> void:
	for tb in book_panel.get_child(0).get_children():
		if tb is Button:
			tb.button_pressed = tb.name == book_mode
	book_head.text = "  Level %d (%d %%)  ·  Talent points %d\n  %s" % [Game.level, 100.0 * Game.xp / Game.xp_need(Game.level), Game.talent_points, Game.elements_text(Game.elements, false)]
	var mt: Button = book_panel.get_child(0).get_node("magic")
	mt.disabled = not Game.magic_unlocked()
	mt.text = "Magic" if not mt.disabled else "🔒 Magic (Lv. %d)" % Game.magic_level()
	mt.tooltip_text = "" if not mt.disabled else "Magic opens up to you from level %d" % Game.magic_level()
	for c in book_nodes.get_children():
		book_nodes.remove_child(c)
		c.queue_free()
	for t in _book_targets():
		var id: String = t[0]
		var c := _book_pos(t[1])
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.position = c - Vector2(BOOK_R, BOOK_R)
		b.size = Vector2(BOOK_R, BOOK_R) * 2.0
		for st in ["normal", "hover", "pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		b.tooltip_text = _book_name(id)
		b.pressed.connect(func():
			book_sel = id
			Sfx.ui("ui_click", -10.0)
			_refresh_book())
		book_nodes.add_child(b)
		var st := _book_state(id)
		# Name als Schildchen unter dem Knoten
		var l := Label.new()
		l.text = _book_name(id)
		l.add_theme_font_size_override("font_size", 10)
		l.add_theme_color_override("font_color", Color(0.45, 0.36, 0.28) if st == "locked" else Color(0.22, 0.11, 0.03))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 0.72, 0.35, 0.97) if id == book_sel else Color(0.94, 0.86, 0.69, 0.92)   # gewählt: leuchtend
		sb.set_corner_radius_all(3)
		sb.content_margin_left = 3
		sb.content_margin_right = 3
		sb.content_margin_top = -1
		sb.content_margin_bottom = -1
		l.add_theme_stylebox_override("normal", sb)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		book_nodes.add_child(l)
		l.size = l.get_minimum_size()
		l.position = c + Vector2(-l.size.x / 2, BOOK_R - 2)
		# Rang bzw. Mindeststufe als Plakette oben rechts am Knoten
		var bd := Label.new()
		bd.text = _book_rank(id)
		bd.add_theme_font_size_override("font_size", 9)
		var sb2 := StyleBoxFlat.new()
		sb2.bg_color = Color(0.5, 0.2, 0.12, 0.95) if st == "locked" else (Color(0.55, 0.42, 0.1, 0.95) if st == "done" else Color(0.2, 0.14, 0.08, 0.95))
		sb2.set_corner_radius_all(6)
		sb2.content_margin_left = 4
		sb2.content_margin_right = 4
		sb2.content_margin_top = -1
		sb2.content_margin_bottom = -1
		bd.add_theme_stylebox_override("normal", sb2)
		bd.add_theme_color_override("font_color", Color(1, 0.93, 0.75))
		bd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		book_nodes.add_child(bd)
		bd.size = bd.get_minimum_size()
		bd.position = c + Vector2(BOOK_R * 0.45, -BOOK_R - 4)
	# Seitentitel
	var titles: Array = BOOK_PAGE_TITLES[book_mode]
	for k in 2:
		if titles[k] == "":
			continue
		var pt := Label.new()
		pt.text = titles[k]
		pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pt.add_theme_font_override("font", UiStyle.title_font())
		pt.add_theme_font_size_override("font_size", 15)
		pt.add_theme_color_override("font_color", Color(0.35, 0.18, 0.06))
		pt.position = _book_pos(Vector2(313 + BOOK_RIGHT_DX * k, 224)) + Vector2(-90, 0)
		pt.size = Vector2(180, 20)
		pt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		book_nodes.add_child(pt)
	if book_mode == "talents":
		_book_class_page()
	elif book_mode == "magic":
		_book_magic_page()
	book_nodes.queue_redraw()
	for c in book_info.get_children():
		book_info.remove_child(c)
		c.queue_free()
	if book_mode == "research":
		_research_item(book_sel, book_info)
		return
	if book_sel in Game.MAGIC_RESEARCH:
		_magic_research_item(book_sel)
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	book_info.add_child(row)
	var nm := _label("%s  –  rank %d / %d" % [Game.SKILLS[book_sel].name, Game.talents.get(book_sel, 0), Game.TALENT_MAX], 18, row)
	nm.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lock := Game.talent_lock(book_sel)
	if lock != "":
		_label("🔒 " + lock, 15, row).add_theme_color_override("font_color", Color(1, 0.6, 0.45))
	var lb := Button.new()
	lb.text = "Spend talent point"
	lb.focus_mode = Control.FOCUS_NONE
	lb.disabled = Game.talent_points <= 0 or int(Game.talents.get(book_sel, 0)) >= Game.TALENT_MAX or lock != ""
	lb.tooltip_text = "No talent points – gain experience until the next level" if Game.talent_points <= 0 else lock
	if book_sel in Game.MAGIC:   # Magie kostet Gold und Elemente statt Talentpunkten
		var mc := Game.magic_talent_cost(book_sel)
		var ml := Game.magic_cost_lock(book_sel)
		lb.text = "Learn: %d gold, %d %s" % [mc.gold, mc[Game.MAGIC_TALENT_ELEMENT[book_sel]], Game.ELEMENT_NAMES[Game.MAGIC_TALENT_ELEMENT[book_sel]]]
		lb.disabled = int(Game.talents.get(book_sel, 0)) >= Game.TALENT_MAX or lock != "" or ml != ""
		lb.tooltip_text = lock if lock != "" else (ml if ml != "" else "You get elements at the sacrificial altar")
	lb.pressed.connect(func():
		Game.learn_talent(book_sel)
		_refresh_book())
	row.add_child(lb)
	var t: Dictionary = Game.TALENT_TREE.get(book_sel, {"lv": 1, "req": []})
	var need := "from level %d" % Game.talent_lv(book_sel) + ("" if t.req.is_empty() else ", needs " + ", ".join(PackedStringArray(t.req.map(func(x): return Game.SKILLS[x].name))))
	var d := _label("%s  ·  each rank 10 %% of the full effect  ·  %s" % [Game.SKILLS[book_sel].info, need], 13, book_info)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.modulate.a = 0.8


## Untere Leiste bei einer Magie-Forschung: Name, Kosten-Knopf, Beschreibung.
func _magic_research_item(id: String) -> void:
	var r: Dictionary = Game.MAGIC_RESEARCH[id]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	book_info.add_child(row)
	var nm := _label(r.name + ("  –  researched" if Game.magic_known(id) else ""), 18, row)
	nm.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not Game.magic_known(id):
		var lock := Game.magic_research_lock(id)
		if lock.begins_with("needs"):
			_label("🔒 " + lock, 15, row).add_theme_color_override("font_color", Color(1, 0.6, 0.45))
		var b := Button.new()
		b.text = "Research: " + Game.magic_research_cost_text(id)
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = lock != ""
		b.tooltip_text = lock if lock != "" else "Gold and elements from the sacrificial altar"
		b.pressed.connect(func():
			Game.learn_magic_research(id)
			_refresh_book())
		row.add_child(b)
	var d := _label(r.desc + "  ·  at the built sacrificial altar", 13, book_info)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.modulate.a = 0.8


## Rechte Seite bei der Magie: Mana und die drei Stäbe.
func _book_magic_page() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.position = _book_pos(Vector2(545, 250))
	v.size = _book_pos(Vector2(880, 760)) - v.position
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	book_nodes.add_child(v)
	var ink := Color(0.26, 0.13, 0.04)
	var lines := ["Mana: %d / %d  " % [Game.mana, Game.mana_max()] + ("(+%.1f per second)" % Game.mana_regen() if Game.mana_regen() > 0.0 else "(only refills at the sacrificial altar – Mana Flow research)")]
	lines.append("Staffs – base damage (grade), mana:")
	var ws := []
	for w in Game.SPELLS:
		ws.append("%s %d (%d) %d %%%s" % [Game.item_name(w), Game.WAND_DMG[w], Game.WAND_TIER[w], roundi(Game.wand_mana(w) * 100.0), "" if w in Game.blueprints else "*"])
	lines.append("   " + " · ".join(ws))
	lines.append("Spells – bonus damage, mana (R switches):")
	for sid in Game.SPELL_ORDER:
		var d: Dictionary = Game.SPELL_DEFS[sid]
		var need := []
		if d.node != "" and Game.ts(d.node) <= 0.0:
			need.append("Talent Tree")
		if d.tier > 1:
			need.append("Grade %d" % d.tier)
		lines.append("%s%s +%d, %d – %s%s" % ["► " if sid == Game.spell_pick else "   ", d.name, roundi(d.bonus), d.mana, d.short, (" · needs " + ", ".join(need)) if not need.is_empty() else ""])
	lines.append("You learn spells in the talent tree (K); they work with any staff – better staffs hit harder. Refill empty staffs in the sacrificial altar. * Blueprint still missing.")
	for t in lines:
		var l := Label.new()   # schlichte Tinte wie das Klassenblatt (ohne HUD-Umriss)
		l.text = t
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = v.size.x
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", ink)
		v.add_child(l)


## Rechte Seite bei den Talenten: Klasse, Stufe, Wegweiser.
func _book_class_page() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.position = _book_pos(Vector2(545, 250))
	v.size = _book_pos(Vector2(880, 760)) - v.position
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	book_nodes.add_child(v)
	var ink := Color(0.26, 0.13, 0.04)
	var c: Dictionary = Game.CLASSES.get(Game.player_class, {})
	if Game.CLASS_BADGES.has(Game.player_class):
		var bc := CenterContainer.new()
		v.add_child(bc)
		var bt := TextureRect.new()
		bt.texture = Game.CLASS_BADGES[Game.player_class]
		bt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bt.custom_minimum_size = Vector2(56, 56)
		bc.add_child(bt)
	var head := Label.new()
	head.text = c.get("name", "No class")
	head.add_theme_font_override("font", UiStyle.title_font())
	head.add_theme_font_size_override("font_size", 24)
	head.add_theme_color_override("font_color", c.get("color", ink).darkened(0.25))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var lines := []
	if not c.is_empty():
		lines.append([c.role, 13, 0.7])
		for pk in c.perks:
			lines.append(["• " + pk, 12, 1.0])
	lines.append(["", 6, 1.0])
	lines.append(["Level %d  ·  %d / %d experience (%d %%)" % [Game.level, Game.xp, Game.xp_need(Game.level), 100.0 * Game.xp / Game.xp_need(Game.level)], 13, 1.0])
	lines.append(["Free talent points: %d" % Game.talent_points, 13, 1.0])
	if not Game.xp_unlocked:
		lines.append(["You only gain experience once you have completed the introduction: build up the fire %d times." % Game.INTRO_TOTEM, 12, 1.0])
	lines.append(["", 6, 1.0])
	lines.append(["How to read the tree: crafting starts at the bottom. Above it branch resources (left), body & combat (middle) and supply & hunting (right). Every talent needs the one below it and a minimum level.", 11, 0.8])
	lines.append(["Everything gives experience: felling trees, mining, harvesting, cooking, fighting.", 11, 0.8])
	for ln in lines:
		var l := Label.new()
		l.text = ln[0]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = v.size.x
		l.add_theme_font_size_override("font_size", ln[1])
		l.add_theme_color_override("font_color", ink)
		l.modulate.a = ln[2]
		v.add_child(l)


## Eine Forschung im Detail: Voraussetzungen, Rohstoffe einzahlen, starten.
func _research_item(id: String, parent: Control) -> void:
	var r: Dictionary = Game.RESEARCH[id]
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	parent.add_child(top)
	var head := _label(r.name, 18, top)
	head.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lock := Game.research_lock(id)
	var owed := Game.research_owed(id)
	if Game.research_known(id):
		_label("✓ Researched", 16, top).add_theme_color_override("font_color", Color(0.6, 1, 0.6))
	elif Game.research_active == id:
		_label("researching ... %d s" % ceili(Game.research_left), 16, top).add_theme_color_override("font_color", Color(0.7, 0.85, 1))
	elif lock != "":
		_label("🔒 " + lock, 15, top).add_theme_color_override("font_color", Color(1, 0.6, 0.45))
	else:
		var b := Button.new()
		b.text = "Research"
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = Game.research_active != "" or not owed.is_empty()
		b.tooltip_text = "Something else is already being researched" if Game.research_active != "" else ("Pay in all resources first" if not owed.is_empty() else "")
		b.pressed.connect(func(): _do_research(id))
		top.add_child(b)
	var d := _label(r.desc, 13, parent)
	d.modulate.a = 0.8
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if Game.research_known(id) or Game.research_active == id:
		return
	var res := HBoxContainer.new()
	res.add_theme_constant_override("separation", 6)
	parent.add_child(res)
	var cost := Game.research_cost(id)
	for item in cost:
		var need: int = cost[item]
		var paid: int = need - int(owed.get(item, 0))
		var nm := "Gold" if item == "gold" else Game.item_name(item)
		var have: int = Game.money if item == "gold" else Game.count(item)
		var rb := Button.new()
		rb.focus_mode = Control.FOCUS_NONE
		rb.add_theme_font_size_override("font_size", 13)
		if paid >= need:
			rb.text = "✓ %s %d/%d" % [nm, need, need]
			rb.disabled = true
		else:
			rb.text = "+ %s %d/%d" % [nm, paid, need]
			rb.disabled = have <= 0 or lock != ""
			rb.tooltip_text = lock if lock != "" else "You have %d – pay in" % have + (" (Scholar: research bonus ×1.2)" if Game.player_class == "gelehrter" else "")
		var it: String = item
		rb.pressed.connect(func(): _pay_research(id, it))
		res.add_child(rb)
	var rel := Game.research_element(id)
	if int(Game.elements[rel]) > 0 and lock == "" and not owed.is_empty():
		var pb := Button.new()
		pb.focus_mode = Control.FOCUS_NONE
		pb.add_theme_font_size_override("font_size", 13)
		pb.text = "✦ Use %s (%d)" % [Game.ELEMENT_NAMES[rel], int(Game.elements[rel])]
		pb.tooltip_text = "Pays missing resources with %s from the sacrificial altar (1 point = 1 gold value) – this research branch needs %s" % [Game.ELEMENT_NAMES[rel], Game.ELEMENT_NAMES[rel]]
		pb.pressed.connect(func():
			if Game.pay_research_points(id) > 0:
				Sfx.ui("coin", -6.0)
				Game.inventory_changed.emit()
			_refresh_research_views())
		res.add_child(pb)


func _book_name(id: String) -> String:
	if id in Game.MAGIC_RESEARCH:
		return Game.MAGIC_RESEARCH[id].name
	return Game.SKILLS[id].name if book_mode != "research" else Game.RESEARCH[id].name


func _book_rank(id: String) -> String:
	if id in Game.MAGIC_RESEARCH:
		return "done" if Game.magic_known(id) else "Research"
	if book_mode != "research":
		var lock := Game.talent_lock(id)
		return "from Lv. %d" % Game.talent_lv(id) if lock.begins_with("from") else "%d/%d" % [Game.talents.get(id, 0), Game.TALENT_MAX]
	if Game.research_known(id):
		return "done"
	if Game.research_active == id:
		return "running"
	return "Lv. %d" % Game.RESEARCH_REQ.get(id, {"lv": 1}).lv


func _draw_book_nodes() -> void:
	# keine Kreise oder Flächen über den Knoten: Zustand zeigen Namensschild und Plakette
	if book_mode != "research":   # rechte Seite wird zum Klassenblatt (Magie: Zauberblatt): Zeichnung mit Pergament überdecken
		var a := _book_pos(Vector2(528, 240))
		var b := _book_pos(Vector2(900, 790))
		book_nodes.draw_rect(Rect2(a, b - a), Color(0.9, 0.81, 0.63, 0.96))
		book_nodes.draw_rect(Rect2(a, b - a).grow(-6), Color(0.55, 0.38, 0.18, 0.6), false, 1.5)
	if book_mode == "magic":   # Plätze der Magie-Forschung: Talentbild mit Pergament abdecken, eigenes Bild darauf
		for sl in BOOK_MAGIC_OLD:   # alte Magietalent-Plätze leer (Pergament)
			book_nodes.draw_circle(_book_pos(BOOK_SLOTS[0][sl]), BOOK_R * 1.18, Color(0.9, 0.81, 0.63, 0.97))
		for rid in BOOK_MAGIC_RESEARCH:
			var c := _book_pos(BOOK_SLOTS[0][BOOK_MAGIC_RESEARCH[rid]])
			var done := Game.magic_known(rid)
			book_nodes.draw_circle(c, BOOK_R * 1.18, Color(0.9, 0.81, 0.63, 0.97))
			book_nodes.draw_circle(c, BOOK_R * 0.98, Color(0.32, 0.2, 0.1, 0.95))
			book_nodes.draw_circle(c, BOOK_R * 0.86, Color(0.82, 0.7, 0.5) if done else Color(0.62, 0.55, 0.45))
			book_nodes.draw_arc(c, BOOK_R * 0.98, 0, TAU, 32, Color(0.85, 0.65, 0.3) if done else Color(0.45, 0.35, 0.22), 2.0)
			var tex: Texture2D = model_icon({"magic_table": "magic_table", "wand_fire": "wand_fire", "wand_frost": "wand_frost", "sacrifice": "altar"}.get(rid, ""))
			var mod := Color.WHITE if done or _book_state(rid) == "open" else Color(0.55, 0.5, 0.45)
			if tex:
				var s := BOOK_R * 1.5
				book_nodes.draw_texture_rect(tex, Rect2(c - Vector2(s, s) / 2, Vector2(s, s)), false, mod)
			else:   # Zauber: leuchtende Kugel in der Farbe der Wirkung
				var oc: Color = {"spell_poison": Color(0.35, 0.85, 0.3), "mana_flow": Color(0.3, 0.6, 1.0), "spell_power": Color(1.0, 0.55, 0.2), "spell_master": Color(0.75, 0.45, 1.0)}.get(rid, Color(0.75, 0.45, 1.0)) * mod
				for k in 5:
					book_nodes.draw_circle(c, BOOK_R * (0.7 - k * 0.12), Color(oc.lightened(k * 0.15), 0.35 + k * 0.15))
				if rid == "spell_master":   # Stern
					for k in 4:
						var dv := Vector2.from_angle(k * PI / 4) * BOOK_R * 0.62
						book_nodes.draw_line(c - dv, c + dv, Color(1, 0.95, 1, 0.8), 1.5)


# ------------------------------------------------------------ Klassenauswahl (vor dem ersten Spiel, auch für Mitspieler)
var class_panel: Control


func class_needed() -> bool:
	var w := get_parent()
	return Game.player_class == "" and class_panel == null and w == get_tree().current_scene and w.get("player") != null


func open_class_select() -> void:
	if class_panel:
		return
	close_menus()
	class_panel = ColorRect.new()
	class_panel.color = Color(0.05, 0.04, 0.03, 0.88)
	class_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(class_panel)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	class_panel.add_child(cc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	cc.add_child(v)
	var t := _title("Choose your class", 34, v)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub := _label("Every class has its own strengths. The choice applies to this world.", 15, v)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.modulate.a = 0.75
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.custom_minimum_size = Vector2(4 * CARD_S.x + CARD_L.x + 48, CARD_L.y)   # bleibt gleich groß, egal welche Karte offen ist
	v.add_child(h)
	for cid in Game.CLASSES:
		h.add_child(_class_card(cid))
	Game.set_ui_open(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


const CARD_S := Vector2(158, 270)   # Klassenkarte zu ...
const CARD_L := Vector2(420, 490)   # ... und mit der Maus darauf


## Karte einer Klasse: zu nur Abzeichen, Name und Rolle. Maus darauf: sie wächst, die anderen rücken zur Seite und werden blasser.
func _class_card(cid: String) -> Control:
	var c: Dictionary = Game.CLASSES[cid]
	var card := Panel.new()
	card.clip_contents = true
	card.custom_minimum_size = CARD_S
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.17, 0.12, 0.08, 0.97).lerp(c.color, 0.07)
	sb.border_color = c.color.darkened(0.25)
	sb.set_border_width_all(2)
	sb.border_width_top = 6
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(c.color, 0.0)
	sb.shadow_size = 18
	card.add_theme_stylebox_override("panel", sb)
	var bt := TextureRect.new()
	bt.texture = Game.CLASS_BADGES[cid]
	bt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bt.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card.add_child(bt)
	_place(bt, Control.PRESET_TOP_WIDE, 0, 24, 0, 128)
	var n := _title(c.name, 25, card)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.add_theme_color_override("font_color", c.color.lightened(0.4))
	_place(n, Control.PRESET_TOP_WIDE, 4, 138, -4, 174)
	var role := _label(c.role, 13, card)
	role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	role.modulate.a = 0.75
	_place(role, Control.PRESET_TOP_WIDE, 8, 176, -8, 216)
	var cv := VBoxContainer.new()   # erst offen zu sehen; feste Breite, damit der Text beim Wachsen nicht umbricht
	cv.add_theme_constant_override("separation", 6)
	cv.modulate.a = 0.0
	card.add_child(cv)
	_place(cv, Control.PRESET_CENTER_TOP, -CARD_L.x / 2 + 22, 206, CARD_L.x / 2 - 22, CARD_L.y - 16)
	var gear := []
	for it in c.start:
		gear.append("%d× %s" % [c.start[it], tr(Game.item_name(it))])
	for line in [[c.desc, Color(1, 1, 1, 0.85)]] + c.perks.map(func(pk): return ["• " + tr(pk), Color(1, 0.9, 0.7)]) + [["Start: " + ", ".join(PackedStringArray(gear)), Color(1, 1, 1, 0.7)]]:
		var l := _label(line[0], 14, cv)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = CARD_L.x - 44
		l.add_theme_color_override("font_color", line[1])
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(sp)
	var b := Button.new()
	b.text = "Choose %s" % c.name
	b.custom_minimum_size.y = 40
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		if card.get_meta("open", false):
			_pick_class(cid))
	cv.add_child(b)
	for ch in [bt, n, role, cv, sp] + cv.get_children():
		if ch != b:
			ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_meta("show", func(on: bool, any: bool):
		card.set_meta("open", on)
		sb.border_color = c.color if on else c.color.darkened(0.25)
		var tw := card.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if card.has_meta("tw") and is_instance_valid(card.get_meta("tw")):
			card.get_meta("tw").kill()
		card.set_meta("tw", tw)
		tw.tween_property(card, "custom_minimum_size", CARD_L if on else CARD_S, 0.28)
		tw.tween_property(card, "modulate", Color.WHITE if on or not any else Color(0.62, 0.62, 0.62), 0.2)
		tw.tween_property(sb, "shadow_color", Color(c.color, 0.45 if on else 0.0), 0.28)
		tw.tween_property(cv, "modulate:a", 1.0 if on else 0.0, 0.2 if on else 0.08).set_delay(0.12 if on else 0.0))
	card.mouse_entered.connect(func():
		if not card.get_meta("open", false):
			Sfx.ui("ui_click", -14.0)
			for o in card.get_parent().get_children():
				o.get_meta("show").call(o == card, true))
	return card


func _pick_class(id: String) -> void:
	Game.choose_class(id)
	var pl = get_parent().player
	pl.hp = Game.hp_max()   # der Krieger beginnt mit seinem vollen Leben
	Game.set_player_hp(pl.hp)
	class_panel.queue_free()
	class_panel = null
	Game.set_ui_open(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
