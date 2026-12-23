extends Node
## Schatzkarte: Karte kommt als Brief, Truhe liegt unter der Erde, erst nach zwei Schichten Graben zu öffnen
func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	Game.set_language("de", false)
	Game.letters.clear()
	m.road.new_treasure()
	var e: Dictionary = m.road.events[-1]
	var c := Vector2i(floori(e.pos.x), floori(e.pos.z))
	var h: int = m.h_at(c.x, c.y)
	print("TEST brief ", Game.letters.size() == 1, " tief ", h - e.pos.y, " nicht auf Karte ", m.road.marks().is_empty())
	m.player.global_position = Vector3(c.x - 1.0, h + 0.2, c.y + 0.5)
	print("TEST zu ", e.node.get_prompt() == "")
	var L = m.find_children("*", "Control", true, false).filter(func(n): return n.get_script() and n.get_script().resource_path.ends_with("letters.gd"))[0]
	L.open()
	await get_tree().create_timer(2.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_map.jpg")
	L.put_away()
	await get_tree().create_timer(0.6).timeout
	print("TEST behalten ", Game.letters.size() == 1, " symbol ", L.icon.visible)
	print("TEST graben '", m.dig(c.x, c.y), "' ", e.node.get_prompt() == "")
	print("TEST graben '", m.dig(c.x, c.y), "' offen ", e.node.get_prompt())
	m.dig(c.x - 1, c.y)
	await get_tree().create_timer(0.5).timeout
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = Vector3(c.x - 1.6, h + 1.5, c.y + 1.4)
	cam.look_at(e.pos + Vector3.UP * 0.2)
	cam.current = true
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_truhe.jpg")
	e.node.interact(m.player)
	await get_tree().process_frame
	print("TEST gehoben ", e.node.done, " karte weg ", Game.letters.is_empty())
	print("TEST DONE")
	get_tree().quit()
