extends Node
## Abbau-Effekte je Material nebeneinander in der Luft: Holz, Stein (Eisen), Eisenerz, Erde.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 11.0
	main.player.set_physics_process(false)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	var fx := preload("res://scripts/fx.gd")
	var base: Vector3 = main.player.global_position + Vector3(0, 6.0, 0)
	cam.global_position = base + Vector3(0, 0.3, 3.2)
	cam.look_at(base)
	var mats := ["wood", "stone", "iron", "dirt"]
	for i in mats.size():
		fx.mine_hit(main, base + Vector3((i - 1.5) * 1.1, 0, 0), mats[i], true, mats[i] == "stone")
	await get_tree().create_timer(0.12).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/minefx_all.png")
	await get_tree().create_timer(0.35).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/minefx_all_late.png")
	print("TEST DONE")
	get_tree().quit()
