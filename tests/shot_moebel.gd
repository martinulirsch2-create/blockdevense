extends Node
## Hausfenster der Stufe 1: vor und nach dem Aufstellen von zwei Möbelstücken (Klick auf den Knopf).


func shot(n: String) -> void:
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_moebel_%s.jpg" % n)


func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	Game.xp_unlocked = true
	var c := Vector3i(-24, 0, 20)
	c.y = m.anchor_height("hut", c)
	m.place_structure("hut", c, 0)
	var s = m.structures[c]
	var kinds: Array = Game.FURNITURE.keys()
	for k in 2:
		Game.add_item(Game.FURNITURE[kinds[k]][0])
	m.player.hud.open_building(s)
	await shot("vor")
	for k in 2:
		var nm: String = tr(Game.item_name(Game.FURNITURE[kinds[k]][0]))
		for b in m.player.hud.find_children("*", "Button", true, false):
			if b.tooltip_text.begins_with(nm + "\n") and not b.is_queued_for_deletion():
				b.pressed.emit()
				break
		await get_tree().process_frame
		print("TEST ", nm, " steht: ", s.furn())
	await shot("nach")
	m.player.hud.close_menus()
	Game.unlock_blueprint("house")
	Game.unlock_blueprint("big_house")
	m.spawn_worker("Greta", {}, true)
	for id in ["house", "big_house"]:
		c.x += 12
		c.y = m.anchor_height(id, c)
		m.place_structure(id, c, 0)
		m.player.hud.open_building(m.structures[c])
		await shot(id)
	print("TEST DONE")
	get_tree().quit()
