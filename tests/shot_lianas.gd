extends Node
## Lianen im Wald: s_li_0..3.jpg
var m


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.5).timeout
	m.hour = 11.0
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	var n := 0
	var seen := []
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		var c := Vector2i(floori(t.global_position.x), floori(t.global_position.z))
		var hv := absi(hash(c * 7919))
		if n > 3 or not hv % 4 in [0, 3] or (hv / 32) % 5 > 1 or m.veg_noise.get_noise_2d(c.x, c.y) < m.FOREST + 0.06 or seen.any(func(s): return s.distance_to(t.global_position) < 50.0):
			continue
		seen.append(t.global_position)
		m.player.hp = 1e6
		m.player.global_position = t.global_position + Vector3(5, 1, 5)
		cam.global_position = t.global_position + Vector3(5.5, 1.7, 5.5)
		cam.look_at(t.global_position + Vector3.UP * 2.2)
		await get_tree().create_timer(1.6).timeout
		print("TEST Baum ", n, " Lianen ", t.get_children().any(func(k): return k is MultiMeshInstance3D), " im Umkreis ", get_tree().get_nodes_in_group("harvest_wood").filter(func(k): return k.get_children().any(func(q): return q is MultiMeshInstance3D)).size())
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_li_%d.jpg" % n)
		n += 1
	get_tree().quit()
