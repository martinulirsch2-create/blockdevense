extends Control
## Hauptmenü: Spiel starten oder beenden. Im Hintergrund treiben Blöcke vorbei.

const UI := preload("res://scripts/ui_style.gd")

var blocks: Array = []   # [pos, size, speed, color]
var t := 0.0
var bg_tex: GradientTexture2D
var slots_box: VBoxContainer
var mp_box: VBoxContainer
var subtitle: Label
var hint: Label
var gap2: Control
var mp_status: Label
var name_edit: LineEdit
var ip_edit: LineEdit
var setup_panel: Control          # "Neues Spiel": Schwierigkeit und Spielregeln
var setup_rules := {}
var setup_host := false
var setup_rows := {}              # Regel -> Label mit dem Wert
var diff_buttons: Array = []
var bg_img: TextureRect
var board: Control                # Knöpfe in Bildpixeln über dem Hintergrundbild
var side: PanelContainer          # Kasten: Mehrspieler / Spielstände
var side_dim: ColorRect
var settings_panel: Control

const BG_TEX := preload("res://assets/models/Hauptmenü.jpeg")
## Lage der gemalten Knöpfe im Bild (1344 × 756): x von–bis, Oberkanten, Höhe; dazu die leere Titeltafel
const BTN_X := Vector2(494, 854)
const BTN_Y := [243, 325, 409, 493, 576]
const BTN_H := 64
const TITLE_RECT := Rect2(540, 105, 270, 66)
## Deine Knopftafeln (tools/cut_menu_buttons.gd aus Hauptmenü_Buttons.png), liegen über den gemalten Knöpfen
const BTN_TEX := [preload("res://assets/ui/menu_btn_0.png"), preload("res://assets/ui/menu_btn_1.png"), preload("res://assets/ui/menu_btn_2.png"),
	preload("res://assets/ui/menu_btn_3.png"), preload("res://assets/ui/menu_btn_4.png")]
## Größe der Tafeln: Breite und Höhe getrennt (1 = Breite des gemalten Knopfs, Höhe nach Seitenverhältnis der Tafel)
const BTN_FACE := Vector2(1.04, 1.0)


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.set_mood("menu")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var grad := Gradient.new()
	grad.set_color(0, Color(0.32, 0.5, 0.72))
	grad.set_color(1, Color(0.12, 0.16, 0.12))
	bg_tex = GradientTexture2D.new()
	bg_tex.gradient = grad
	bg_tex.fill_to = Vector2(0, 1)
	for i in 40:
		blocks.append(_new_block(true))

	# Hintergrund: Bild des Hauptmenüs (Burgflur mit Holztafel); die gemalten Knöpfe sind die echten Knöpfe
	bg_img = TextureRect.new()
	bg_img.texture = BG_TEX
	bg_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_img.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg_img)
	board = Control.new()   # liegt deckungsgleich über dem Bild (gleiche Pixel wie das Bild)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board)
	var title_l := UI.title("Blockdevense", 40, Color(1, 0.85, 0.5))
	title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_l.position = TITLE_RECT.position
	title_l.size = TITLE_RECT.size
	board.add_child(title_l)
	_board_button(0, "Singleplayer", _start)
	_board_button(1, "Multiplayer", _multiplayer)
	var load_b := _board_button(2, "Load game", _toggle_slots)
	if not Game.has_save():
		load_b.disabled = true
		load_b.tooltip_text = "No saved game yet"
		var shade := ColorRect.new()
		shade.color = Color(0, 0, 0, 0.5)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shade.set_anchors_preset(Control.PRESET_FULL_RECT)
		load_b.add_child(shade)
	_board_button(3, "Settings", _open_settings)
	_board_button(4, "Quit", _quit)
	resized.connect(_layout_board)
	_layout_board()

	# Kasten in der Mitte (Bild abgedunkelt): Mehrspieler oder Spielstände
	side_dim = ColorRect.new()
	side_dim.color = Color(0, 0, 0, 0.55)
	side_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	side_dim.visible = false
	add_child(side_dim)
	var sc := CenterContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	side_dim.add_child(sc)
	side = PanelContainer.new()
	side.add_theme_stylebox_override("panel", UI.frame(Color(0.17, 0.12, 0.08), 0.97, 22))
	sc.add_child(side)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	side.add_child(col)
	subtitle = UI.label("", 1)   # früher Untertitel – bleibt unsichtbar
	subtitle.visible = false
	gap2 = Control.new()
	hint = UI.label("", 1)
	_make_mp_box(col)
	mp_status = UI.label(Net.leave_reason, 18, Color(1, 0.8, 0.5))
	mp_status.visible = Net.leave_reason != ""
	mp_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # lange Meldungen umbrechen statt rechts abschneiden
	mp_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mp_status.custom_minimum_size.x = 600
	Net.leave_reason = ""
	col.add_child(mp_status)
	Net.status.connect(func(t):
		mp_status.text = t
		mp_status.visible = true
		_side_update())
	slots_box = VBoxContainer.new()
	slots_box.add_theme_constant_override("separation", 6)
	slots_box.visible = false
	col.add_child(slots_box)
	var newest := Game.newest_save()
	for p in Game.SAVE_SLOTS + [Game.AUTO_SAVE]:
		var info: String = Game.save_info(p)
		if info == "":
			continue
		var name := "Automatic" if p == Game.AUTO_SAVE else "Slot %d" % (Game.SAVE_SLOTS.find(p) + 1)
		var b := UI.button("%s:  %s%s" % [name, info, "  (newest)" if p == newest else ""], _load.bind(p))
		b.add_theme_font_size_override("font_size", 17)
		slots_box.add_child(b)
	var back := UI.button("Back", _side_close)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(back)
	_side_update()


