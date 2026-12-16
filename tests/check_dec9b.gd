extends Node
## Prüft: Pilze sammelbar, wachsen an neuen Bäumen; Hauspfad; AK-47 weg; Schmiede ohne Eisen; Wellen kleiner.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	var sh := get_tree().get_nodes_in_group("pickups").filter(func(p): return p.item_id == "mushroom")
	print("TEST pilzgruppen ", sh.size())
	var before := Game.count("mushroom")
	sh[0].interact(main.player)
	print("TEST geerntet ", Game.count("mushroom") - before)
	var n0 := get_tree().get_nodes_in_group("pickups").filter(func(p): return p.item_id == "mushroom").size()
	var grown := 0
	for i in 40:
		main.spawn_tree(150 + i * 3, 150)
	await get_tree().process_frame
	var n1 := get_tree().get_nodes_in_group("pickups").filter(func(p): return p.item_id == "mushroom").size()
	print("TEST neue baeume 40 -> pilzgruppen +", n1 - n0)
	main._house_path(Vector3(20, 0, 14))
	print("TEST pfad wear ", main.wear.get(Vector2i(12, 8), 0), " cells ", main.wear.size())
	print("TEST ak47 ", Game.count("ak47"), " ", "ak47" in Game.blueprints, " forge cost ", Game.BLUEPRINTS.forge.cost)
	for n in [1, 2, 3, 5]:
		print("TEST welle ", n, " = ", main._wave_kinds(n).size())
	print("TEST DONE")
	get_tree().quit()
