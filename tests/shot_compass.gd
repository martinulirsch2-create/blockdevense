extends Node
## Kompass zeigt entdeckte Dungeons.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	var d: Dictionary = main.dungeons[0]
	var de: Vector2i = d.origin - d.fwd * 10
	main.reveal(de.x, de.y, 6)
	var p = main.player
	p.global_position = Vector3(de.x + d.fwd.x * -40, main.h_at(de.x - d.fwd.x * 40, de.y - d.fwd.y * 40) + 0.2, de.y + d.fwd.y * -40)
	p.look_at(Vector3(de.x, p.global_position.y, de.y))
	p.set_physics_process(false)
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/compass_dungeon.png")
	print("TEST DONE")
	get_tree().quit()
