extends Node
## HUD aus dem Bild des Spielers: Pergament, Kompass, Tränke, Lebenskugel, Hotbar.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.player.set_physics_process(false)
	main.player.rotation.y = 2.3
	for id in ["bucket", "water_bucket", "pitch_bucket_full"]:
		Game.add_item(id, 1)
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
	Game.xp_unlocked = not Game.xp_unlocked
	Game.hunger = 60.0
	Game.thirst = 45.0
	Game.xp = 0.6 * Game.xp_need(Game.level)
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/hud_c.png")
	for i in 101:   # jeder Füllstand muss sich zeichnen lassen (sonst "Invalid polygon data" im Protokoll)
		Game.thirst = float(i)
		Game.xp = i / 100.0 * Game.xp_need(Game.level)
		await get_tree().process_frame
		await get_tree().process_frame
	print("TEST DONE")
	get_tree().quit()
