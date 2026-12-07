extends Node
## Axt und Spitzhacke in der Hand eines Arbeiters von der Seite und von vorn.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 12.0
	main.player.set_physics_process(false)
	var ws := []
	for i in 2:
		var w = main.spawn_worker("A%d" % i, {}, true)
		w.gear.tool = "axe" if i == 0 else "pickaxe"
		w.set_job("wood" if i == 0 else "stone", true)
		w.set_physics_process(false)
		w.global_position = Vector3(6.5 + i * 1.6, main.h_at(6, 4), 4.5)
		w.rotation.y = 0.0
		ws.append(w)
	await get_tree().create_timer(0.6).timeout
	for w in ws:
		w._update_label()
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	for v in [["side", Vector3(-3.2, 1.2, 0)], ["front", Vector3(0.8, 1.2, 3.2)]]:
		cam.global_position = ws[0].global_position + v[1]
		cam.look_at(ws[0].global_position + Vector3(0.8, 1.0, 0))
		await get_tree().create_timer(0.4).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/axe_%s.png" % v[0])
	print("TEST DONE")
	get_tree().quit()
