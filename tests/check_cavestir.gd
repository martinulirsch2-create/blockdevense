extends Node
## Lose Zapfen (knirschen, fallen, treffen) und Leuchtpilze in der großen Höhle. Bilder s_st_*.jpg
var m
var cam: Camera3D


func secs(t: float) -> void:
	await get_tree().create_timer(t).timeout


func shot(n: String) -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_st_%s.jpg" % n, 0.92)


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	cam = Camera3D.new()
	cam.fov = 75
	add_child(cam)
	await secs(2.0)
	m.autosave_t = -1e9
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	var bc = m.bigcave
	bc._settle()
	var no := int(OS.get_environment("BD_PART"))
	bc._build(no)
	bc.enter(no)
	await secs(2.5)
	var p = m.player
	p.hp = 1000.0
	p.set_physics_process(false)
	p.visible = false
	cam.current = true
	var st = bc.sites[no].stir
	print("TEST Zapfen ", st.rocks.size(), " Pilze ", st.shrooms.size(), " Höhen ", st.rocks.map(func(r): return snappedf(r.top.y - r.floor, 0.1)))
	var r: Dictionary = st.rocks[0]
	var at := Vector3(r.top.x, r.floor, r.top.z)
	cam.global_position = at + Vector3(2.4, 1.3, 2.4)
	cam.look_at(at + Vector3.UP * (r.top.y - r.floor) * 0.55)
	await secs(1.0)
	await shot("0")
	p.global_position = at + Vector3(0.3, 0.05, 0.2)
	await secs(0.35)
	print("TEST knirscht ", r.state == 1)
	while r.state == 1:
		await get_tree().physics_frame
	await secs(0.25)
	await shot("1")
	while r.state == 2:
		await get_tree().physics_frame
	await secs(0.12)
	await shot("2")
	print("TEST getroffen ", 1000.0 - p.hp, " weg ", not r.n.visible)
	var r2: Dictionary = st.rocks[1]   # wer weitergeht, wird nicht getroffen
	var hp: float = p.hp
	p.global_position = Vector3(r2.top.x + 1.5, r2.floor + 0.05, r2.top.z)
	await secs(0.3)
	p.global_position.x += 2.0
	await secs(2.5)
	print("TEST ausgewichen ", p.hp == hp, " verloren ", snappedf(hp - p.hp, 0.1), " Abstand ", snappedf(Vector2(p.global_position.x - r2.top.x, p.global_position.z - r2.top.z).length(), 0.1), " Zustand ", r2.state,
		" Gegner nah ", get_tree().get_nodes_in_group("enemies").filter(func(e): return e.global_position.distance_to(p.global_position) < 8.0).map(func(e): return [e.type if "type" in e else e.name, snappedf(e.global_position.distance_to(p.global_position), 0.1)]),
		" andere Zapfen ", st.rocks.map(func(q): return q.state))
	var s: Dictionary = st.shrooms[0]
	var q: Vector3 = s.n.global_position
	cam.global_position = q + Vector3(1.8, 1.1, 1.8)
	cam.look_at(q + Vector3.UP * 0.4)
	await secs(1.0)
	await shot("3")
	p.global_position = q + Vector3(0.8, 0, 0)
	await secs(0.3)
	await shot("4")
	var w: Vector3 = bc.sites[no].pts.P_wood
	cam.global_position = w + Vector3(5.0, 1.7, 5.0)
	cam.look_at(w + Vector3.UP * 1.2)
	await secs(1.0)
	await shot("5")
	print("TEST Pilz ", s.t > 0.0, " fps ", Engine.get_frames_per_second())
	get_tree().quit()
