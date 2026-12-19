extends Node
## Holzfäller und Steinhauer arbeiten wirklich: Abstand, Takt und Bilderfolge eines Schlags. Dazu Gegner mit neuem Rig beim Angriff.
var dir := ""


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.hour = 11.0
	main.trickle_timer = 9999.0
	main.player.set_physics_process(false)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	main.place_structure("storage", Vector3i(5, main.h_at(5, 4), 4), 0)
	var cam := Camera3D.new()
	cam.fov = 40.0
	main.add_child(cam)
	cam.current = true
	for job in ["wood", "stone"]:
		var w = main.spawn_worker("A", {}, true)
		w.gear.tool = "axe" if job == "wood" else "pickaxe"
		w.set_job(job, true)
		var near: Node3D = null
		for r in get_tree().get_nodes_in_group("harvest_" + job):
			if r.get("hp") and r.hp > 0 and (near == null or r.global_position.length() < near.global_position.length()):
				near = r
		w.area = {"circle": Vector2(near.global_position.x, near.global_position.z), "r": 12.0}
		w.hunger = 100.0
		w.thirst = 100.0
		var t := 0.0
		while t < 25.0 and w.pose.act == "":
			await get_tree().create_timer(0.1).timeout
			t += 0.1
		if w.pose.act == "":
			print("TEST ", job, " started no work: ", w.activity())
			w.free()
			continue
		await get_tree().create_timer(1.0).timeout
		var tp: Vector3 = w.target.global_position
		print("TEST ", job, " act=", w.pose.act, " dist=", snappedf(Vector2(tp.x - w.global_position.x, tp.z - w.global_position.z).length(), 0.01), " blows=", w._act_n, " rate=", snappedf(w._act_rate, 0.01))
		var sidev: Vector3 = w.global_transform.basis.x * -2.6 + w.global_transform.basis.z * 0.7
		cam.global_position = w.global_position + sidev + Vector3.UP * 1.6
		cam.look_at(w.global_position + w.global_transform.basis.z * 0.6 + Vector3.UP * 1.0)
		for i in 8:
			var want: float = [0.02, 0.15, 0.3, 0.5, 0.7, 0.85, 0.93, 0.99][i]
			var g := 0
			while g < 400 and is_instance_valid(w) and not (w.pose.act != "" and absf(w.pose.phase - want) < 0.02):
				await get_tree().process_frame
				g += 1
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(dir + "/chop_%s_%d.png" % [job, i])
		w.free()
	var fy := 60.0
	var fl := MeshInstance3D.new()
	fl.mesh = PlaneMesh.new()
	fl.mesh.size = Vector2(60, 60)
	fl.material_override = StandardMaterial3D.new()
	fl.material_override.albedo_color = Color(0.3, 0.4, 0.25)
	main.add_child(fl)
	fl.global_position = Vector3(0, fy, 0)
	var x := 0.0
	var foes := []
	for k in ["orc", "chief", "dwarf", "witch", "cultist", "dark_knight", "troll"]:
		var e = main._spawn_enemy(k, Vector3(x, fy, 0.0))
		if e == null:
			print("TEST no enemy ", k)
			continue
		e.set_physics_process(false)
		e.rotation.y = -0.4
		foes.append(e)
		x += 2.6
	cam.global_position = Vector3(x / 2.0 - 1.3, fy + 2.6, 16.0)
	cam.look_at(Vector3(x / 2.0 - 1.3, fy + 1.2, 0.0))
	for a in ["walk", "attack"]:
		for e in foes:
			if e.anim and e.anim.has_animation(a):
				e.anim.play(a)
				e.anim.seek(0.38, true)
				e.anim.speed_scale = 0.0
		await get_tree().create_timer(0.4).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/foes_%s.png" % a)
	print("TEST DONE")
	get_tree().quit()
