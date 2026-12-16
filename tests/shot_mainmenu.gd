extends Node
## Hauptmenü mit Bild: normal, Knopf-Lage (Rahmen), Einstellungen, Mehrspieler-Kasten. SHOT_DIR.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var m: Control = load("res://menu.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/mm_a.png")
	for b in m.board.get_children():
		if b is Button:
			var r := ReferenceRect.new()
			r.border_color = Color(1, 0, 0)
			r.border_width = 2
			r.editor_only = false
			r.set_anchors_preset(Control.PRESET_FULL_RECT)
			b.add_child(r)
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/mm_b.png")
	m._open_settings()
	await get_tree().create_timer(0.4).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/mm_c.png")
	m._close_settings()
	m._multiplayer()
	await get_tree().create_timer(0.4).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/mm_d.png")
	m._side_close()
	m._toggle_slots()
	await get_tree().create_timer(0.4).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/mm_e.png")
	print("TEST DONE")
	get_tree().quit()
