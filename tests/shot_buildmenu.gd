extends Node
## Baumenü mit allen Plänen: Bilder einiger Reiter. SHOT_DIR.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	await get_tree().create_timer(1.0).timeout
	main.pause_menu._unlock_all()
	var hud = main.player.hud
	hud._open_build(false)
	for c in ["Siedlung", "Werkstätten", "Geschütze", "Material"]:
		hud.build_cat = c
		hud._refresh_build()
		print("TEST reiter ", c, " -> ", hud.build_cat, " | ", hud.cats_box.get_children().filter(func(b): return not b.is_queued_for_deletion()).map(func(b): return b.text))
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png(dir + "/menu_%s.png" % c.left(4))
	print("TEST DONE")
	get_tree().quit()
