extends Node
## Neue Arbeiterfiguren je Beruf: stehend, beim Ausholen und mit Helm (nicht headless).
## SHOT_DIR = Zielordner.

var dir := ""
var main: Node3D


func _shot(name: String) -> void:
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	var p = main.player
	var jobs := ["", "wood", "stone", "cook", "fish", "warrior"]
	var ws := []
	var base := Vector3(6.5, main.h_at(6, 4) + 0.0, 4.5)
	for i in jobs.size():
		var w = main.spawn_worker("T%d" % i, {}, true)
		w.set_physics_process(false)
		w.set_job(jobs[i], true)
		w.global_position = Vector3(base.x + i * 1.3 - 3.2, main.h_at(int(base.x + i * 1.3 - 3.2), int(base.z)) , base.z)
		w.rotation.y = 0.0
		ws.append(w)
	print("TEST models=", ws.map(func(w): return w.model_key))
	p.global_position = base + Vector3(0, 1.2, 5.5)
	p.look_at(base + Vector3(0, 1.0, 0))
	p.rotation.x = 0
	p.cam.rotation.x = -0.12
	for w in ws:
		w.rotation.y = 0.0   # Gesicht zur Kamera (+Z)
	await _shot("nw_idle")
	for w in ws:
		w.pose.swing = 1.0
		w.pose.bend = 0.5
	await _shot("nw_swing")
	for w in ws:
		w.pose.swing = -0.6
	await _shot("nw_hit")
	for w in ws:
		w.pose.swing = 0.0
		w.pose.bend = 0.0
		w.rotation.y = PI / 2
	await _shot("nw_side")
	for w in ws:
		w.rotation.y = 0.0
		w.gear.head = "iron_helmet"
		w.gear.chest = "iron_chest"
		w._refresh_gear()
	await _shot("nw_armor")
	# Berufswechsel: Holzfäller wird Bauer (wieder Junge), Bauer wird Fischer
	ws[1].set_job("farm", true)
	ws[0].set_job("fish", true)
	await get_tree().process_frame
	print("TEST switch=", ws[1].model_key, ",", ws[0].model_key)
	print("TEST DONE")
	get_tree().quit()
