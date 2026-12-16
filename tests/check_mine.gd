extends Node
## Spielstand-Kopie (BD_SAVE): Höhlen (Spirale) von außen – Eingangshöhe gegen Gelände ringsum. SHOT_DIR = Bilder.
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
	print("TEST player=", p.global_position, " seed=", main.world_seed)
	var dir := OS.get_environment("SHOT_DIR")
	for i in main.mines.size():
		var m: Dictionary = main.mines[i]
		var mid: Vector2 = m.center
		print("TEST mine ", i, " start=", m.start, " h0=", m.h0, " center=", mid, " ground_mid=", main.ground_y(mid.x, mid.y), " dist_player=", mid.distance_to(Vector2(p.global_position.x, p.global_position.z)))
		for ax in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
			var row := []
			for d in range(0, 44, 2):
				var q: Vector2i = Vector2i(roundi(mid.x), roundi(mid.y)) + ax * d
				row.append("%d%s" % [main.h_at(q.x, q.y), "z" + str(m.zone.get(q, 99)) if m.zone.has(q) else ""])
			print("TEST   ax=", ax, " ", " ".join(row))
		if dir != "" and i < 3:
			var cam: Camera3D = get_viewport().get_camera_3d()
			p.set_physics_process(false)
			var eye := Vector3(mid.x + 34, m.h0 + 6, mid.y + 34)
			p.global_position = eye - Vector3.UP * 1.6
			await get_tree().create_timer(1.5).timeout
			cam.global_position = eye
			cam.look_at(Vector3(mid.x, m.h0, mid.y))
			await get_tree().process_frame
			await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(dir + "/mine%d.png" % i)
	print("TEST DONE")
	get_tree().quit()
