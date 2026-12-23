extends Node
## Trefferkästen über den Figuren (Bilder) und Probe: Pfeil auf Kopf, knapp daneben, zwischen die Beine.
var main
var p
var cam: Camera3D
var dir := OS.get_environment("SHOT_DIR")


func _show(who: Node3D) -> void:
	if not who.has_node("HitBody"):
		print("TEST FEHLER ohne Kästen ", who.get("kind"))
		return
	for q in who.get_node("HitBody").parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = q[3] * 2.0
		var m := StandardMaterial3D.new()
		m.albedo_color = {"head": Color(1, 0.2, 0.1, 0.35), "legs": Color(0.2, 0.5, 1, 0.35)}.get(q[4], Color(0.2, 1, 0.3, 0.35))
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.material = m
		mi.mesh = bm
		main.add_child(mi)
		mi.global_transform = q[5]
		mi.add_to_group("hitshow")


func _ready() -> void:
	Game.reset()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	p = main.player
	p.set_physics_process(false)
	main.hour = 11.0
	main.trickle_timer = 1e9
	cam = Camera3D.new()
	cam.fov = 45
	add_child(cam)
	cam.current = true
	var rows := [["orc", "wolf", "spider", "skeleton", "troll", "bear"], ["dwarf", "cultist", "wraith", "golem", "rat", "witch"], ["dark_knight", "king", "orc_archer", "skeleton_small", "r0_warrior", "r0_king"], ["deer", "rabbit", "sheep", "chicken"]]
	var y: float = 60.0
	var floor_ := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	fs.shape = BoxShape3D.new()
	fs.shape.size = Vector3(80, 1, 80)
	floor_.add_child(fs)
	main.add_child(floor_)
	floor_.global_position = Vector3(0, y - 0.5, 0)
	for r in rows.size():
		var made := []
		var x := -8.0
		for k in rows[r]:
			var e
			if r == 3:
				e = load("res://scripts/animal.gd").new()
				e.setup(k)
				main.add_child(e)
				e.global_position = Vector3(x * 0.4, y, 0)
			else:
				e = main._spawn_enemy(k, Vector3(x, y, 0))
			e.set_physics_process(false)
			e.global_position.y = y + 0.02
			e.rotation.y = 0.9
			made.append(e)
			x += 3.2 if r < 3 else 2.4
		cam.global_position = Vector3(0, y + 2.6, 14 if r < 3 else 5)
		cam.look_at(Vector3(0, y + 1.2, 0))
		p.global_position = Vector3(0, y, 12)
		await get_tree().create_timer(0.7).timeout
		for e in made:
			_show(e)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(dir + "/z_hit%d.jpg" % r, 0.92)
		get_tree().call_group("hitshow", "free")
		if r == 0 or r == 3:
			await _arrows(made[0])
		for e in made:
			if is_instance_valid(e):
				e.free()
		await get_tree().process_frame
	print("TEST DONE")
	get_tree().quit()


func _arrows(e) -> void:
	var hb = e.get_node("HitBody")
	var space: PhysicsDirectSpaceState3D = e.get_world_3d().direct_space_state
	var head = (hb.parts.filter(func(q): return q[4] == "head") + hb.parts.filter(func(q): return hb.sk.get_bone_name(q[0]).ends_with("Spine1")))[0]
	for t in [["Kopf", head[5].origin, true], ["neben dem Kopf", head[5].origin + Vector3(0.75, 0.15, 0) if e.is_in_group("enemies") else head[5].origin + Vector3(0, 0.6, 0), false]]:
		e.hp = 500.0
		var q := PhysicsRayQueryParameters3D.create(t[1] + Vector3(0, 0, 3), t[1] - Vector3(0, 0, 3), 512)
		print("TEST kasten ", head[5], " halb ", head[3], " ist ", PhysicsServer3D.body_get_state(head[2], PhysicsServer3D.BODY_STATE_TRANSFORM), " formen ", PhysicsServer3D.body_get_shape_count(head[2]))
		print("TEST strahl ", t[1], " ", space.intersect_ray(q), " teile ", hb.parts.size(), " layer ", PhysicsServer3D.body_get_collision_layer(hb.parts[0][2]), " raum ", PhysicsServer3D.body_get_space(hb.parts[0][2]) == e.get_world_3d().space)
		var a = Area3D.new()
		a.set_script(load("res://scripts/projectile.gd"))
		a.hit_enemies = true
		a.source = p
		var from: Vector3 = t[1] + Vector3(0, 0, 9)
		main.add_child(a)
		a.setup(from, t[1], 45.0, 10.0, Color(0.6, 0.5, 0.3), 0.05, false)
		await get_tree().create_timer(0.5).timeout
		print("TEST ", "OK" if (e.hp < 500.0) == t[2] else "FEHLER", " Pfeil ", t[0], " an ", e.kind, " Schaden ", 500.0 - e.hp)
