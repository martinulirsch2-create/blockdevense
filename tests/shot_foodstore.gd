extends Node
## Lebensmittellager (1,5-fach) mit Nachbarn, Ausbau mit Rauch. SHOT_DIR.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	await get_tree().create_timer(1.0).timeout
	main.pause_menu._unlock_all()
	for id in ["ammo_depot", "food_storage", "storage"]:
		main.place_structure(id, main.plot_cell(id), 0)
	var fs = main.structures[main.plot_cell("food_storage")]
	fs.inv.add("bread", 40)
	fs.inv.add("wheat", 60)
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	p.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	var c: Vector3 = main.structure_center("food_storage", main.plot_cell("food_storage"))
	cam.global_position = c + Vector3(0, 3.2, 6.5)
	cam.look_at(c + Vector3.UP * 0.8)
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/food_l1.png")
	Game.add_item("wood", 50)
	Game.add_item("nail", 10)
	print("TEST upgrade '", main.upgrade_storage(fs), "' level ", fs.level)
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/food_up.png")
	print("TEST DONE")
	get_tree().quit()
