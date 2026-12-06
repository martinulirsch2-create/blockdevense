extends Node
## Erfolge: freischalten, speichern, im Pausemenü zeigen.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	Game.add_stat("trees", 30)
	main.dungeons[0].cleared = true
	main._check_achievements()
	main._check_achievements()
	main._check_achievements()
	print("TEST got=", Game.achievements)
	print("TEST saved=", Game.save_state().get("achievements"))
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/ach_announce.png")
	main.pause_menu.open()
	main.pause_menu._show_achievements()
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/ach_menu.png")
	print("TEST DONE")
	get_tree().quit()
