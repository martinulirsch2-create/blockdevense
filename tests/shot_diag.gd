extends Node
## Diagnose: Lücke unter Palisadenstufe, Schattenstreifen am Hügel. SHOT_DIR = Zielordner.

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
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	p.global_position += Vector3(0, 60, 0)
	p.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	var base := Vector2i(28, 0)
	# Palisade wie im Bau-Test
	var step := Vector3i(9999, 0, 0)
	for r in range(25, 80):
		for a in 64:
			var x := roundi(cos(a * TAU / 64.0) * r)
			var z := roundi(sin(a * TAU / 64.0) * r)
			if main.h_at(x, z) - main.h_at(x - 1, z) == 1 and not main._hard_cell(x, z) and not main._hard_cell(x - 1, z) 					and main.can_place("palisade", Vector3i(x, main.h_at(x, z), z), Vector3(9999, 0, 9999)):
				step = Vector3i(x, main.h_at(x, z), z)
				base = Vector2i(x - 6, z - 5)
				break
		if step.x != 9999:
			break
	for dx in range(-4, 5):
		var c := Vector3i(step.x + dx, main.h_at(step.x + dx, step.z), step.z)
		if main.can_place("palisade", c, Vector3(9999, 0, 9999)):
			main.place_structure("palisade", c, 0)
	await get_tree().process_frame
	await get_tree().process_frame
	print("TEST step ", step)
	for dz in range(-2, 3):
		var row := []
		var crow := []
		for dx in range(-2, 3):
			row.append(main.h_at(step.x + dx, step.z + dz))
			crow.append(Array(main.cell_corners(step.x + dx, step.z + dz)))
		print("TEST h ", row)
		print("TEST c ", crow)
	var st := Vector3(step.x, step.y, step.z + 0.5)
	cam.global_position = st + Vector3(-1.5, 2.0, 5.5)
	cam.look_at(st)
	await _shot("diag_1_step", 1.0)
	cam.global_position = st + Vector3(-1.5, 2.0, -5.5)
	cam.look_at(st)
	await _shot("diag_2_step_back", 0.4)
	# Hügel hinter dem Dorf
	var mid := Vector3(base.x + 6, main.h_at(base.x + 6, base.y + 1), base.y + 1.5)
	cam.global_position = mid + Vector3(-6, 10, 16)
	cam.look_at(mid)
	await _shot("diag_3_hill", 0.4)
	main.sun.shadow_enabled = false
	await _shot("diag_4_hill_noshadow", 0.4)
	main.sun.shadow_enabled = true
	# näher an den Hügel
	cam.global_position = mid + Vector3(-4, 8, -8)
	cam.look_at(mid + Vector3(-4, 4, -22))
	await _shot("diag_5_hill_close", 0.5)
	get_tree().quit()
