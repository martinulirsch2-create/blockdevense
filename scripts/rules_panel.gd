extends VBoxContainer
## Spielregeln: oben Leicht / Normal / Fortgeschritten / Schwer, darunter Reiter (Game.RULE_TABS) mit Schiebereglern.
## Benutzt vom Hauptmenü (neues Spiel) und vom Pausenmenü (laufendes Spiel). Ändert `rules` direkt.

signal changed

const UI := preload("res://scripts/ui_style.gd")
const W := 860.0

var rules := {}
var locked := false            # Mitspieler: nur ansehen
var diff_buttons: Array = []
var tab_buttons: Array = []
var pages: Array = []
var sliders := {}              # Regel -> HSlider
var values := {}               # Regel -> Label mit dem Wert
var diff_label: Label
var reserve := 370.0          # so viel Höhe braucht das Fenster rundherum
var _busy := false             # Regler werden gerade gesetzt


func setup(r: Dictionary, lock := false) -> void:
	rules = r
	locked = lock
	add_theme_constant_override("separation", 10)
	var drow := HBoxContainer.new()
	drow.alignment = BoxContainer.ALIGNMENT_CENTER
	drow.add_theme_constant_override("separation", 10)
	add_child(drow)
	for d in Game.DIFFICULTIES:
		var b := _button(d[0], pick.bind(d[1]), 170, 21)
		b.set_meta("diff", d[0])
		b.disabled = lock
		b.visible = not d[0] in Game.DIFFICULTIES_HIDDEN
		drow.add_child(b)
		diff_buttons.append(b)
	diff_label = UI.label("", 16, Color(0.9, 0.85, 0.75, 0.85))
	add_child(diff_label)
	add_child(HSeparator.new())
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 6)
	trow.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(trow)
	var scroll := ScrollContainer.new()   # auf kleinen Bildschirmen: Mausrad
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var stack := MarginContainer.new()    # alle Seiten übereinander: das Fenster springt beim Wechseln nicht
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("margin_right", 14)
	scroll.add_child(stack)
	for i in Game.RULE_TABS.size():
		var tb := _button(Game.RULE_TABS[i][1], show_tab.bind(i), 190, 20)
		trow.add_child(tb)
		tab_buttons.append(tb)
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 8)
		stack.add_child(page)
		pages.append(page)
		for d in Game.RULE_DEFS:
			if d.tab == Game.RULE_TABS[i][0]:
				page.add_child(_row(d))
	show_tab(0)
	refresh()
	var h := stack.get_combined_minimum_size().y
	for p in pages:   # höchste Seite bestimmt die Höhe
		h = maxf(h, p.get_combined_minimum_size().y)
	scroll.custom_minimum_size = Vector2(W, minf(h + 4.0, get_viewport_rect().size.y - reserve))


func _button(text: String, cb: Callable, w: float, px: int) -> Button:
	var b := UI.button(text, cb)
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(w, 44)
	b.add_theme_font_size_override("font_size", px)
	b.add_theme_stylebox_override("pressed", UI.frame(Color(0.5, 0.33, 0.12), 1.0, 10))   # gewählt: hell
	b.add_theme_color_override("font_pressed_color", Color(1, 0.95, 0.75))
	return b


func _row(d: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	row.add_child(left)
	var n := UI.label(d.name, 20)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	left.add_child(n)
	var t := UI.label(d.desc, 14, Color(0.85, 0.8, 0.7, 0.8))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = 400
	left.add_child(t)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = d.opts.size() - 1
	s.step = 1
	s.tick_count = d.opts.size()
	s.ticks_on_borders = true
	s.scrollable = false   # das Mausrad blättert, es verstellt nichts
	s.editable = not locked
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size = Vector2(190, 26)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(func(v):
		if not _busy:
			rules[d.key] = d.opts[int(v)][1]
			refresh()
			changed.emit())
	row.add_child(s)
	sliders[d.key] = s
	var val := UI.label("", 18, Color(1, 0.85, 0.45))
	val.custom_minimum_size.x = 200
	val.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(val)
	values[d.key] = val
	return row


func show_tab(i: int) -> void:
	for k in pages.size():
		pages[k].visible = k == i
		tab_buttons[k].set_pressed_no_signal(k == i)


## Eine Schwierigkeitsstufe stellt alle ihre Regler auf einmal.
func pick(vals: Dictionary) -> void:
	rules.merge(vals, true)
	refresh()
	changed.emit()


func refresh() -> void:
	_busy = true
	for d in Game.RULE_DEFS:
		var v := float(rules.get(d.key, 1.0))
		var best := 0
		for j in d.opts.size():
			if absf(d.opts[j][1] - v) < absf(d.opts[best][1] - v):
				best = j
		sliders[d.key].value = best
		values[d.key].text = d.opts[best][0]
	_busy = false
	var dn := Game.difficulty_name(rules)
	for b in diff_buttons:
		b.set_pressed_no_signal(b.get_meta("diff") == dn)
	diff_label.text = "Only the host can change these settings." if locked else Game.DIFFICULTY_TEXT.get(dn, "%s – your own mix" % dn)
