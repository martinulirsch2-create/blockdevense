extends Node
## Welt öffnen und gleich wieder verlassen, mehrmals: im Hintergrund wird dann noch gerechnet, das darf nicht abstürzen.
func _ready() -> void:
	var p := "user://test_sicher.dat"
	for n in 3:   # Speichern ersetzt den alten Stand, ohne Reste zu lassen
		var good: bool = Game.write_save({"n": n, "list": range(1000)}, p) and Game.read_save(p).n == n and not FileAccess.file_exists(p + ".neu")
		printerr("TEST ", "ok" if good else "FEHLER", " speichern ", n)
	DirAccess.remove_absolute(p)
	for i in 7:
		Game.reset()
		var m: Node3D = load("res://main.tscn").instantiate()
		add_child(m)
		for k in [0, 1, 2, 4, 8, 16, 40][i]:
			await get_tree().process_frame
		for d in m.dungeons:   # Gewölbe werden gerade eingerichtet
			m.DungeonDeco.dress(m, d)
		if i > 3:
			await get_tree().process_frame
		if i % 2:
			m.free()
		else:
			m.queue_free()
		for k in 30:
			await get_tree().process_frame
		printerr("TEST ok ", i)
	print("TEST DONE")
	get_tree().quit()
