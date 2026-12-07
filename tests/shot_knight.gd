extends Node
## Bildschirmfoto: Schwarzer Ritter (Boss) stehend, gehend, schlagend und der sitzende Junge am Lagerfeuer (nicht headless).
## SHOT_DIR = Zielordner.

func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	var p = main.player
	var fwd: Vector3 = -p.global_transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)
	var ks := []
	for i in 3:
		var pos: Vector3 = p.global_position + fwd * 8.0 + right * (i - 1) * 3.0
		pos.y = main.h_at(floori(pos.x), floori(pos.z)) + 0.2
		var e = main._spawn_enemy("dark_knight", pos)
		e.set_physics_process(false)
		e.global_position = pos
		e.look_at(p.global_position * Vector3(1, 0, 1) + Vector3(0, pos.y, 0), Vector3.UP, true)
		ks.append(e)
	print("TEST boss=", ks[0].is_in_group("bosses"), " hp=", ks[0].hp)
	ks[1].rotation.y += PI / 2
	for i in 3:
		ks[i].anim.play(["idle", "walk", "attack"][i])
		ks[i].anim.seek([0.0, 0.3, 0.3][i], true)
		ks[i].anim.pause()
	p.cam.rotation.x = -0.1
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/knight.png")
	for e in ks:
		e.queue_free()
	var boy: Node3D = main.get_node("Camp/Junge")
	p.global_position = boy.global_position + Vector3(0, 1.5, 3.5)
	p.look_at(boy.global_position + Vector3(0, 0.6, 0))
	p.rotation.x = 0
	p.cam.rotation.x = -0.15
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/camp_boy.png")
	print("TEST DONE")
	get_tree().quit()
