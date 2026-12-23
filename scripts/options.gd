extends ColorRect
## Einstellungen für Hauptmenü und Pausenmenü: Grafik, Ton, Steuerung (Tasten belegen), Sprache. Alles wird sofort gespeichert.

signal closed

const UI := preload("res://scripts/ui_style.gd")
const Pad := preload("res://scripts/pad.gd")
const TABS := ["Graphics", "Sound", "Controls", "Controller"]
## Grafikstufen: [Name, Sichtweite, 3D-Auflösung]; Schatten, Lichtstrahlen und Leuchten stellt world.apply_quality ein
const LEVELS := [["Low", 180.0, 0.6], ["Medium", 300.0, 0.85], ["High", 400.0, 1.0]]
const FPS := [0, 30, 60, 120]

var pages: Array = []
var tab_b: Array = []
var level_b: Array = []
var sliders := {}
var waiting := ""        # Aktion, die gerade eine neue Taste bekommt
var key_b := {}


func _ready() -> void:
	color = Color(0, 0, 0, 0.6)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var box := StyleBoxTexture.new()   # Bild des Spielers: Tafel aus Eiche und Feldstein, Innenfläche frei
	box.texture = preload("res://assets/ui/settings_panel.png")
	for m in [[SIDE_LEFT, 92], [SIDE_RIGHT, 92], [SIDE_TOP, 98], [SIDE_BOTTOM, 88]]:
		box.set_content_margin(m[0], m[1])
	panel.add_theme_stylebox_override("panel", box)
	panel.custom_minimum_size = Vector2(1000, 644)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	panel.add_child(v)
	var lang := _row(v)
	var head := UI.title("Settings", 34)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lang.add_child(head)
	for l in [["en", "English"], ["de", "Deutsch"]]:
		var b := _small(l[1], func(): Game.set_language(l[0]), 150)
		b.toggle_mode = true
		b.button_group = _group(lang)
		b.button_pressed = Game.language == l[0]
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		lang.add_child(b)
	var tabs := _row(v)
	var stack := MarginContainer.new()
	stack.custom_minimum_size = Vector2(800, 0)
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(stack)
	for i in TABS.size():
		var b := _small(TABS[i], _tab.bind(i), 160)
		b.toggle_mode = true
		tabs.add_child(b)
		tab_b.append(b)
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		stack.add_child(sc)
		var p := VBoxContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_theme_constant_override("separation", 10)
		sc.add_child(p)
		pages.append(sc)
		[_graphics, _sound, _controls, _controller][i].call(p)
	_tab(0)
	var back := UI.button("Back", close)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(back)


func close() -> void:
	closed.emit()
	queue_free()


func _group(n: Node) -> ButtonGroup:
	if not n.has_meta("g"):
		n.set_meta("g", ButtonGroup.new())
	return n.get_meta("g")


func _row(v: Control) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", 8)
	v.add_child(r)
	return r


func _small(text: String, cb: Callable, w: float) -> Button:
	var b := UI.button(text, cb)
	b.custom_minimum_size = Vector2(w, 40)
	b.add_theme_font_size_override("font_size", 19)
	b.add_theme_stylebox_override("pressed", UI.frame(Color(0.5, 0.33, 0.12), 1.0, 10))   # gewählt: hell
	b.add_theme_color_override("font_pressed_color", Color(1, 0.95, 0.75))
	return b


func _tab(i: int) -> void:
	waiting = ""
	for j in pages.size():
		pages[j].visible = i == j
		tab_b[j].set_pressed_no_signal(i == j)


func _grid(p: Control) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 3
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 8)
	p.add_child(g)
	return g


func _name(g: Control, text: String) -> void:
	var l := UI.label(text, 19, Color(0.95, 0.8, 0.6))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.custom_minimum_size.x = 230
	g.add_child(l)


func _slider(g: Control, title: String, lo: float, hi: float, step: float, val: float, set_cb: Callable, txt: Callable) -> HSlider:
	_name(g, title)
	var sl := HSlider.new()
	sl.custom_minimum_size = Vector2(300, 28)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.value = val
	g.add_child(sl)
	var vl := UI.label(txt.call(val), 18, Color(1, 0.85, 0.45))
	vl.custom_minimum_size.x = 80
	g.add_child(vl)
	sl.value_changed.connect(func(x):
		set_cb.call(x)
		vl.text = txt.call(x))
	return sl


func _setting(g: Control, key: String, title: String, lo: float, hi: float, step: float, fmt: String) -> void:
	sliders[key] = _slider(g, title, lo, hi, step, Game.settings[key], func(x): Game.set_setting(key, x), func(x): return fmt % (x if fmt.contains("f") else roundi(x)))


