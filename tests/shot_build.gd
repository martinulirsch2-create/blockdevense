extends Node
## Bauten im Raster: Hütte, Wohnhaus, Langhaus planiert, Palisade am Hang, Raster-Vorschau. SHOT_DIR = Zielordner.

var dir := ""
var main


func _shot(name: String, wait := 0.6) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _place(id: String, x: int, z: int) -> Vector3i:
	var c := Vector3i(x, 0, z)
	c.y = main.anchor_height(id, c)
	if main.can_place(id, c, Vector3(9999, 0, 9999)):
		main.place_structure(id, c, 0)
		return c
	return Vector3i(9999, 0, 0)


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	p.set_physics_process(false)
	p.global_position += Vector3(0, 60, 0)
	var cam: Camera3D = get_viewport().get_camera_3d()
	# Platz für ein kleines Dorf suchen: alle drei Häuser passen nebeneinander
	var base := Vector2i(9999, 0)
	for r in range(28, 90, 2):
		for a in 36:
			var x := roundi(cos(a * TAU / 36.0) * r)
			var z := roundi(sin(a * TAU / 36.0) * r)
			var ok := true
			for spec in [["hut", 0, 0], ["house", 4, 0], ["big_house", 8, 0]]:
				var c := Vector3i(x + spec[1], 0, z + spec[2])
				c.y = main.anchor_height(spec[0], c)
				ok = ok and main.can_place(spec[0], c, Vector3(9999, 0, 9999))
			if ok:
				base = Vector2i(x, z)
				break
		if base.x != 9999:
			break
	print("TEST base ", base)
	var placed := []
	for spec in [["hut", 0, 0], ["house", 4, 0], ["big_house", 8, 0]]:
		var c := _place(spec[0], base.x + spec[1], base.y + spec[2])
		placed.append(c)
		print("TEST ", spec[0], " ", c)
	# Palisade quer zum Hang vor den Häusern: jede auf ihrer eigenen Kachelhöhe
	var pal := 0
	for dx in range(-2, 13):
		var x: int = base.x + dx
		var z: int = base.y + 5
		var c := Vector3i(x, main.h_at(x, z), z)
		if main.can_place("palisade", c, Vector3(9999, 0, 9999)):
			main.place_structure("palisade", c, 0)
			pal += 1
	print("TEST palisades ", pal)
	var mid := Vector3(base.x + 6, main.h_at(base.x + 6, base.y + 1), base.y + 1.5)
	# Übersicht
	cam.global_position = mid + Vector3(-6, 10, 16)
	cam.look_at(mid)
	await _shot("bau_1_dorf", 1.2)
	# Raster-Vorschau für ein weiteres Haus daneben
	var gc := Vector3i(base.x + 12, 0, base.y)
	gc.y = main.anchor_height("house", gc)
	var gok: bool = main.can_place("house", gc, Vector3(9999, 0, 9999))
	var ghost: Node3D = main.make_visual("house", true)
	main.add_child(ghost)
	ghost.position = main.structure_center("house", gc)
	main.tint_ghost(ghost, gok)
	var gt := Vector3(gc.x + 1, gc.y, gc.z + 1)
	cam.global_position = gt + Vector3(-5, 7, 9)
	cam.look_at(gt)
	for i in 30:
		main.set_build_grid("house", gc, gok)
		await get_tree().process_frame
	await _shot("bau_2_vorschau", 0.05)
	ghost.queue_free()
	# Nahaufnahme Langhaus mit Sockel und Böschung
	var bh: Vector3i = placed[2]
	var bt := Vector3(bh.x + 1.5, bh.y, bh.z + 1.5)
	cam.global_position = bt + Vector3(5, 4, 6)
	cam.look_at(bt + Vector3(0, 1, 0))
	await _shot("bau_3_langhaus", 0.5)
	# Palisade am Hang von der Seite
	var pt := Vector3(base.x + 5, main.h_at(base.x + 5, base.y + 5), base.y + 5.5)
	cam.global_position = pt + Vector3(2, 3, 8)
	cam.look_at(pt + Vector3(0, 1, 0))
	await _shot("bau_4_palisade", 0.5)
	get_tree().quit()
