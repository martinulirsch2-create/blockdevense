extends Node
## Baumenü: Klick auf einen Bauplan -> Menü zu, Bauplan in der Hand (Hotbar bleibt gleich).
## Alternativ: in die Hotbar ziehen, Menü zu, Ziffer drücken -> bauen.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.pause_menu._unlock_all()
	var p = main.player
	var hud = p.hud
	var before: Array = Game.hotbar.duplicate()
	hud.build_cat = Game.BLUEPRINTS.cannon.cat
	hud.toggle_build_menu()
	await get_tree().process_frame
	var btn: Button = null
	for b in hud.build_list.find_children("*", "Button", true, false):
		if b.tooltip_text.begins_with(Game.BLUEPRINTS.cannon.name):
			btn = b
	print("TEST menu_open=%s tile=%s" % [hud.build_panel.visible, btn != null])
	btn.pressed.emit()
	await get_tree().process_frame
	print("TEST after_click menu_open=%s held=%s ghost=%s hotbar_same=%s mouse_captured=%s" % [hud.build_panel.visible, Game.selected_item(), p.ghost_id, Game.hotbar == before, Input.mouse_mode == Input.MOUSE_MODE_CAPTURED])
	Game.select_slot(0)
	await get_tree().process_frame
	print("TEST after_key1 held=%s ghost=%s" % [Game.selected_item(), p.ghost_id])
	hud.toggle_build_menu()
	hud._drop_on_slot(4, {"id": "cannon"})
	hud.close_menus()
	Game.select_slot(4)
	await get_tree().process_frame
	print("TEST drag_then_key5 item=%s ghost=%s" % [Game.selected_item(), p.ghost_id])
	get_tree().quit()
