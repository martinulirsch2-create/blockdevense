extends Node
## Bildschirmfoto: Mitspieler-Figuren mit jedem Werkzeug (ohne Netzwerk, nur die Darstellung).

func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	var items := ["", "axe", "iron_axe", "pickaxe", "iron_pickaxe", "sword", "iron_sword", "bow"]
	for i in items.size():
		var id := 2 + i
		Net.names[id] = "Spieler %d" % (i + 1)
		var r := Node3D.new()
		r.set_script(preload("res://scripts/remote_player.gd"))
		main.add_child(r)
		r.setup(id)
		var x := -7.0 + i * 2.0
		r.apply(Vector3(x, main.h_at(floori(x), 8) , 8.5), 0.0, items[i], 0, 100.0 if i != 3 else 64.0)
		r.set_class(["krieger", "schuetze", "bauer", "gelehrter", ""][i % 5])
	var p = main.player
	p.global_position = Vector3(0, main.h_at(0, 13) + 0.2, 13.0)
	p.rotation.y = 0.0
	p.cam.rotation.x = -0.12
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/remotes.png")
	for c in main.get_children():
		if c.has_method("_swing"):
			c._swing()
	await get_tree().create_timer(0.14).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/remotes_swing.png")
	Net.names.clear()
	get_tree().quit()
