extends Node
## Gruft und Halle des Kristallgolems aus der Nähe (BD_PART = Höhle).
var m
var cam: Camera3D
var n := 0


func pic(from: Vector3, at: Vector3) -> void:
	cam.look_at_from_position(from, at)
	m.player.global_position = from - Vector3.UP * 1.4
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_tb_%d.jpg" % n, 0.92)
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
	print("TEST Nischen/Säulen ", root.get_meta("tomb"), " Runensteine ", root.get_meta("menhirs"))
	var c: Vector3 = P.P_crypt
	var x: Vector3 = P.X_crypt
	var d := ((x - c) * Vector3(1, 0, 1)).normalized()
	var sd := Vector3.UP.cross(d)
	await pic(c - d * 5.0 + Vector3.UP * 1.8, x + Vector3.UP * 1.0)
	await pic(c + Vector3.UP * 1.7, c + sd * 6.0 + Vector3.UP * 1.2)
	await pic(c + Vector3.UP * 1.7, c - sd * 6.0 + Vector3.UP * 1.2)
	print("TEST König ", root.has_meta("king"))
	if root.has_meta("king"):
		var k: Transform3D = root.global_transform * root.get_meta("king")
		await pic(k * Vector3(0.6, 1.9, 2.3), k * Vector3(0, 1.6, 0))
	await pic(x + Vector3.UP * 2.0, c - d * 5.0 + Vector3.UP * 0.8)
	for g in root.get_children():   # zwei Nischen aus der Nähe
		if g is MeshInstance3D and g.mesh == preload("res://scripts/dungeon_deco.gd")._mats.get("tomb_niche") or g is MeshInstance3D and g.has_meta("niche"):
			await pic(g.global_transform * Vector3(0.3, 1.5, 2.3), g.global_transform * Vector3(0, 0.95, 0))
			if n > 6:
				break
	var b: Vector3 = P.X_boss
	for a in 3:
		await pic(b + Vector3.UP * 1.8 - Vector3(cos(a * 2.09), 0, sin(a * 2.09)) * 3.0, b + Vector3(cos(a * 2.09), 0.12, sin(a * 2.09)) * 10.0)
	print("TEST DONE")
	get_tree().quit()
