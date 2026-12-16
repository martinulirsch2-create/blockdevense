extends Node
## Pechquellen aus der Nähe (BD_SEED = Welt des Spielers). SHOT_DIR = Zielordner.
var dir := ""
var main

func _shot(name: String, wait := 0.6) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")

func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 10.5
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	p.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	var i := 0
	for ps in main.pitch_spots:
		var pc: Vector2i = ps.center
		p.global_position = Vector3(pc.x, ps.h + 30, pc.y)
		await get_tree().create_timer(1.5).timeout
		var tgt := Vector3(pc.x + 0.5, ps.h, pc.y + 0.5)
		cam.global_position = tgt + Vector3(5, 2.5, 6)
		cam.look_at(tgt)
		await _shot("pit%d_a" % i, 1.0)
		cam.global_position = tgt + Vector3(-6, 1.2, -3)
		cam.look_at(tgt)
		await _shot("pit%d_b" % i, 0.4)
		i += 1
	print("TEST DONE")
	get_tree().quit()
