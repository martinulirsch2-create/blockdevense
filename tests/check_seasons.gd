extends Node
## Jahreszeiten: Herbst/Winter-Bilder (Wiese, Wüstenrand, See), Eis begehbar, Wachstum aus (SHOT_DIR).
func _shot(n: String) -> void:
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")

func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(4.0).timeout
	var p = main.player
	p.hp = 100000.0
	# Lager: nach Norden (Schnee kommt) und Süden (Wüste kommt), je Jahreszeit
	for season in [["fruehling", 2], ["sommer", 6], ["herbst", 11], ["winter", 13]]:
		main.day_count = season[1]
		main.hour = 12.0
		await get_tree().create_timer(0.3).timeout
		print("TEST season ", season[0], " clock=", Game.clock_text, " snow_front=", main.snow_front, " sand_front=", main.sand_front,
			" camp_snow=", main.season_amount(0, 0, main.BIOME_SNOW), " camp_sand=", main.season_amount(0, 0, main.BIOME_DESERT))
		for look in [["nord", Vector3(0, 0, -1)], ["sued", Vector3(0, 0, 1)]]:
			p.global_position = Vector3(0, main.ground_y(0, 0) + 8.0, 0) - look[1] * 12.0
			p.look_at(p.global_position + look[1] * 50.0, Vector3.UP)
			p.rotation.x = 0
			p.cam.rotation.x = -0.12
			await _shot(season[0] + "_" + look[0])
	# See im Winter
	var lk = null
	for l in main.lakes:
		if l.has("mi_w"):
			lk = l
			break
	if lk:
		print("TEST lake frozen=", lk.frozen, " has_ice=", lk.mi_w.has_node("Eis"))
		var c: Vector2 = lk.center
		p.global_position = Vector3(c.x + lk.r + 4, main.ground_y(c.x + lk.r + 4, c.y) + 2.0, c.y)
		p.look_at(Vector3(c.x, lk.h, c.y), Vector3.UP)
		p.rotation.x = 0
		p.cam.rotation.x = -0.3
		await _shot("see_winter")
		p.global_position = Vector3(c.x, lk.h + 1.5, c.y)
		await get_tree().create_timer(1.5).timeout
		print("TEST on_ice y=", p.global_position.y, " lake_h=", lk.h, " on_ice=", main.on_ice(p.global_position))
		main.day_count = 2
		main.hour = 12.0
		await get_tree().create_timer(0.5).timeout
		print("TEST spring lake frozen=", lk.frozen, " growth=", Game.growth_mult)
	print("TEST DONE")
	get_tree().quit()
