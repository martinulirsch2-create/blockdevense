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
	if OS.has_environment("FILM"):   # Nachfassen und Schlag der rechten Hand als Bildfolge
		var h = p.body_fig.fingers[0]
		for i in 12:
			h._life = 1.0
			h._shift = i / 6.0 if i < 6 else -3.0
			if i >= 6:
				if i == 6:
					p.attack_cd = 0.0
					p._swing_view(p.tools[Game.selected_item()], Callable(), "", 0.9)
				p.set_process(false)
				p._view_tw.pause()
				p._view_tw.custom_step(0.12)
				h.firm = 1.0
			await get_tree().process_frame
			var at: Vector3 = p.cam.global_transform.affine_inverse() * (h.global_position + h.global_basis.y * 0.05)
			if i < 6:
				p.cam.set_frustum(0.05 * 0.5, Vector2(at.x, at.y) / -at.z * 0.05, 0.05, 500.0)
			else:
				p.cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			im.resize(960, 540)
			im.save_png(OS.get_environment("SHOT_DIR") + "/film_%02d.png" % i)
	print("TEST DONE")
	get_tree().quit()
