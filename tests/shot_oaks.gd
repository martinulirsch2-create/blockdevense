extends Node
## Eiche und Buche: nah, mittlere Entfernung, fern (Bild). SHOT_DIR/s_oaks_*.jpg
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.hour = 12.0
	main.set_process(false)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	cam.fov = 60
	for k in [0, 3]:
		var best: Node3D = null
		for n in get_tree().get_nodes_in_group("harvest_wood"):
			if absi(hash(Vector2i(floori(n.global_position.x), floori(n.global_position.z)) * 7919)) % 4 == k and main.biome_amount(floori(n.global_position.x), floori(n.global_position.z), main.BIOME_SNOW) < 0.1 and (best == null or n.global_position.length() < best.global_position.length()):
				best = n
		if best == null:
			print("TEST kein Baum ", k)
			continue
		var p := best.global_position
		main.player.hud.visible = false
		for g in ["harvest_wood", "harvest_stone"]:   # freistellen
			for n in get_tree().get_nodes_in_group(g):
				if n != best and Vector2(n.global_position.x - p.x, n.global_position.z - p.z).length() < 16.0:
					n.queue_free()
		main.player.global_position = p + Vector3(0, 0.5, 5)
		for v in [["nah", Vector3(1.5, 1.7, 3.2), 1.9], ["mitte", Vector3(7, 2.5, 11), 3.6], ["fern", Vector3(20, 6, 32), 3.0], ["bild", Vector3(36, 12, 64), 3.0]]:
			cam.global_position = p + v[1]
			cam.global_position.y = maxf(cam.global_position.y, main.h_at(floori(cam.global_position.x), floori(cam.global_position.z)) + 1.6)
			cam.look_at(p + Vector3(0, v[2], 0))
			await get_tree().create_timer(0.8).timeout
			var im := get_viewport().get_texture().get_image()
			im.save_jpg(OS.get_environment("SHOT_DIR") + "/s_oaks_%d_%s.jpg" % [k, v[0]])
	print("TEST DONE")
	get_tree().quit()
