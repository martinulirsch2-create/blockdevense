extends Node
## Rundgang in Augenhöhe: je Ort ein Bild, zu Bögen zusammengesetzt: s_tour_<n>.jpg. BD_PART = Liste (0 Ruinen/Lager/Marken, 1 Rest)
var main: Node3D


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 1e9
	var pl = main.player
	pl.set_physics_process(false)
	pl.visible = false
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var cam := Camera3D.new()
	cam.fov = 62
	main.add_child(cam)
	cam.current = true
	var spots := []
	var want := {"camps": 3, "landmarks": 8, "ruins": 5, "mines": 2, "dungeons": 4, "lakes": 2, "quarries": 1, "pitch_spots": 1, "bridges": 2}
	for k in want:
		if not k in main:
			continue
		var seen := {}
		for e in main.get(k):
			var c = null
			var kind := ""
			if e is Dictionary:
				for q in ["center", "cell", "pos", "mouth", "c"]:
					if e.has(q):
						c = e[q]
						break
				kind = str(e.get("kind", e.get("theme", e.get("name", ""))))
			elif e is Vector2i or e is Vector2 or e is Vector3:
				c = e
			if c == null or (kind != "" and seen.has(kind)) or seen.size() >= want[k]:
				continue
			seen[kind if kind != "" else str(seen.size())] = true
			spots.append([k + " " + kind, Vector2(c.x, c.z if c is Vector3 or c is Vector3i else c.y)])
	if OS.get_environment("BD_PART") == "1":
		spots = spots.slice(9)
	elif OS.get_environment("BD_PART") == "2":   # Landschaft: je Klima ein paar beliebige Stellen
		spots.clear()
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var had := {}
		for t in 4000:
			var c := Vector2i(rng.randi_range(-330, 330), rng.randi_range(-330, 330))
			var b := str(main.biome(c.x, c.y))
			if b != "0" and had.get(b, 0) < 4 and main.h_at(c.x, c.y) > 2 and c.length() > 60:
				had[b] = had.get(b, 0) + 1
				spots.append(["Klima " + b, Vector2(c)])
		spots.sort_custom(func(a, b): return a[0] < b[0])
	else:
		spots = spots.slice(0, 9)
	print("TEST Schmuck ", preload("res://scripts/biome_deco.gd").count)
	print("TEST Orte ", spots.size())
	var sheet := Image.create(640 * 3, 360 * 3, false, Image.FORMAT_RGB8)
	var n := 0
	for i in spots.size():
		var c: Vector2 = spots[i][1]
		var out := c.normalized() if c.length() > 1.0 else Vector2.RIGHT
		var e2 := c - out.rotated(0.35) * 15.0
		main.hour = [9.0, 12.0, 17.5][i % 3]
		pl.global_position = Vector3(e2.x, main.ground_y(e2.x, e2.y) + 1.0, e2.y)
		cam.global_position = Vector3(e2.x, main.ground_y(e2.x, e2.y) + 2.3, e2.y)
		cam.look_at(Vector3(c.x, main.ground_y(c.x, c.y) + 1.8, c.y))
		await get_tree().create_timer(1.3).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(640, 360)
		sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i(i % 9 % 3 * 640, i % 9 / 3 * 360))
		print("TEST ", i / 9, ".", i % 9, " ", spots[i])
		if i % 9 == 8 or i == spots.size() - 1:
			sheet.save_jpg(OS.get_environment("SHOT_DIR") + "/s_tour_%s%d.jpg" % [OS.get_environment("BD_PART"), n])
			n += 1
			sheet.fill(Color.BLACK)
	get_tree().quit()
