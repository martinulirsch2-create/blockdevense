extends Node
## Zufriedenheit: Zusatzpunkte für Abwechslung, Licht, Gesellschaft, Wachturm.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	for i in 3:
		main.spawn_worker("Test%d" % i, {}, true)
	await get_tree().create_timer(0.5).timeout
	var w = get_tree().get_nodes_in_group("workers")[0] if not get_tree().get_nodes_in_group("workers").is_empty() else null
	if w == null:
		print("TEST no worker (spawn_worker missing)")
		print("TEST DONE")
		get_tree().quit()
		return
	w.recent_food = ["bread", "cooked_fish", "carrot"]
	main.place_structure("torch", Vector3i(5, main.CAMP_H, 5), 0)
	w._extras = {}
	print("TEST extras=", w.mood_extras())
	print("TEST text=", w.mood_text())
	print("TEST target=", w.mood_target())
	print("TEST DONE")
	get_tree().quit()
