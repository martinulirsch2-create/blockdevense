extends CanvasLayer
## Esc im Spiel: pausiert und zeigt "Zurück" und "Spiel verlassen".

const UI := preload("res://scripts/ui_style.gd")

var root: Control
var slots_box: VBoxContainer   # Speicherplätze (zum Speichern oder Laden)
var slots_mode := 0            # 0 = zu, 1 = speichern, 2 = laden
var extras: VBoxContainer
var mp_box: VBoxContainer      # Mehrspieler: Adresse zum Weitergeben (Klick kopiert)
var ach_box: VBoxContainer     # Erfolge (aufklappbar)
const ENEMY_NAMES := {"orc": "Ork", "orc_archer": "Ork-Bogenschütze", "dwarf": "Zwerg", "cultist": "Kultist", "skeleton": "Skelett",
	"troll": "Troll", "wolf": "Wolf", "spider": "Spinne", "wraith": "Geist", "rat": "Ratte", "ram": "Rammbock", "ladder": "Leiterträger", "chief": "Häuptling (Boss)", "dark_knight": "Schwarzer Ritter (Boss)"}


var death_button: Button


func _death_text(b: Button) -> void:
	b.disabled = Net.active and not Net.hosting
	var names := ["Inventar behalten", "Inventar fallen lassen", "Inventar verlieren"]
	b.text = "Beim Tod: %s" % names[clampi(roundi(Game.rule("death")), 0, 2)]
	if b.disabled:
		b.tooltip_text = "Nur der Host kann die Regel ändern."


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS   # muss auch bei pausiertem Spiel reagieren
	root = ColorRect.new()
	root.color = Color(0, 0, 0, 0.55)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	# Scrollbar, falls alles nicht ins Fenster passt (Mausrad oder Leiste rechts)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.box(Color(0.1, 0.08, 0.06, 0.94), Color(0.45, 0.35, 0.2)))
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)
	col.add_child(UI.title("Pause", 54, Color(1, 0.85, 0.5)))
	col.add_child(UI.button("Zurück", close))
	mp_box = VBoxContainer.new()
	mp_box.add_theme_constant_override("separation", 6)
	col.add_child(mp_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(UI.button("Spiel speichern", _show_slots.bind(true)))
	row.add_child(UI.button("Spiel laden", _show_slots.bind(false)))
	col.add_child(row)
	slots_box = VBoxContainer.new()
	slots_box.add_theme_constant_override("separation", 6)
	col.add_child(slots_box)
	col.add_child(UI.button("Erfolge", _show_achievements))
	ach_box = VBoxContainer.new()
	ach_box.add_theme_constant_override("separation", 2)
	col.add_child(ach_box)
	col.add_child(UI.button("Spiel verlassen", _leave))
	extras = VBoxContainer.new()   # Lautstärke und Testhilfen (zu, solange Speicherplätze offen sind)
	extras.add_theme_constant_override("separation", 14)
	col.add_child(extras)
	col = extras
	# Lautstärke: Musik, Geräusche, Umgebung (wird gespeichert)
	var vol := GridContainer.new()
	vol.columns = 2
	vol.add_theme_constant_override("h_separation", 12)
	for b in [["Music", "Musik"], ["SFX", "Geräusche"], ["Ambience", "Umgebung"]]:
		vol.add_child(UI.label(b[1], 18, Color(0.95, 0.8, 0.6)))
		var sl := HSlider.new()
		sl.custom_minimum_size = Vector2(220, 24)
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = Sfx.volumes[b[0]]
		sl.value_changed.connect(func(v): Sfx.set_volume(b[0], v))
		vol.add_child(sl)
	# Steuerung und Bild (wird gespeichert)
	for s in [["sens", "Maus", 0.3, 3.0, 0.05], ["view", "Sichtweite", 120.0, 500.0, 20.0], ["fov", "Sichtfeld", 60.0, 100.0, 1.0]]:
		vol.add_child(UI.label(s[1], 18, Color(0.95, 0.8, 0.6)))
		var sl2 := HSlider.new()
		sl2.custom_minimum_size = Vector2(220, 24)
		sl2.min_value = s[2]
		sl2.max_value = s[3]
		sl2.step = s[4]
		sl2.value = Game.settings[s[0]]
		var key: String = s[0]
		sl2.value_changed.connect(func(v): Game.set_setting(key, v))
		vol.add_child(sl2)
	col.add_child(vol)
	col.add_child(UI.button("Vollbild an/aus (F11)", Game.toggle_fullscreen))
	# Spielregel "Beim Tod" auch im laufenden Spiel ändern (im Mehrspieler nur der Host, gilt dann für alle)
	var death_b := UI.button("", func(): pass)
	death_b.pressed.connect(func():
		Game.rules["death"] = fmod(Game.rule("death") + 1.0, 3.0)
		_death_text(death_b)
		var w = get_parent()   # die Welt
		if w and w.has_method("net_send"):
			w.net_send("rules", [Game.rules.duplicate()]))
	death_button = death_b
	_death_text(death_b)
	col.add_child(death_b)
	var cheat := UI.button("Alles freischalten + 10000 Gold + 100 von allem", _unlock_all)
	cheat.add_theme_font_size_override("font_size", 18)
	col.add_child(cheat)
	# Testhilfe: Gegner direkt vor dem Spieler erscheinen lassen
	col.add_child(UI.label("Test: Gegner vor dir erscheinen lassen", 18, Color(0.95, 0.8, 0.6)))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	col.add_child(grid)
	for kind in ENEMY_NAMES:
		var b := UI.button(ENEMY_NAMES[kind], _spawn_test.bind(kind))
		b.add_theme_font_size_override("font_size", 15)
		b.custom_minimum_size = Vector2(110, 34)
		grid.add_child(b)
	root.visible = false


## Speicherplätze unter den Knöpfen zeigen (nochmal drücken klappt sie wieder zu).
func _show_slots(saving: bool) -> void:
	if Net.is_client():
		Game.notify("Im Mehrspieler speichert und lädt nur der Host.")
		return
	for c in slots_box.get_children():
		c.queue_free()
	for c in ach_box.get_children():
		c.queue_free()
	var mode := 1 if saving else 2
	if slots_mode == mode:
		slots_mode = 0
		extras.visible = true
		return
	slots_mode = mode
	extras.visible = false
	slots_box.add_child(UI.label("Wohin speichern?" if saving else "Welchen Spielstand laden?", 18, Color(0.95, 0.8, 0.6)))
	var paths: Array = Game.SAVE_SLOTS.duplicate()
	if not saving:
		paths.append(Game.AUTO_SAVE)
	for p in paths:
		var info: String = Game.save_info(p)
		var name := "Automatisch" if p == Game.AUTO_SAVE else "Platz %d" % (Game.SAVE_SLOTS.find(p) + 1)
		var b := UI.button("%s:  %s" % [name, info if info != "" else "leer"], _slot_pressed.bind(p, saving))
		b.add_theme_font_size_override("font_size", 17)
		b.disabled = not saving and info == ""
		slots_box.add_child(b)


func _slot_pressed(path: String, saving: bool) -> void:
	if saving:
		if get_parent().save_game(false, path):
			slots_mode = 0
			for c in slots_box.get_children():
				c.queue_free()
			close()
		else:
			Game.notify("Speichern geht gerade nicht.")
		return
	get_tree().paused = false
	Net.leave()   # anderen Spielstand laden: Mitspieler werden getrennt
	Game.reset()
	Game.load_path = path
	Game.load_pending = true
	preload("res://scripts/loading_screen.gd").go(get_tree())


func is_open() -> bool:
	return root.visible


func open() -> void:
	root.visible = true
	_death_text(death_button)
	_fill_mp_box()
	get_tree().paused = not Net.active   # im Mehrspieler läuft die Welt weiter
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Adresse für Mitspieler zeigen; ein Klick kopiert sie in die Zwischenablage.
func _fill_mp_box() -> void:
	for c in mp_box.get_children():
		c.queue_free()
	if not Net.active:
		return
	var addrs: Array = Net.local_ips() if Net.hosting else [Net.last_ip]
	if Net.hosting and addrs.is_empty():
		addrs = ["127.0.0.1"]
	if Net.hosting and Net.code != "":
		addrs.push_front(Net.code)
	mp_box.add_child(UI.label("Mehrspieler – Adresse (klicken zum Kopieren):", 17, Color(0.95, 0.8, 0.6)))
	mp_box.add_child(UI.label("Chat: Taste T", 15, Color(0.8, 0.8, 0.75)))
	for a in addrs:
		var b := UI.button(str(a), func():
			DisplayServer.clipboard_set(str(a))
			Game.notify("Adresse %s kopiert" % a))
		b.add_theme_font_size_override("font_size", 20)
		b.tooltip_text = "In die Zwischenablage kopieren"
		b.text = ("Code: " if Net.is_code(str(a)) else "Heimnetz: ") + str(a)
		mp_box.add_child(b)


func close() -> void:
	root.visible = false
	slots_mode = 0
	extras.visible = true
	for c in slots_box.get_children():
		c.queue_free()
	for c in ach_box.get_children():
		c.queue_free()
	get_tree().paused = false
	if not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(e: InputEvent) -> void:
	if root.visible and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


func _leave() -> void:
	get_tree().paused = false
	Net.leave()
	get_tree().change_scene_to_file("res://menu.tscn")


## Testhilfe: einen Gegner 6 Blöcke vor dem Spieler absetzen (Spiel läuft danach weiter).
func _spawn_test(kind: String) -> void:
	var world := get_parent()
	var p: Node3D = world.player
	if p == null:
		return
	var fwd := -p.global_transform.basis.z
	fwd.y = 0
	var pos := p.global_position + fwd.normalized() * 6.0
	pos.y = world.h_at(floori(pos.x), floori(pos.z)) + 0.5
	var e: Node = world._spawn_enemy(kind, pos)
	e.look_at(Vector3(p.global_position.x, pos.y, p.global_position.z))
	Game.notify("Test: %s erscheint vor dir" % ENEMY_NAMES[kind])
	close()


## Testhilfe: alle Baupläne, Axt, Händler und 10000 Gold.
func _unlock_all() -> void:
	for id in Game.BLUEPRINTS:
		Game.unlock_blueprint(id)
	if not Game.has_axe:
		Game.give_axe()
	Game.add_money(10000)
	for id in Game.RESOURCES:   # von jedem Rohstoff 100 Stück
		Game.add_item(id, 100)
	for slot in Game.GEAR:   # und je 5 Ausrüstungsteile für die Arbeiter
		for id in Game.GEAR[slot]:
			Game.add_item(id, 5)
	var world := get_parent()
	if world.has_method("_spawn_merchant") and world.get_node_or_null("Haendler") == null:
		world._spawn_merchant()
	Game.announce("Alles freigeschaltet: alle Baupläne, 10000 Gold und 100 von jedem Rohstoff")
	close()


## Erfolge aufklappen: geschaffte golden mit Häkchen, offene grau mit Aufgabe.
func _show_achievements() -> void:
	var was_open := ach_box.get_child_count() > 0
	for c in ach_box.get_children():
		c.queue_free()
	extras.visible = was_open   # Einstellungen ausblenden, solange die Liste offen ist
	if was_open:
		return
	slots_mode = 0
	for c in slots_box.get_children():
		c.queue_free()
	# kurze Statistik dieses Spiels
	var w := Net.world()
	var st: Dictionary = Game.stats
	var line := "Tag %d  ·  %d Bäume  ·  %d Steine  ·  %d gebaut  ·  %d Wellen abgewehrt  ·  %d Gegner besiegt" % [
		int(w.get("day_count")) if w else 1, st.get("trees", 0), st.get("stones", 0), st.get("built", 0),
		Game.waves_done, int(w.get("kill_count")) if w and w.get("kill_count") != null else 0]
	ach_box.add_child(UI.label(line, 15, Color(0.85, 0.9, 1.0)))
	ach_box.add_child(UI.label("%d von %d geschafft" % [Game.achievements.size(), Game.ACHIEVEMENTS.size()], 18, Color(1, 0.85, 0.5)))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 2)
	for a in Game.ACHIEVEMENTS:
		var got: bool = a[0] in Game.achievements
		grid.add_child(UI.label(("🏆 " if got else "·  ") + a[1], 16, Color(1, 0.82, 0.35) if got else Color(0.6, 0.58, 0.55)))
		grid.add_child(UI.label(a[2], 15, Color(0.9, 0.88, 0.8) if got else Color(0.55, 0.53, 0.5)))
	ach_box.add_child(grid)
