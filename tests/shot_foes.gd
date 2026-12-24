extends Node
## Gegner und Tiere im Spiel-Licht: je Art eine Zeile mit Stehen, Gehen, Angriffen, Zauber oder Schuss, Sterben und Gesicht.
## KINDS=Kommaliste (Tiere als animal:deer), Bild SHOT_DIR/foes.png
const N := 340
var cam: Camera3D
var pics := []


func _pic(at: Vector3, size: float, side := 0.6, into: Array = []) -> void:
	cam.look_at_from_position(at + Vector3(sin(side), 0.12, cos(side)) * size, at)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	var h := im.get_height()
	im = im.get_region(Rect2i((im.get_width() - h) / 2, 0, h, h))
	im.resize(N, N, Image.INTERPOLATE_LANCZOS)
	im.convert(Image.FORMAT_RGB8)
	into.append(im)


func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.game_over = true
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.hour = 10.5
	main.player.hud.visible = false
	main.player.set_physics_process(false)
	main.player.visible = false
	cam = Camera3D.new()
	cam.fov = 40.0
	main.add_child(cam)
	cam.current = true
	var p: Vector3 = main.player.global_position + Vector3(6, 0, 6)
	p.y = main.ground_y(p.x, p.z) + 0.7
	var pod := MeshInstance3D.new()
	pod.mesh = BoxMesh.new()
	pod.mesh.size = Vector3(9, 0.7, 9)
	main.add_child(pod)
	pod.global_position = p - Vector3(0, 0.35, 0)
	for k in OS.get_environment("KINDS").split(","):
		var d: Node3D
		var h := 1.2
		if k.begins_with("animal:"):
			d = preload("res://scripts/animal.gd").new()
			d.setup(k.trim_prefix("animal:"))
			main.add_child(d)
			h = {"deer": 1.8, "rabbit": 0.8, "sheep": 1.1, "chicken": 0.55}[k.trim_prefix("animal:")]
		else:
			d = preload("res://scripts/enemy.gd").new()
			main.add_child(d)
			d.setup(k, main.player)
			h = maxf(d.STATS[k].height, 0.9)
			if OS.get_environment("CIRCLE") != "" and k in ["skeleton", "wraith", "cultist", "troll"]:
				d.circle_mark(0)
		d.set_physics_process(false)
		d.set_process(false)
		d.global_position = p
		d.rotation = Vector3.ZERO
		await get_tree().create_timer(0.2).timeout
		var row := []
		var ap: AnimationPlayer = d.anim
		print("TEST ", k, " ", ap.get_animation_list())
		var far := h * 2.5 if h > 1.3 else h * 3.0
		for v in ([["idle", 0.2], ["strafe_l", 0.0], ["strafe_l", 0.25], ["strafe_l", 0.5], ["strafe_l", 0.75], ["strafe_r", 0.0], ["strafe_r", 0.25], ["strafe_r", 0.5], ["strafe_r", 0.75]] if OS.get_environment("STRAFE") != "" else [["idle", 0.2], ["graze", 0.5], ["cast", 0.2], ["cast", 0.32], ["cast", 0.5], ["cast2", 0.27], ["attack", 0.27], ["attack", 0.42], ["attack", 0.6], ["attack2", 0.27], ["attack2", 0.45], ["attack3", 0.24], ["attack3", 0.4], ["dead", 0.3], ["dead", 0.55], ["dead", 1.0], ["dead2", 0.4], ["dead2", 0.6], ["dead2", 1.0]]):
			if row.size() < 9 and ap.has_animation(v[0]):
				ap.play(v[0], 0.0)
				ap.seek(v[1] * ap.get_animation(v[0]).length, true)
				ap.speed_scale = 0.0
				await _pic(p + Vector3(0, h * 0.5, 0), far, 0.6, row)
		ap.play("idle", 0.0)
		ap.seek(0.3, true)
		var sk: Skeleton3D = d.find_children("*", "Skeleton3D", true, false)[0]
		var hb := sk.find_bone("head")
		await get_tree().process_frame
		var hp: Vector3 = sk.global_transform * sk.get_bone_global_pose(hb).origin
		await _pic(hp + Vector3(0, h * 0.06, 0), h * 0.7, 0.35, row)
		pics.append(row)
		d.free()
	var out := Image.create(N * 10, N * pics.size(), false, Image.FORMAT_RGB8)
	for y in pics.size():
		for x in pics[y].size():
			out.blit_rect(pics[y][x], Rect2i(0, 0, N, N), Vector2i(x * N, y * N))
	out.save_png(OS.get_environment("SHOT_DIR") + "/foes.png")
	print("TEST DONE")
	get_tree().quit()
