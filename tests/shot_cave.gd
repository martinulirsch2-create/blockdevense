extends Node
## Höhleneingang der Zwergenmine von vorn, hinten, links, rechts. SHOT_DIR = Zielordner.

var dir := ""


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	await get_tree().create_timer(0.7).timeout
	var p = main.player
	p.set_physics_process(false)
	for mn in main.find_children("MinePortal", "", true, false):
		var o: Vector3 = mn.global_position
		var fw: Vector3 = mn.global_transform.basis.z.normalized()
		var rt: Vector3 = mn.global_transform.basis.x.normalized()
		var space := main.get_world_3d().direct_space_state
		for off in [rt * 2.0, -rt * 2.0, Vector3.ZERO, -fw * 0.8]:
			var q := PhysicsRayQueryParameters3D.create(o + off + Vector3.UP * 3.5, o + off + Vector3.DOWN * 3.0)
			var hit := space.intersect_ray(q)
			print("TEST ray ", off.round(), " hit=", hit.get("collider"), " y=", (hit.get("position", Vector3.ZERO) - o).y)
		var views := {"front": fw * 8.0 + Vector3.UP * 3.0, "back": -fw * 8.0 + Vector3.UP * 4.0,
			"left": -rt * 8.0 + Vector3.UP * 3.0, "right": rt * 8.0 + Vector3.UP * 3.0, "backlow": -fw * 4.0 + rt * 3.0 + Vector3.UP * 1.0}
		for k in views:
			p.global_position = o + views[k]
			p.look_at(o + Vector3.UP * 1.2)
			await get_tree().create_timer(0.6).timeout
			get_viewport().get_texture().get_image().save_png(dir + "/cave_" + k + ".png")
		break
	print("TEST DONE")
	get_tree().quit()
