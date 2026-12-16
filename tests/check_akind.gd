extends Node
## Pfeilmanufaktur: Pfeilart umschalten, Pfeilmacher übernimmt sie, Speichern behält sie.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.trickle_timer = 9999.0
	main.place_structure("arrow_workshop", main.plot_cell("storage") + Vector3i(6, 0, 0), 0)
	var ws = get_tree().get_nodes_in_group("prod_sites").filter(func(s): return s.id == "arrow_workshop")[0]
	var kinds := []
	for i in 4:
		ws.interact(main.player)
		kinds.append(ws.get_meta("akind"))
	var w = main.spawn_worker("F", {}, true)
	w.set_job("fletch", true)
	ws.set_meta("akind", "feather_arrow")
	var k: String = w._arrow_kind()
	w.bag.add("feather", 2)
	var has_extra: bool = w._has_extra("feather_arrow")
	var d: Dictionary = main.save_data()
	var saved := false
	for e in d.structures:
		if e.id == "arrow_workshop":
			saved = e.get("akind", "") == "feather_arrow"
	print("TEST akind cycle=", kinds, " worker_kind=", k, " extra_ok(2 feathers)=", has_extra, " saved=", saved, " prompt=", ws.get_prompt())
	print("TEST DONE")
	get_tree().quit()
