extends Node
## Neue Modelle im Spiel: Wachturm (mit Klettertest), Leiter an der Mauer, Armbrustturm, Armbruststation,
## Lagerfeuer mit altem Mann. Bilder nach SHOT_DIR (nicht headless starten).


func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = main.player
	var bx := 14
	var bz := 6
	var gy: int = main.h_at(bx, bz)
	var c := Vector3i(bx, gy, bz)
	main.place_structure("watchtower", c, 0)
	# Mauer mit Leiter davor
	var w := Vector3i(bx + 3, main.h_at(bx + 3, bz), bz)
	main.place_structure("stone_wall", w, 0)
	main.place_structure("ladder", w + Vector3i(0, 0, 1), -1)
	# Armbrustturm und Armbruststation auf einer Mauer
	var t := Vector3i(bx - 3, main.h_at(bx - 3, bz), bz)
	main.place_structure("crossbow_tower", t, 0)
	var w2 := Vector3i(bx - 6, main.h_at(bx - 6, bz), bz)
	main.place_structure("stone_wall", w2, 0)
	main.place_structure("wall_crossbow", w2 + Vector3i(0, 2, 0), 0)
	# Hütte, Ofen, Werkbank dahinter
	for b in [["hut", -4], ["oven", 0], ["workbench", 2]]:
		var hc := Vector3i(bx + b[1], main.h_at(bx + b[1], bz - 4), bz - 4)
		main.place_structure(b[0], hc, 0)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 55
	var mid := Vector3(bx - 1, gy + 1.8, bz + 0.5)
	for shot in [["front", Vector3(0, 2.5, 11)], ["side", Vector3(9, 3, 6)], ["back", Vector3(-3, 3, -10)], ["houses", Vector3(0, 2.0, 3.5)]]:
		cam.global_position = mid + shot[1]
		cam.look_at(mid)
		await get_tree().create_timer(0.6).timeout
		get_viewport().get_texture().get_image().save_png("%s/props_%s.png" % [dir, shot[0]])
	# Lager: Feuer und alter Mann
	var camp: Node3D = main.get_node("Camp")
	cam.global_position = camp.global_position + Vector3(2.5, 2.2, 3.5)
	cam.look_at(camp.global_position + Vector3(0, 0.6, -1.0))
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png("%s/props_camp.png" % dir)
	# Klettern: vor der Leiterseite (+Z) stehen, vorwärts drücken
	p.global_position = Vector3(bx + 0.5, gy + 0.1, bz + 1.5)
	p.rotation.y = 0.0
	p.velocity = Vector3.ZERO
	await get_tree().physics_frame
	print("TEST ladder_at front=", main.ladder_at(p.global_position) != null, " side=", main.ladder_at(Vector3(bx + 1.5, gy + 0.1, bz + 0.5)) != null)
	Input.action_press("move_forward")
	var top := 0.0
	for i in 240:
		await get_tree().physics_frame
		top = maxf(top, p.global_position.y - gy)
	Input.action_release("move_forward")
	for i in 30:
		await get_tree().physics_frame
	var rel: Vector3 = p.global_position - Vector3(bx + 0.5, gy, bz + 0.5)
	print("TEST climb max_h=", snappedf(top, 0.01), " end rel=", rel.snapped(Vector3.ONE * 0.01), " on_deck=", rel.y > 2.8 and absf(rel.z) < 0.6 and absf(rel.x) < 0.6)
	cam.global_position = p.global_position + Vector3(3, 1.5, 4)
	cam.look_at(p.global_position + Vector3.UP)
	await get_tree().create_timer(0.4).timeout
	get_viewport().get_texture().get_image().save_png("%s/props_climb.png" % dir)
	# wieder herunter: rückwärts
	print("TEST done")
	get_tree().quit()
