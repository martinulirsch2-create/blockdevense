extends Node
## Gelände: Ladezeit und Ansichten (Lagerrand, Hügel, Berg, See). SHOT_DIR = Zielordner.

var dir := ""


func _shot(name: String, wait := 0.5) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var t0 := Time.get_ticks_msec()
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	print("TEST load_ms=", Time.get_ticks_msec() - t0)
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = main.player
	var hud = main.get_node_or_null("HUD")
	if hud:
		hud.visible = false
	var views := [["camp_edge", Vector3(0, 0, 18), Vector3(0, 0, 40)], ["hills", Vector3(40, 0, 40), Vector3(60, 0, 70)],
		["mount", main.near_mount.x * 0.5, null], ["lake", null, null]]
	var cam: Camera3D = get_viewport().get_camera_3d()
	var spots := [[Vector3(-12, 0, 16), Vector3(-30, 0, 40)], [Vector3(35, 0, 30), Vector3(55, 0, 55)],
		[Vector3(main.near_mount.x * 0.55, 0, main.near_mount.y * 0.55), Vector3(main.near_mount.x, 0, main.near_mount.y)]]
	if main.lakes.size() > 0:
		var l = main.lakes[0]
		spots.append([Vector3(l.center.x + l.r + 8, 0, l.center.y + l.r + 8), Vector3(l.center.x, 0, l.center.y)])
	var i := 0
	for s in spots:
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		a.y = main.ground_y(a.x, a.z) + 1.0
		b.y = main.ground_y(b.x, b.z)
		p.global_position = a
		p.set_physics_process(false)
		await get_tree().process_frame
		cam = get_viewport().get_camera_3d()
		cam.global_position = a + Vector3(0, 2.5, 0)
		cam.look_at(b)
		await _shot("terrain_%d" % i, 0.6)
		i += 1
	print("TEST DONE")
	get_tree().quit()
