extends Node
## Wüstengrab: Bilder von außen und innen, Begehung mit einem Spielerkörper, Truhe erreichbar (tomb.png in SHOT_DIR).
var main: Node3D
var cam: Camera3D
var pics: Array[Image] = []


func _pic(from: Vector3, to: Vector3, wait := 0.8) -> void:
	main.player.global_position = from - Vector3(0, 1.6, 0)
	cam.global_position = from
	cam.look_at(to)
	await get_tree().create_timer(wait).timeout
	var im := get_viewport().get_texture().get_image()
	im.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	im.convert(Image.FORMAT_RGB8)
	pics.append(im)


## Schiebt eine Kapsel (Spielermaß) in 5-cm-Schritten vorwärts. -> wie weit sie kommt
func _walk(from: Vector3, to: Vector3) -> float:
	var sh := CapsuleShape3D.new()
	sh.radius = 0.35
	sh.height = 1.7
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = 1
	q.exclude = [main.player.get_rid()]
	q.transform.origin = from + Vector3(0, 1.0, 0)
	q.motion = to - from
	return main.get_world_3d().direct_space_state.cast_motion(q)[0]


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.game_over = true
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.hour = 10.5
	main.player.hud.visible = false
	main.player.set_physics_process(false)
	main.player.visible = false
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	cam = Camera3D.new()
	cam.fov = 70.0
	main.add_child(cam)
	cam.current = true
	var n := 0
	for lm in main.landmarks:
		if lm.kind != "tomb":
			continue
		var fw := Vector3(main._desert_frame(lm)[0].x, 0, main._desert_frame(lm)[0].y)
		var o := Vector3(lm.center.x + 0.5, lm.h, lm.center.y + 0.5)
		var t := Transform3D(Basis(Vector3.UP, atan2(fw.x, fw.z)), o)
		var up := Vector3(0, 0.12, 0)
		main.player.global_position = o + fw * 5.0
		await get_tree().create_timer(1.0 if n else 2.5).timeout
		var r := {"rein": _walk(t * Vector3(0, 0, 6) + up, t * Vector3(0, 0, 0.3) + up), "links": _walk(t * Vector3(0, 0, 0) + up, t * Vector3(-3.0, 0, 0) + up),
			"sarg": _walk(t * Vector3(0, 0, 0) + up, t * Vector3(3.0, 0, 0) + up), "wand_vorn": _walk(t * Vector3(-3, 0, 6) + up, t * Vector3(-3, 0, 0) + up),
			"wand_hinten": _walk(t * Vector3(0, 0, -7) + up, t * Vector3(0, 0, 0) + up), "wand_seite": _walk(t * Vector3(9, 0, 0) + up, t * Vector3(0, 0, 0) + up)}
		var ok: bool = r.rein == 1.0 and r.links == 1.0 and r.sarg > 0.3 and r.sarg < 0.7 and r.wand_vorn < 0.75 and r.wand_hinten < 0.7 and r.wand_seite < 0.45
		var chest: Node3D = null
		for ch in main.get_children():
			if ch.has_method("key") and "chest" in lm and ch.get("loot") != null and ch.key() == lm.chest:
				chest = ch
		print("TEST grab ", n, " ", "OK" if ok else "FEHLER", " ", r, " truhe=", (t.affine_inverse() * chest.global_position).snappedf(0.01) if chest else "keine")
		n += 1
		if n == 1:
			await _pic(t * Vector3(1.5, 2.2, 13), t * Vector3(0, 2.0, 0), 2.5)
			await _pic(t * Vector3(-11, 3.5, 8), t * Vector3(0, 1.6, 0))
			await _pic(t * Vector3(0.5, 1.7, 5.2), t * Vector3(0, 1.8, 0))
			await _pic(t * Vector3(-2.6, 1.8, 1.0), t * Vector3(1.4, 1.2, -1.2), 2.5)
			await _pic(t * Vector3(2.0, 2.2, 1.0), t * Vector3(-2.0, 1.2, -1.0))
			main.hour = 23.0
			await _pic(t * Vector3(3, 2.0, 11), t * Vector3(0, 2.0, 0), 2.0)
	var out := Image.create(1920, 540 * 3, false, Image.FORMAT_RGB8)
	for i in pics.size():
		out.blit_rect(pics[i], Rect2i(0, 0, 960, 540), Vector2i(i % 2 * 960, i / 2 * 540))
	out.save_png(OS.get_environment("SHOT_DIR") + "/tomb.png")
	print("TEST DONE")
	get_tree().quit()
