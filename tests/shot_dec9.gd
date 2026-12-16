extends Node
## Wolken, Regen, Baum kippt, Laub; Mauerreihen schräg mit Zinnen.
var dir := ""
var main: Node3D

func _shot(n: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + n + ".png")

func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	var p = main.player
	# Wolken
	p.global_position = Vector3(30.5, main.h_at(30, 30) + 0.2, 30.5)
	p.rotation.y = 0.3
	p.cam.rotation.x = 0.45
	await _shot("d_wolken", 1.5)
	# Baum fällen: nächster Baum, alle Hiebe
	var best = null
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if best == null or t.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position):
			best = t
	var tp: Vector3 = best.global_position
	p.global_position = tp + Vector3(5, 0.3, 4)
	p.look_at(tp + Vector3(0, 3.5, 0))
	p.cam.rotation.x = 0.0
	p.look_at(tp + Vector3(0, 2.0, 0))
	await _shot("d_baum_steht", 0.8)
	var hits := 0
	while is_instance_valid(best) and best.hp > 0 and hits < 200:
		best.chop("iron_axe", true, {}, 1.0, 0.0)
		hits += 1
	await _shot("d_baum_kippt", 1.6)
	await _shot("d_baum_liegt", 2.0)
	# Laub nah an einem Baum
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if t.global_position.distance_to(tp) > 6 and t.global_position.distance_to(tp) < 30:
			p.global_position = t.global_position + Vector3(3, 0.3, 2)
			p.look_at(t.global_position + Vector3(0, 3.0, 0))
			break
	await _shot("d_krone", 3.0)
	# Regen
	main.set_weather("rain")
	main.weather_k = 1.0
	await _shot("d_regen", 2.0)
	# Mauern: gerade Wehrmauer an Steinmauer, schräge Steinmauer, schräge Wehrmauer
	main.set_weather("clear")
	main.weather_k = 0.0
	var x0 := 24
	var z0 := 14
	for i in 3:
		main.place_structure("stone_wall", Vector3i(x0 + i, main.h_at(x0 + i, z0), z0), 0)
	for i in 3:
		main.place_structure("rampart", Vector3i(x0 + 3 + i, main.h_at(x0 + 3 + i, z0), z0), 0)
	for i in 4:
		main.place_structure("stone_wall", Vector3i(x0 - 1 - i, main.h_at(x0 - 1 - i, z0 + 1 + i), z0 + 1 + i), 5)
	for i in 4:
		main.place_structure("rampart", Vector3i(x0 + 6 + i, main.h_at(x0 + 6 + i, z0 + 1 + i), z0 + 1 + i), 4)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.global_position = Vector3(x0 + 2.5, main.h_at(x0, z0) + 9.0, z0 + 13.5)
	cam.look_at(Vector3(x0 + 2.5, main.h_at(x0, z0) + 1.5, z0 + 2))
	cam.current = true
	await _shot("d_mauern", 1.2)
	cam.global_position = Vector3(x0 + 2.5, main.h_at(x0, z0) + 3.0, z0 + 5.5)
	cam.look_at(Vector3(x0 + 5.0, main.h_at(x0, z0) + 2.3, z0))
	await _shot("d_zinnen", 0.6)
	get_tree().quit()
