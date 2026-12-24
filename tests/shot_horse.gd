extends Node3D
## Pferd von der Seite in allen Haltungen: s_pf.jpg
const Gait := preload("res://scripts/horse_gait.gd")


func _ready() -> void:
	var e := WorldEnvironment.new()
	e.environment = Environment.new()
	e.environment.background_mode = Environment.BG_COLOR
	e.environment.background_color = Color(0.55, 0.63, 0.7)
	e.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	add_child(e)
	var l := DirectionalLight3D.new()
	l.rotation = Vector3(-0.8, 0.6, 0)
	l.shadow_enabled = true
	add_child(l)
	var fl := MeshInstance3D.new()
	fl.mesh = PlaneMesh.new()
	fl.mesh.size = Vector2(60, 60)
	add_child(fl)
	var set_ := [["stand", 0.0, {}], ["grasen", 0.0, {"graze": 1.0}], ["schaut", 0.0, {"look": 0.6, "alert": 1.0}], ["schritt", 1.5, {}], ["schritt2", 1.5, {}], ["trab", 5.0, {}], ["trab2", 5.0, {}],
		["galopp", 11.0, {}], ["galopp2", 11.0, {}], ["galopp3", 11.0, {}], ["steigt", 0.0, {"rear": 1.0}], ["schlägt aus", 0.0, {"rear": -1.0}]]
	for i in set_.size():
		var m: Node3D = load("res://assets/models/horse.glb").instantiate()
		add_child(m)
		m.position = Vector3((i % 4) * 2.9 - 4.35, 0, -3.4 * float(i / 4))
		m.position.y = 0.0
		m.rotation.y = PI / 2
		pass
		var g := Gait.new(m.find_children("*", "Skeleton3D", true, false)[0])
		g.clock = 2.0
		g.phase = 0.0
		for k in set_[i][2]:
			g.set(k, set_[i][2][k])
		g.tick(0.0, set_[i][1])
		g.phase = 0.33 * (i % 3)
		g.tick(0.0, set_[i][1])
		if i == 0:
			print("TEST teile ", m.find_children("*", "MeshInstance3D", true, false).map(func(x): return x.name), " knochen ", g.bone.keys())
	var c := Camera3D.new()
	add_child(c)
	c.look_at_from_position(Vector3(0, 3.6, 8.5), Vector3(0, 0.6, -3.0))
	c.fov = 46
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_pf.jpg", 0.95)
	for i in 3:   # nah: Sattel, Grasen, Kopf
		c.fov = 40
		c.look_at_from_position([Vector3(-5.6, 1.7, 3.3), Vector3(-1.45, 0.9, 3.6), Vector3(-1.6, 1.9, 1.7)][i], [Vector3(-4.4, 1.1, 0), Vector3(-1.2, 0.8, 0), Vector3(-3.4, 1.7, 0)][i])
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_pf%d.jpg" % i, 0.95)
	print("TEST DONE")
	get_tree().quit()
