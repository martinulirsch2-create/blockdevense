extends Node
var m


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func pic(n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_ph_%s.jpg" % n, 0.93)


var checker := false


func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	await wait(2.0)
	Net.my_name = "Gast"
	Net.join("127.0.0.1")


func _check() -> void:
	while true:
		await wait(0.5)
		m = get_tree().current_scene
		if m and m.has_method("save_data") and m.player:
			break
	await wait(3.0)
	var hs = m.herds
	print("TEST j Pferde ", hs.all.size())
	var p = m.player
	p.hp = 1.0e6
	p.hud._pick_class("krieger")
	p.set_physics_process(false)
	var ids: Array = hs.all.keys()
	ids.sort()
	var a: Node3D = hs.all[ids[0]]
	var cam := Camera3D.new()
	cam.fov = 55
	cam.far = 700
	m.add_child(cam)
	cam.current = true
	p.global_position = a.global_position + Vector3(3, 0.5, 12)
	for i in 300:
		await wait(0.1)
		if a.rider:
			break
	print("TEST j Host sitzt ", a.rider != null, " zahm ", a.tame, " ", hs.all.values().filter(func(h): return h.herd == 0).map(func(h): return [h.id, Vector3i(h.global_position), h.mood]))
	await wait(1.5)
	for k in 3:
		var s: Vector3 = a.global_transform.basis.x * (1.0 if k != 1 else -0.4) + a.global_transform.basis.z * (0.3 if k != 1 else 1.0)
		cam.look_at_from_position(a.global_position + s * 4.2 + Vector3.UP * 1.7, a.global_position + Vector3.UP * 1.3 + a.global_transform.basis.z * a.v * 0.05)
		await pic("host%d" % k)
		await wait(1.0)
	print("TEST j Tempo Host ", snappedf(a.v, 0.1), " Ort ", a.global_position.snappedf(0.1))
	for i in 100:
		await wait(0.1)
		if a.rider == null:
			break
	var foes: Array = m.get_children().filter(func(e): return e.get("puppet") == true and e.get("mount") != null)
	await wait(1.5)
	print("TEST j Gegner ", get_tree().get_nodes_in_group("enemies").filter(func(e): return e.kind == "orc").map(func(e): return [Vector3i(e.global_position), e.puppet, e.mount != null, e.hp]))
	print("TEST j berittene Gegner ", foes.map(func(e): return [e.kind, e.puppet, e.mount.coat, snappedf(e.mount.v, 0.1), snappedf(e.model.position.y, 0.01)]))
	if foes:
		var e: Node3D = foes[0]
		for k in 3:
			cam.look_at_from_position(e.global_position + e.global_transform.basis.x * 5.0 + e.global_transform.basis.z * 2.0 + Vector3.UP * 1.9, e.global_position + Vector3.UP * 1.4)
			await pic("foe%d" % k)
			await wait(0.7)
		await wait(4.0)
		for q in 150:
			if not is_instance_valid(e) or e.mount == null:
				break
			await wait(0.1)
		await wait(1.0)
		print("TEST j nach dem Sturz: zu Pferd ", is_instance_valid(e) and e.mount != null, " Höhe ", snappedf(e.model.position.y, 0.01) if is_instance_valid(e) else -1.0)
	await wait(1.0)
	var b: Node3D = hs.all[ids[1]]
	Game.inventory["carrot"] = 9
	Game.hotbar[0] = "carrot"
	p._select(0) if p.has_method("_select") else null
	p.global_position = b.global_position + b.global_transform.basis.z * 1.8 + Vector3.UP * 0.2
	for i in 3:
		b.interact(p)
		await wait(4.0)
	print("TEST j Vertrauen ", b.trust, " Karotten ", Game.count("carrot"))
	p.set_physics_process(true)
	b.interact(p)
	for i in 1200:
		await get_tree().physics_frame
		Input.action_release("move_left")
		Input.action_release("move_right")
		if p._buck <= 0.0 or p.horse == null:
			break
		if absf(p._sway) > 0.12:
			Input.action_press("move_left" if p._sway > 0.0 else "move_right")
	Input.action_release("move_left")
	Input.action_release("move_right")
	print("TEST j gezähmt ", b.tame, " im Sattel ", p.horse == b)
	Input.action_press("move_forward")
	await wait(3.0)
	Input.action_release("move_forward")
	await wait(2.0)
	p.dismount()
	await wait(3.0)
	print("TEST j DONE")
	get_tree().quit()
