extends Node
## Höhe der Modell-Oberfläche (Modell-Meter, Breite 26) an den Plätzen für Schützen, Geschütze, Wächter.
func _ready() -> void:
	add_child(preload("res://scripts/castle_model.gd").make(26.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var sp := get_viewport().find_world_3d().direct_space_state
	var spots := [Vector2(-5, 5.5), Vector2(5, 5.5), Vector2(-1.5, 5.5), Vector2(1.5, 5.5), Vector2(-7, 5.5), Vector2(7, 5.5), Vector2(3.3, 5.5), Vector2(10, 3.5), Vector2(10, 2.3), Vector2(10, 1), Vector2(10, -0.8), Vector2(10, -2.5), Vector2(10, -4.2), Vector2(10, -6), Vector2(10, -7.7), Vector2(3, -10), Vector2(0, -10), Vector2(-3, -10), Vector2(-4.5, -10), Vector2(7, -10), Vector2(-9, 2.5), Vector2(-9, 0), Vector2(-5.5, -9.5), Vector2(5.5, 2), Vector2(-4.5, -9), Vector2(-4.5, -3), Vector2(0, 0.6), Vector2(5, 0.6), Vector2(0, 5.4), Vector2(0, 4), Vector2(0, 3)]
	for s in spots:
		var h := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(s.x, 30, s.y), Vector3(s.x, -5, s.y)))
		print("TEST spot ", s, " top=", snappedf(h.position.y, 0.01) if h else -99.0)
	# Mauerkrone abtasten: höchste "begehbare" Stelle je Seite (Wehrgang zwischen Zinnen)
	for z in [-11.5, -11.0, -10.5, -10.0, 10.0, 4.5, 5.0, 5.5]:
		var line := ""
		for x in range(-12, 13, 2):
			var h := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 30, z), Vector3(x, -5, z)))
			line += "%5.1f" % (h.position.y if h else -9.0)
		print("TEST z=", z, " ", line)
	for x in [-11.5, -11.0, -10.5, 10.5, 11.0, 11.5]:
		var line := ""
		for z in range(-12, 7, 2):
			var h := sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 30, z), Vector3(x, -5, z)))
			line += "%5.1f" % (h.position.y if h else -9.0)
		print("TEST x=", x, " ", line)
	print("TEST DONE")
	get_tree().quit()
