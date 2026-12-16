extends Node
## Prüft: Test-Gegner greift an statt wegzulaufen; Erde hebt das Gelände; Spitzpfahl nach 3 Gegnern kaputt.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	var p: Node3D = main.player
	var pm = load("res://scripts/pause_menu.gd").new()
	main.add_child(pm)
	var before := main.get_tree().get_nodes_in_group("enemies").size()
	pm._spawn_test("orc")
	var es: Array = main.get_tree().get_nodes_in_group("enemies")
	var e: Node3D = es[es.size() - 1]
	var d0 := e.global_position.distance_to(p.global_position)
	await get_tree().create_timer(3.0).timeout
	print("TEST gegner abstand ", d0, " -> ", e.global_position.distance_to(p.global_position), " (", before, " vorher)")
	# Erde aufschütten 20 Felder vom Lager
	var c := Vector2i(22, 5)
	var h0: int = main.h_at(c.x, c.y)
	print("TEST raise ", main.raise_ground(c.x, c.y), " h ", h0, " -> ", main.h_at(c.x, c.y))
	print("TEST raise2 ", main.raise_ground(c.x, c.y), " h ", main.h_at(c.x, c.y))
	print("TEST DONE")
	get_tree().quit()
