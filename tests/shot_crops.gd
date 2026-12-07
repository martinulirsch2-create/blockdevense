extends Node
## Pflanzen (gemeinsame Meshes): Weizen, Kartoffel, Karotte und Keimling nebeneinander.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 12.0
	var p = main.player
	p.set_physics_process(false)
	var base := Vector3(6.5, main.h_at(6, 6), 6.5)
	var items := ["wheat", "potato", "carrot", "wheat"]
	for i in items.size():
		var crop := StaticBody3D.new()
		crop.set_script(main.CropScript)
		crop.item = items[i]
		crop.planted = i == 3
		crop.position = base + Vector3(i * 0.9, 0.05, 0)
		main.add_child(crop)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.global_position = base + Vector3(1.4, 1.3, 2.6)
	cam.look_at(base + Vector3(1.4, 0.2, 0))
	cam.current = true
	await get_tree().create_timer(0.5).timeout
	print("TEST crops=", get_tree().get_nodes_in_group("crops").size())
	get_viewport().get_texture().get_image().save_png(dir + "/crops.png")
	print("TEST DONE")
	get_tree().quit()
