extends Node
## Mehrspieler: der Host arbeitet, kämpft, angelt; der Mitspieler (mp_acts_join) schreibt mit, was er sieht. BD_PORT setzen.
func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Net.my_name = "Host"
	var ok = Net.host()
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 99999.0
	print("TEST host ready ", ok)
	while Net.remotes.is_empty():
		await get_tree().create_timer(0.3).timeout
	await get_tree().create_timer(6.0).timeout
	var p = main.player
	for id in ["hand_axe", "iron_pickaxe", "shovel", "cobble", "bucket", "bow", "iron_sword", "fishing_rod"]:
		Game.add_item(id, 1)
		Game.set_hotbar_slot(0, id)
		Game.select_slot(0)
		p._on_hotbar_changed()
		await get_tree().create_timer(0.7).timeout
		p.attack_cd = 0.0
		p.stamina = 100.0
		match id:
			"bucket": p._bucket_fill("water_bucket", "splash")
			"bow": p.draw_t = 0.8; p.set_physics_process(false)
			"iron_sword": p.blocking = true; p.set_physics_process(false)
			"fishing_rod":
				var b: Node3D = p._bobber()
				main.add_child(b)
				b.global_position = p.global_position - p.global_basis.z * 5.0
				p.fishing = {"phase": "wait", "nib": -1.0, "node": b, "t": 99.0, "from": p.global_position, "y": b.global_position.y}
			_: p._attack()
		await get_tree().create_timer(1.0).timeout
		p.draw_t = -1.0
		p.blocking = false
		p.set_physics_process(true)
	p.carry_animal("sheep")
	await get_tree().create_timer(1.2).timeout
	p.set_down_animal()
	var e = main._spawn_enemy("dark_knight", p.global_position + Vector3(6, 0.2, 0))
	await get_tree().create_timer(1.0).timeout
	e._special("sp_dash", p)
	await get_tree().create_timer(4.0).timeout
	print("TEST DONE")
	get_tree().quit()
