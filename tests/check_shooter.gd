extends Node
## Schütze: holt nur aus dem Munitionslager, nur bei leerer Kiste, legt Taschenpfeile in die Kiste.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 22.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	main.pause_menu._unlock_all()
	Game.add_item("arrow", 50)
	var gc := Vector3i(9, main.h_at(9, 2), 2)
	main.place_structure("ballista", gc, 0)
	var gun = main.structures[gc]
	var bc := Vector3i(10, main.h_at(10, 2), 2)
	main.place_structure("ammo_box", bc, 0)
	var box = main.structures[bc]
	var w = main.spawn_worker("Kurt", {"accuracy": 8, "speed": 8, "wood": 2, "stone": 2, "farm": 2})
	w.set_job("ballista", true)
	var pa: int = Game.count("arrow")
	for i in 40:
		await get_tree().create_timer(0.5).timeout
	print("TEST ohne lager: box ", box.inv.count("arrow"), " spieler unveraendert ", Game.count("arrow") == pa, " ", w.activity())
	w.bag.add("arrow", 3)
	for i in 30:
		await get_tree().create_timer(0.5).timeout
		if box.inv.count("arrow") > 0:
			break
	print("TEST tasche: box ", box.inv.count("arrow"), " tasche ", w.bag.count("arrow"))
	main.place_structure("ammo_depot", main.plot_cell("ammo_depot"), 0)
	var depot = main.structures[main.plot_cell("ammo_depot")]
	depot.inv.add("arrow", 100)
	for i in 30:
		await get_tree().create_timer(0.5).timeout
	print("TEST nicht leer: depot ", depot.inv.count("arrow"), " box ", box.inv.count("arrow"))
	box.inv.take("arrow", 99)
	for i in 90:
		await get_tree().create_timer(0.5).timeout
		if box.inv.count("arrow") > 0:
			break
	print("TEST leer -> geholt: box ", box.inv.count("arrow"), " depot ", depot.inv.count("arrow"), " spieler unveraendert ", Game.count("arrow") == pa)
	print("TEST DONE")
	get_tree().quit()
