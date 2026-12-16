extends Node
func _shot(n: String) -> void:
	var im := get_viewport().get_texture().get_image().get_region(Rect2i(20, 920, 230, 150))
	im.resize(690, 450, Image.INTERPOLATE_NEAREST)
	im.save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	var hud = main.player.hud
	for unl in [false, true]:
		Game.xp_unlocked = unl
		hud._place_shelf()
		for h in [100.0, 70.0, 30.0]:
			Game.hunger = h
			await get_tree().create_timer(0.6).timeout
			_shot("bread_%s_%d" % [unl, int(h)])
	print("TEST DONE")
	get_tree().quit()
