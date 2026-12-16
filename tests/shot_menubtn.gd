extends Node
## Hauptmenü-Knopfanimation: normal, Hover auf Knopf 2, gedrückt. SHOT_DIR.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var m: Control = load("res://menu.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/mb_a.png")
	var btns: Array = m.board.get_children().filter(func(b): return b is Button)
	btns[1].mouse_entered.emit()
	await get_tree().create_timer(0.4).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/mb_b.png")
	btns[1].button_down.emit()
	await get_tree().create_timer(0.2).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/mb_c.png")
	print("TEST DONE")
	get_tree().quit()
