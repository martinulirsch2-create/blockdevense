extends Node
## Tierzaun und Pflasterweg: Gehege mit Schaf und Huhn, bleiben sie drin? Weg macht schneller. SHOT_DIR.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	var ox := 4
	var oz := 9
	var flat: int = main.h_at(ox, oz)
	for i in 6:   # Gehege 6x6 (Rand), innen 4x4
		for c in [Vector2i(ox + i, oz), Vector2i(ox + i, oz + 5), Vector2i(ox, oz + i), Vector2i(ox + 5, oz + i)]:
			if not main.structures.has(Vector3i(c.x, main.h_at(c.x, c.y), c.y)):
				main.place_structure("fence", Vector3i(c.x, main.h_at(c.x, c.y), c.y))
	for z in range(oz - 5, oz):   # Weg zum Gehege
		main.place_structure("path", Vector3i(ox + 2, main.h_at(ox + 2, z), z))
	var pen := []
	for k in ["sheep", "chicken", "sheep"]:
		var an := CharacterBody3D.new()
		an.set_script(main.AnimalScript)
		an.setup(k)
		an.position = Vector3(ox + 2.5 + pen.size() * 0.6, flat + 0.3, oz + 2.5)
		main.add_child(an)
		pen.append(an)
	var pl = main.player
	pl.global_position = Vector3(ox + 2.5, flat + 0.5, oz - 9)
	pl.rotation.y = PI
	print("TEST on_path=", main.on_path(Vector3(ox + 2.5, flat, oz - 3)), " off=", main.on_path(Vector3(ox + 4.5, flat, oz - 3)))
	await get_tree().create_timer(1.0).timeout
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	cam.global_position = Vector3(ox + 2.5, flat + 5.5, oz - 5.5)
	cam.look_at(Vector3(ox + 2.5, flat, oz + 2.5))
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/pen.png")
	# Tiere aufscheuchen: Spieler läuft durchs Gehege
	for t in 40:
		for an in pen:
			an.flee_t = 2.0
			an.flee_from = Vector3(ox + 2.5 + sin(t * 0.7) * 1.5, flat, oz + 2.5 + cos(t * 0.7) * 1.5)
		await get_tree().create_timer(0.5).timeout
	var inside := 0
	for an in pen:
		var p: Vector3 = an.global_position
		if p.x > ox + 0.9 and p.x < ox + 5.1 and p.z > oz + 0.9 and p.z < oz + 5.1:
			inside += 1
		else:
			print("TEST draußen ", an.kind, " ", p)
	print("TEST im_gehege ", inside, "/", pen.size())
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/pen2.png")
	print("TEST DONE")
	get_tree().quit()
