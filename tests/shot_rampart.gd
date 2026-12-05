extends Node
## Bildschirmfotos: Wehrmauer mit Zinnen, Kanone darauf, Leiter, Bogen- und Armbrustturm
## mit schießenden Arbeitern (nicht headless). SHOT_DIR = Zielordner.

var dir := ""
var main: Node3D


func _shot(name: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _put(id: String, x: int, z: int, rot := 0) -> Node:
	var c := Vector3i(x, main.h_at(x, z), z)
	if id == "cannon":
		c.y += 2   # Wehrmauer ist 2 Blöcke hoch
	main.place_structure(id, c, rot)
	return main.structures.get(c)


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	for g in ["harvest_wood", "harvest_stone", "harvest_iron", "enemies"]:
		for t in get_tree().get_nodes_in_group(g):
			var q: Vector3 = t.global_position
			if absf(q.x) < 20 and q.z > -6 and q.z < 40:
				t.free()
	Game.add_item("arrow", 80)
	Game.add_item("stone_ball", 30)
	# zwei Reihen Wehrmauer = breiter Wehrgang
	for x in range(-5, 6):
		for z in [10, 11]:
			_put("rampart", x, z)
	var ladder = _put("ladder", 0, 9)
	var cannon = _put("cannon", 3, 11, 2)
	for x in range(-6, 7):
		_put("palisade", x, 17)
	var archer = _put("archer_tower", -3, 15)
	var xbow = _put("crossbow_tower", 3, 15)
	print("TEST ladder=", ladder != null and is_instance_valid(ladder), " ladder_h=", ladder.cells.size() if ladder else 0,
		" cannon_on_wall=", cannon != null, " can_place_ladder_free=", main.can_place("ladder", Vector3i(-12, main.h_at(-12, 25), 25), Vector3.ZERO))
	var p = main.player
	# Arbeiter auf den Türmen und an der Kanone
	var names := ["Hagen", "Ida", "Otto"]
	var guns := [archer, xbow, cannon]
	for i in 3:
		var w = main.spawn_worker(names[i], {"accuracy": 8, "speed": 5, "wood": 2, "stone": 2, "farm": 2})
		w.set_job("ballista", true)
		w.target = guns[i]
		w.manning = guns[i]
		guns[i].operator = w
	main._spawn_enemy("orc", Vector3(-2, main.h_at(-2, 34) + 0.5, 34))
	main._spawn_enemy("orc", Vector3(4, main.h_at(4, 36) + 0.5, 36))
	# von außen: Palisade, Türme, Mauer
	p.global_position = Vector3(0.5, main.h_at(0, 27) + 0.2, 27.5)
	p.look_at(Vector3(0.5, p.global_position.y, 10))
	p.cam.rotation.x = -0.12
	await _shot("rampart_outside", 1.2)
	# nah am Bogenturm: Schütze spannt den Bogen
	p.global_position = Vector3(-1.2, main.h_at(-3, 15) + 2.6, 18.5)
	p.look_at(Vector3(-2.5, p.global_position.y, 15.5))
	p.cam.rotation.x = -0.15
	for k in 3:
		await _shot("archer_%d" % k, 0.35)
	print("TEST archer draw=", archer.operator.pose.draw, " bow=", archer.operator.bow_node.visible, " arrows=", Game.count("arrow"))
	p.global_position = Vector3(4.8, main.h_at(3, 15) + 2.6, 18.0)
	p.look_at(Vector3(3.5, p.global_position.y, 15.3))
	await _shot("crossbow_tower", 0.4)
	# Spieler klettert die Leiter hoch
	p.global_position = Vector3(0.5, main.h_at(0, 9) + 0.1, 9.4)
	p.look_at(Vector3(0.5, p.global_position.y, 14))
	p.cam.rotation.x = 0.0
	Input.action_press("move_forward")
	await get_tree().create_timer(2.5).timeout
	Input.action_release("move_forward")
	await get_tree().create_timer(0.5).timeout
	var top: int = main.h_at(0, 10) + 2
	print("TEST climb y=", p.global_position.y, " wall_top=", top, " on_wall=", p.global_position.y > top - 0.3, " z=", p.global_position.z)
	# auf dem Wehrgang: Blick zu Kanone und Zinnen
	p.global_position = Vector3(-2.5, main.h_at(-2, 10) + 2.1, 10.5)
	p.look_at(Vector3(3.5, p.global_position.y, 11.5))
	p.cam.rotation.x = -0.2
	await _shot("rampart_walk", 0.6)
	# von innen mit Leiter
	p.global_position = Vector3(-3.5, main.h_at(-3, 2) + 3.5, 2.5)
	p.look_at(Vector3(1, main.h_at(0, 10) + 1.5, 10))
	await _shot("rampart_inside", 0.5)
	print("TEST shots_fired arrows_left=", Game.count("arrow"), " balls_left=", Game.count("stone_ball"))
	# Verteidiger nimmt die Leiter zur freien Kanone auf der Mauer
	var cannon2 = _put("cannon", -3, 11, 2)
	var kurt = main.spawn_worker("Kurt", {"accuracy": 7, "speed": 7, "wood": 2, "stone": 2, "farm": 2})
	kurt.global_position = Vector3(0.5, main.h_at(0, 5) + 0.3, 5.5)
	kurt.set_job("ballista", true)
	var maxy := 0.0
	var ok := false
	for i in 60:
		await get_tree().create_timer(0.5).timeout
		maxy = maxf(maxy, kurt.global_position.y)
		if kurt.manning == cannon2:
			ok = true
			break
	print("TEST ladder_worker manning=", ok, " max_y=", maxy, " wall_top=", top, " pos=", kurt.global_position)
	p.global_position = Vector3(-6.5, main.h_at(-6, 7) + 3.0, 7.0)
	p.look_at(kurt.global_position + Vector3.UP)
	await _shot("ladder_worker", 0.3)
	print("SHOT done")
	get_tree().quit()
