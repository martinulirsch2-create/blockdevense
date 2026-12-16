extends Node
## FPS-Anzeige, Werkzeug in der Hand, Lagerfeuer aus der Ferne, Musik als OGG geladen. SHOT_DIR = Zielordner.

func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 21.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	await get_tree().create_timer(0.7).timeout
	print("TEST music day=", Sfx.get_stream("music_day"), " night=", Sfx.get_stream("music_night"), " battle=", Sfx.get_stream("music_battle"))
	main.pause_menu._unlock_all()
	var p = main.player
	p.set_physics_process(false)
	Game.select_slot(Game.hotbar.find("hand_axe"))
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/fps_near.png")
	var fire: Vector3 = Vector3(0, main.CAMP_H, 0)
	for dist in [60, 110, 160]:
		p.global_position = fire + Vector3(dist * 0.7, 25, dist * 0.7)
		p.look_at(fire + Vector3.UP)
		await get_tree().create_timer(1.5).timeout
		var img := get_viewport().get_texture().get_image()
		var sz := img.get_size()
		var crop := img.get_region(Rect2i(sz.x / 2 - 120, sz.y / 2 - 80, 240, 160))
		crop.resize(960, 640, Image.INTERPOLATE_NEAREST)
		crop.save_png(dir + "/fire_far_%d.png" % dist)
	print("TEST DONE")
	get_tree().quit()
