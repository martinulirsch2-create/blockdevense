extends "res://tests/mp_join.gd"
const Host := preload("res://tests/mp_water_host.gd")


func _check() -> void:
	get_tree().create_timer(150.0).timeout.connect(get_tree().quit)
	while true:
		await get_tree().create_timer(1.0).timeout
		var w := get_tree().current_scene
		if not (w and w.has_method("save_data") and w.player):
			continue
		w.player.hp = 1.0e6
		await get_tree().create_timer(3.0).timeout
		var st: Dictionary = w.streams[0]
		var cells: Array = st.cells.keys()
		var c: Vector2i = cells[cells.size() / 2 + 12]
		var side := Vector2i(Vector2(-w.stream_dir[c].y, w.stream_dir[c].x).round())
		var got := "nichts"
		for k in range(1, 7):
			var q := c + side * k
			if not w.stream_cells.has(q):
				got = w.dig(q.x, q.y)
				break
		print("TEST join: gegraben='", got, "'")
		for k in 60:
			await get_tree().create_timer(3.0).timeout
			if w.live_water.running:
				print("TEST join uhr=", int(Time.get_unix_time_from_system()) % 1000, " ", Host.mp_state(w), " kacheln=", w.live_water._shown.size())
