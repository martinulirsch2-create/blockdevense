extends Node
## Pyramidenkiste öffnen: Skelette/Spinnen erscheinen draußen und kommen herein (SHOT_DIR für Bild).
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	var chest: Node = null
	for c in get_tree().get_nodes_in_group("chests"):
		if c.has_meta("ambush"):
			chest = c
	if chest == null:
		print("TEST ambush no_pyramid_chest")
		get_tree().quit()
		return
	var p = main.player
	var a: Array = chest.get_meta("ambush")
	p.global_position = chest.global_position + a[1] * 1.5 + Vector3.UP
	p.look_at(chest.global_position + a[1] * 30.0, Vector3.UP)
	p.hp = 100000.0
	var before := get_tree().get_nodes_in_group("enemies").size()
	chest.interact(p)
	await get_tree().process_frame
	var foes: Array = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.global_position.distance_to(a[0]) < 6.0:
			foes.append(e)
	var d0 := 0.0
	for e in foes:
		d0 += e.global_position.distance_to(chest.global_position)
	print("TEST ambush spawned=", get_tree().get_nodes_in_group("enemies").size() - before, " at_door=", foes.size(), " avg_dist=", d0 / maxf(foes.size(), 1))
	await get_tree().create_timer(8.0).timeout
	var d1 := 0.0
	for e in foes:
		if is_instance_valid(e):
			d1 += e.global_position.distance_to(chest.global_position)
	print("TEST ambush after8s avg_dist=", d1 / maxf(foes.size(), 1))
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/ambush.png")
	print("TEST DONE")
	get_tree().quit()
