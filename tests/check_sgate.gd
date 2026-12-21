extends Node
## Steintor: in eine Steinmauer setzen (beide Richtungen), Spieler geht durch, Gegner prallt ab, Flügel gehen auf; Bilder.
var main


func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _s(1.0)
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 10.0
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var p = main.player
	var z := 14
	var y: int = main.h_at(0, z)
	var ok: bool = main.can_place("stone_gate", Vector3i(0, y, z), Vector3(0, 0, 0), false, 0)
	main.place_structure("stone_gate", Vector3i(0, main.h_at(0, z), z), 0)
	for x in [-5, -4, -3, -2, 2, 3, 4, 5]:
		main.place_structure("stone_wall", Vector3i(x, main.h_at(x, z), z), 0)
	var g = main.structures.get(Vector3i(0, main.h_at(0, z), z))
	print("TEST platz ok=", ok, " zellen=", g.cells.size(), " links=", main.structures.get(Vector3i(-1, main.h_at(0, z), z)) == g)
	# zweites Tor quer (entlang z)
	var c2 := Vector3i(-9, main.h_at(-9, 20), 20)
	print("TEST quer ok=", main.can_place("stone_gate", c2, Vector3.ZERO, false, 1), " gleich gesperrt x=", main.can_place("stone_gate", c2 + Vector3i(0, 0, 1), Vector3.ZERO, false, 0))
	main.place_structure("stone_gate", c2, 1)
	print("TEST quer zellen z: ", main.structures.get(c2 + Vector3i(0, 0, 1)) != null, " x frei: ", main.structures.get(c2 + Vector3i(1, 0, 0)) == null)
	await _s(0.5)
	await _shot("closed", Vector3(0, y + 1.5, z), Vector3(4, y + 3.5, z + 8))
	# Spieler läuft durch
	p.global_position = Vector3(0.5, main.ground_y(0.5, z - 3.5) + 0.3, z - 3.5)
	p.rotation.y = PI   # Blick nach +z
	Input.action_press("move_forward")
	await _s(0.9)
	print("TEST tor offen=", snappedf(g.door_open, 0.01))
	await _shot("open", Vector3(0, y + 1.3, z), Vector3(3, y + 2.5, z + 6))
	await _s(1.6)
	Input.action_release("move_forward")
	print("TEST spieler z ", z - 3.5, " -> ", snappedf(p.global_position.z, 0.1), " durch=", p.global_position.z > z + 1)
	# Gegner prallt ab
	p.global_position = Vector3(0.5, main.ground_y(0.5, z - 6) + 0.3, z - 6)
	var e = main._spawn_enemy("orc", Vector3(0.5, main.ground_y(0.5, z + 4) + 0.5, z + 4))
	var h0: float = g.hp
	var cross := 99.0
	for k in 80:
		await _s(0.1)
		if is_instance_valid(e) and absf(e.global_position.z - (z + 0.5)) < 0.6:
			cross = minf(cross, absf(e.global_position.x - 0.5))
	print("TEST orc kreuzt die Mauerlinie bei |x|=", snappedf(cross, 0.1), " (Tor: < 1.5)")
	print("TEST orc z=", snappedf(e.global_position.z, 0.1) if is_instance_valid(e) else -1.0, " tor hp ", roundi(h0), " -> ", roundi(g.hp))
	print("TEST DONE")
	get_tree().quit()


func _s(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _shot(n: String, at: Vector3, from: Vector3) -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(from, at)
	cam.make_current()
	await _s(0.4)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/sg_" + n + ".png")
	cam.queue_free()
	main.player.cam.make_current()