func _graphics(p: Control) -> void:
	p.add_child(UI.label("Quality – shadows, light rays, glow, view distance and 3D resolution", 16, Color(0.9, 0.85, 0.75, 0.85)))
	var r := _row(p)
	for i in LEVELS.size():
		var b := _small(LEVELS[i][0], _level.bind(i), 170)
		b.toggle_mode = true
		b.button_group = _group(r)
		b.button_pressed = int(Game.settings.quality) == i
		r.add_child(b)
		level_b.append(b)
	var g := _grid(p)
	_setting(g, "view", "View distance", 120.0, 500.0, 20.0, "%d m")
	_setting(g, "res3d", "3D resolution", 0.5, 1.0, 0.05, "%.2f")
	_setting(g, "fov", "Field of view", 60.0, 100.0, 1.0, "%d°")
	_slider(g, "Frame limit", 0, FPS.size() - 1, 1, maxi(0, FPS.find(int(Game.settings.fps))), func(x): Game.set_setting("fps", float(FPS[int(x)])),
		func(x): return "None" if x < 1 else "%d FPS" % FPS[int(x)])
	_slider(g, "V-Sync", 0, 1, 1, Game.settings.vsync, func(x): Game.set_setting("vsync", x), func(x): return "On" if x > 0.5 else "Off")
	_slider(g, "Adapt automatically", 0, 1, 1, Game.settings.auto, func(x): Game.set_setting("auto", x), func(x): return "On" if x > 0.5 else "Off")
	var full := _small("Fullscreen on/off (F11)", Game.toggle_fullscreen, 300)
	full.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.add_child(full)


func _level(i: int) -> void:
	Game.set_setting("quality", float(i))
	sliders.view.value = LEVELS[i][1]
	sliders.res3d.value = LEVELS[i][2]


func _sound(p: Control) -> void:
	var g := _grid(p)
	var pct := func(x): return "%d %%" % roundi(x * 100)
	_slider(g, "Overall volume", 0.0, 1.0, 0.05, Game.settings.master, func(x): Game.set_setting("master", x), pct)
	for b in [["Music", "Music"], ["SFX", "Sounds"], ["Ambience", "Ambience"]]:
		_slider(g, b[1], 0.0, 1.0, 0.05, Sfx.volumes[b[0]], func(x): Sfx.set_volume(b[0], x), pct)


func _controls(p: Control) -> void:
	var g := _grid(p)
	_setting(g, "sens", "Mouse", 0.3, 3.0, 0.05, "%.2f")
	p.add_child(UI.label("Click a key, then press the new one (Esc cancels). A key already in use swaps places.", 15, Color(0.9, 0.85, 0.75, 0.85)))
	var kg := GridContainer.new()
	kg.columns = 4
	kg.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	kg.add_theme_constant_override("h_separation", 12)
	kg.add_theme_constant_override("v_separation", 4)
	p.add_child(kg)
	for a in Game.BINDS:
		var l := UI.label(a[1], 16, Color(0.95, 0.8, 0.6))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.custom_minimum_size.x = 170
		kg.add_child(l)
		var b := _small("", _wait.bind(a[0]), 150)
		b.custom_minimum_size.y = 32
		b.add_theme_font_size_override("font_size", 16)
		kg.add_child(b)
		key_b[a[0]] = b
	var reset := _small("Reset all keys", func():
		Game.reset_keys()
		_key_texts(), 240)
	reset.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.add_child(reset)
	_key_texts()


func _controller(p: Control) -> void:
	var names := Input.get_connected_joypads().map(func(i): return Input.get_joy_name(i))
	p.add_child(UI.label("No controller connected. Plug one in, it works at once." if names.is_empty() else "Connected: %s" % ", ".join(PackedStringArray(names)), 17, Color(0.6, 1.0, 0.65)))
	p.add_child(UI.label("In menus the left stick moves the pointer, A clicks and B closes.", 15, Color(0.9, 0.85, 0.75, 0.85)))
	var g := GridContainer.new()
	g.columns = 4
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	g.add_theme_constant_override("h_separation", 20)
	g.add_theme_constant_override("v_separation", 6)
	p.add_child(g)
	for h in Pad.HELP:
		for i in 2:
			var l := UI.label(h[i], 16, Color(1, 0.85, 0.45) if i == 0 else Color(1, 0.92, 0.75))
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			g.add_child(l)


func _key_texts() -> void:
	for a in key_b:
		key_b[a].text = "…" if a == waiting else Game.key_text(a)


func _wait(action: String) -> void:
	waiting = action
	_key_texts()


func _input(e: InputEvent) -> void:
	if waiting != "":
		if e is InputEventKey and e.pressed and not e.echo:
			if e.physical_keycode != KEY_ESCAPE:
				var ev := InputEventKey.new()
				ev.physical_keycode = e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode
				Game.bind_key(waiting, ev)
		elif e is InputEventMouseButton and e.pressed and not e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var mb := InputEventMouseButton.new()
			mb.button_index = e.button_index
			Game.bind_key(waiting, mb)
		else:
			return
		waiting = ""
		_key_texts()
		get_viewport().set_input_as_handled()
	elif e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
