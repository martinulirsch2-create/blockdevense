extends Node
## Brücke über einen Bach: schnappt quer, man kann darüber laufen. Bild: SHOT_DIR/bridge.png; Kakteen: cactus.png
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	var best := Vector2i.ZERO
	var bd := 1e9
	for c in main.stream_cells:
		var d := Vector2(c).length()
		if d > 25 and d < bd and not main.bridge_span(Vector3i(c.x, main.h_at(c.x, c.y), c.y)).is_empty():
			bd = d
			best = c
	var cell := Vector3i(best.x, main.h_at(best.x, best.y), best.y)
	var span: Dictionary = main.bridge_span(cell)
	print("TEST span=", span, " can=", main.can_place("bridge", cell, Vector3(999, 0, 999)))
	main.place_structure("bridge", cell, 0)
	var worst := 0.0   # Luft unter den Enden, über alle Bachzellen in der Nähe
	var flat := 0.0
	var tested := 0
	for c in main.stream_cells:
		if tested >= 400:
			break
		var sp: Dictionary = main.bridge_span(Vector3i(c.x, main.h_at(c.x, c.y), c.y))
		if sp.is_empty():
			continue
		tested += 1
		var ax := Basis(Vector3.UP, sp.rot) * Basis(Vector3.BACK, sp.tilt) * Vector3.RIGHT
		for e in [-1.0, 1.0]:
			var w: Vector3 = sp.pos + ax * e * (sp.len * 0.5 - 0.5)
			worst = maxf(worst, w.y - main.ground_y(w.x, w.z))
			flat = maxf(flat, sp.pos.y - main.ground_y(w.x, w.z))
	print("TEST enden_luft=%.2f frueher=%.2f spannen=%d %s" % [worst, flat, tested, "OK" if worst < 0.1 else "FEHLER"])
	await get_tree().physics_frame
	var p = main.player
	p.global_position = span.pos + Vector3(0, 3.0, 0)
	p.velocity = Vector3.ZERO
	await get_tree().create_timer(1.5).timeout
	print("TEST player_y=", snappedf(p.global_position.y, 0.01), " deck_base=", snappedf(span.pos.y, 0.01), " water=", main.water_level(span.pos.x, span.pos.z))
	main.hour = 12.0
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	p.global_position = span.pos + Vector3(0, 0.5, 30)
	cam.global_position = span.pos + Vector3(4, 3.5, 6)
	cam.look_at(span.pos + Vector3(0, 0.8, 0))
	await get_tree().create_timer(2.0).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/bridge.png")
	# Kakteen
	var cz := 215.0
	cam.global_position = Vector3(60, main.top_y(60, cz) + 3.0, cz - 3)
	cam.look_at(Vector3(60, main.top_y(60, cz) + 1.0, cz + 12))
	p.global_position = Vector3(60, main.top_y(60, cz) + 1, cz - 40)
	await get_tree().create_timer(2.0).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/cactus.png")
	print("TEST cacti=", main.cacti_count)
	get_tree().quit()
