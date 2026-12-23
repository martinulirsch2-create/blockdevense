extends Node
## Wohnhäuser: 4x4-Grundstück mit Garten, alte Häuser bleiben klein, Ausbau auf beiden, Speichern und Laden.
var main: Node3D
func ok(n: String, b: bool, x = "") -> void:
	print("TEST ", "OK " if b else "FEHLER ", n, " ", x)

func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.autosave_t = -1e9
	Game.unlock_blueprint("house")
	Game.unlock_blueprint("big_house")
	for k in ["wood", "plank", "stone_brick", "nail", "iron", "stone"]:
		Game.add_item(k, 900)
	var far := Vector3(0, -99, 0)
	# neu: 4x4, Garten begehbar
	var c: Vector3i = main.find_spot("hut", Vector2(-18, 8))
	main.place_structure("hut", c, 0)
	var h = main.structures[c]
	ok("16 Felder", h.cells.filter(func(q): return q.y == c.y).size() == 16, h.cells.size())
	ok("Garten da", h.has_node("YardPlants") and h.get_node("YardPlants").get_child_count() == 3)
	ok("daneben frei, darin nicht", not main.can_place("palisade", c + Vector3i(3, 0, 3), far) )
	await get_tree().physics_frame
	await get_tree().physics_frame
	var sp: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var ray := func(x: float, z: float) -> bool:
		var a: Vector3 = h.global_transform * Vector3(x, 1.0, 3.0)
		var q := PhysicsRayQueryParameters3D.create(a, h.global_transform * Vector3(x, 1.0, z), 1)
		var r := sp.intersect_ray(q)
		return not r.is_empty() and r.collider == h
	ok("Beet begehbar", not ray.call(1.2, -1.9))
	ok("Haus fest", ray.call(-0.8, -0.7))
	for to in ["house", "big_house"]:
		var e: String = main.upgrade_house(h)
		h = main.structures.get(c)
		ok("Ausbau " + to, e == "" and h != null and h.id == to and h.cells.size() == 48 and not h.has_meta("small"), e)
	# klein: alter Stand; eng zugebaut bleibt es klein, sonst wächst das Grundstück
	var d: Vector3i = main.find_spot("hut", Vector2(18, 14))
	main.place_structure("hut", d, 5)
	var s = main.structures[d]
	ok("klein 4 Felder", s.cells.size() == 12 and s.has_meta("small") and not s.has_node("YardPlants"), s.cells.size())
	ok("Drehung", posmod(roundi(s.rotation.y / (PI / 2)), 4) == 1)
	var walls := []
	for w in [Vector2i(-1, 0), Vector2i(2, 0), Vector2i(0, -1), Vector2i(0, 2)]:
		var q := Vector3i(d.x + w.x, main.h_at(d.x + w.x, d.z + w.y), d.z + w.y)
		main.place_structure("wood_block", q, 0)
		walls.append(q)
	ok("eng: Haus passt", main.upgrade_blocker(s) == "", main.upgrade_blocker(s))
	var e1: String = main.upgrade_house(s)
	s = main.structures.get(d)
	ok("eng: bleibt klein", e1 == "" and s.id == "house" and s.has_meta("small") and s.cells.size() == 12, e1)
	ok("eng: großes nicht", main.upgrade_blocker(s) != "", main.upgrade_blocker(s))
	var data: Dictionary = main.save_data() if main.has_method("save_data") else {}
	if not data.is_empty():
		var hs: Array = data.structures.filter(func(x): return x.id in Game.HOUSE_BEDS)
		ok("gespeichert", hs.any(func(x): return x.id == "house" and x.rot == 5) and hs.any(func(x): return x.id == "big_house" and x.rot == 0) and data.yards, hs.map(func(x): return [x.id, x.rot]))
	for q in walls:
		var b = main.structures[q]
		main._on_structure_destroyed(b)
		b.queue_free()
	await get_tree().process_frame
	var e2: String = main.upgrade_house(s)
	var bigs := get_tree().get_nodes_in_group("huts").filter(func(x): return x.id == "big_house" and not x.is_queued_for_deletion())
	ok("frei: großes Grundstück", e2 == "" and bigs.size() == 2 and bigs.all(func(x): return x.cells.size() == 48), e2)
	ok("nichts übrig", main.structures.values().all(func(x): return is_instance_valid(x) and not x.is_queued_for_deletion()))
	get_tree().quit()
