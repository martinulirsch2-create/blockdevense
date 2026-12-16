extends Node
## Wettersymbol, Regal vor/nach der Magie, Wellengrößen, Zufriedenheit ohne Essen, Magie ab Stufe 15, Geschosse, Berufe.
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")


func _proj(main: Node, from: Vector3, to: Vector3, col: Color, r: float, glow: bool, heavy: bool, speed: float) -> void:
	var p := Area3D.new()
	p.set_script(preload("res://scripts/projectile.gd"))
	main.add_child(p)
	p.setup(from, to, speed, 1.0, col, r, glow, heavy)


func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	var p = main.player
	var hud = p.hud
	# Wellen
	for n in range(1, 13):
		print("TEST wave %d: %d Gegner, Leben x%.2f" % [n, main._wave_kinds(n).size(), main.wave_hp_mult(n)])
	for d in [1, 2, 3, 4, 5, 6, 8, 10, 14, 20]:
		main.day_count = d
		print("TEST day %d level %d" % [d, main.wave_level()])
	main.day_count = 1
	# Magie gesperrt
	Game.add_item("wand_arcane", 1)
	var m0: float = Game.mana
	p._cast("wand_arcane")
	print("TEST cast lv1 mana_used=", m0 - Game.mana, " blueprint=", "wand_arcane" in Game.blueprints)
	# Zufriedenheit
	var w = main.spawn_worker("Testarbeiter", {}, true)
	await get_tree().process_frame
	w.hunger = 0.0
	print("TEST mood_target hunger0=", w.mood_target())
	w.hunger = 100.0
	w.thirst = 0.0
	print("TEST mood_target thirst0=", w.mood_target())
	w.thirst = 100.0
	# Wetter + altes Regal + Geschosse
	main.set_weather("storm")
	main.weather_k = 1.0
	main.weather_storm_k = 1.0
	await get_tree().create_timer(0.5).timeout
	var cam: Camera3D = get_viewport().get_camera_3d()
	var f := -cam.global_transform.basis.z
	var side := cam.global_transform.basis.x
	var base := cam.global_position + f * 7.0
	_proj(main, base - side * 3.0, base + side * 3.0 + f * 2.0, Color(0.7, 0.2, 1.0), 0.16, true, false, 4.0)
	_proj(main, base - side * 3.0 + Vector3.UP * 1.2, base + side * 3.0 + Vector3.UP * 1.2, Color(0.2, 0.2, 0.22), 0.18, false, true, 5.0)
	_proj(main, base - side * 3.0 - Vector3.UP * 0.8, base + side * 3.0 - Vector3.UP * 0.8, Color(0.45, 0.3, 0.15), 0.06, false, false, 5.0)
	await get_tree().create_timer(0.45).timeout
	_shot("sturm_regal_alt_geschosse")
	await get_tree().create_timer(1.0).timeout
	# Einschlag
	_proj(main, cam.global_position + f * 3.0, cam.global_position + f * 3.0 + Vector3.DOWN * 5.0, Color(0.7, 0.2, 1.0), 0.16, true, false, 12.0)
	await get_tree().create_timer(0.3).timeout
	_shot("einschlag")
	main.set_weather("rain")
	main.hour = 23.0
	await get_tree().create_timer(0.3).timeout
	_shot("regen_nacht")
	# Stufe 15: Magie frei, neues Regal
	Game.xp_unlocked = true
	Game._gain_xp(0.0)
	Game.level = 14
	Game.xp = Game.xp_need(14)
	Game._gain_xp(0.0)
	await get_tree().create_timer(0.5).timeout
	m0 = Game.mana
	p.attack_cd = 0.0
	p._cast("wand_arcane")
	print("TEST cast lv15 level=", Game.level, " mana_used=", m0 - Game.mana, " blueprint=", "wand_arcane" in Game.blueprints)
	main.set_weather("clear")
	main.hour = 12.0
	await get_tree().create_timer(0.5).timeout
	_shot("regal_neu_sonne")
	hud.open_worker(w)
	await get_tree().create_timer(0.5).timeout
	_shot("arbeiter_berufe")
	print("TEST DONE")
	get_tree().quit()
