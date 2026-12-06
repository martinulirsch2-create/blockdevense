extends Node
## Optik prüfen: Seeshader, fallende Blätter, Laufstaub, Glühwürmchen, neue Ruinen-/Burgblöcke.
func _shot(dir: String, name: String) -> void:
	await get_tree().create_timer(0.9).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.hour = 10.0
	main.player.set_physics_process(false)
	var cam := Camera3D.new()
	cam.far = 900
	main.add_child(cam)
	cam.current = true
	var fx := main.get_node_or_null("AmbientFx")
	print("TEST ambient=", fx != null, " water_shader=", main.water_mat is ShaderMaterial)
	# See von schräg oben
	var lk: Dictionary = main.lakes[0]
	var lc := Vector3(lk.center.x, main.h_at(lk.center.x, lk.center.y), lk.center.y)
	cam.global_position = lc + Vector3(lk.r + 6, 7, lk.r + 6)
	cam.look_at(lc)
	await _shot(dir, "pretty_lake")
	# Wald: Blätter fallen (Kamera dicht an einem Baum)
	var tree: Node3D = null
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if Vector2(t.global_position.x, t.global_position.z).length() > 30:
			tree = t
			break
	cam.global_position = tree.global_position + Vector3(11, 2.2, 11)
	cam.look_at(tree.global_position + Vector3.UP * 2.5)
	await get_tree().create_timer(4.0).timeout
	print("TEST leaves=", fx.leaves.size())
	await _shot(dir, "pretty_leaves")
	# Ruinen mit neuen Blöcken
	for i in main.ruins.size():
		var r: Dictionary = main.ruins[i]
		var rc := Vector3(r.center.x, main.h_at(r.center.x, r.center.y), r.center.y)
		cam.global_position = rc + Vector3(9, 5, 9)
		cam.look_at(rc + Vector3.UP)
		await _shot(dir, "pretty_ruin_%d" % i)
	# Feindlager mit Geschützpodest
	var cp: Dictionary = main.camps[0]
	var cpc := Vector3(cp.center.x, cp.h, cp.center.y)
	cam.global_position = cpc + Vector3(16, 9, 14)
	cam.look_at(cpc)
	await _shot(dir, "pretty_camp")
	# Burgmauer nah
	var c: Dictionary = main.caves[0]
	var cc := Vector3(c.center.x, c.h, c.center.y)
	var rr: float = main.castle_style(c).r
	cam.global_position = cc + Vector3(rr + 7, 3, 2)
	cam.look_at(cc + Vector3(rr, 2, 0))
	await _shot(dir, "pretty_castle_wall")
	# Laufstaub: Spieler läuft übers Gras
	main.player.set_physics_process(true)
	cam.current = false
	var pc: Camera3D = main.player.get_node_or_null("Camera3D")
	var puffs0 := 0
	Input.action_press("move_forward") if InputMap.has_action("move_forward") else null
	var walk := 0
	cam.current = true
	while walk < 90:   # Kamera läuft seitlich mit und schaut auf die Füße
		walk += 1
		var pp: Vector3 = main.player.global_position
		cam.global_position = pp + main.player.global_transform.basis.x * 2.2 + Vector3.UP * 1.1
		cam.look_at(pp + Vector3.UP * 0.2)
		await get_tree().process_frame
	print("TEST walked=", snappedf(Vector2(main.player.velocity.x, main.player.velocity.z).length(), 0.1))
	await _shot(dir, "pretty_dust")
	if InputMap.has_action("move_forward"):
		Input.action_release("move_forward")
	# Nacht: Glühwürmchen
	main.hour = 22.5
	cam.current = true
	cam.global_position = main.player.global_position + Vector3(0, 1.5, 0)
	cam.look_at(cam.global_position + Vector3(1, -0.15, 0.3))
	await get_tree().create_timer(2.5).timeout
	print("TEST fireflies=", fx.fireflies.emitting)
	await _shot(dir, "pretty_night")
	cam.global_position = lc + Vector3(lk.r + 6, 7, lk.r + 6)
	cam.look_at(lc)
	await _shot(dir, "pretty_lake_night")
	# Fackel nah, nachts
	var tc := Vector3i(3, main.h_at(3, 4), 4)
	main.place_structure("torch", tc, 0)
	cam.global_position = Vector3(tc) + Vector3(2.2, 1.6, 2.2)
	cam.look_at(Vector3(tc) + Vector3(0.5, 1.2, 0.5))
	await _shot(dir, "pretty_torch")
	# Farbstimmung: Morgen, Mittag, Abend über die Wiese
	for hh in [7.0, 12.0, 17.3]:
		main.hour = hh
		cam.global_position = Vector3(10, main.CAMP_H + 3, 16)
		cam.look_at(Vector3(40, main.CAMP_H + 1, 40))
		await _shot(dir, "pretty_mood_%d" % int(hh))
	# Gras nah (Halme, Wind)
	main.hour = 11.0
	var gp: Vector2i = main.grass_at.keys()[0]
	cam.global_position = Vector3(gp.x, main.h_at(gp.x, gp.y) + 0.9, gp.y + 2.5)
	cam.look_at(Vector3(gp.x, main.h_at(gp.x, gp.y) + 0.2, gp.y))
	await _shot(dir, "pretty_grass")
	print("TEST DONE")
	get_tree().quit()
