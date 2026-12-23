extends Node
## Alter Spielstand (SAVE = Kopie): alle Häuser stehen noch auf ihren alten Feldern, klein und ohne Garten; nach neuem Speichern ebenso.
func _ready() -> void:
	Game.reset()
	Game.load_pending = true
	Game.load_path = OS.get_environment("SAVE")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	var hs := get_tree().get_nodes_in_group("huts")
	print("TEST haeuser ", hs.map(func(h): return [h.id, h.cells.size() / 3, h.has_meta("small"), h.cells[0]]), " lager ", main.structures.size())
	print("TEST ", "OK" if hs.all(func(h): return h.has_meta("small")) else "FEHLER", " klein, gespeichert ", main.save_data().structures.filter(func(e): return e.id in Game.HOUSE_BEDS).map(func(e): return e.rot))
	print("TEST ", "OK" if hs.all(func(h): return is_equal_approx(h.hp, h.max_hp)) else "SCHAUEN", " leben ", hs.map(func(h): return [h.hp, h.max_hp]), " stufe ", main.camp_level, " ", main.camp_progress())
	print("TEST arbeiter mit haus ", get_tree().get_nodes_in_group("workers").map(func(w): return w.home != null))
	get_tree().quit()
