extends Node
## Arbeiter winken dem Spieler zu.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	var p = main.player
	var jobs := ["", "wood", "cook", "warrior"]
	var ws := []
	var base := Vector3(6.5, 0, 4.5)
	for i in jobs.size():
		var w = main.spawn_worker("W%d" % i, {}, true)
		w.set_physics_process(false)
		w.set_job(jobs[i], true)
		var x := base.x + i * 1.4 - 2.1
		w.global_position = Vector3(x, main.h_at(int(x), int(base.z)), base.z)
		w.rotation.y = 0.0
		w.pose.wave = 1.0
		ws.append(w)
	p.global_position = base + Vector3(0, main.h_at(6, 4) + 1.2, 5.0)
	p.look_at(Vector3(base.x, main.h_at(6, 4) + 1.0, base.z))
	p.rotation.x = 0
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/wave.png")
	# Gruß-Logik: Spieler kommt nah, Arbeiter winkt von selbst
	for w in ws:
		w.pose.wave = 0.0
	var w0 = ws[0]
	w0._greet_cd = 0.0
	p.global_position = w0.global_position + Vector3(0, 0.2, 3.0)
	w0._greet_tick(0.1)
	print("TEST greet waving=", w0._wave_t > 0.0, " cd=", w0._greet_cd > 60.0)
	print("TEST DONE")
	get_tree().quit()
