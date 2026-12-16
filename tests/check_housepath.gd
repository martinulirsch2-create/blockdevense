extends Node
## Hausweg führt um eine Palisade herum durch das Tor.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	var R := 12
	for i in range(-R, R + 1):
		for c in [Vector2i(i, -R), Vector2i(i, R), Vector2i(-R, i), Vector2i(R, i)]:
			if c == Vector2i(0, -R):
				continue
			if main.structures.has(Vector3i(c.x, main.h_at(c.x, c.y), c.y)):
				continue
			main.place_structure("palisade", Vector3i(c.x, main.h_at(c.x, c.y), c.y), 0 if absi(c.y) == R else 1)
	main.place_structure("gate", Vector3i(0, main.h_at(0, -R), -R), 0)
	var hx := 4
	var hz := 24
	main.place_structure("hut", Vector3i(hx, main.h_at(hx, hz), hz), 0)
	main.rebuild_house_paths()
	var walls := 0
	var gate := 0
	var n := 0
	for key in main.house_paths:
		for c in main.house_paths[key]:
			if main.house_paths[key][c][0] != 170:
				continue
			n += 1
			for k in range(-1, 3):
				var s = main.structures.get(Vector3i(c.x, main.h_at(c.x, c.y) + k, c.y))
				if s and is_instance_valid(s):
					if s.id == "gate":
						gate += 1
					elif s.id == "palisade":
						walls += 1
					break
	var gc: Array = []
	for c in main.structures:
		if main.structures[c].id == "gate":
			gc.append(c)
	print("TEST pfad zellen ", n, " auf palisade ", walls, " im tor ", gate, " torzellen ", gc)
	print("TEST DONE")
	get_tree().quit()
