extends Node
func _click(at: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		get_viewport().push_input(ev)
		await get_tree().process_frame


func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	var hud = main.player.hud
	Game.player_class = "magier"
	hud.toggle_book()
	await get_tree().create_timer(0.3).timeout
	var c: Vector2 = hud.book_nodes.get_global_transform_with_canvas() * hud._book_pos(hud.BOOK_SLOTS[0][hud.BOOK_TALENTS["archery"]])
	print("TEST archery at ", c)
	for n in get_tree().root.find_children("*", "Control", true, false):
		if n.is_visible_in_tree() and n.mouse_filter != Control.MOUSE_FILTER_IGNORE and n.get_global_rect().has_point(c):
			print("TEST stop: ", n.get_path(), " ", n.get_class(), " f=", n.mouse_filter, " ", n.get_global_rect(), " layer=", (n.get_canvas_layer_node().layer if n.get_canvas_layer_node() else 0))
	print("TEST DONE")
	get_tree().quit()
