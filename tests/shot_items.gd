extends Node
## Bildschirmfotos: neue Werkzeug-Modelle (Axt, Spitzhacke, Schwert, Bogen) in der Hand
## des Spielers und bei Arbeitern. Nicht headless. SHOT_DIR = Zielordner.

var dir := ""


func _shot(name: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = main.player
	Game.give_axe()
	for id in ["iron_axe", "pickaxe", "iron_pickaxe", "sword", "iron_sword", "bow"]:
		Game.add_item(id, 1)
	var ids := ["axe", "iron_axe", "pickaxe", "iron_pickaxe", "sword", "iron_sword", "bow"]
	for i in ids.size():
		Game.set_hotbar_slot(i, ids[i])
	for i in ids.size():
		Game.select_slot(i)
		await _shot("hand_" + ids[i], 0.3)
		print("TEST hand ", ids[i], " visible=", p.bow.visible if ids[i] == "bow" else p.tools[ids[i]].visible)
	# Arbeiter: Holzfäller, Steinhauer, mit Schwert
	var y: float = main.CAMP_H
	var w1 = main.spawn_worker("Axt", {"wood": 5})
	var w2 = main.spawn_worker("Hacke", {"stone": 5})
	for w in [w1, w2]:
		w.set_physics_process(false)
	w1.set_job("wood", true)
	w2.set_job("stone", true)
	Game.add_item("iron_sword", 1)
	w2.equip("iron_sword")
	w1.global_position = Vector3(-1.2, y, 5.0)
	w2.global_position = Vector3(1.2, y, 5.0)
	w1.rotation.y = 0.5
	w2.rotation.y = -0.5
	Game.select_slot(8)
	p.global_position = Vector3(0, y + 0.2, 6.9)
	p.cam.look_at(Vector3(0, y + 0.9, 5.0))
	await _shot("workers_tools", 0.6)
	print("TEST DONE")
	get_tree().quit()
