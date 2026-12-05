extends Node
## Prüft: Wellenplan, Häuptlingswelle mit Verstärkung, Kopfgeld, Händlerpreise,
## Arbeiter wehren sich (mit Waffe) oder fliehen (ohne), Pecheimer an der Pechnase.


func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for n in range(1, 8):
		print("TEST wave ", n, " ", main.wave_name(n), " count=", main._wave_kinds(n).size(), " hp x", main.wave_hp_mult(n))
	# Händlerpreise
	var m = StaticBody3D.new()
	m.set_script(load("res://scripts/merchant.gd"))
	add_child(m)
	var cheap := []
	var normal := []
	for i in 200:
		cheap.append(m.make_offer(true).price)
		normal.append(m.make_offer().price)
	cheap.sort()
	normal.sort()
	print("TEST price lehrling ", cheap[0], "-", cheap[199], " median ", cheap[100], " | normal ", normal[0], "-", normal[199], " median ", normal[100])
	m.queue_free()
	var p = main.player
	p.set_physics_process(false)
	var base: Vector3 = p.global_position
	# Arbeiter ohne Waffe flieht, mit Schwert kämpft er
	var st := {"accuracy": 5, "speed": 5, "wood": 5, "stone": 5, "farm": 5, "cook": 5, "fish": 5}
	var w1 = main.spawn_worker("Ohnewaffe", st, true)
	var w2 = main.spawn_worker("Mitschwert", st, true)
	w2.gear.weapon = "iron_sword"
	w1.global_position = base + Vector3(-12, 1, 12)
	w2.global_position = base + Vector3(12, 1, 12)
	var o1 = main._spawn_enemy("orc", w1.global_position + Vector3(3, 0, 0))
	var o2 = main._spawn_enemy("orc", w2.global_position + Vector3(4, 0, 0))
	for o in [o1, o2]:
		o.set_physics_process(false)
	var d1: float = w1.global_position.distance_to(o1.global_position)
	var hp2: float = o2.hp
	var money0: int = Game.money
	for i in 180:
		await get_tree().physics_frame
	print("TEST unarmed fleeing=", w1.fleeing, " ", w1.activity(), " dist ", snappedf(d1, 0.1), " -> ", snappedf(w1.global_position.distance_to(o1.global_position), 0.1))
	print("TEST armed fighting=", w2.fighting, " orc hp ", int(hp2), " -> ", int(o2.hp), " bounty=", Game.money - money0)
	for o in [o1, o2]:
		if is_instance_valid(o):
			o.free()
	# Pecheimer an der Pechnase: Nase leer, Eimer voll -> gießt trotzdem
	var c := Vector3i(floori(base.x) + 6, main.h_at(floori(base.x) + 6, floori(base.z) - 8), floori(base.z) - 8)
	main.place_structure("stone_wall", c, 0)
	main.place_structure("stone_wall", c + Vector3i(1, 0, 0), 0)
	main.place_structure("pitch_nose", c + Vector3i(0, 2, 0), 0)
	print("TEST bucket placeable=", main.can_place("pitch_bucket", c + Vector3i(1, 2, 0), base))
	main.place_structure("pitch_bucket", c + Vector3i(1, 2, 0), 0)
	var nose = null
	var bucket = null
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == "pitch_nose":
			nose = s
		if s.id == "pitch_bucket":
			bucket = s
	nose.set_meta("pitch", 0)
	bucket.inv.add("pitch", 5)
	var orc = main._spawn_enemy("orc", Vector3(c) + Vector3(0.5, 0.1, -1.5))
	orc.set_physics_process(false)
	var ohp: float = orc.hp
	await get_tree().create_timer(1.0).timeout
	print("TEST nose via bucket: orc hp ", int(ohp), " -> ", int(orc.hp), " bucket left=", bucket.inv.count("pitch"), " prompt=", nose.get_prompt())
	# Häuptlingswelle mit Verstärkung (Zeit läuft schneller)
	for n in get_tree().get_nodes_in_group("inhabitants"):   # Test: Lager darf nicht fallen
		n.max_hp = 1e7
		n.hp = 1e7
	main.wave = 4
	main._start_wave()
	var start_alive: int = main.wave_alive
	Engine.time_scale = 10.0
	await get_tree().create_timer(55.0).timeout
	Engine.time_scale = 1.0
	print("TEST wave5 alive start=", start_alive, " after reinforce=", main.wave_alive, " enemies=", get_tree().get_nodes_in_group("enemies").size())
	print("TEST DONE")
	get_tree().quit()
