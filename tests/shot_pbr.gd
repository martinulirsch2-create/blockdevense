extends Node
## PBR + Parallax der Blöcke: Nahaufnahmen (Burgmauer, Erzfels, Wiese) mit und ohne Effekt.
func _shot(name: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + name + ".png")


func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 9.5
	main.player.set_physics_process(false)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	var c: Dictionary = main.caves[0]
	var R: int = main.castle_style(c).r
	var wall := Vector3(c.center.x + 0.5, c.h + 2.0, c.center.y + 0.5)
	# Mauer: von der Burgmitte aus Richtung Lager nach außen gehen bis vor die Mauer
	var out := Vector3(-c.center.x, 0, -c.center.y).normalized()
	var shots := []
	shots.append(["wall", wall + out * (R + 2.2) + Vector3(1.2, 0.2, 0), wall + out * R])
	var ore: Node3D = null
	for n in get_tree().get_nodes_in_group("harvest_iron") + get_tree().get_nodes_in_group("harvest_copper_ore"):
		if (ore == null or n.global_position.length() < ore.global_position.length()):
			ore = n
	if ore:
		shots.append(["ore", ore.global_position + Vector3(1.4, 1.3, 1.1), ore.global_position + Vector3(0, 0.5, 0)])
	var g: Vector3 = main.player.global_position
	shots.append(["grass", g + Vector3(0, 1.0, 0), g + Vector3(0, 0, -4)])
	for s in shots:
		cam.global_position = s[1]
		cam.look_at(s[2])
		for on in [true, false]:
			# an: Standardwerte des Shaders, aus: flach
			main.block_mat.set_shader_parameter("depth", null if on else 0.0)
			main.block_mat.set_shader_parameter("bump", null if on else 0.0)
			await _shot("pbr_%s_%s" % [s[0], "on" if on else "off"], 0.3)
	print("TEST shots ", shots.size(), " ore=", ore != null)
	print("TEST DONE")
	get_tree().quit()
