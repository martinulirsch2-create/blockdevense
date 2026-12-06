extends Node
## Bogen-Haltung in mehreren Phasen fotografieren.
var dir := ""
var main: Node3D


func _shot(name: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 12.0
	var p = main.player
	Game.add_item("bow", 1)
	Game.add_item("arrow", 10)
	Game.put_in_hotbar("bow")
	p.global_position = Vector3(0.5, main.h_at(0, 6) + 0.2, 6.5)
	p.rotation.y = 0.0
	p.cam.rotation.x = 0.05
	await _shot("bow_0_idle", 0.6)
	Input.action_press("attack")
	p._attack()
	await _shot("bow_1_third", 0.3)
	await _shot("bow_2_full", 0.9)
	Input.action_release("attack")
	await _shot("bow_3_after", 0.15)
	await _shot("bow_4_later", 0.8)
	get_tree().quit()
