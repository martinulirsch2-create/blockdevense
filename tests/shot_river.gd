extends Node
## Bach aus einem Spielstand (BD_LOAD, Kopie!) aus der Nähe: löchrige oder fleckige Wasserfläche? BD_AT = x,z sonst Platz des Spielers.
func _ready() -> void:
	var S := OS.get_environment("SHOT_DIR")
	Game.load_path = OS.get_environment("BD_LOAD")
	Game.load_pending = Game.load_path != ""
	Game.save_path = "user://test_save_tmp.dat"   # nie in echte Spielstände schreiben
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	main.autosave_t = -1e9
	await get_tree().create_timer(2.0).timeout
	main.autosave_t = -1e9
	main.hour = 11.0
	var p = main.player
	p.hp = 1e6
	var at := Vector2i(floori(p.global_position.x), floori(p.global_position.z))
	print("TEST seed=", main.world_seed, " spieler=", at, " live=", main.live_water.running, " seen=", main.live_water.live_lakes.keys(), " baeche=", main.live_water.live_streams.keys(), " gegraben=", main.dug.size())
	var best := Vector2i(9999, 0)
	for c in main.stream_cells:
		if Vector2(c).distance_to(Vector2(at)) < Vector2(best).distance_to(Vector2(at)):
			best = c
	if OS.get_environment("BD_AT") != "":
		var a := OS.get_environment("BD_AT").split(",")
		best = Vector2i(int(a[0]), int(a[1]))
	print("TEST bach ", best, " abstand ", Vector2(best).distance_to(Vector2(at)))
	p.hud.visible = false
	p.set_physics_process(false)
	p.global_position = Vector3(best.x, main.ground_y(best.x, best.y) + 12, best.y)
	var lw = main.live_water
	for dz in range(-3, 4):
		var l := ""
		for dx in range(-5, 6):
			var c := best + Vector2i(dx, dz)
			var bed: bool = main.stream_cells.has(c)
			var k: int = lw.kind[lw._idx(c)] if lw.running else 0
			l += ("%d" % main.h_at(c.x, c.y)) + ("s" if bed else ".") + str(k) + (":%.2f " % (lw.g[lw._idx(c)] + lw.d[lw._idx(c)]) if lw.running and lw.d[lw._idx(c)] > 0.02 else "- ")
		print("TEST ", l)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	for i in 3:
		var y: float = main.ground_y(best.x, best.y)
		cam.global_position = Vector3(best.x, y, best.y) + [Vector3(5, 3.2, 5), Vector3(-6, 4, 3), Vector3(0.1, 16, 0)][i]
		cam.look_at(Vector3(best.x, y, best.y))
		await get_tree().create_timer(1.5).timeout
		get_viewport().get_texture().get_image().save_png(S + "/river%d.png" % i)
	var hud = main.player.hud
	hud._map_refresh(main)
	var mc: Dictionary = lw.map_cells() if lw.running else {}
	print("TEST karte wasserfelder ", mc.values().count(true), " trockenes altes bett ", mc.values().count(false))
	hud.map_img.save_png(OS.get_environment("SHOT_DIR") + "/river_map.png")
	print("TEST DONE")
	get_tree().quit()
