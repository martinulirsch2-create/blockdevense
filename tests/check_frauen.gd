extends Node
## Frauen ohne Beruf: eigene Figur, wechselt mit dem Beruf; alle Frauennamen gibt es beim Händler. s_frauen.jpg
func _ready() -> void:
	var W := preload("res://scripts/worker.gd")
	for n in W.WOMEN:
		assert(n in preload("res://scripts/merchant.gd").NAMES, n)
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.hour = 11.0
	var ida = m.spawn_worker("Ida 12", {}, true)
	var otto = m.spawn_worker("Otto", {}, true)
	print("TEST ", ida.model_key, " ", otto.model_key)
	assert(ida.model_key == "worker_farmer" and otto.model_key == "worker_idle")
	for j in ["wood", "craft", "pitch", ""]:
		ida.set_job(j, true)
		await get_tree().create_timer(0.3).timeout
		print("TEST ", j, " ", ida.model_key)
	assert(ida.model_key == "worker_farmer")
	for n in m.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	otto.global_position = ida.global_position + Vector3(1, 0, 0)
	await get_tree().create_timer(1.0).timeout
	cam.global_position = ida.global_position + Vector3(0.5, 1.6, 3)
	cam.look_at(ida.global_position + Vector3(0.5, 1, 0))
	await get_tree().create_timer(0.4).timeout
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_frauen.jpg")
	print("TEST DONE")
	get_tree().quit()
