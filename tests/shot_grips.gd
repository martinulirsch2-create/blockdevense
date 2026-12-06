extends Node
## Sichtbarer Test: Hände mit Werkzeug aus Blender (Axt, Spitzhacke, Schwert) vor der Kamera.

var dir := ""


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	var p = main.player
	p.set_physics_process(false)
	Game.has_axe = true
	for id in ["pickaxe", "sword", "iron_axe"]:
		Game.add_item(id, 1)
	var ids := ["axe", "pickaxe", "sword", "iron_axe"]
	for i in ids.size():
		Game.set_hotbar_slot(i, ids[i])
	for i in ids.size():
		Game.select_slot(i)
		await get_tree().create_timer(0.3).timeout
		_shot("grip_" + ids[i])
	print("TEST DONE")
	get_tree().quit()


func _shot(name: String) -> void:
	if dir != "":
		get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")