## Ein unsichtbarer Knopf genau über dem gemalten Knopf Nr. i (leuchtet beim Darüberfahren auf).
func _board_button(i: int, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.position = Vector2(BTN_X.x, BTN_Y[i])
	b.size = Vector2(BTN_X.y - BTN_X.x, BTN_H)
	b.set_meta("tip", tip)
	var glow := StyleBoxFlat.new()
	glow.bg_color = Color(1, 0.8, 0.45, 0.14)
	glow.set_corner_radius_all(6)
	var press := glow.duplicate()
	press.bg_color = Color(0, 0, 0, 0.25)
	var none := StyleBoxEmpty.new()
	b.add_theme_stylebox_override("normal", none)
	b.add_theme_stylebox_override("hover", glow)
	b.add_theme_stylebox_override("pressed", press)
	b.add_theme_stylebox_override("hover_pressed", press)
	b.add_theme_stylebox_override("disabled", none)
	b.add_theme_stylebox_override("focus", none)
	# Animation: der gemalte Knopf (Ausschnitt aus dem Hintergrund, Ränder weich ausgeblendet) hebt sich beim
	# Darüberfahren leicht an, wird heller und größer; beim Klick drückt er sich kurz ein.
	var face := TextureRect.new()
	var tex: Texture2D = BTN_TEX[i]
	face.texture = tex
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_SCALE   # Breite und Höhe getrennt ziehbar (BTN_FACE)
	var fw := b.size.x * BTN_FACE.x
	var fs := Vector2(fw, fw * tex.get_height() / tex.get_width() * BTN_FACE.y / BTN_FACE.x)
	face.size = fs
	face.position = (b.size - fs) / 2.0
	face.pivot_offset = fs / 2.0
	face.set_meta("y0", face.position.y)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(face)
	b.mouse_entered.connect(func(): _btn_anim(face, 1.06, -3.0, 1.18, 0.12))
	b.mouse_exited.connect(func(): _btn_anim(face, 1.0, 0.0, 1.0, 0.18))
	b.button_down.connect(func(): _btn_anim(face, 1.01, 0.0, 0.78, 0.05))
	b.button_up.connect(func(): _btn_anim(face, 1.06 if b.is_hovered() else 1.0, -3.0 if b.is_hovered() else 0.0, 1.18 if b.is_hovered() else 1.0, 0.12))
	b.pressed.connect(cb)
	board.add_child(b)
	return b


func _btn_anim(face: Control, sc: float, dy: float, light: float, dur: float) -> void:
	if face.has_meta("tw"):
		var old: Tween = face.get_meta("tw")
		if old and old.is_valid():
			old.kill()
	var tw := face.create_tween().set_parallel().set_trans(Tween.TRANS_BACK if sc > 1.0 else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(face, "scale", Vector2(sc, sc), dur)
	tw.tween_property(face, "position:y", float(face.get_meta("y0", 0.0)) + dy, dur)
	tw.tween_property(face, "modulate", Color(light, light, light * 0.95), dur)
	face.set_meta("tw", tw)


static var _feather: Shader
static func _feather_shader() -> Shader:
	if _feather == null:
		_feather = Shader.new()
		_feather.code = """shader_type canvas_item;
void fragment() {
	vec2 e = min(UV, 1.0 - UV) * vec2(18.0, 5.0);
	COLOR.a *= clamp(min(e.x, e.y), 0.0, 1.0);
}"""
	return _feather


## Bildpixel -> Bildschirm: wie STRETCH_KEEP_ASPECT_COVERED (füllt, Mitte bleibt Mitte).
func _layout_board() -> void:
	var img := Vector2(BG_TEX.get_width(), BG_TEX.get_height())
	var k := maxf(size.x / img.x, size.y / img.y)
	board.scale = Vector2(k, k)
	board.position = (size - img * k) / 2.0
	board.size = img


func _new_block(anywhere := false) -> Array:
	var s := randf_range(14, 60)
	var vp := get_viewport_rect().size
	var x := randf_range(-60, vp.x) if anywhere else -s - 10.0
	var shade := randf_range(0.6, 1.0)
	var c: Color = [Color(0.45, 0.65, 0.3), Color(0.55, 0.38, 0.2), Color(0.55, 0.55, 0.58), Color(0.95, 0.95, 0.97)][randi() % 4]
	return [Vector2(x, randf_range(0, vp.y)), s, randf_range(8, 30) * (s / 40.0), c * shade]


func _process(delta: float) -> void:
	t += delta
	var vp := get_viewport_rect().size
	for i in blocks.size():
		blocks[i][0].x += blocks[i][2] * delta
		if blocks[i][0].x > vp.x + 70:
			blocks[i] = _new_block()
	queue_redraw()


func _draw() -> void:
	if bg_img:
		return
	draw_texture_rect(bg_tex, Rect2(Vector2.ZERO, size), false)
	for b in blocks:
		var p: Vector2 = b[0]
		var s: float = b[1]
		var c: Color = b[3]
		c.a = 0.55
		draw_rect(Rect2(p, Vector2(s, s)), c)
		draw_rect(Rect2(p, Vector2(s, s * 0.25)), c.lightened(0.2))


func _start() -> void:
	_open_setup(false)


## Neues Spiel: erst Schwierigkeit und Regeln wählen, dann starten (Einzelspieler oder als Host).
func _open_setup(host: bool) -> void:
	setup_host = host
	setup_rules = Game.default_rules()
	if setup_panel:
		setup_panel.queue_free()
	var dim := ColorRect.new()   # abgedunkelter Hintergrund, fängt Klicks ab
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	setup_panel = dim
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.frame(Color(0.17, 0.12, 0.08), 0.97, 22))
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	v.add_child(UI.title("New game" if not host else "Host new world", 54))
	# Schwierigkeit: setzt mehrere Regeln auf einmal
	var drow := HBoxContainer.new()
	drow.alignment = BoxContainer.ALIGNMENT_CENTER
	drow.add_theme_constant_override("separation", 10)
	v.add_child(drow)
	diff_buttons.clear()
	for d in Game.DIFFICULTIES:
		var b := UI.button(d[0], _pick_difficulty.bind(d[1]))
		b.custom_minimum_size = Vector2(150, 46)
		b.add_theme_font_size_override("font_size", 21)
		b.toggle_mode = true
		b.set_meta("diff", d[0])
		drow.add_child(b)
		diff_buttons.append(b)
	v.add_child(HSeparator.new())
	# einzelne Regeln: ◀ Wert ▶
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	var rules_scroll := ScrollContainer.new()   # viele Regeln: nach unten scrollen (Mausrad)
	rules_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rules_scroll.add_child(grid)
	v.add_child(rules_scroll)
	setup_rows.clear()
	for d in Game.RULE_DEFS:
		var name_l := UI.label(d.name, 21)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_l.custom_minimum_size.x = 210
		name_l.tooltip_text = d.desc
		name_l.mouse_filter = Control.MOUSE_FILTER_PASS
		grid.add_child(name_l)
		grid.add_child(_arrow("◀", _step_rule.bind(d.key, -1)))
		var val := UI.label("", 21, Color(1, 0.85, 0.45))
		val.custom_minimum_size.x = 170
		grid.add_child(val)
		setup_rows[d.key] = val
		grid.add_child(_arrow("▶", _step_rule.bind(d.key, 1)))
	var gs := grid.get_combined_minimum_size()
	rules_scroll.custom_minimum_size = Vector2(gs.x + 14, minf(gs.y, get_viewport_rect().size.y - 330.0))
	var hint_l := UI.label("Hover over a rule for an explanation. Mouse wheel: more rules.", 15, Color(0.9, 0.85, 0.75, 0.75))
	v.add_child(hint_l)
	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	brow.add_theme_constant_override("separation", 16)
	v.add_child(brow)
	var back := UI.button("Back", _close_setup)
	back.custom_minimum_size.x = 200
	brow.add_child(back)
	brow.add_child(UI.button("Start game", _begin_game))
	_refresh_setup()


func _arrow(t: String, cb: Callable) -> Button:
	var b := UI.button(t, cb)
	b.custom_minimum_size = Vector2(48, 40)
	b.add_theme_font_size_override("font_size", 18)
	return b


func _pick_difficulty(vals: Dictionary) -> void:
	for k in vals:
		setup_rules[k] = vals[k]
	_refresh_setup()


## Eine Regel eine Stufe weiter (dir = -1 / +1).
func _step_rule(key: String, dir: int) -> void:
	for d in Game.RULE_DEFS:
		if d.key != key:
			continue
		var i := 0
		for j in d.opts.size():
			if is_equal_approx(d.opts[j][1], setup_rules[key]):
				i = j
		setup_rules[key] = d.opts[clampi(i + dir, 0, d.opts.size() - 1)][1]
	_refresh_setup()


func _refresh_setup() -> void:
	for d in Game.RULE_DEFS:
		var txt := "%d %%" % roundi(setup_rules[d.key] * 100)
		for o in d.opts:
			if is_equal_approx(o[1], setup_rules[d.key]):
				txt = o[0]
		setup_rows[d.key].text = txt
	var dn := Game.difficulty_name(setup_rules)
	for b in diff_buttons:
		b.set_pressed_no_signal(b.get_meta("diff") == dn)


func _close_setup() -> void:
	if setup_panel:
		setup_panel.queue_free()
		setup_panel = null


func _begin_game() -> void:
	if setup_host:
		if not Net.host():
			_close_setup()
			return
	else:
		Net.leave()
	Game.reset()
	Game.rules = setup_rules.duplicate()
	preload("res://scripts/loading_screen.gd").go(get_tree())


func _continue() -> void:
	_load(Game.newest_save())


func _multiplayer() -> void:
	mp_box.visible = not mp_box.visible
	slots_box.visible = false
	_side_update()


func _side_update() -> void:
	side_dim.visible = mp_box.visible or slots_box.visible or mp_status.visible


func _side_close() -> void:
	mp_box.visible = false
	slots_box.visible = false
	mp_status.visible = false
	_side_update()


## Mehrspieler: Name, eigenes Spiel hosten (neu oder aus einem Spielstand) oder per IP beitreten.
func _make_mp_box(col: VBoxContainer) -> void:
	mp_box = VBoxContainer.new()
	mp_box.add_theme_constant_override("separation", 8)
	mp_box.visible = false
	col.add_child(mp_box)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.box(Color(0.1, 0.08, 0.06, 0.9), Color(0.45, 0.35, 0.2)))
	mp_box.add_child(panel)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 10)
	panel.add_child(inner)
	var nrow := HBoxContainer.new()
	nrow.alignment = BoxContainer.ALIGNMENT_CENTER
	nrow.add_theme_constant_override("separation", 10)
	nrow.add_child(UI.label("Your name:", 20))
	name_edit = _edit(Net.my_name, 260)
	nrow.add_child(name_edit)
	inner.add_child(nrow)
	# Hosten
	var hrow := HBoxContainer.new()
	hrow.alignment = BoxContainer.ALIGNMENT_CENTER
	hrow.add_theme_constant_override("separation", 10)
	hrow.add_child(_small(UI.button("Host new world", _host.bind(""))))
	var newest := Game.newest_save()
	if newest != "":
		hrow.add_child(_small(UI.button("Host last save", _host.bind(newest))))
	inner.add_child(hrow)
	var ips: Array = Net.local_ips()
	if not ips.is_empty():
		inner.add_child(UI.label("Players on the home network enter: %s" % ", ".join(ips), 16, Color(0.9, 0.85, 0.7)))
	inner.add_child(UI.label("Game version %s – must be the same for all players" % Net.version, 14, Color(0.75, 0.72, 0.62)))
	# Beitreten
	var jrow := HBoxContainer.new()
	jrow.alignment = BoxContainer.ALIGNMENT_CENTER
	jrow.add_theme_constant_override("separation", 10)
	jrow.add_child(UI.label("Code or IP:", 20))
	ip_edit = _edit(Net.last_ip, 300)
	ip_edit.text_submitted.connect(func(_t): _join())
	jrow.add_child(ip_edit)
	jrow.add_child(_small(UI.button("Join", _join)))
	inner.add_child(jrow)


