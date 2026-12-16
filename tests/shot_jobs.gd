extends Node
## Neue Berufsfiguren nebeneinander + Hausausbau-Meldung + Werkstätten. SHOT_DIR.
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
	var p = main.player
	# Hausausbau: Wohnhaus mit Palisade im Weg
	var hc := Vector3i(-14, 0, 12)
	hc.y = main.anchor_height("house", hc)
	main.place_structure("house", hc, 0)
	var house = main.structures.get(hc)
	print("TEST haus ", house != null)
	var block_cell := Vector3i(hc.x + 2, 0, hc.z + 2)
	block_cell.y = main.h_at(block_cell.x, block_cell.z)
	main.place_structure("palisade", block_cell, 0)
	print("TEST blocker: ", main.upgrade_blocker(house))
	print("TEST prompt: ", house.get_prompt().replace("\n", " | "))
	var pal = main.structures[block_cell]
	for k in main.structures.keys():
		if main.structures[k] == pal:
			main.structures.erase(k)
	pal.queue_free()
	print("TEST frei: '", main.upgrade_blocker(house), "'")
	# Arbeiter
	var ws := []
	var jobs := ["", "farm", "fish", "mason", "saw", "fletch", "ballista"]
	for i in jobs.size():
		var w = main.spawn_worker("W%d" % i, {}, true)
		w.set_job(jobs[i], true)
		w.set_physics_process(false)
		w.global_position = Vector3(8 + i * 1.3, main.ground_y(8 + i * 1.3, 8), 8)
		w.rotation.y = 0
		ws.append(w)
		print("TEST job '", jobs[i], "' modell ", w.model_key)
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	p.set_physics_process(false)
	p.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	cam.global_position = Vector3(10.6, main.ground_y(10.6, 12) + 1.4, 12.5)
	cam.look_at(Vector3(10.6, main.ground_y(10.6, 8) + 0.9, 8))
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/jobs.png")
	print("TEST DONE")
	get_tree().quit()
