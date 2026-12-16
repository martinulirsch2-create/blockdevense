extends Node
## Werkstatt-Vorschau: liegt die Mitte unter dem Fadenkreuz? (SHOT_DIR für Bild)
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(4.0).timeout
	var p = main.player
	p.global_position += Vector3(0, 0, 14)
	p.rotation.y = 0
	p.cam.rotation.x = -0.45
	for id in ["sawmill", "hut", "stonemason"]:
		Game.add_item(id, 1)
		Game.set_hotbar_slot(0, id)
		Game.select_slot(0)
		await get_tree().create_timer(0.6).timeout
		var hp: Vector3 = p.ray.get_collision_point()
		print("TEST ghost ", id, " aim=", Vector2(hp.x, hp.z), " center=", Vector2(p.ghost.position.x, p.ghost.position.z), " off=", Vector2(hp.x - p.ghost.position.x, hp.z - p.ghost.position.z).length())
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/ghost.png")
	print("TEST DONE")
	get_tree().quit()
