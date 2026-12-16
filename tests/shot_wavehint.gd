extends Node
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	Game.has_axe = true
	Game.waves_done = 4
	main.wave = 4
	main.hour = 19.0
	await get_tree().create_timer(1.0).timeout
	print("TEST text=", Game.wave_text)
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/wavehint.png")
	print("TEST DONE")
	get_tree().quit()
