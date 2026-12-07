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


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.set_mood("day")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var grad := Gradient.new()
	grad.set_color(0, Color(0.32, 0.5, 0.72))
	grad.set_color(1, Color(0.12, 0.16, 0.12))
	bg_tex = GradientTexture2D.new()
	bg_tex.gradient = grad
	bg_tex.fill_to = Vector2(0, 1)
	for i in 40:
		blocks.append(_new_block(true))

	# Scrollbar, falls das Fenster zu klein ist (Mausrad oder Leiste rechts)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	center.add_child(col)
	col.add_child(UI.title("Blockdevense", 92, Color(1, 0.85, 0.5)))
	subtitle = UI.label("Baue. Verteidige. Überlebe die Nacht.", 22)
	col.add_child(subtitle)
	var gap := Control.new()
	gap.custom_minimum_size.y = 30
	col.add_child(gap)
	# oben nebeneinander: Einzelspieler / Mehrspieler
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(UI.button("Singleplayer", _start))
	row.add_child(UI.button("Multiplayer", _multiplayer))
	col.add_child(row)
	_make_mp_box(col)
	mp_status = UI.label(Net.leave_reason, 18, Color(1, 0.8, 0.5))
	mp_status.visible = Net.leave_reason != ""
	Net.leave_reason = ""
	col.add_child(mp_status)
	Net.status.connect(func(t):
		mp_status.text = t
		mp_status.visible = true)
	# darunter: Spiel laden (klappt die Spielstände auf)
	var load_b := UI.button("Spiel laden", _toggle_slots)
	load_b.custom_minimum_size.x = 616
	load_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if not Game.has_save():
		load_b.disabled = true
		load_b.modulate.a = 0.7
		load_b.tooltip_text = "Noch kein Spielstand gespeichert"
	col.add_child(load_b)
	slots_box = VBoxContainer.new()
	slots_box.add_theme_constant_override("separation", 6)
	slots_box.visible = false
	col.add_child(slots_box)
	var newest := Game.newest_save()
	for p in Game.SAVE_SLOTS + [Game.AUTO_SAVE]:
		var info: String = Game.save_info(p)
		if info == "":
			continue
		var name := "Automatisch" if p == Game.AUTO_SAVE else "Platz %d" % (Game.SAVE_SLOTS.find(p) + 1)
		var b := UI.button("%s:  %s%s" % [name, info, "  (neuester)" if p == newest else ""], _load.bind(p))
		b.add_theme_font_size_override("font_size", 17)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		slots_box.add_child(b)
	# ganz unten: Verlassen
	gap2 = Control.new()
	gap2.custom_minimum_size.y = 40
	col.add_child(gap2)
	var quit_b := UI.button("Verlassen", _quit)
	quit_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(quit_b)
	hint = UI.label("", 16, Color(0.9, 0.9, 0.85, 0.8))   # früher Tastenhilfe – bewusst leer
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.position.y -= 40
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(hint)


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
	v.add_child(UI.title("Neues Spiel" if not host else "Neue Welt hosten", 54))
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
	var hint_l := UI.label("Fahre mit der Maus über eine Regel für eine Erklärung. Mausrad: weitere Regeln.", 15, Color(0.9, 0.85, 0.75, 0.75))
	v.add_child(hint_l)
	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	brow.add_theme_constant_override("separation", 16)
	v.add_child(brow)
	var back := UI.button("Zurück", _close_setup)
	back.custom_minimum_size.x = 200
	brow.add_child(back)
	brow.add_child(UI.button("Spiel starten", _begin_game))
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
	subtitle.visible = not mp_box.visible   # Platz sparen, damit "Verlassen" sichtbar bleibt
	gap2.visible = not mp_box.visible
	hint.visible = not mp_box.visible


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
	nrow.add_child(UI.label("Dein Name:", 20))
	name_edit = _edit(Net.my_name, 260)
	nrow.add_child(name_edit)
	inner.add_child(nrow)
	# Hosten
	var hrow := HBoxContainer.new()
	hrow.alignment = BoxContainer.ALIGNMENT_CENTER
	hrow.add_theme_constant_override("separation", 10)
	hrow.add_child(_small(UI.button("Neue Welt hosten", _host.bind(""))))
	var newest := Game.newest_save()
	if newest != "":
		hrow.add_child(_small(UI.button("Letzten Spielstand hosten", _host.bind(newest))))
	inner.add_child(hrow)
	var ips: Array = Net.local_ips()
	if not ips.is_empty():
		inner.add_child(UI.label("Mitspieler im Heimnetz geben ein: %s" % ", ".join(ips), 16, Color(0.9, 0.85, 0.7)))
	# Beitreten
	var jrow := HBoxContainer.new()
	jrow.alignment = BoxContainer.ALIGNMENT_CENTER
	jrow.add_theme_constant_override("separation", 10)
	jrow.add_child(UI.label("Code oder IP:", 20))
	ip_edit = _edit(Net.last_ip, 300)
	ip_edit.text_submitted.connect(func(_t): _join())
	jrow.add_child(ip_edit)
	jrow.add_child(_small(UI.button("Beitreten", _join)))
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
	Net.my_name = n.left(20) if n != "" else "Spieler"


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


func _load(path: String) -> void:
	Net.leave()
	Game.reset()
	Game.load_path = path
	Game.load_pending = true
	preload("res://scripts/loading_screen.gd").go(get_tree())


func _quit() -> void:
	get_tree().quit()
