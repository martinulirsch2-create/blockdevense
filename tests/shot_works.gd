extends Node
## Bergwerk und Schatzkammer der großen Höhle aus der Nähe (BD_PART = Höhle): Gleise, Förderschacht, Gerüst mit Rampe, Goldberge.
var m
var cam: Camera3D
var n := 0


func pic(from: Vector3, at: Vector3) -> void:
	cam.look_at_from_position(from, at)
	m.player.global_position = from - Vector3.UP * 1.4
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_wk_%d.jpg" % n, 0.92)
	n += 1


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	cam = Camera3D.new()
	cam.fov = 75
	add_child(cam)
	await get_tree().create_timer(2.0).timeout
	m.bigcave.set_process(false)
	for x in m.find_children("*", "CanvasLayer", true, false):
		x.visible = false
	var bc = m.bigcave
	bc._settle()
	var i := OS.get_environment("BD_PART").to_int()
	bc._build(i)
	bc.enter(i)
	await get_tree().create_timer(1.5).timeout
	m.player.set_physics_process(false)
	cam.current = true
	var P: Dictionary = bc.sites[i].pts
	var root: Node3D = bc.sites[i].node
	var spots := {}
	for c in root.get_children():
		for g in c.get_children():
			if g is MeshInstance3D and g.mesh is ArrayMesh and c is Node3D and not c is MeshInstance3D:
				if g.mesh == preload("res://scripts/dungeon_deco.gd")._mats.get("cave_hoist"):
					spots.hoist = c
		if c.has_meta("scaffold"):
			spots.scaffold = c
	print("TEST Stellen ", spots.keys())
	var mid: Vector3 = P.P_mine
	await pic(mid + Vector3.UP * 5.0, P.P_m3)
	if spots.has("hoist"):
		var h: Vector3 = spots.hoist.global_position
		await pic(h + (mid - h).normalized() * 4.2 + Vector3.UP * 1.7, h + Vector3.UP * 1.5)
	if spots.has("scaffold"):
		var s: Node3D = spots.scaffold
		await pic(s.global_transform * Vector3(2.0, 1.8, 6.5), s.global_position + Vector3.UP * 1.6)
		# die Rampe zu Fuß hinauf
		var b := CharacterBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = CapsuleShape3D.new()
		cs.shape.radius = 0.35
		cs.shape.height = 1.7
		cs.position.y = 0.85
		b.add_child(cs)
		b.floor_max_angle = deg_to_rad(50)
		add_child(b)
		b.global_position = s.global_transform * Vector3(6.7 * s.get_meta("scaffold"), 0.6, 0.1)
		for k in 240:
			await get_tree().physics_frame
			var d: Vector3 = s.global_transform.basis * Vector3(-3.0 * s.get_meta("scaffold"), 0, 0)
			b.velocity = Vector3(d.x, b.velocity.y - 0.25, d.z) if (s.global_transform.affine_inverse() * b.global_position).x * s.get_meta("scaffold") > 0.5 else Vector3(0, b.velocity.y - 0.25, 0)
			b.move_and_slide()
		print("TEST oben ", s.global_transform.affine_inverse() * b.global_position)
	var ch: Vector3 = P.X_vault
	var v: Vector3 = P.P_vault
	await pic(v + (v - ch).normalized() * 2.0 + Vector3.UP * 1.9, ch + Vector3.UP * 0.8)
	await pic(ch + (v - ch).normalized() * 2.4 + Vector3.UP * 1.6, ch + Vector3.UP * 0.6)
	await pic(ch + Vector3.UP * 2.2, v + Vector3.UP * 1.0)
	print("TEST DONE")
	get_tree().quit()
