extends CanvasLayer
## Esc im Spiel: pausiert und zeigt "Zurück" und "Spiel verlassen".

const UI := preload("res://scripts/ui_style.gd")

var root: Control
const ENEMY_NAMES := {"orc": "Ork", "orc_archer": "Ork-Bogenschütze", "dwarf": "Zwerg", "cultist": "Kultist", "skeleton": "Skelett",
	"troll": "Troll", "wolf": "Wolf", "spider": "Spinne", "wraith": "Geist", "rat": "Ratte", "ram": "Rammbock", "chief": "Häuptling (Boss)"}


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS   # muss auch bei pausiertem Spiel reagieren
	root = ColorRect.new()
	root.color = Color(0, 0, 0, 0.55)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.box(Color(0.1, 0.08, 0.06, 0.94), Color(0.45, 0.35, 0.2)))
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)
	col.add_child(UI.label("Pause", 40, Color(1, 0.85, 0.5)))
	col.add_child(UI.button("Zurück", close))
	col.add_child(UI.button("Spiel speichern", func():
		if get_parent().save_game():
			close()
		else:
			Game.notify("Speichern geht gerade nicht.")))
	col.add_child(UI.button("Spiel verlassen", _leave))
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
	col.add_child(vol)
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


func is_open() -> bool:
	return root.visible


func open() -> void:
	root.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	root.visible = false
	get_tree().paused = false
	if not Game.ui_open:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(e: InputEvent) -> void:
	if root.visible and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


func _leave() -> void:
	get_tree().paused = false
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
