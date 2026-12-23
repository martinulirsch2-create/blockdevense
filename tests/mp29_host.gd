extends Node
## Mehrspieler (Host): Pferd, Truppbefehl, Parade, Ereignis und Kleidung vom Mitspieler aus. Partner: mp29_join.


func _ready() -> void:
	Game.reset()
	Net.my_name = "Host"
	print("TEST host ok=", Net.host())
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.hour = 10.0
	main.player.set_physics_process(false)
	main.player.hp = 1.0e6
	var c := Vector3i(8, 0, 8)
	c.y = main.anchor_height("stable", c)
	main.place_structure("stable", c, 0)
	var w = main.spawn_worker("Krieger", {}, true)
	w.set_job("warrior", true)
	w.fights = 6
	w._update_label()
	var h = main.spawn_worker("Heilerin", {}, true)
	h.set_job("healer", true)
	h.gear.weapon = "heal_staff"
	print("TEST host ready")
	while Net.remotes.is_empty():
		await get_tree().create_timer(0.3).timeout
	await get_tree().create_timer(2.0).timeout
	var orc = main._spawn_enemy("troll", Vector3(20, main.ground_y(20, 20) + 0.3, 20))
	orc.hp = 1.0e5
	main.road.start("wounded", Vector3(24, main.ground_y(24, 6), 6))
	var ho = main.structures[c].get_node("Horse")
	get_tree().create_timer(0.1).timeout.connect(func():
		while is_instance_valid(orc):
			if orc.stun > 0.8:
				print("TEST host troll taumelt ", orc.stun)
				break
			await get_tree().process_frame)
	var tots: Array = main.castle_guns.filter(func(g): return g.kind == "totem")   # Endburg: vier zerschlägt der Host, das letzte der Mitspieler
	for k in 14:
		await get_tree().create_timer(1.5).timeout
		var r = Net.remotes.values()[0] if not Net.remotes.is_empty() else null
		print("TEST host t=", k, " reiter=", ho.peer != 0, " reitet=", r.riding if r else null, " schild=", r.shield != null and r.shield.visible if r else null, " krieger folgt=", w.boss_peer != 1, " hold=", w.hold, " abstand=%.1f" % (w._flat(r.global_position) if r else -1.0), " stun=%.1f" % orc.stun, " ereignis=", main.road.events.map(func(e): return [e.kind, e.node.done]))
		if k == 4:
			tots[0].cd = 999.0
			tots[0]._call_foe()
			for i in 4:
				tots[i].take_damage(9000.0)
		if tots.any(func(t): return is_instance_valid(t)) != (not main.citadel_done):
			print("TEST host FEHLER Endburg")
		if k == 13:
			print("TEST host endburg=", main.citadel_done)
		if k == 6:
			main.set_camp_level(2)
	print("TEST DONE")
	get_tree().quit()
