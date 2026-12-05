extends Node
## Händler, Hacke, Äcker, Setzlinge und Arbeiter testen + Fotos (nicht headless). SHOT_DIR = Zielordner.

func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.game_over = true   # keine Wellen, kein Neustart während des Tests
	var p = main.player
	main.pause_menu._unlock_all()
	Game.add_item("hoe", 1)
	for sid in ["seed_wheat", "seed_potato", "seed_carrot"]:
		Game.add_item(sid, 4)
	Game.add_item("sapling", 3)
	# Foto vom Händlerstand
	var m: Node3D = main.get_node("Haendler")
	var front: Vector3 = m.global_position + m.global_transform.basis.z * 5.0
	p.global_position = Vector3(front.x, m.global_position.y + 0.2, front.z)
	p.look_at(Vector3(m.global_position.x, p.global_position.y, m.global_position.z))
	p.cam.rotation.x = -0.05
	await get_tree().create_timer(1.2).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/merchant.png")
	# Spieler: Acker mit der Hacke, dann säen; ohne Acker darf Säen nicht gehen
	var spot := Vector3.ZERO
	for i in 400:
		var c := Vector2i(randi_range(-20, 20), randi_range(-20, 20))
		if main.can_till(c.x, c.y):
			spot = Vector3(c.x + 0.5, main.h_at(c.x, c.y), c.y + 0.5)
			break
	print("TEST till=", main.till(spot), " plant=", main.plant_crop("wheat", spot), " plant_twice=", main.plant_crop("wheat", spot))
	# Setzling wächst zum Baum
	var trees0 := get_tree().get_nodes_in_group("harvest_wood").size()
	var sp := Vector3.ZERO
	for i in 400:
		var c := Vector2i(randi_range(-25, 25), randi_range(-25, 25))
		if main._ground_free(c.x, c.y, 2.2) and not main.farmland.has(c):
			sp = Vector3(c.x + 0.5, main.h_at(c.x, c.y), c.y + 0.5)
			break
	print("TEST sapling_planted=", main.plant_sapling(sp))
	await get_tree().process_frame
	var sap = get_tree().get_nodes_in_group("saplings")[0]
	sap.age = sap.GROW - 0.05
	await get_tree().create_timer(0.3).timeout
	print("TEST sapling_grew trees=", get_tree().get_nodes_in_group("harvest_wood").size() - trees0, " saplings_left=", get_tree().get_nodes_in_group("saplings").size())
	# Arbeiter: Bauer und Holzfäller
	var farmer = main.spawn_worker("Gunda", {"accuracy": 3, "speed": 9, "wood": 3, "stone": 3, "farm": 10})
	var lumber = main.spawn_worker("Otto", {"accuracy": 3, "speed": 9, "wood": 10, "stone": 3, "farm": 3})
	await get_tree().process_frame
	farmer.job = "farm"
	lumber.job = "wood"
	lumber.area = {"circle": Vector2.ZERO, "r": 60.0}
	farmer.target = null
	lumber.target = null
	var saplings0 := Game.count("sapling")
	var wood0 := Game.count("wood")
	Engine.time_scale = 4.0
	for i in 5:
		await get_tree().create_timer(4.0, true, false, true).timeout
		print("TEST t=", i * 16, " plots=", main.farmland.size(), " planted=", main.planted.size(), " seeds=", Game.count("seed_wheat") + Game.count("seed_potato") + Game.count("seed_carrot"), " target=", farmer.target.get_groups() if is_instance_valid(farmer.target) else "-", " pos=", farmer.global_position.round())
	Engine.time_scale = 1.0
	print("TEST farmer plots=", main.farmland.size(), " planted=", main.planted.size(), " marks=", main.till_marks.size(), " seeds_left=", Game.count("seed_wheat") + Game.count("seed_potato") + Game.count("seed_carrot"))
	print("TEST lumber wood=", Game.count("wood") - wood0, " saplings_in_store=", Game.count("sapling") - saplings0, " saplings_growing=", get_tree().get_nodes_in_group("saplings").size())
	# Foto vom Feld
	var cells: Array = main.farmland.keys()
	if cells.size() > 0:
		var c: Vector2i = cells[cells.size() - 1]
		var cp := Vector3(c.x + 0.5, main.h_at(c.x, c.y), c.y + 0.5)
		var away := Vector3(cp.x, 0, cp.z).normalized()
		var eye := cp + away * 5.0
		eye.y = maxf(main.h_at(floori(eye.x), floori(eye.z)), cp.y) + 2.5
		p.global_position = eye
		p.look_at(Vector3(cp.x, p.global_position.y, cp.z))
		p.cam.rotation.x = -0.35
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/field.png")
	print("SHOT done")
	get_tree().quit()
