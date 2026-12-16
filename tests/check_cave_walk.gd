extends Node
## Höhlen ohne Springen? Den Gang entlang den echten Boden (Kollision) abtasten: steilste Stelle und größte Stufe.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(4.0).timeout
	var p = main.player
	var space := main.get_world_3d().direct_space_state
	for mi in main.mines.size():
		var m: Dictionary = main.mines[mi]
		var path: Array = m.path
		# Spieler hinstellen, damit die Kollision der Gegend geladen ist
		p.global_position = Vector3(path[path.size() / 2].x + 0.5, main.h_at(path[path.size() / 2].x, path[path.size() / 2].y) + 1.0, path[path.size() / 2].y + 0.5)
		await get_tree().create_timer(2.5).timeout
		var mo := Vector2(path[0]) + Vector2(0.5, 0.5)
		var md := (Vector2(path[0]) - Vector2(path[3])).normalized()
		var outs := []
		for k in 5:
			var q0 := mo + md * (k * 0.5)
			outs.append("%.2f" % main.ground_y(q0.x, q0.y))
		print("TEST mine %d Mündung: Boden von innen nach außen %s, Wiese h0 %d" % [mi, outs, m.h0])
		var pts: Array[Vector2] = []
		for i in path.size() - 1:
			var a := Vector2(path[i]) + Vector2(0.5, 0.5)
			var b := Vector2(path[i + 1]) + Vector2(0.5, 0.5)
			for k in 4:
				pts.append(a.lerp(b, k / 4.0))
		var prev := INF
		var worst_step := 0.0
		var worst_ang := 0.0
		var worst_at := Vector2.ZERO
		var misses := 0
		for q in pts:
			var gy: float = main.ground_y(q.x, q.y)
			var ray := PhysicsRayQueryParameters3D.create(Vector3(q.x, gy + 1.2, q.y), Vector3(q.x, gy - 3.0, q.y), 1)
			var hit := space.intersect_ray(ray)
			if hit.is_empty():
				misses += 1
				continue
			var y: float = hit.position.y
			if prev != INF:
				var dy := absf(y - prev)
				var ang := rad_to_deg(atan2(dy, 0.25))
				if dy > worst_step:
					worst_step = dy
					worst_at = q
				worst_ang = maxf(worst_ang, ang)
			prev = y
		print("TEST mine %d (%s): Länge %d Felder, Tiefe %.1f, größte Stufe %.2f m bei %s, steilste Stelle %.0f°, ohne Boden %d" % [mi, m.get("ore", "?"), path.size(), m.cells[path[0]].x - m.cells[path[-1]].x, worst_step, worst_at, worst_ang, misses])
	print("TEST DONE")
	get_tree().quit()
