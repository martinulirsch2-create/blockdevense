extends Node
## Spielstand-Kopie (BD_SAVE): Bäche/Seen in Spielernähe – Wasserspiegel gegen Boden. SHOT_DIR = Bild.
var main: Node3D
func _process(_d: float) -> void:
	if main:
		main.autosave_t = -1e9
func _ready() -> void:
	var sv := OS.get_environment("BD_SAVE")
	if sv != "":
		Game.load_pending = true
		Game.load_path = sv
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	main.trickle_timer = 9999.0
	var p = main.player
	var pp := Vector2(p.global_position.x, p.global_position.z)
	print("TEST player=", p.global_position, " seed=", main.world_seed)
	var bad := 0
	var near := 0
	for c in main.stream_cells:
		if Vector2(c).distance_to(pp) > 60:
			continue
		near += 1
		var w: float = main.stream_cells[c] - 0.15
		var g: float = main.ground_y(c.x + 0.5, c.y + 0.5)
		if w - g > 0.5:
			bad += 1
			if bad < 6:
				print("TEST high cell=", c, " water=", w, " ground=", g, " h=", main.h_at(c.x, c.y))
	print("TEST stream_near=", near, " high=", bad)
	for l in main.lakes:
		if Vector2(l.center).distance_to(pp) < 80:
			print("TEST lake c=", l.center, " r=", l.r, " h=", l.h, " ground_c=", main.ground_y(l.center.x, l.center.y))
	var hi := 0
	var tot := 0
	var worst := []
	for c in main.stream_cells:
		tot += 1
		var w: float = main.stream_cells[c] - 0.15
		var g: float = main.ground_y(c.x + 0.5, c.y + 0.5)
		if w - g > 0.4:
			hi += 1
			if worst.size() < 8:
				worst.append([c, snappedf(w - g, 0.01), Vector2(c).length()])
	print("TEST all streams=", tot, " high=", hi, " ex=", worst)
	var ring := []
	for c in main.stream_cells:
		var d := Vector2(c).length()
		if d > 55 and d < 200:
			ring.append(c)
	print("TEST ring_streams=", ring.size(), " first=", ring.slice(0, 3))
	for l in main.lakes:
		var d := Vector2(l.center).length()
		if d < 110:
			print("TEST lake c=", l.center, " r=", l.r, " h=", l.h, " dist=", int(d))
	if ring.size() > 0:
		var c0: Vector2i = ring[ring.size() / 2]
		for dz in range(-3, 4):
			var row := ""
			for dx in range(-3, 4):
				var c := c0 + Vector2i(dx, dz)
				var tag := ("S%d" % main.stream_cells[c]) if main.stream_cells.has(c) else "  "
				var cc: PackedFloat32Array = main.cell_corners(c.x, c.y)
				row += "%s h%d g%.2f | " % [tag, main.h_at(c.x, c.y), cc[0]]
			print("TEST ", row)
	var sd := OS.get_environment("SHOT_DIR")
	if sd != "" and ring.size() > 0:
		var c: Vector2i = ring[ring.size() / 2]
		var cam := get_viewport().get_camera_3d()
		var cam2 := Camera3D.new()
		add_child(cam2)
		cam2.global_position = Vector3(c.x + 7, main.ground_y(c.x, c.y) + 4.0, c.y + 7)
		cam2.look_at(Vector3(c.x, main.ground_y(c.x, c.y), c.y))
		cam2.current = true
		await get_tree().create_timer(1.5).timeout
		get_viewport().get_texture().get_image().save_png(sd + "/river_view.png")
	print("TEST DONE")
	get_tree().quit()
