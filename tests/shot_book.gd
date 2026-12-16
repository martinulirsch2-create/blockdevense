extends Node
## Buch des Wissens, Klassenauswahl und neues Regal. Bilder: SHOT_DIR/book.png, classes.png, shelf.png
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	var dir := OS.get_environment("SHOT_DIR")
	main.hour = 12.0
	Game.add_xp("wood", 300.0)
	print("TEST level=", Game.level, " pts=", Game.talent_points, " xp=", snappedf(Game.xp, 0.1))
	Game.learn_talent("wood")
	Game.learn_talent("combat")
	print("TEST frac_wood=", Game.skill_frac("wood"), " pts=", Game.talent_points)
	Game.player_class = "gelehrter"
	Game.hunger = 60.0
	Game.thirst = 30.0
	await get_tree().create_timer(3.0).timeout   # Erfahrungsflasche läuft nach
	get_viewport().get_texture().get_image().save_png(dir + "/shelf.png")
	Game.hunger = 15.0
	Game.thirst = 97.0
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/shelf2.png")
	main.player.hud.toggle_book()
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/book.png")
	main.player.hud.book_mode = "research"
	main.player.hud.book_sel = "arrow_workshop"
	main.player.hud._refresh_book()
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/book2.png")
	main.player.hud.close_menus()
	main.player.hud.open_class_select()
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/classes.png")
	main.player.hud._pick_class("schuetze")
	print("TEST class=", Game.player_class, " arrows=", Game.count("arrow"), " bow=", Game.count("bow"), " cls_bow=", Game.cls("bow"))
	get_tree().quit()
