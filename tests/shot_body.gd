extends Node
## Bildschirmfotos: Arme (leere Hand, Axt, Bogen) und Beine beim Runterschauen. SHOT_DIR = Zielordner.

func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	var p = main.player
	p.cam.rotation.x = -0.1
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/body_hand.png")
	Game.give_axe()
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/body_axe.png")
	Game.add_item("bow", 1)
	Game.put_in_hotbar("bow")
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/body_bow.png")
	p.cam.rotation.x = -1.5
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/body_down.png")
	p.cam.rotation.x = -1.1
	Input.action_press("move_forward")
	await get_tree().create_timer(0.45).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/body_walk.png")
	Input.action_release("move_forward")
	print("SHOT done legs=", p.legs[0].rotation.x)
	get_tree().quit()
