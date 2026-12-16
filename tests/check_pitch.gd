extends Node
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	for ps in [main.pitch_spots[0], main.pitch_spots[2]]:
		var c: Vector2i = ps.center
		print("TEST pit ", c, " surf=", ps.h - 0.15)
		var mid := Vector2(c.x + 0.5, c.y + 0.5)
		for dz in range(-5, 6):
			var row := ""
			for dx in range(-5, 6):
				var cn = main.cell_corners(c.x + dx, c.y + dz)
				var d := Vector2(c.x + dx + 0.5, c.y + dz + 0.5).distance_to(mid)
				var tag := "P" if d < main.PITCH_R else ("r" if d < main.PITCH_R + 2.5 else " ")
				row += "%s%5.2f/%5.2f " % [tag, minf(minf(cn[0], cn[1]), minf(cn[2], cn[3])) - ps.h, maxf(maxf(cn[0], cn[1]), maxf(cn[2], cn[3])) - ps.h]
			print("   ", row)
	print("TEST DONE")
	get_tree().quit()
