extends Node
## Steinkreis (Modell): Bild von außen und vom Altar; Kollision prüfen. SHOT_DIR.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	p.visible = false
	var lm: Dictionary = {}
	for l in main.landmarks:
		if l.kind == "circle":
			lm = l
			break
	var c := Vector3(lm.center.x + 0.5, lm.h, lm.center.y + 0.5)
	p.global_position = c + Vector3(0, 3, 12)
	await get_tree().create_timer(2.0).timeout
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.global_position.distance_to(c) < 30:
			e.free()
	var space := main.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(c + Vector3(0, 10, 0), c + Vector3(0, -2, 0))
	var hit := space.intersect_ray(q)
	print("TEST altar hit y ", (hit.position.y - lm.h) if hit else -1.0)
	var cam: Camera3D = get_viewport().get_camera_3d()
	cam.global_position = c + Vector3(9, 4.5, 11)
	cam.look_at(c + Vector3.UP)
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/circle_out.png")
	cam.global_position = c + Vector3(2.0, 1.8, 2.5)
	cam.look_at(c + Vector3.UP * 0.8)
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/circle_in.png")
	print("TEST DONE")
	get_tree().quit()
