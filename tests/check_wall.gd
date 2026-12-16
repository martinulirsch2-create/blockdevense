extends Node
## Zwei Steinmauern nebeneinander (bündig?) + Mittenprüfung beim Bauvorschau-Raster (SHOT_DIR).
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(4.0).timeout
	var p = main.player
	var w = main
	var c := Vector3i(floori(p.global_position.x), 0, floori(p.global_position.z) - 4)
	for dx in [0, 1, 2]:
		var cc := Vector3i(c.x + dx, w.h_at(c.x + dx, c.z), c.z)
		w.place_structure("stone_wall", cc)
	p.global_position = Vector3(c.x + 1.5, w.h_at(c.x + 1, c.z + 3) + 0.2, c.z + 3.6)
	p.rotation.y = 0
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/wall.png")
	print("TEST DONE")
	get_tree().quit()
