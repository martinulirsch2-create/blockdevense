extends Node
## Sichtbarer Test: Ork mit Keule, Burg-Spitzpfähle (verletzen Spieler), Feindlager mit
## Palisade + Bogentürmen, baubare Spitzpfähle zerbrechen in Stufen. SHOT_DIR = Zielordner.

var dir := ""


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	var p = main.player
	# Feindlager
	p.set_physics_process(false)
	var cp: Dictionary = main.camps[2]
	var cc := Vector3(cp.center.x + 0.5, cp.h, cp.center.y + 0.5)
	var o := -Vector3(cc.x, 0, cc.z).normalized()
	p.global_position = cc + o * 22.0 + Vector3.UP * 3.0
	await get_tree().create_timer(0.5).timeout
	p.cam.global_position = cc + o * 15.0 + Vector3(-o.z, 0, o.x) * 7.0 + Vector3.UP * 8.0
	p.cam.look_at(cc)
	await get_tree().create_timer(1.0).timeout
	_shot("camp")
	# Ork mit Keule aus der Nähe
	var base: Vector3 = main.player_spawn if "player_spawn" in main else Vector3(0, main.h_at(0, 6) , 6)
	var orc = main._spawn_enemy("orc", Vector3(0.5, main.h_at(0, 12) + 0.3, 12.5))
	orc.set_physics_process(false)
	p.global_position = Vector3(0.5, main.h_at(0, 9) + 1.0, 9.5)
	p.cam.global_position = Vector3(1.4, main.h_at(0, 12) + 1.7, 14.6)
	p.cam.look_at(orc.global_position + Vector3.UP * 1.0)
	await get_tree().create_timer(0.6).timeout
	_shot("orc_club")
	orc.free()
	# Burg-Spitzpfähle: Spieler läuft hinein
	var traps := []
	for ch in main.get_children():
		if ch.get_script() == preload("res://scripts/spike_trap.gd"):
			traps.append(ch)
	print("TEST castle traps ", traps.size())
	var t: Node3D = traps[3]
	p.set_physics_process(true)
	var hp0: float = p.hp
	p.global_position = t.global_position + Vector3.UP * 0.6
	for i in 6:
		await get_tree().physics_frame
	print("TEST castle trap player hp ", int(hp0), " -> ", int(p.hp), " slow=", p.tar_slow > 0.0, " uses=", t.uses)
	p.set_physics_process(false)
	p.global_position = t.global_position + Vector3(0, 3, 4)
	p.cam.global_position = t.global_position + Vector3(2.0, 1.6, 2.0)
	p.cam.look_at(t.global_position + Vector3.UP * 0.3)
	await get_tree().create_timer(0.3).timeout
	_shot("castle_spikes")
	# baubare Spitzpfähle: Orks laufen nacheinander hinein
	var cell := Vector3i(0, main.h_at(0, -13), -13)
	main.place_structure("spikes", cell, 0)
	var sp = main.structures[cell]
	var spos: Vector3 = sp.global_position
	p.global_position = spos + Vector3(0, 2, 5)
	p.cam.global_position = spos + Vector3(1.6, 1.3, 1.6)
	p.cam.look_at(spos + Vector3.UP * 0.3)
	for n in 6:
		var e = main._spawn_enemy("orc", spos + Vector3(0, 0.3, 0))
		e.set_physics_process(false)
		var ehp: float = e.hp
		for i in 4:
			await get_tree().physics_frame
		var alive := is_instance_valid(sp)
		print("TEST spikes hit ", n + 1, " orc hp ", int(ehp), " -> ", int(e.hp), " slowed=", e.slowed > 0.0, " spikes hp=", int(sp.hp) if alive else -1)
		e.free()
		await get_tree().physics_frame
		if n == 1 or n == 3:
			await get_tree().create_timer(0.3).timeout
			_shot("spikes_hit%d" % (n + 1))
		if not alive:
			break
	await get_tree().create_timer(0.3).timeout
	_shot("spikes_broken")
	print("TEST DONE")
	get_tree().quit()


func _shot(name: String) -> void:
	if dir != "":
		get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")
