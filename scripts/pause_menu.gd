extends CanvasLayer
## Esc im Spiel: pausiert und zeigt "Zurück" und "Spiel verlassen".

const UI := preload("res://scripts/ui_style.gd")

var root: Control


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
	col.add_child(UI.button("Spiel verlassen", _leave))
	var cheat := UI.button("Alles freischalten + 10000 Gold + 100 von allem", _unlock_all)
	cheat.add_theme_font_size_override("font_size", 18)
	col.add_child(cheat)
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
