extends Node
## Rund ums Lager + Stollen 0 (BD_SEED). SHOT_DIR = Zielordner.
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
	await get_tree().create_timer(1.5).timeout
	for k in (0 if OS.get_environment("NO_DIRS") != "" else 8):
		var a := k * TAU / 8.0
		var pos := Vector3(cos(a) * 22.0, 0, sin(a) * 22.0)
		pos.y = main.ground_y(pos.x, pos.z) + 1.7
		cam.global_position = pos
		cam.look_at(pos + Vector3(cos(a), -0.12, sin(a)) * 10.0)
		await _shot("dir%d" % k, 0.5)
	var mi := 0
	for m in main.mines:
		var st: Vector2 = Vector2(m.start) + Vector2(0.5, 0.5)
		var dr: Vector2 = Vector2(m.dir).normalized() if Vector2(m.dir).length() > 0 else Vector2(1, 0)
		print("TEST mine ", mi, " start ", m.start, " dir ", m.dir)
		for side in [-1.0, 1.0]:
			var e: Vector2 = st - dr.rotated(side * 0.6) * 14.0
			var pos := Vector3(e.x, main.ground_y(e.x, e.y) + 4.0, e.y)
			cam.global_position = pos
			cam.look_at(Vector3(st.x, main.ground_y(st.x, st.y), st.y))
			await _shot("mine%d_%d" % [mi, int(side)], 0.6)
		mi += 1
	print("TEST DONE")
	get_tree().quit()
