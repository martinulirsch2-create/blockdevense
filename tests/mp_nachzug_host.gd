extends Node
## Host lädt einen Stand mitten in der Welle, ein Mitspieler tritt bei: beide sehen dieselben Gegner, Nachzügler und Reiter.
var m: Node3D


func _world() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.5).timeout
	m.autosave_t = -1e9
	m.player.hp = 1.0e6


func _ready() -> void:
	Game.reset()
	await _world()
	Game.give_axe()
	m.hour = 0.2
	m.wave = 9
	m._start_wave()
	m._wave_spawn("orc_rider", m._edge_pos(1.0))
	m.drop_items(Vector3(6, m.CAMP_H + 1.0, 6), {"wood": 7})
	await get_tree().create_timer(2.0).timeout
	var d: Dictionary = bytes_to_var(var_to_bytes(m.save_data()))
	m.queue_free()
	await get_tree().create_timer(0.5).timeout
	Game.reset()
	Net.my_name = "Host"
	Net.host()
	Game.load_data = d
	Game.load_pending = true
	await _world()
	m.trickle_timer = 9999.0
	m.late_troops[0][0] = 9999.0
	print("TEST host ready")
	while Net.remotes.is_empty() and OS.get_environment("BD_ALLEIN") == "":
		await get_tree().create_timer(0.2).timeout
	await get_tree().create_timer(12.0).timeout
	print("TEST h vorher: Welle ", get_tree().get_nodes_in_group("wave_foes").size(), " gezählt ", m.wave_alive, " unterwegs ", m.late_troops.size())
	print("TEST h zustand: ", m.late_troops.map(func(t): return [t[0], t[1], t[2].size()]))
	m.late_troops[0][0] = 0.0
	await get_tree().create_timer(8.0).timeout
	print("TEST h zustand: vorbei ", m.game_over, " Stunde ", m.hour, " Welle ", m.wave, " bezahlt ", m.wave_paid, " unterwegs ", m.late_troops.map(func(t): return [t[0], t[1], t[2].size()]), " gezählt ", m.wave_alive)
	print("TEST h nachher: Welle ", get_tree().get_nodes_in_group("wave_foes").size(), " Reiter ", get_tree().get_nodes_in_group("enemies").filter(func(e): return e.mount != null).size(), " Holz am Boden ", get_tree().get_nodes_in_group("drops").filter(func(o): return o.item == "wood" and o.amount == 7).size())
	await get_tree().create_timer(12.0).timeout
	print("TEST DONE")
	get_tree().quit()
