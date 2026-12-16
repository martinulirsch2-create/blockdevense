extends Node
## Setzling: zufällige neue Baumart, wächst stetig; Größe, Schläge und Holz wachsen mit.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var sp := Vector3.INF
	for i in 400:
		var c := Vector2i(randi_range(-30, 30), randi_range(-30, 30))
		if main._ground_free(c.x, c.y, 2.2) and not main.farmland.has(c) and main.is_grass(c.x, c.y):
			sp = Vector3(c.x + 0.5, main.h_at(c.x, c.y), c.y + 0.5)
			break
	print("TEST planted=", main.plant_sapling(sp))
	await get_tree().process_frame
	var t = get_tree().get_nodes_in_group("saplings")[0]
	for g in [0.0, 0.25, 0.5, 1.0 - 0.0001]:
		t.age = g * t.GROW
		t._apply_growth()
		print("TEST g=%.2f scale=%.2f hp=%d bonus=%d holz_beim_faellen=%d" % [g, t.scale.x, t.hp, t.bonus, t.bonus + maxi(0, t.hp_max - 1) / t.every])
	await get_tree().create_timer(0.3).timeout
	print("TEST grown in_wood=", t.is_in_group("harvest_wood"), " saplings=", get_tree().get_nodes_in_group("saplings").size())
	for k in 3:
		print("TEST modell ", k, " ", main._new_tree_model(k) != null)
	print("TEST DONE")
	get_tree().quit()
