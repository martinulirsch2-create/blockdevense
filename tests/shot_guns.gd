extends Node
## Bildschirmfoto: Kanone und Katapult (Modelle mit beweglichen Teilen) in Ruhe, gezielt und beim Wurf (nicht headless).
## SHOT_DIR = Zielordner.

func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.pause_menu._unlock_all()
	var p = main.player
	var cells := [Vector3i(10, 0, 14), Vector3i(14, 0, 14), Vector3i(18, 0, 14)]
	var ids := ["cannon", "catapult", "ballista"]
	var guns := []
	for i in 3:
		var c: Vector3i = cells[i]
		c.y = main.h_at(c.x, c.z)
		main.place_structure(ids[i], c, 0)
	for s in get_tree().get_nodes_in_group("structures"):
		if s.get("id") in ids:
			guns.append(s)
	print("TEST guns=", guns.map(func(g): return [g.id, g.head != null, g.head.get_node_or_null("Arm") != null if g.head else false]))
	p.global_position = Vector3(14, main.h_at(14, 20) + 0.5, 20.5)
	p.look_at(Vector3(14, p.global_position.y - 0.8, 14))
	p.rotation.x = 0
	p.cam.rotation.x = -0.15
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/guns_rest.png")
	for g in guns:   # schräg nach rechts oben zielen
		g._aim(Vector3(1, 0.35, -1))
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/guns_aim.png")
	for g in guns:
		g._recoil()
	await get_tree().create_timer(0.1).timeout
	for g in guns:   # Katapult: Abwurfpunkt muss bei der Schale oben am Arm liegen
		if g.id == "catapult":
			var arm: Node3D = g.head.get_node("Arm")
			var bucket: Vector3 = arm.global_transform * Vector3(0, 0.15, 1.5)
			print("TEST catapult rot=%.2f release_h=%.2f bucket_h=%.2f dist=%.2f" % [arm.rotation.x, g._muzzle().y - g.global_position.y, bucket.y - g.global_position.y, g._muzzle().distance_to(bucket)])
	await get_tree().create_timer(0.05).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/guns_fire.png")
	await get_tree().create_timer(0.7).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/guns_smoke.png")
	p.global_position = Vector3(20, main.h_at(20, 11) + 0.5, 11.5)
	p.look_at(Vector3(12, p.global_position.y - 0.8, 14.5))
	p.rotation.x = 0
	await get_tree().create_timer(2.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/guns_side.png")
	print("TEST DONE")
	get_tree().quit()
