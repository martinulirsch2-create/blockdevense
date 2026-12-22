extends Node
## Neue Figuren im Spiel-Licht: Zwerg als echter Gegner (Stehen, Gehen, Hiebe, Sterben) und Spielerfigur mit Werkzeug,
## dazu beide Gesichter von nahem. SHOT_DIR/figures.png
const AnimUtil := preload("res://scripts/anim_util.gd")
var main: Node3D
var cam: Camera3D
var pics: Array[Image] = []


func _pic(at: Vector3, size: float, side := 0.6) -> void:
	var c := at + Vector3(sin(side + PI), 0.12, cos(side + PI)) * size
	cam.look_at_from_position(c, at)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	var h := im.get_height()
	im = im.get_region(Rect2i((im.get_width() - h) / 2, 0, h, h))
	im.resize(480, 480, Image.INTERPOLATE_LANCZOS)
	im.convert(Image.FORMAT_RGB8)
	pics.append(im)


func _pose(ap: AnimationPlayer, n: String, t: float) -> void:
	ap.play(n, 0.0)
	ap.speed_scale = 1.0
	ap.seek(t * ap.get_animation(n).length, true)
	ap.speed_scale = 0.0


func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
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
	cam.fov = 40.0
	main.add_child(cam)
	cam.current = true
	var p: Vector3 = main.player.global_position
	p += Vector3(6, 0, 6)
	p.y = main.ground_y(p.x, p.z) + 0.7
	var pod := MeshInstance3D.new()   # Podest über dem Gras
	pod.mesh = BoxMesh.new()
	pod.mesh.size = Vector3(5, 0.7, 5)
	main.add_child(pod)
	pod.global_position = p - Vector3(0, 0.35, 0)
	var d: Node3D = main._spawn_enemy("dwarf", p)
	if d == null:
		d = preload("res://scripts/enemy.gd").new()
		main.add_child(d)
		d.setup("dwarf", main.player)
		d.global_position = p
	d.set_physics_process(false)
	d.set_process(false)
	d.rotation = Vector3(0, PI, 0)
	print("TEST zwerg clips ", d.anim.get_animation_list())
	await get_tree().create_timer(1.5).timeout
	d.global_position = p
	for v in [["idle", 0.2], ["walk", 0.3], ["run", 0.3], ["attack", 0.3], ["attack", 0.5], ["attack2", 0.38], ["attack2", 0.5], ["dead", 1.0]]:
		_pose(d.anim, v[0], v[1])
		await _pic(p + Vector3(0, 0.8, 0), 3.6)
	_pose(d.anim, "idle", 0.2)
	await _pic(p + Vector3(0, 1.42, -0.05), 1.1, 0.35)
	d.visible = false
	var r: Node3D = preload("res://scripts/player_shadow.gd").new()
	main.add_child(r)
	r.set_process(false)
	r._make_figure()
	r.global_position = p
	r.rotation.y = PI
	print("TEST spieler clips ", r.anim.get_animation_list())
	for v in [["idle", 0.2, "", ""], ["walk", 0.3, "iron_sword", ""], ["run", 0.3, "iron_axe", ""], ["idle", 0.0, "iron_pickaxe", "mine0.7"], ["idle", 0.0, "iron_pickaxe", "mine0.0"], ["idle", 0.0, "iron_axe", "chop0.7"], ["idle", 0.0, "bow", "aim"], ["idle", 0.0, "crossbow", "aim"], ["idle", 0.0, "bow", ""], ["dead", 0.5, "", ""], ["dead", 1.0, "", ""]]:
		r.item = v[2]
		r._show_item()
		var act: String = v[3]
		r.pose.act = act.left(4) if act.length() > 4 else ""
		r.pose.phase = act.right(3).to_float()
		r.pose.aim = 1.0 if act == "aim" else 0.0
		r.pose.draw = 0.9 if act == "aim" and v[2] == "bow" else 0.3
		_pose(r.anim, v[0], v[1])
		await get_tree().create_timer(0.7).timeout
		await _pic(p + Vector3(0, 0.9, 0), 3.6)
	r.item = ""
	r._show_item()
	_pose(r.anim, "idle", 0.2)
	await get_tree().create_timer(0.5).timeout
	await _pic(p + Vector3(0, 1.66, -0.03), 1.1, 0.35)
	var out := Image.create(480 * 6, 480 * 4, false, Image.FORMAT_RGB8)
	for i in pics.size():
		out.blit_rect(pics[i], Rect2i(0, 0, 480, 480), Vector2i(i % 6 * 480, i / 6 * 480))
	out.save_png(OS.get_environment("SHOT_DIR") + "/figures.png")
	print("TEST DONE")
	get_tree().quit()
