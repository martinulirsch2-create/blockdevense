extends Node
## Hände der Ich-Ansicht ganz nah: Haut, Nägel, Griff. NUR=ids, SPAET=1 = späteres Aussehen. SHOT_DIR/nah_*.png
func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 12.0
	main.autosave_t = -1e9
	var p = main.player
	p.global_position = Vector3(3, main.h_at(3, 7) + 0.2, 7)
	p.cam.rotation.x = -0.1
	if OS.has_environment("SPAET"):
		Game.camp_level = 3
	for c in main.get_children():
		if c is CanvasLayer:
			c.visible = false
	var ids := OS.get_environment("NUR").split(",", false)
	for id in ids if not ids.is_empty() else PackedStringArray(["iron_axe", "bread", "hand_axe", "bow"]):
		Game.add_item(id, 1)
		Game.set_hotbar_slot(0, id)
		Game.select_slot(0)
		p._on_hotbar_changed()
		await get_tree().create_timer(1.6).timeout
		for h in p.body_fig.fingers:
			var at: Vector3 = h.global_position
			at += h.global_basis.y * 0.05
			var q: Vector3 = p.cam.global_transform.affine_inverse() * at
			if q.z > -0.15:
				continue
			p.cam.set_frustum(0.05 * 0.5, Vector2(q.x, q.y) / -q.z * 0.05, 0.05, 500.0)   # Ausschnitt um die Hand
			await get_tree().create_timer(0.25).timeout
			get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/nah_%s_%s.png" % [id, "L" if h.left else "R"])
			p.cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	print("TEST DONE")
	get_tree().quit()
