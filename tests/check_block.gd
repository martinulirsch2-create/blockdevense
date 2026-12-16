extends Node
## Blockhaltung mit Schwert: Bild vorher/nachher (SHOT_DIR).
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(4.0).timeout
	var p = main.player
	Game.add_item("iron_sword", 1)
	await get_tree().create_timer(0.3).timeout
	Game.set_hotbar_slot(0, "iron_sword")
	Game.select_slot(0)
	await get_tree().create_timer(0.5).timeout
	var dir := OS.get_environment("SHOT_DIR")
	get_viewport().get_texture().get_image().save_png(dir + "/hold.png")
	p._block_pose(p.tools["iron_sword"], true)
	await get_tree().create_timer(0.4).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/block.png")
	print("TEST DONE")
	get_tree().quit()
