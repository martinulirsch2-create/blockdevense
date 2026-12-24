extends Node
## Volle Lager im Dorf: s_store_*.jpg
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(3.0).timeout
	main.trickle_timer = 99999.0
	var p = main.player
	var at := []
	for e in [["storage", Vector2i(12, 8), ["wood", "stone", "iron_ore", "copper_ore", "plank", "dirt", "iron_bar", "stone_brick", "wool"]], ["food_storage", Vector2i(16, 8), ["potato", "carrot", "wheat", "bread", "fish", "egg"]], ["ammo_box", Vector2i(20, 9), ["arrow"]], ["pitch_nose", Vector2i(22, 9), []], ["fence", Vector2i(24, 9), []], ["fence", Vector2i(25, 9), []], ["fence", Vector2i(26, 9), []]]:
		var c := Vector3i(e[1].x, main.h_at(e[1].x, e[1].y), e[1].y)
		main.place_structure(e[0], c, 0)
		var s = main.structures.get(c)
		if s == null:
			print("TEST fehlt ", e[0])
			continue
		at.append(s.global_position)
		if not e[2].is_empty():
			for i in s.inv.slots.size():
				s.inv.slots[i] = {"id": e[2][i % e[2].size()], "n": 64}
			main.refresh_store(s)
			print("TEST ", e[0], " voll ", s.inv.fill(), " Teile ", s.get_child_count())
	var cam := Camera3D.new()
	cam.fov = 45
	add_child(cam)
	cam.make_current()
	if main.has_node("HUD"):
		main.get_node("HUD").visible = false
	for i in at.size():
		if i > 2:
			break
		p.global_position = at[i] + Vector3(-6, 1, 8)
		cam.global_position = at[i] + Vector3(1.9, 2.1, 2.9)
		cam.look_at(at[i] + Vector3(0, 0.5, 0))
		await get_tree().create_timer(0.7).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_store_%d.jpg" % i)
	print("TEST fertig")
	get_tree().quit()
