extends Node
## Schatten dürfen nicht flimmern: Kamera steht still, Zeit läuft; Bilder hintereinander vergleichen.
func _diff(a: Image, b: Image) -> float:
	var n := 0
	var d := 0.0
	for y in range(0, a.get_height(), 4):
		for x in range(0, a.get_width(), 4):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			d += absf(ca.v - cb.v)
			n += 1
	return d / n * 100.0


func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.hour = 9.0
	main.player.set_physics_process(false)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	cam.global_position = Vector3(6, main.CAMP_H + 6, 10)
	cam.look_at(Vector3(0, main.CAMP_H, 0))
	await get_tree().create_timer(1.0).timeout
	var prev := get_viewport().get_texture().get_image()
	var changes := []
	var rots := {}
	for i in 8:
		await get_tree().create_timer(0.5).timeout
		var img := get_viewport().get_texture().get_image()
		changes.append(snappedf(_diff(prev, img), 0.01))
		rots[str(main.sun.rotation)] = true
		prev = img
	img_save(prev, dir + "/shadow_check.png")
	print("TEST shadow frame_change%=", changes, " sun_steps=", rots.size(), " atlas_bias=", main.sun.shadow_normal_bias)
	print("TEST DONE")
	get_tree().quit()


func img_save(i: Image, p: String) -> void:
	i.save_png(p)
