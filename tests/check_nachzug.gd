extends Node
## Mitten in der Welle: Pause hält die Nachzügler an, und Speichern + Laden behält sie samt Pferden der Reiter.
var bad := 0


func ok(b: bool, t: String) -> void:
	print("TEST ", "ok   " if b else "FEHLER ", t)
	bad += int(not b)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var m: Node3D = load("res://main.tscn").instantiate()
	m.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	Game.give_axe()
	m.hour = 0.2
	m.wave = 9   # nächste: 10, mit Boss
	m._start_wave()
	m._send_later(3.0, "Orc Wave", ["orc", "orc"], 0.0, "")
	var e = m._wave_spawn("orc_rider", m._edge_pos(1.0))
	ok(e.mount != null, "Reiter sitzt auf")
	var n: int = m.late_troops.size()
	var foes := get_tree().get_nodes_in_group("wave_foes").size()
	print("TEST unterwegs ", n, " da ", foes, " gezählt ", m.wave_alive)
	get_tree().paused = true
	await get_tree().create_timer(4.0).timeout
	ok(m.late_troops.size() == n and get_tree().get_nodes_in_group("wave_foes").size() == foes, "in der Pause kommt niemand")
	var d: Dictionary = m.save_data()
	get_tree().paused = false
	await get_tree().create_timer(4.5).timeout
	ok(m.late_troops.size() == n - 1 and get_tree().get_nodes_in_group("wave_foes").size() >= foes + 2, "danach kommen sie")
	ok(d.late_troops.size() == n and d.wave_foes.any(func(f): return f[4] >= 0), "im Spielstand")
	m.queue_free()
	await get_tree().create_timer(1.0).timeout
	Game.load_data = bytes_to_var(var_to_bytes(d))
	Game.load_pending = true
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(0.5).timeout
	var now := get_tree().get_nodes_in_group("wave_foes")
	var left: int = m.late_troops.reduce(func(s, t): return s + t[2].size(), 0)
	print("TEST geladen: da ", now.size(), " unterwegs ", m.late_troops.size(), " gezählt ", m.wave_alive)
	ok(m.late_troops.size() == n and now.any(func(f): return f.mount != null), "geladen: Nachzügler und Reiter sind noch da")
	ok(m.wave_alive == now.size() + left, "Zählung stimmt")
	m.wave_dawn()
	await get_tree().create_timer(0.3).timeout
	ok(m.late_troops.is_empty() and m.wave_alive <= get_tree().get_nodes_in_group("wave_foes").size(), "nach 6 Uhr kommt niemand mehr")
	print("TEST Fehler ", bad)
	print("TEST DONE")
	get_tree().quit()
