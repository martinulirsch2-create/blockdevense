extends Node
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	Game.give_axe()
	var i: int = Game.hotbar.find("hand_axe")
	print("TEST slot ", i)
	Game.select_slot(i)
	var p = main.player
	p.cam.rotation.x = -0.2
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/handaxe.png")
	Input.action_press("attack") if InputMap.has_action("attack") else null
	await get_tree().create_timer(0.12).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/handaxe_swing.png")
	get_tree().quit()
