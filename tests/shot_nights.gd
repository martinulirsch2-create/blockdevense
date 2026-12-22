extends "res://tests/shot_dec22d.gd"
## Besondere Nächte, Anführer mit Namen (Flucht, Rückkehr, Tod), Taumeln, Zeitlupe (SHOT_DIR).

func day_of(kind: String) -> int:
	for d in range(3, 60):
		main.day_count = d
		if main.nights.tonight() == kind:
			return d
	return -1


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.autosave_t = -1e9
	main.trickle_timer = 1e9
	p = main.player
	p.set_physics_process(false)
	Game.give_axe()
	var n = main.nights
	main.hour = 23.0
	main.wave = 2
	var plan := []
	for d in range(1, 31):
		main.day_count = d
		plan.append(n.tonight())
	print("TEST plan ", plan)
	look(ground(1.0, 16.0), Vector3(0, main.CAMP_H + 4.0, 0))
	for k in ["blood", "fog", "thunder"]:
		main.day_count = day_of(k)
		main.hour = 23.0
		if k == "blood":
			look(ground(1.0, 16.0), Vector3(0, main.CAMP_H + 6.0, 0))
			n.warn()
		await wait(1.5 if k != "thunder" else 9.0)
		if k == "thunder":
			var s: Vector3i = main.find_spot("workbench", Vector2(-6, 2))
			main.place_structure("workbench", s, 0)
			var o: Node = main.structures[s]
			var h0: float = o.hp
			for i in 12:
				n.strike(o.global_position)
			print("TEST blitz bauwerk ", h0, " -> ", o.hp, " wetter=", main.weather)
			n.strike(Vector3(-5, main.CAMP_H, 0))
			await get_tree().process_frame
		await snap("nacht_" + k)
	# stille Nacht: niemand oder einer
	main.day_count = day_of("calm")
	var got := {}
	for i in 12:
		main.hour = 0.0
		main.wave = 6
		main.wave_paid = 6
		main.wave_alive = 0
		main._start_wave()
		got[main.wave_alive] = got.get(main.wave_alive, 0) + 1
		for e in get_tree().get_nodes_in_group("wave_foes"):
			e.free()
		n.nemesis = {}
	print("TEST stille nacht ", got, " titel=", main.wave_title)
	# Anführer: fliehen, wiederkommen, sterben
	main.day_count = 4
	main.hour = 1.0
	main.wave = 4
	main.wave_paid = 4
	main.wave_alive = 0
	main.set_weather("clear")
	main.weather_k = 0.0
	var e = n.spawn_leader(0.0, ["orc"])
	e.rally = Vector3.INF
	e.global_position = ground(9.0, 9.0) + Vector3.UP * 0.4
	look(e.global_position + Vector3(2.2, 0.6, 2.6), e.global_position + Vector3.UP * 1.2)
	p.set_process(false)
	await wait(0.3)
	print("TEST anführer ", e.get_meta("boss_name"), " hp=", roundi(e.hp), " schaden=", snappedf(e.damage, 0.1), " snap=", e.snap()[14])
	await snap("anfuehrer")
	var d0: float = e.global_position.length()
	e.take_damage(e.hp * (0.75 if e.leader.trait != "stone" else 1.15))
	print("TEST flieht=", e.flee_t > 0.0, " rest=", roundi(e.hp))
	await wait(6.0)
	print("TEST abstand ", roundi(d0), " -> ", roundi(e.global_position.length()))
	await wait(9.0)
	print("TEST weg=", not is_instance_valid(e), " nemesis=", n.nemesis, " gespeichert=", main.save_data().nemesis == n.nemesis, " alive=", main.wave_alive)
	n.maybe_leader(0.0, [])
	print("TEST zu früh keiner=", get_tree().get_nodes_in_group("leaders").is_empty())
	main.day_count = 6
	n.maybe_leader(0.0, [])
	var b = get_tree().get_nodes_in_group("leaders")[0]
	print("TEST zurück ", b.get_meta("boss_name"), " hp=", roundi(b.hp), " jagt=", b.provoked)
	b.global_position = ground(6.0, 9.0) + Vector3.UP * 0.4
	main.wave_paid = 3
	b.take_damage(1e6)
	print("TEST tot, nemesis leer=", n.nemesis.is_empty(), " zeitlupe=", Engine.time_scale, " bezahlt=", main.wave_paid)
	await get_tree().create_timer(1.8, true, false, true).timeout
	print("TEST tempo wieder ", Engine.time_scale)
	# Taumeln
	var o = main._spawn_enemy("orc", ground(5.0, 12.0) + Vector3.UP * 0.4)
	await wait(0.2)
	var t0: float = o.model.rotation.x
	o.take_damage(7.0)
	await wait(0.07)
	print("TEST taumelt=", o.stun > 0.0, " neigung=", snappedf(o.model.rotation.x - t0, 0.01))
	await wait(0.6)
	print("TEST wieder gerade=", absf(o.model.rotation.x - t0) < 0.01)
	print("TEST DONE")
	get_tree().quit()
