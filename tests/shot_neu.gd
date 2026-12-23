extends Node
## Deutsche Anzeige im Spiel: Thermometer, Essen/Trinken, Einleitung aus, Wahl, Ende, Wolken. SHOT_DIR/neu_*.png
var main: Node3D
func snap(n: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	var im := get_viewport().get_texture().get_image()
	im.save_png(OS.get_environment("SHOT_DIR") + "/neu_%s.png" % n)

func ok(b: bool, what: String) -> void:
	print("TEST ", "OK   " if b else "FEHLER ", what)

func _ready() -> void:
	Game.set_language("de", false)
	Game.save_path = "user://test_save_tmp.dat"
	Game.rules["intro"] = 0.0
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.5).timeout
	var p = main.player
	ok(Game.xp_unlocked and Game.has_axe and Game.intro_done(), "Tutorial aus: Erfahrung %s, Axt %s" % [Game.xp_unlocked, Game.has_axe])
	Game.hunger = 40.0
	Game.thirst = 40.0
	p.hp = 50.0
	Game.add_item("bread", 2)
	p._eat("bread")
	var f0: float = Game.food_left
	Game.drink_left = 35.0
	ok(f0 > 0.0 and Game.hunger < 41.0, "Essen wirkt nicht sofort: Rest %.1f, Hunger %.1f" % [f0, Game.hunger])
	await snap("essen", 1.5)
	ok(Game.thirst > 43.0 and Game.thirst < 60.0, "Durst steigt: %.1f, Rest %.1f" % [Game.thirst, Game.drink_left])
	await get_tree().create_timer(9.0).timeout
	ok(Game.drink_left == 0.0 and Game.thirst > 72.0 and Game.hunger > 40.0 + f0 - 2.0, "fertig: Durst %.1f Hunger %.1f" % [Game.thirst, Game.hunger])
	for t in [34.0, 35.5, 37.0, 38.5, 41.0]:
		Game.body_temp = t
		await get_tree().create_timer(0.15).timeout
		Game.body_temp = t
		await get_tree().process_frame
		await get_tree().process_frame
		var im := get_viewport().get_texture().get_image()
		im.get_region(Rect2i(0, int(im.get_height() * 0.74), 330, int(im.get_height() * 0.26))).save_png(OS.get_environment("SHOT_DIR") + "/neu_t%d.png" % int(t * 10))
	Game.body_temp = 37.0
	for tot in main.find_children("Totem", "StaticBody3D", true, false):
		p.hud.open_choice(tot)
		await snap("wahl")
		p.hud.close_menus()
	p.hud.toggle_build_menu()
	await snap("bau")
	p.hud.close_menus()
	p.hud.toggle_book()
	await snap("buch")
	p.hud.close_menus()
	p.hud.visible = false
	p.set_physics_process(false)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 85
	cam.global_position = p.global_position + Vector3.UP * 14
	cam.look_at(cam.global_position + Vector3(1, 0.55, 0.2))
	main.weather = "rain"
	for i in 6:
		main.weather_k = i * 0.2
		await snap("w%d" % i, 0.25)
	print("TEST DONE")
	get_tree().quit()
