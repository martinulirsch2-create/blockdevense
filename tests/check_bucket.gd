extends Node
## Eimer: am Wasser schöpfen, ins Fass gießen, Pech in den Pecheimer.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	var p = main.player
	Game.add_item("bucket", 1)
	# Wasserfass
	main.place_structure("water_barrel", Vector3i(6, main.h_at(6, 10), 10), 0)
	var b = main.structures.get(Vector3i(6, main.h_at(6, 10), 10))
	b.set_barrel(0)
	Game.add_item("water_bucket", 1)
	b.interact(p)
	while p.busy != "":
		await get_tree().process_frame
	print("TEST barrel=", b.get_meta("water"), " water_buckets=", Game.count("water_bucket"), " buckets=", Game.count("bucket"))
	# Pecheimer an der Pechnase
	Game.inventory["pitch_bucket_full"] = 1
	var pb := Node.new()
	print("TEST has_use_bucket=", p.has_method("_use_bucket"))
	# am Wasser schöpfen: Spieler an einen See stellen
	var lake = main.lakes[0]
	p.global_position = Vector3(lake.center.x, main.water_level(lake.center.x, lake.center.y) - 0.6, lake.center.y)
	await get_tree().physics_frame
	p.attack_cd = 0.0
	var before := Game.count("water_bucket")
	var filled: bool = p._use_bucket("bucket")
	while p.busy != "":
		await get_tree().process_frame
	print("TEST fill_at_lake=", filled, " water_buckets ", before, "->", Game.count("water_bucket"))
	# Gießen
	main.till(Vector3i(3, main.h_at(3, 12), 12)) if main.has_method("till") else null
	await get_tree().process_frame
	var crops := get_tree().get_nodes_in_group("crops").filter(func(c): return c.planted or not c.ripe)
	var c = null
	for k in get_tree().get_nodes_in_group("crops"):
		c = k
		break
	c.ripe = false
	c.grow_left = 100.0
	var n: int = main.water_crops(c.global_position)
	var g0: float = c.grow_left
	await get_tree().create_timer(1.0).timeout
	print("TEST watered=", n, " wet=", c.wet > 0.0, " grown_in_1s=", snappedf(g0 - c.grow_left, 0.01), " prompt=", c.get_prompt())
	print("TEST DONE")
	get_tree().quit()
