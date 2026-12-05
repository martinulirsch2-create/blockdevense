extends Node
## Gesindehändler von vorne, der Seite und hinten fotografieren. SHOT_DIR = Zielordner.

func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.game_over = true
	main.hour = 12.0
	var p = main.player
	main.pause_menu._unlock_all()
	var m: Node3D = main.get_node("Haendler")
	var b: Basis = m.global_transform.basis
	for v in [["front", b.z], ["side", b.x], ["back", -b.z], ["diag", (b.z + b.x).normalized()]]:
		var at: Vector3 = m.global_position + v[1] * 4.5
		p.global_position = Vector3(at.x, m.global_position.y + 0.2, at.z)
		p.look_at(Vector3(m.global_position.x, p.global_position.y, m.global_position.z))
		p.cam.rotation.x = -0.05
		await get_tree().create_timer(0.8).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/merchant_%s.png" % v[0])
	get_tree().quit()
