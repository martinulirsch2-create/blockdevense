extends "res://tests/shot_steam.gd"
## Bilder: die drei Wohnhäuser auf ihren 4x4-Grundstücken (Sommer, Nacht, Winter) und ein altes auf 2x2.
func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	var p = main.player
	p.set_physics_process(false)
	p.hud.visible = false
	p.visible = false
	p.cam.visible = false
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
	cam = Camera3D.new()
	cam.far = p.cam.far
	cam.fov = 60
	main.add_child(cam)
	cam.current = true
	main.hour = 12.0
	main.day_count = 3
	var at := {}
	var x := -26
	for id in ["hut", "house", "big_house"]:
		var c := Vector3i(x, 0, -9)
		c.y = main.anchor_height(id, c)
		for g in ["harvest_wood", "harvest_stone"]:
			for t in get_tree().get_nodes_in_group(g):
				if Vector2(t.global_position.x - x - 2, t.global_position.z + 5).length() < 10.0:
					t.queue_free()
		main.place_structure(id, c, 0)
		at[id] = main.structures[c]
		x += 5
	var sc := Vector3i(x, 0, -8)
	for id in ["house", "big_house"]:
		sc.y = main.h_at(sc.x, sc.z)
		main.place_structure(id, sc, 4)
		at[id + "_klein"] = main.structures[sc]
		sc.x += 3
	await get_tree().create_timer(1.6).timeout
	var m: Vector3 = at.house.global_position
	await snap("hof_alle", m + Vector3(-1.5, 4.5, 12.5), m + Vector3(1.5, 1.8, 0), 1.0)
	for id in ["hut", "house", "big_house"]:
		var q: Vector3 = at[id].global_position
		await snap("hof_" + id, q + Vector3(2.6, 2.6, 5.6), q + Vector3(0.1, 1.2 if id != "big_house" else 2.4, 0), .3)
	await snap("hof_klein", at.house_klein.global_position + Vector3(1.5, 2.2, 9.0), at.house_klein.global_position + Vector3(1.4, 1.9, 0), .3)
	await snap("hof_hinten", m + Vector3(-3, 5.5, -11.5), m + Vector3(0, 1.8, 0), .3)
	main.hour = 21.5
	for h in get_tree().get_nodes_in_group("huts"):
		h.set_process(false)
	await get_tree().create_timer(.6).timeout
	for h in get_tree().get_nodes_in_group("huts"):
		h.get_node("WinLight").visible = true
		h.get_node("Smoke").emitting = true
	await snap("hof_nacht", m + Vector3(-1.5, 4.0, 11.5), m + Vector3(1.5, 1.8, 0), 1.5)
	main.day_count = 14
	main.hour = 12.0
	main._cap_t = 0.0
	await get_tree().create_timer(2.6).timeout
	main.hour = 12.0
	await snap("hof_winter", m + Vector3(-1.5, 4.5, 12.5), m + Vector3(1.5, 1.8, 0), .5)
	get_tree().quit()
