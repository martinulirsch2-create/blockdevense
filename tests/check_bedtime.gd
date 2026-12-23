extends Node
## Abends geht der Arbeiter durchs Gartentor ins Haus und kommt morgens wieder heraus.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.autosave_t = -1e9
	main.hour = 20.5
	var ws := []
	for e in [["hut", -16, 9, 0], ["big_house", 16, 12, 2], ["house", 14, -14, 5]]:
		var c: Vector3i = main.find_spot(e[0], Vector2(e[1], e[2]))
		main.place_structure(e[0], c, e[3])
		var w = main.hire_worker("T" + e[0], {})
		w.home = main.structures[c]
		w.global_position = w.home.global_position + Vector3(0, 1.5, 0) - w.home.global_position.normalized() * 7.0
		ws.append(w)
	Engine.time_scale = 2.0
	for i in 100:
		await get_tree().create_timer(0.5).timeout
		main.hour = 21.0
		if ws.all(func(w): return w.sleeping == 1):
			break
	for w in ws:
		print("TEST ", "OK" if w.sleeping == 1 and w._sleep_walk < 40.0 else "FEHLER", " schläft ", w.home.id, " ", w.sleeping, " ", w.global_position - w.home.global_position)
	main.hour = 8.0
	for i in 40:
		await get_tree().create_timer(0.5).timeout
		main.hour = 8.0
	for w in ws:
		var l: Vector3 = w.home.to_local(w.global_position)
		print("TEST ", "OK" if w.sleeping == 0 and w.visible and l.length() > 2.0 else "FEHLER", " wach ", w.home.id, " ", w.sleeping, " ", l)
	get_tree().quit()
