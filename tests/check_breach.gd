extends "res://tests/check_raid.gd"
## Schützen der Gegner nehmen die Geschützmannschaft aufs Korn; fällt eine Mauer, planen alle in der Nähe gleich neu.

func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	Game.give_axe()
	m.autosave_t = -1e9
	m.trickle_timer = 1e9
	m.hour = 1.0
	m.player.hp = 1e6
	m.player.global_position = Vector3(-30, m.ground_y(-30, 0) + 1, 0)
	var gun := put("ballista", 12, 0)
	var wall := put("palisade", 18, 2)
	var w = m.spawn_worker("Schuetze", {}, true)
	w.set_job("ballista", true)
	w.manning = gun
	w.set_physics_process(false)
	w.global_position = gun.global_position + Vector3.UP * 0.5
	m._spawn_troop(["orc_archer", "orc", "orc"], 0.0, "")
	var foes := get_tree().get_nodes_in_group("wave_foes")
	for e in foes:
		e.rally = Vector3.INF
		e.global_position = Vector3(26, m.ground_y(26, 1) + 0.5, 1 + randf())
		e.path_t = 2.5
	await get_tree().physics_frame
	for e in foes:
		var t = e._pick_target_raw()
		print("TEST ", e.kind, " zielt auf ", "Schütze" if t == w else t)
	wall.take_damage(1e5)
	print("TEST Wartezeit nach der Bresche ", foes.map(func(e): return snappedf(e.path_t, 0.01)))
	print("TEST DONE")
	get_tree().quit()
