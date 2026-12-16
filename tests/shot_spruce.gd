extends Node
## Fichte aus der Nähe: SHOT_DIR/spruce<BD_TAG>.png (BD_TREE_FULL=1 = Originalmodell).
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	var t: Node3D = main.spawn_tree(20, 52, 2)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	cam.global_position = t.global_position + Vector3(3.5, 3.0, 3.5)
	cam.look_at(t.global_position + Vector3(0, 3.2, 0))
	main.player.global_position = t.global_position + Vector3(12, 0.5, 12)
	main.hour = 12.0
	await get_tree().create_timer(2.5).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/spruce" + OS.get_environment("BD_TAG") + ".png")
	get_tree().quit()
