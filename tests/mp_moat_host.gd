extends Node
## Zu zweit (Host): Brücke über einen Graben, Ork gräbt sich durch die Böschung, König schießt auf den Gast.
const X := 24


func _ready() -> void:
	get_tree().create_timer(110.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	Net.my_name = "Host"
	print("TEST host ok=", Net.host())
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 23.0
	main.is_night = true
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.player.set_physics_process(false)
	main.player.global_position = Vector3(X - 8, main.ground_y(X - 8, 0) + 0.2, 0)
	print("TEST host ready")
	while main.players().size() < 2:
		await get_tree().create_timer(0.5).timeout
	await get_tree().create_timer(6.0).timeout
	for p in main.players():
		p.set("hp", 1.0e6)
	for z in range(-14, 15):
		for b in 3:
			var h: int = main.h_at(X + b, z)
			main.net_send("dig", [X + b, z, h - 2])
			main._dig_apply(X + b, z, h - 2)
	var a := Vector3i(X - 1, main.h_at(X - 1, 5) - 1, 5)
	var b := Vector3i(X + 3, main.h_at(X + 3, 5) - 1, 5)
	var pl: Dictionary = main.high.rope_plan(a, b, main.player.global_position)
	main.place_structure("rope_bridge", pl.cell, pl.rot)
	print("TEST host bruecke why='", pl.why, "' ", pl.cell)
	var bait = main.spawn_worker("Koeder", {})
	bait.global_position = Vector3(X - 5.5, main.ground_y(X - 5.5, 0) + 0.3, -8)
	bait.idle_spot = bait.global_position
	var e = main._spawn_enemy("orc", Vector3(X + 12.5, main.ground_y(X + 12.5, -8) + 0.4, -8))
	var h0 := {}
	for z in range(-14, 15):
		h0[z] = main.h_at(X - 1, z)
	var t := 0.0
	while t < 30.0 and is_instance_valid(e) and e.global_position.x > X - 2.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	var down := []
	for z in h0:
		if main.h_at(X - 1, z) != h0[z]:
			down.append([z, main.h_at(X - 1, z)])
	print("TEST host ork nach s=", t, " abgetragen=", down)
	var at: Vector2i = main.rivals.camps[0].at
	main.net_send("chat_test", [])
	await get_tree().create_timer(22.0).timeout   # der Gast steht jetzt beim König
	var k = main.rivals._folk[0].filter(func(q): return is_instance_valid(q) and q.base_kind == "rival_king")
	print("TEST host koenig da=", k.size(), " lager=", at, " gast=", main.players()[-1].global_position.snappedf(0.1))
	print("TEST DONE")
	await get_tree().create_timer(3.0).timeout
	get_tree().quit()
