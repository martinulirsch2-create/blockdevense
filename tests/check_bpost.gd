extends Node
## Balken von einer Mauer ins Leere: am Ende entsteht eine Mauersäule bis unter das Balkenende; Bilder.
var main


func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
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
	p.set_physics_process(false)
	Game.add_item("beam", 60)
	Game.add_item("stone", 200)
	var res := []
	for t in 2:
		var x0 := -14 + t * 8
		var z0 := 16
		var g0: int = main.h_at(x0, z0)
		main.place_structure("stone_wall", Vector3i(x0, g0, z0), 0)
		main.place_structure("stone_wall", Vector3i(x0, g0 + 2, z0), 0)
		var a := Vector3i(x0, g0 + 3, z0)   # oberste Zelle der oberen Mauer
		var b := Vector3i(x0, g0 + 3, z0 + 4 + t)
		var post: Dictionary = main.beam_post(a, b, p.global_position)
		var gb: int = main.h_at(b.x, b.z)
		p.ghost_id = "beam"
		p.line_active = true
		p.line_start = a
		p.beam_end = b
		var stone0: int = Game.count("stone")
		p._place_beam()
		await _s(0.3)
		var beams := 0
		for c in main.structures:
			var s = main.structures[c]
			if is_instance_valid(s) and s.id == "beam":
				beams += 1
		var wall = main.structures.get(Vector3i(b.x, b.y, b.z))
		print("TEST ", t, " boden am ende=", gb, " -> ", main.h_at(b.x, b.z), " saeule=", post.get("cells", []).size(), " dig=", post.get("dig"), " why='", post.get("why"), "' mauer oben=", wall.id if wall else "-", " balkenzellen=", beams, " stein -", stone0 - Game.count("stone"))
		if t == 0:
			await _shot("bpost", Vector3(x0 + 0.5, g0 + 2.5, z0 + 2.5), Vector3(x0 + 7, g0 + 4.5, z0 + 3))
	# ungerade Höhe: Ende eine Stufe höher/tiefer -> Gelände wird abgegraben
	for x in range(-30, 30):
		for z in range(-30, 30):
			if absf(Vector2(x, z).length()) < 12 or main.structures.has(Vector3i(x, main.h_at(x, z), z)):
				continue
			var g0: int = main.h_at(x, z)
			if main.h_at(x, z + 3) == g0 + 1 and main.h_at(x, z + 1) == g0 and main.h_at(x, z + 2) == g0 and main.terrain_locked(x, z + 3) == "" and not main.structures.has(Vector3i(x, g0 + 1, z + 3)):
				main.place_structure("stone_wall", Vector3i(x, g0, z), 0)
				var a := Vector3i(x, g0 + 1, z)
				var b := Vector3i(x, g0 + 1, z + 3)
				var post: Dictionary = main.beam_post(a, b, p.global_position)
				Game.notified.connect(func(t): print("TEST notify: ", t))
				p.ghost_id = "beam"
				p.line_active = true
				p.line_start = a
				p.beam_end = b
				p._place_beam()
				await _s(0.3)
				var wall = main.structures.get(b)
				print("TEST ungerade: boden ", g0 + 1, " -> ", main.h_at(b.x, b.z), " dig=", post.get("dig"), " why='", post.get("why"), "' mauer oben=", wall.id if wall else "-", " balken=", main.structures.get(Vector3i(x, g0 + 1, z + 1)) != null)
				print("TEST DONE")
				get_tree().quit()
				return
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
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
	cam.queue_free()
