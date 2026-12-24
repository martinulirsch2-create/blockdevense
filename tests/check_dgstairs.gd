extends Node
## Geht in jedem Dungeon ohne Sprung die Treppe hinab und wieder hinauf.
func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	m.autosave_t = -1e9
	m.player.set_physics_process(false)
	for d in m.dungeons:
		var b := CharacterBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = CapsuleShape3D.new()
		cs.shape.radius = 0.35
		cs.shape.height = 1.7
		cs.position.y = 0.85
		b.add_child(cs)
		add_child(b)
		b.global_position = m._dg_pos(d, -11.0, 0.3, d.h + 0.2)
		m.player.global_position = b.global_position + Vector3(3, 0, 0)
		b.floor_max_angle = deg_to_rad(56.0)   # wie Spieler und Gegner
		var low := 0.0
		for dir in [1.0, -1.0]:
			var fwd: Vector3 = Vector3(d.fwd.x, 0, d.fwd.y) * dir * 4.0
			for k in 600:
				await get_tree().physics_frame
				b.velocity = Vector3(fwd.x, b.velocity.y - 0.3, fwd.z)
				b.move_and_slide()
				if (b.global_position - m._dg_pos(d, 2.0 if dir > 0.0 else -11.0, 0.3, 0.0)).dot(fwd) > 0.0:
					break
			if dir > 0.0:
				low = b.global_position.y - d.h
		var up: float = b.global_position.y - d.h
		print("TEST ", "OK   " if low < -m._dg_depth(d) + 0.5 and up > -0.2 else "FAIL ", d.kind, " unten ", snappedf(low, 0.01), " oben ", snappedf(up, 0.01))
	print("TEST ENDE")
	get_tree().quit()