func _edit(text: String, w: float) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.custom_minimum_size = Vector2(w, 44)
	e.add_theme_font_size_override("font_size", 20)
	return e


func _small(b: Button) -> Button:
	b.custom_minimum_size = Vector2(240, 46)
	b.add_theme_font_size_override("font_size", 20)
	return b


func _take_name() -> void:
	var n := name_edit.text.strip_edges()
	Net.my_name = n.left(20) if n != "" else "Players"


func _host(path: String) -> void:
	_take_name()
	if path == "":   # neue Welt: erst die Spielregeln wählen
		_open_setup(true)
		return
	if not Net.host():
		return
	Game.reset()
	if path != "":
		Game.load_path = path
		Game.load_pending = true
	preload("res://scripts/loading_screen.gd").go(get_tree())


func _join() -> void:
	_take_name()
	if ip_edit.text.strip_edges() == "":
		return
	Net.join(ip_edit.text)


func _toggle_slots() -> void:
	slots_box.visible = not slots_box.visible
	mp_box.visible = false
	_side_update()


## Einstellungen: Lautstärke, Maus, Sichtweite, Sichtfeld, Vollbild (werden gespeichert).
func _open_settings() -> void:
	_close_settings()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	settings_panel = dim
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.frame(Color(0.17, 0.12, 0.08), 0.97, 22))
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	v.add_child(UI.title("Settings", 54))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for b in [["Music", "Music"], ["SFX", "Sounds"], ["Ambience", "Ambience"]]:
		var bus: String = b[0]
		_setting_row(grid, b[1], 0.0, 1.0, 0.05, Sfx.volumes[bus], func(x): Sfx.set_volume(bus, x), func(x): return "%d %%" % roundi(x * 100))
	for st in [["sens", "Mouse", 0.3, 3.0, 0.05, "%.2f"], ["view", "View distance", 120.0, 500.0, 20.0, "%d m"], ["fov", "Field of view", 60.0, 100.0, 1.0, "%d°"], ["res3d", "3D resolution", 0.5, 1.0, 0.05, "%.2f"]]:
		var key: String = st[0]
		var fmt: String = st[5]
		_setting_row(grid, st[1], st[2], st[3], st[4], Game.settings[key], func(x): Game.set_setting(key, x),
			func(x): return fmt % (x if fmt.contains("f") else roundi(x)))
	var full := UI.button("Fullscreen on/off (F11)", Game.toggle_fullscreen)
	full.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(full)
	var back := UI.button("Back", _close_settings)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(back)


func _setting_row(grid: GridContainer, title: String, lo: float, hi: float, step: float, val: float, set_cb: Callable, txt: Callable) -> void:
	var l := UI.label(title, 21, Color(0.95, 0.8, 0.6))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.custom_minimum_size.x = 150
	grid.add_child(l)
	var sl := HSlider.new()
	sl.custom_minimum_size = Vector2(300, 28)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.value = val
	grid.add_child(sl)
	var vl := UI.label(txt.call(val), 19, Color(1, 0.85, 0.45))
	vl.custom_minimum_size.x = 80
	grid.add_child(vl)
	sl.value_changed.connect(func(x):
		set_cb.call(x)
		vl.text = txt.call(x))


func _close_settings() -> void:
	if settings_panel:
		settings_panel.queue_free()
		settings_panel = null


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		if settings_panel:
			_close_settings()
		elif setup_panel:
			_close_setup()
		elif side_dim.visible:
			_side_close()


func _load(path: String) -> void:
	Net.leave()
	Game.reset()
	Game.load_path = path
	Game.load_pending = true
	preload("res://scripts/loading_screen.gd").go(get_tree())


func _quit() -> void:
	get_tree().quit()
