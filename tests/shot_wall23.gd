extends Node
## Mauern 2,3 m: Steinmauer + Wehrmauer, Leiter davor, Armbrust oben; Spieler steht oben.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if t.global_position.distance_to(Vector3(25, t.global_position.y, 8)) < 12:
			t.free()
	var x0 := 22
	var z := 6
	var g: int = main.h_at(x0, z)
	for i in 6:
		var x := x0 + i
		var c := Vector3i(x, main.h_at(x, z), z)
		main.place_structure("stone_wall" if i < 3 else "rampart", c, 0)
	var wl := Vector3i(x0 + 1, main.h_at(x0 + 1, z + 1), z + 1)
	print("TEST can_ladder ", main.can_place("ladder", wl, Vector3(0, 50, 0)))
	main.place_structure("ladder", wl, -1)
	var top := Vector3i(x0, main.h_at(x0, z) + 2, z)
	print("TEST can_xbow ", main.can_place("wall_crossbow", top, Vector3(0, 50, 0)))
	main.place_structure("wall_crossbow", top, 0)
	var xb = main.structures.get(top)
	print("TEST xbow_y ", xb.global_position.y - main.h_at(x0, z))
	var p = main.player
	p.global_position = Vector3(x0 + 4.5, main.h_at(x0 + 4, z) + 2.6, z + 0.5)
	await get_tree().create_timer(1.5).timeout
	print("TEST player_on_top dy=", snappedf(p.global_position.y - main.h_at(x0 + 4, z), 0.01))
	p.global_position = Vector3(x0 - 1.0, g + 0.2, z + 5.0)
	p.look_at(Vector3(x0 + 2.5, g + 1.4, z))
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/wall23.png")
	get_tree().quit()
