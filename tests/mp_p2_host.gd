extends Node
## Paket 2 zu zweit (Host): Steintor, Balken mit Mauersäule, Plündern eines fremden Lagers; der Gast prüft alles.
func _ready() -> void:
	get_tree().create_timer(135.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	Net.my_name = "Host"
	print("TEST host ok=", Net.host())
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 11.0
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.player.set_physics_process(false)
	print("TEST host ready")
	while main.players().size() < 2:
		await get_tree().create_timer(0.5).timeout
	await get_tree().create_timer(5.0).timeout
	var c := Vector3i(-14, main.h_at(-14, 16), 16)
	main.place_structure("stone_gate", c, 1)
	var x0 := -6
	var g0: int = main.h_at(x0, 16)
	main.place_structure("stone_wall", Vector3i(x0, g0, 16), 0)
	Game.add_item("beam", 20)
	Game.add_item("stone", 50)
	var p = main.player
	p.ghost_id = "beam"
	p.line_active = true
	p.line_start = Vector3i(x0, g0 + 1, 16)
	p.beam_end = Vector3i(x0, g0 + 1, 20)
	p._place_beam()
	var rv = main.rivals
	p.hp = 1.0e6
	p.global_position = rv._roots[0].position + rv._local(0, 60, 0) + Vector3.UP * 0.3
	for k in 60:
		await get_tree().create_timer(0.5).timeout
		if k % 4 == 0:
			print("TEST host warte k=", k, " peers=", multiplayer.get_peers(), " spieler=", main.players().size())
		if rv._ready_once[0] and rv._folk[0].size() >= 1 + rv.camps[0].men + rv.camps[0].army:
			break
	await get_tree().create_timer(4.0).timeout
	var took := ""
	for k in rv._made[0]:
		var s = rv._made[0][k]
		if is_instance_valid(s) and rv.plans[0][k].id == "storage":
			print("TEST host plunder: peers=", multiplayer.get_peers(), " quiet=", main.net_quiet)
			rv.plunder(s)
			took = s.get_prompt() + " k=%d loot=%s now=%.1f" % [k, rv.camps[0].get("loot"), rv._now()]
	var jobs := {}
	for e in rv._folk[0]:
		jobs[e.get_meta("job")] = jobs.get(e.get_meta("job"), 0) + 1
	print("TEST host: tor ", c, " saeule=", main.structures.get(Vector3i(x0, g0, 20)) != null, " gepluendert '", took, "' leute ", jobs)
	for k in 9:
		await get_tree().create_timer(5.0).timeout
		print("TEST host debug: spieler ", main.players().map(func(q): return q.global_position.round()), " folk net_id ", rv._folk[0].slice(0, 3).map(func(e): return e.net_id if is_instance_valid(e) else -1), " snap ", main.snap_for(main.players()[-1].global_position)[0].size())
	print("TEST DONE")
	get_tree().quit()
