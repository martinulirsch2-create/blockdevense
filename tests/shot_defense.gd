extends Node
## Bildschirmfoto der Verteidigungsanlagen und der Schutzzone (nicht headless). SHOT_DIR = Zielordner.

func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	var z := 8
	for g in ["harvest_wood", "harvest_stone", "harvest_iron"]:
		for t in get_tree().get_nodes_in_group(g):
			var q: Vector3 = t.global_position
			if absf(q.x) < 14 and q.z > -14 and q.z < 22:
				t.free()
	for x in range(-5, 6):
		var id := "gate" if x == 0 else "stone_wall"
		main.place_structure(id, Vector3i(x, main.h_at(x, z), z), 0)
	for x in [-2, 2]:
		main.place_structure("pit_trap", Vector3i(x, main.h_at(x, z + 2), z + 2), 0)
	var p = main.player
	p.global_position = Vector3(0.5, main.h_at(0, 16) + 0.2, 16.5)
	p.look_at(Vector3(0.5, p.global_position.y, 0))
	p.cam.rotation.x = -0.25
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/defense_outside.png")
	# von oben: Schutzzone
	p.global_position = Vector3(0.5, main.h_at(0, 13) + 9, 13)
	p.look_at(Vector3(0.5, main.CAMP_H, 0))
	p.cam.rotation.x = -0.55
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/defense_zone.png")
	# Spieler geht durchs Tor: Flügel öffnet sich
	p.global_position = Vector3(0.5, main.h_at(0, z - 2) + 0.2, z - 1.2)
	p.look_at(Vector3(0.5, p.global_position.y, z + 6))
	p.cam.rotation.x = -0.1
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/defense_gate.png")
	print("SHOT done")
	get_tree().quit()
