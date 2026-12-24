extends Node
## Große Höhle (BD_PART 0/1): Tageslicht durch die Decke, Lianenvorhänge, Fledermäuse hängend und fliegend.
var m
var cam: Camera3D
var part := OS.get_environment("BD_PART")


func secs(t: float) -> void:
	await get_tree().create_timer(t).timeout


func shot(n: String, from: Vector3, at: Vector3, wait := 0.9) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP if absf((at - from).normalized().y) < 0.97 else Vector3.RIGHT)
	await secs(wait)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_cl%s_%s.jpg" % [part, n])
	print("TEST ", n, " fps ", Engine.get_frames_per_second())


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	m = load("res://main.tscn").instantiate()
	add_child(m)
	cam = Camera3D.new()
	cam.fov = 80
	add_child(cam)
	await secs(2.0)
	m.hour = 12.0
	var bc = m.bigcave
	bc._settle()
	var i := int(part)
	bc._build(i)
	bc.enter(i)
	await secs(2.5)
	m.player.hp = 1e7
	m.player.set_physics_process(false)
	cam.current = true
	var root: Node3D = bc.sites[i].node
	var P: Dictionary = bc.sites[i].pts
	for k in ["wood", "mid", "lake"]:
		var c: Vector3 = P["P_" + k]
		m.player.global_position = c + Vector3.UP * 0.3
		await shot(k, c + Vector3(5.5, 1.8, 5.5), c + Vector3.UP * 2.6)
	var spots := root.get_children().filter(func(o): return o is SpotLight3D and o.distance_fade_enabled)
	print("TEST Löcher ", spots.size())
	if spots.size() > 0:
		var s: Vector3 = spots[0].global_position
		await shot("loch", Vector3(s.x + 2.4, P.P_wood.y + 1.7, s.z + 0.5), s)
	for k in ["f1:f2", "n1:n2", "m0:m1", "lk0:lk1", "grot0:grot"]:
		var q: PackedStringArray = k.split(":")
		var a: Vector3 = P["P_" + q[0]]
		var b: Vector3 = P["P_" + q[1]]
		var d := (b - a).normalized()
		m.player.global_position = a - d * 4.0
		await shot("v_" + q[0], a - d * 3.2 + Vector3.UP * 1.7, a + d * 2.0 + Vector3.UP * 1.5)
	var bats := root.get_children().filter(func(o): return o is MultiMeshInstance3D and "roost" in o)
	print("TEST Pulke ", bats.size(), " ", bats.map(func(o): return [o.roost.size(), snappedf(o.room, 0.1)]))
	var b: Node3D = bats[1]
	m.player.global_position = P.P_start
	await secs(0.3)
	await shot("bat_ruhe", b.to_global(b.roost[0].origin) + Vector3(0.7, -0.35, 0.7), b.to_global(b.roost[0].origin))
	var g := b.global_position + Vector3.DOWN * 5.0
	m.player.global_position = g
	await shot("bat_flug", b.global_position + Vector3(0.6, -2.4, 0.6), b.global_position + Vector3(-1.5, -1.0, -1.5), 2.6)
	m.hour = 23.5
	await secs(2.2)
	await shot("nacht", P.P_wood + Vector3(5.5, 1.8, 5.5), P.P_wood + Vector3.UP * 2.6)
	m.player.global_position = P.P_start
	await secs(15.0)
	print("TEST wieder ruhig ", b._t < 0.0)
	print("TEST DONE")
	get_tree().quit()
