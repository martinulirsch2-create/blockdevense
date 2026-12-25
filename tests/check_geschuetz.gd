extends Node
## Treffen bemannte Geschütze laufende Gegner? Je Geschütz 25 s auf einen Gegner, der quer vorbeiläuft. VORHALT=0: wie früher ohne Vorhalten.
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.set_process(false)
	m.player.set_physics_process(false)
	m.player.global_position = Vector3(-60, 60, 0)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	seed(3)
	for id in ["ballista", "catapult", "cannon"]:
		var c := Vector3i(12, 60, 0)   # hoch über dem Gelände: nichts im Weg
		m.place_structure(id, c, 0)
		var g: Node = m.structures[c]
		m.place_structure("ammo_box", c + Vector3i(0, 0, 3), 0)
		var box: Node = m.structures[c + Vector3i(0, 0, 3)]
		box.inv.add(g.ammo_id(), 90)
		g.ammo_box = box
		var w: Node = m.spawn_worker("Schütze", {"accuracy": 8, "speed": 5, "wood": 2, "stone": 2, "farm": 2}, true)
		w.set_physics_process(false)
		w.global_position = Vector3(-60, 60, 0)
		g.operator = w
		var e: Node = m._spawn_enemy("orc", Vector3(30, 60, -9))
		e.set_physics_process(false)
		e.hp = 1.0e6
		var dir := 1.0
		var shots := 0
		var last := 90
		var t := 0.0
		while t < 25.0:
			await get_tree().physics_frame
			var dt := get_physics_process_delta_time()
			t += dt
			if absf(e.global_position.z) > 9.0:
				dir = -signf(e.global_position.z)
			e.velocity = Vector3(0, 0, 3.0 * dir)
			e.global_position += e.velocity * dt
			e.global_position.y = 60.0
		shots = last - box.inv.count(g.ammo_id())
		print("TEST %s: %d Schuss, %.0f Schaden, je Schuss %.0f von %.0f" % [id, shots, 1.0e6 - e.hp, (1.0e6 - e.hp) / maxi(1, shots), g.w.damage])
		e.free()
		g.free()
		box.free()
		w.free()
	print("TEST DONE")
	get_tree().quit()
