extends Node
## Mehrspieler (Host): große Höhle, Rudel, Fallgrube und Pech beim Mitspieler. Partner: mp31_join.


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
	await get_tree().create_timer(1.0).timeout
	main.bigcave._settle()
	main.wildlife._settle()
	var c := Vector3i(10, 0, 8)
	c.y = main.anchor_height("pit_trap", c)
	main.place_structure("pit_trap", c, 0)
	var trap = main.structures[c]
	print("TEST host ready hoehlen=", main.bigcave.sites.size(), " bauten=", main.wildlife.dens.size())
	while Net.remotes.is_empty():
		await get_tree().create_timer(0.3).timeout
	await get_tree().create_timer(5.0).timeout
	var o = main._spawn_enemy("orc", trap.global_position + Vector3.UP * 0.5)
	o.hp = 1.0e5
	for k in 12:
		await get_tree().create_timer(1.5).timeout
		var s: Dictionary = main.bigcave.sites[0]
		print("TEST host t=", k, " falle=", trap.get_meta("sprung", false), " unten gebaut=", s.node != null, " gegner=", s.live.size(), " bosshp=", s.boss.hp if s.get("boss") != null and is_instance_valid(s.boss) else null, " tot=", s.dead, " pech=", main.film.cells.size(), " kristalle=", get_tree().get_nodes_in_group("harvest_crystal").size())
	print("TEST DONE")
	get_tree().quit()
