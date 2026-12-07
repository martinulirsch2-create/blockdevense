extends Node
## HUD aus dem Bild des Spielers: Pergament, Kompass, Tränke, Lebenskugel, Hotbar.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.player.set_physics_process(false)
	main.player.rotation.y = 2.3
	Game.hunger = 51.0
	Game.thirst = 17.0
	Game.player_hp = 64.0
	Game.player_stamina = Game.STAMINA_MAX * 0.6
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/hud_a.png")
	Game.hunger = 100.0
	Game.thirst = 90.0
	Game.player_hp = 100.0
	Game.player_stamina = Game.STAMINA_MAX
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/hud_b.png")
	print("TEST DONE")
	get_tree().quit()
