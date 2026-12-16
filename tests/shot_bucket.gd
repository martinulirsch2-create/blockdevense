extends Node
## Eimer in der Hand: leer, Wasser, Pech. SHOT_DIR.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	var p = main.player
	p.cam.rotation.x = -0.25
	Game.add_item("bucket", 1)
	Game.put_in_hotbar("bucket")
	Game.select_slot(Game.hotbar.find("bucket"))
	for id in ["bucket", "water_bucket", "pitch_bucket_full"]:
		if id != "bucket":
			Game.swap_item(Game.hotbar[Game.selected], id)
		await get_tree().create_timer(0.6).timeout
		print("TEST ", id, " sichtbar=", p.tools[id].visible, " hotbar=", Game.hotbar[Game.selected])
		get_viewport().get_texture().get_image().save_png(dir + "/bk_" + id + ".png")
	p.velocity = Vector3(4, 0, 0)
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/bk_swing.png")
	print("TEST DONE")
	get_tree().quit()
