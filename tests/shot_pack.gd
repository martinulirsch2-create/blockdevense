extends "res://tests/shot_steam.gd"
## Bilder: Marktplatz je Dorfstufe, beschädigtes Haus, Mühle/Räucherei/Bienen, Zugbrücke, Eiche. TEIL=markt,haus,werk,bruecke
func put(id: String, x: int, z: int, rot := 0) -> Node3D:
	for g2 in ["harvest_wood", "harvest_stone"]:
		for t in get_tree().get_nodes_in_group(g2):
			if Vector2(t.global_position.x - x - 2, t.global_position.z - z - 2).length() < 11.0:
				t.queue_free()
	var c := Vector3i(x, 0, z)
	c.y = main.anchor_height(id, c)
	main.place_structure(id, c, rot)
	return main.structures.get(c)


func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	var p = main.player
	p.set_physics_process(false)
	p.hud.visible = false
	p.visible = false
	p.cam.visible = false
	cam = Camera3D.new()
	cam.far = p.cam.far
	cam.fov = 60
	main.add_child(cam)
	cam.current = true
	main.hour = 12.0
	if want("markt"):
		put("market_post", 0, -24)
		for x in [-10, -5, 5, 10]:
			for g2 in ["harvest_wood", "harvest_stone"]:
				for t in get_tree().get_nodes_in_group(g2):
					if Vector2(t.global_position.x - x, t.global_position.z + 22).length() < 13.0:
						t.queue_free()
		main._market_tick(true)
		var m: Vector3 = main.market_center()
		for lv in [1, 2, 3, 4]:
			main.set_camp_level(lv)
			main._market_tick(true)
			await snap("pack_markt%d" % lv, m + Vector3(5, 6.0, 15), m + Vector3(0, 0.6, 0), 1.6)
		await snap("pack_markt_nah", m + Vector3(6, 1.8, 12), m + Vector3(-2, 1.4, -2), .4)
		main.hour = 21.5
		await snap("pack_markt_nacht", m + Vector3(5, 4.0, 14), m + Vector3(0, 1.0, 0), 1.6)
		main.hour = 12.0
	if want("haus"):
		var x := -34
		for id in ["hut", "house", "big_house"]:
			var n = put(id, x, -12)
			n.hp = n.max_hp * 0.12
			n._shade()
			x += 6
			await snap("pack_schaden_" + id, n.global_position + Vector3(-5.5, 5.8 if id != "big_house" else 8.0, 7.5), n.global_position + Vector3(0, 2.2 if id != "big_house" else 3.6, 0), 1.2)
	if want("werk"):
		var a = put("windmill", -40, 10)
		var b = put("smokehouse", -32, 12)
		var d = put("beehives", -27, 13)
		for n in [a, b, d]:
			n.set_meta("work", {"on": true})
		await snap("pack_muehle", a.global_position + Vector3(6, 4, 14), a.global_position + Vector3(0, 4, 0), 3.0)
		await snap("pack_raeucher", b.global_position + Vector3(3.5, 2.2, 5.5), b.global_position + Vector3(0, 1.7, 0), 3.0)
		await snap("pack_bienen", d.global_position + Vector3(2.5, 1.9, 4.5), d.global_position + Vector3(0, 0.8, 0), .8)
	if want("bruecke"):
		var z := 26
		var br = put("drawbridge", 0, z)
		for x in range(-9, 10):
			if absi(x) > 1:
				put("stone_wall", x, z)
			for zz in [z + 1, z + 2, z + 3]:
				main._dig_apply(x, zz, main.h_at(0, z) - 2)
		await snap("pack_bruecke_unten", br.global_position + Vector3(6, 3.5, 10), br.global_position + Vector3(0, 0.8, 1), 1.5)
		br.set_meta("up", true)
		await snap("pack_bruecke_mitte", br.global_position + Vector3(6, 3.5, 10), br.global_position + Vector3(0, 0.8, 1), 1.1)
		await snap("pack_bruecke_oben", br.global_position + Vector3(6, 3.5, 10), br.global_position + Vector3(0, 0.8, 1), 2.0)
		await snap("pack_bruecke_innen", br.global_position + Vector3(3, 2.5, -7), br.global_position + Vector3(0, 1.4, 0), .4)
	print("TEST DONE")
	get_tree().quit()
