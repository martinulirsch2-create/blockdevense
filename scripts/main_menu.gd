extends Control
## Hauptmenü: Spiel starten oder beenden. Im Hintergrund treiben Blöcke vorbei.

const UI := preload("res://scripts/ui_style.gd")

var blocks: Array = []   # [pos, size, speed, color]
var t := 0.0
var bg_tex: GradientTexture2D
var slots_box: VBoxContainer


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

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	center.add_child(col)
	col.add_child(UI.label("BLOCKDEVENSE", 76, Color(1, 0.85, 0.5)))
	col.add_child(UI.label("Baue. Verteidige. Überlebe die Nacht.", 22))
	var gap := Control.new()
	gap.custom_minimum_size.y = 30
	col.add_child(gap)
	var buttons := []
	if Game.has_save():
		buttons.append(UI.button("Spiel fortsetzen", _continue))
		buttons.append(UI.button("Spiel laden", _toggle_slots))
	buttons += [UI.button("Neues Spiel" if Game.has_save() else "Spiel starten", _start), UI.button("Beenden", _quit)]
	for b in buttons:
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(b)
	slots_box = VBoxContainer.new()
	slots_box.add_theme_constant_override("separation", 6)
	slots_box.visible = false
	col.add_child(slots_box)
	col.move_child(slots_box, col.get_child_count() - 3)   # direkt unter "Spiel laden"
	for p in Game.SAVE_SLOTS + [Game.AUTO_SAVE]:
		var info: String = Game.save_info(p)
		if info == "":
			continue
		var name := "Automatisch" if p == Game.AUTO_SAVE else "Platz %d" % (Game.SAVE_SLOTS.find(p) + 1)
		var b := UI.button("%s:  %s" % [name, info], _load.bind(p))
		b.add_theme_font_size_override("font_size", 17)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		slots_box.add_child(b)
	var hint := UI.label("WASD laufen · Maus umsehen · E sprechen · F bauen · Esc Pause · F11 Vollbild", 16, Color(0.9, 0.9, 0.85, 0.8))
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
	Game.reset()
	get_tree().change_scene_to_file("res://main.tscn")


func _continue() -> void:
	_load(Game.newest_save())


func _toggle_slots() -> void:
	slots_box.visible = not slots_box.visible


func _load(path: String) -> void:
	Game.reset()
	Game.load_path = path
	Game.load_pending = true
	get_tree().change_scene_to_file("res://main.tscn")


func _quit() -> void:
	get_tree().quit()
