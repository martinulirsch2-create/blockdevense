extends Node
## Bildschirmfotos der neuen Modelle (Dez. 8): Lager-Reihe hinten im Lager, Lebensmittellager Stufe 1–3,
## Holztor (auf/zu), Munitionskiste, gesetzte Steinblöcke, Höhleneingang, Schilf/Seerosen, Brunnen-Fundort,
## Leuchtpilze bei Nacht. Nicht headless starten. SHOT_DIR = Zielordner.

var dir := ""
var main: Node3D
var p


func _shot(name: String, wait := 0.5) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")
	print("SHOT ", name)


func _look(from: Vector3, at: Vector3) -> void:
	p.global_position = from
	p.look_at(at)


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	await get_tree().create_timer(0.7).timeout
	main.pause_menu._unlock_all()
	p = main.player
	p.set_physics_process(false)
	# 1) Lager-Reihe
	for id in ["ammo_depot", "food_storage", "storage", "well"]:
		main.place_structure(id, main.plot_cell(id), main.OLD_PLOTS[id].rot)
	await get_tree().create_timer(0.5).timeout
	var fs = main.structures[main.plot_cell("food_storage")]
	fs.inv.add("bread", 20)
	fs.inv.add("potato", 40)
	fs.inv.add("cooked_meat", 10)
	print("TEST food_storage level=", fs.level, " slots=", fs.inv.size(), " cells=", fs.cells.size())
	_look(Vector3(-1.0, main.CAMP_H + 3.5, 1.0), Vector3(-1.0, main.CAMP_H + 0.5, -6.0))
	await _shot("row_l1")
	for k in {"wood": 100, "nail": 20, "stone": 40}:
		Game.add_item(k, {"wood": 100, "nail": 20, "stone": 40}[k])
	print("TEST up2='", main.upgrade_storage(fs), "' level=", fs.level, " slots=", fs.inv.size())
	await _shot("row_l2")
	print("TEST up3='", main.upgrade_storage(fs), "' level=", fs.level, " slots=", fs.inv.size())
	var fc: Vector3 = main.structure_center("food_storage", main.plot_cell("food_storage"))
	_look(fc + Vector3(1.5, 1.8, 3.2), fc + Vector3.UP * 0.8)
	await _shot("food_l3")
	# 2) Tor, Munitionskiste, Steinblöcke
	var base := Vector3i(10, main.h_at(10, 10), 10)
	main.place_structure("gate", base, 0)
	main.place_structure("ammo_box", base + Vector3i(2, main.h_at(12, 10) - base.y, 0), 0)
	for k in 3:
		var c := Vector3i(8 - k, main.h_at(8 - k, 10), 10)
		main.place_structure("stone_block", c, 0)
	main.place_structure("stone_block", Vector3i(7, main.h_at(7, 10) + 1, 10), 0)
	await get_tree().create_timer(0.4).timeout
	_look(Vector3(9.5, base.y + 2.2, 15.5), Vector3(9.5, base.y + 0.8, 10.5))
	await _shot("gate_closed")
	p.global_position = Vector3(10.5, base.y + 0.1, 11.5)
	p.set_physics_process(false)
	await get_tree().create_timer(1.2).timeout
	_look(Vector3(9.5, base.y + 2.2, 15.5), Vector3(9.5, base.y + 0.8, 10.5))
	await _shot("gate_open", 0.1)
	# 3) Höhleneingang
	for mn in main.find_children("MinePortal", "", true, false):
		var fw: Vector3 = mn.global_transform.basis.z.normalized()
		print("TEST portal at ", mn.global_position)
		_look(mn.global_position + fw * 9.0 + Vector3(2.0, 4.0, 0), mn.global_position + Vector3.UP * 1.5)
		await _shot("cave_entrance", 1.0)
		break
	# 4) Ufer mit Schilf und Seerosen
	if main.lakes.size() > 1:
		var l: Dictionary = main.lakes[1]
		var lc := Vector3(l.center.x, l.h, l.center.y)
		_look(lc + Vector3(l.r + 3.0, 3.0, 0), lc)
		await _shot("lake", 1.0)
	# 5) Brunnen-Fundort
	for lm in main.landmarks:
		if lm.kind == "well":
			var wc := Vector3(lm.center.x + 0.5, lm.h, lm.center.y + 0.5)
			_look(wc + Vector3(5, 3.5, 5), wc + Vector3.UP)
			await _shot("old_well", 1.0)
			break
	# 6) Leuchtpilze bei Nacht
	for mmi in main.get_children():
		if mmi is MultiMeshInstance3D and mmi.visibility_range_end == 60.0 and mmi.multimesh.instance_count > 0:
			var at: Vector3 = mmi.multimesh.get_instance_transform(0).origin
			main.hour = 23.0
			_look(at + Vector3(0.5, 1.4, 0.5), at)
			await _shot("shrooms_night", 1.5)
			main.hour = 12.0
			_look(at + Vector3(0.5, 1.4, 0.5), at)
			await _shot("shrooms_day", 1.5)
			break
	print("TEST DONE")
	get_tree().quit()
