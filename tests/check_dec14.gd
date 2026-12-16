extends Node
## Magietisch weg, Handwerker-Sperre, Werkstatt-Hitbox nach Modell, Wartplätze ohne Händlerplatz, Namensschild, neue Symbole am Boden.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	await get_tree().create_timer(1.0).timeout
	main.pause_menu._unlock_all()
	var hud = main.player.hud
	print("TEST magic_table in menu=", hud._in_menu(Game.BLUEPRINTS.magic_table, "magic_table"))
	# Handwerker: Sperre gilt, Werkstatt-Zuweisung nicht
	var c1 := Vector3i(-14, 0, 14)
	c1.y = main.anchor_height("sawmill", c1)
	main.place_structure("sawmill", c1, 0)
	var saw = main.structures[c1]
	var w = main.spawn_worker("Hans", {"accuracy": 5, "speed": 9, "wood": 5, "stone": 5, "farm": 2, "craft": 10})
	w.set_job("craft", true, true)
	print("TEST craft->wood allowed=", w.set_job("wood", true, true), " job=", w.job)
	print("TEST craft->saw allowed=", w.set_job("saw", true, true), " job=", w.job)
	var tri := 0
	var box_on := 0
	for ch in saw.get_children():
		if ch is CollisionShape3D and not ch.disabled:
			if ch.shape is ConcavePolygonShape3D:
				tri += 1
			else:
				box_on += 1
	print("TEST sawmill trimesh=", tri, " boxes=", box_on)
	# Wartplätze: Händler da -> keiner auf seinem Platz
	main._spawn_merchant(true)
	var m: Node3D = main.get_node("Haendler")
	var bad := 0
	for i in 8:
		var ww = main.spawn_worker("W%d" % i, {"accuracy": 5, "speed": 5, "wood": 5, "stone": 5, "farm": 2, "craft": 2}, true)
		if Vector2(ww.idle_spot.x - m.position.x, ww.idle_spot.z - m.position.z).length() < 1.2:
			bad += 1
	print("TEST idle spots on merchant=", bad, " label=", m.name_label.modulate, " nodepth=", m.name_label.no_depth_test)
	# neue Symbole am Boden
	var ids := ["nail", "fire_arrow", "fur_helmet", "fur_legs", "copper_armor", "copper_boots"]
	var items := {}
	for id in ids:
		items[id] = 1
		print("TEST icon ", id, " ok=", hud.model_icon(id) != null)
	var p: Node3D = main.player
	main.drop_items(p.global_position + p.global_transform.basis.z * -2.0, items)
	await get_tree().create_timer(2.0).timeout
	var cam: Camera3D = get_viewport().get_camera_3d()
	cam.global_position = p.global_position + Vector3(0, 2.2, 0) + p.global_transform.basis.z * -0.2
	cam.look_at(p.global_position + p.global_transform.basis.z * -2.0)
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/d14_drops.png")
	cam.global_position = m.global_position + Vector3(2.5, 2.4, 3.5)
	cam.look_at(m.global_position + Vector3.UP * 1.2)
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/d14_merchant.png")
	print("TEST DONE")
	get_tree().quit()
