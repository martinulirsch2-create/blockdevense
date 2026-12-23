extends Node
## Bäume aus der Nähe: Fichte (nah, mittel, fern), Rinde von Fichte und Birke. SHOT_DIR/sp_*.png
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.game_over = true
	main.hour = 10.0
	main.player.hud.visible = false
	main.player.set_physics_process(false)
	main.player.visible = false
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	var trees := {}
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		var mi = t.find_children("*", "MeshInstance3D", true, false)
		if mi.is_empty() or t.global_position.length() < 20.0 or t.global_position.length() > 110.0:
			continue
		for k in [1, 2]:
			if mi[0].mesh == main._tree_models.get("new_%d" % k) and not trees.has(k):
				trees[k] = t
	print("TEST trees ", trees.keys())
	for v in [["near", 2, Vector3(1.6, 1.7, 1.6), 2.4], ["mid", 2, Vector3(5, 2.2, 5), 4.0], ["far", 2, Vector3(20, 6, 20), 4.0],
			["bark2", 2, main.sun.global_transform.basis.z * Vector3(0.9, 0, 0.9) + Vector3(0, 1.2, 0), 1.0], ["bark1", 1, Vector3(0.75, 1.3, 0.55), 1.2], ["near2", 2, main.sun.global_transform.basis.z * Vector3(3.2, 0, 3.2) + Vector3(0, 2.6, 0), 2.6]]:
		if not trees.has(v[1]):
			continue
		var at: Vector3 = trees[v[1]].global_position
		main.player.global_position = at + Vector3(4, 1, 4)
		cam.global_position = at + v[2]
		cam.look_at(at + Vector3(0, v[3], 0))
		await get_tree().create_timer(1.5).timeout
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/sp_" + v[0] + ".png")
	print("TEST DONE")
	get_tree().quit()
