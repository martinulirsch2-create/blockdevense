extends Node
## Faustkeil und Arme aus der Nähe: Ruhe, Schlag, leere Hände, Stab, Axt. KEIL="id,id" wählt aus.


func shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/k_%s.png" % n)


func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.hour = 11.0
	var p: Node = m.player
	for c in m.get_children():
		if c is CanvasLayer:
			c.visible = false
	for id in ["hand_axe", "", "iron_axe", "torch"]:
		if id != "":
			Game.add_item(id)
		Game.set_hotbar_slot(0, id)
		Game.select_slot(0)
		p._on_hotbar_changed()
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		shot(id if id != "" else "leer")
		for q in get_tree().root.find_children("*", "MeshInstance3D", true, false):
			if q.mesh and "hand_rig" in str(q.mesh.resource_path) + str(q.owner.scene_file_path if q.owner else ""):
				print("TEST Hand ", id, " ", q.global_basis.determinant() < 0.0, " ", q.is_visible_in_tree(), " cull ", q.get_active_material(0).cull_mode)
		if id == "hand_axe":
			p.attack_cd = 3.0
			p._swing_view(p.tools[id])
			for k in 4:
				await get_tree().create_timer(0.11).timeout
				await RenderingServer.frame_post_draw
				shot("schlag%d" % k)
			await get_tree().create_timer(1.0).timeout
	print("TEST DONE")
	get_tree().quit()
