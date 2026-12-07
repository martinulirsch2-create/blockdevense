extends Node
## Bildschirmfotos: Baumschatten auf dem Boden (Streifen? Lücken?). SHOT_DIR = Zielordner.
## SHADOW_TRY = "normal_bias,bias" zum Ausprobieren.
var dir := ""

func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = main.player
	p.set_physics_process(false)
	var best: Node3D = null
	for t in get_tree().get_nodes_in_group("harvest_wood"):
		if best == null or t.global_position.length() < best.global_position.length():
			best = t
	var tr := OS.get_environment("SHADOW_TRY")
	if tr != "":
		var v := tr.split(",")
		main.sun.shadow_normal_bias = float(v[0])
		main.sun.shadow_bias = float(v[1])
	for hr in [9.0, 17.5]:
		main.hour = hr
		main._update_daylight()
		var c: Vector3 = best.global_position
		var sd: Vector3 = main.sun.global_transform.basis.z   # zur Sonne hin
		var away := -Vector3(sd.x, 0, sd.z).normalized()
		var ground := c + away * 3.0
		var side := away.cross(Vector3.UP)
		p.global_position = ground + side * 9.0 + Vector3(0, 4.5, 0)
		p.look_at(ground + Vector3(0, 1.5, 0))
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png("%s/shadow_%s_%d.png" % [dir, tr.replace(",", "_"), int(hr)])
	get_tree().quit()
