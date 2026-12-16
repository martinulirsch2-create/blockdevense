extends Node
## Biom-Wellen (Eiswolf, Skorpion), Magie-Stufe, Uhr hält bei Welle, Palisade tut weh, Schütze an bestimmtes Geschütz.
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	await get_tree().create_timer(1.0).timeout
	main.pause_menu._unlock_all()
	var p = main.player
	# neue Gegner vor die Kamera
	var f: Vector3 = -p.global_transform.basis.z
	var side: Vector3 = p.global_transform.basis.x
	var ens := []
	for kv in [["wolf", -2.4], ["ice_wolf", -0.8], ["spider", 0.8], ["scorpion", 2.4]]:
		var at: Vector3 = p.global_position + f * 6.0 + side * kv[1]
		var e = main._spawn_enemy(kv[0], Vector3(at.x, main.ground_y(at.x, at.z) + 0.3, at.z))
		e.set_physics_process(false)
		ens.append(e)
	await get_tree().create_timer(0.8).timeout
	_shot("foes")
	for e in ens:
		print("TEST foe ", e.kind, " base=", e.base_kind, " hp=", e.hp)
		e.queue_free()
	# Biom-Welle
	print("TEST theme normal='", main.camp_season_theme(), "' themes3=", main.wave_themes(3))
	main.snow_front = 80.0
	print("TEST theme snow='", main.camp_season_theme(), "' themes3=", main.wave_themes(3), " themes7=", main.wave_themes(7), " name3=", main.wave_name(3))
	main.snow_front = main.SNOW_LINE
	main.sand_front = -80.0
	print("TEST theme sand='", main.camp_season_theme(), "' themes3=", main.wave_themes(3), " kinds=", main._theme_wave(3, main._wave_kinds(3)))
	# Magie
	Game.player_class = "magier"
	var ml := Game.magic_level()
	Game.player_class = ""
	print("TEST magic mage=", ml, " normal=", Game.magic_level())
	# Palisade
	var pc := Vector3i(6, 0, -6)
	pc.y = main.h_at(pc.x, pc.z)
	main.place_structure("palisade", pc, 0)
	await get_tree().process_frame
	var hp0: float = p.hp
	p.global_position = Vector3(pc.x + 0.5, pc.y + 3.5, pc.z + 0.5)
	await get_tree().create_timer(2.0).timeout
	print("TEST palisade hp ", hp0, " -> ", p.hp, " pos.y=", p.global_position.y)
	p.global_position = Vector3(0, main.ground_y(0, 3) + 0.5, 3)
	# Schütze an bestimmtes Geschütz
	var g1 := Vector3i(-10, 0, 8)
	g1.y = main.anchor_height("ballista", g1)
	main.place_structure("ballista", g1, 0)
	var g2 := Vector3i(10, 0, 8)
	g2.y = main.anchor_height("ballista", g2)
	main.place_structure("ballista", g2, 0)
	main.hour = 18.0
	var w = main.spawn_worker("Schuetze", {"accuracy": 5, "speed": 6, "wood": 3, "stone": 3, "farm": 2, "craft": 2})
	w.set_job("ballista", true, true)
	w.global_position = Vector3(-6, main.ground_y(-6, 6) + 0.5, 6)   # näher an g1
	w.set_area({"gun": [g2.x, g2.y, g2.z]})
	await get_tree().create_timer(14.0).timeout
	print("TEST shooter manning=", w.manning.cells[0] if w.manning else "none", " want=", g2, " act='", w.activity(), "'")
	# Uhr hält
	main.wave_alive = 10
	main.wave_peak = 10
	main.hour = 5.97
	await get_tree().create_timer(3.0).timeout
	print("TEST hold hour=", main.hour)
	main.wave_alive = 1
	await get_tree().create_timer(3.0).timeout
	print("TEST release hour=", main.hour)
	print("TEST DONE")
	get_tree().quit()
