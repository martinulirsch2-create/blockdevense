extends Node
## Wilde Pflanze wächst nach der Ernte sichtbar nach; Turm ignoriert Gegner direkt darunter.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var c = null
	for o in get_tree().get_nodes_in_group("crops"):
		if not o.planted and o.ripe:
			c = o
			break
	var got: int = c.harvest(true)
	print("TEST pflanze geerntet ", got, " sichtbar=", c.plant.visible, " groesse=", snappedf(c.plant.scale.x, 0.01), " noch da=", is_instance_valid(c))
	c.grow_left = c.REGROW * 0.5
	await get_tree().process_frame
	await get_tree().process_frame
	print("TEST pflanze halb nachgewachsen groesse=", snappedf(c.plant.scale.x, 0.01))
	c.grow_left = 0.01
	await get_tree().create_timer(0.3).timeout
	print("TEST pflanze reif=", c.ripe, " groesse=", c.plant.scale.x)
	var gc := Vector3i(9, main.h_at(9, 2), 2)
	main.place_structure("ballista", gc, 0)
	var gun = main.structures[gc]
	var e = main._spawn_enemy("orc", gun.global_position + Vector3(1.0, 0, 0.5))
	await get_tree().create_timer(0.2).timeout
	e.global_position = gun.global_position + Vector3(1.0, 0, 0.5)
	gun.scan_at = 0
	var below = gun._nearest_enemy()
	e.global_position = gun.global_position + Vector3(10, 0, 0)
	await get_tree().physics_frame
	gun.scan_at = 0
	var far = gun._nearest_enemy()
	print("TEST turm: Gegner direkt daneben/unten -> ", below, ", 10 m weg -> ", far != null)
	print("TEST DONE")
	get_tree().quit()
