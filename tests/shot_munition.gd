extends Node
## Munitionslager mit wenigen und vielen Kugeln und Pfeilen, Kiste am Geschütz. s_mun_<n>.jpg
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	for n in m.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	m.hour = 11.0
	m.player.set_physics_process(false)
	m.player.visible = false
	var c: Vector3i = m.plot_cell("ammo_depot")
	m.place_structure("ammo_depot", c, 0)
	var d = m.structures[c]
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	var at: Vector3 = d.global_position
	for i in 3:
		d.inv.add("stone_ball", [7, 20, 60][i])
		d.inv.add("arrow", [10, 80, 100][i])
		m.refresh_store(d)
		cam.global_position = at + Vector3(1.6, 1.5, 2.6)
		cam.look_at(at + Vector3.UP * 0.3)
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_mun_%d.jpg" % i)
	print("TEST DONE")
	get_tree().quit()
