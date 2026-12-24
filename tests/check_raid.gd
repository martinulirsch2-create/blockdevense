extends Node
## Trupps mit eigenen Zielen (raid.gd): kleines Dorf, jede Art greift einmal an; dazu Plan auf der Karte (s_raidmap.jpg, nur mit Fenster) und Morgenbericht.
var m: Node3D


func put(id: String, x: int, z: int) -> Node:
	for r in 8:
		for a in 16:
			var c := Vector3i(x + roundi(cos(a * TAU / 16.0) * r), 0, z + roundi(sin(a * TAU / 16.0) * r))
			c.y = m.h_at(c.x, c.z)
			if m.can_place(id, c, Vector3(999, 0, 999)):
				m.place_structure(id, c, 0)
				return m.get_child(m.get_child_count() - 1)
	print("TEST KEIN PLATZ ", id)
	return null


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	Game.give_axe()
	m.autosave_t = -1e9
	m.trickle_timer = 1e9
	m.hour = 14.95
	m.wave = 4
	m.day_count = 5
	m.player.hp = 1e6
	m.player.global_position = Vector3(3, m.CAMP_H + 1, 40)
	m.player.set_physics_process(false)
	Game.notified.connect(func(t): print("TEST meldung ", t))
	var hut := put("hut", -14, 6)
	var food := put("food_storage", 12, 8)
	food.inv.add("bread", 10)
	var farm := put("farmhouse", 14, -12)
	farm.set_meta("herd", {"chicken": 6, "feed": 9.0})
	var gun := put("ballista", -10, -14)
	for i in 14:   # Mauer nur im Osten
		put("palisade", 24, -7 + i)
	put("watchtower", 0, 18)
	await get_tree().create_timer(1.0).timeout
	print("TEST schwächste Seite ", snappedf(m.raid.weakest(), 0.01), " (Osten = 0 ist stark)")
	await get_tree().create_timer(6.0).timeout
	print("TEST Plan: ", m.raid.shown.map(func(t): return [t.name, t.want, snappedf(t.a, 0.01)]))
	if DisplayServer.get_name() != "headless":
		hut.hp = hut.max_hp * 0.4
		gun.hp = gun.max_hp * 0.8
		m.player.hud.toggle_map()
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_raidmap.jpg", 0.95)
		m.player.hud.toggle_map()
		hut.hp = hut.max_hp
		gun.hp = gun.max_hp
	m.hour = 1.0
	for q in [["food", "rat", food], ["herd", "wolf", farm], ["homes", "orc", hut], ["guns", "orc", gun], ["walls", "dwarf", null]]:
		var hp0: float = q[2].hp if q[2] else 0.0
		m._spawn_troop([q[1], q[1], q[1]], 0.8, q[0])
		var foes := get_tree().get_nodes_in_group("wave_foes")
		for e in foes:   # kürzerer Anmarsch
			e.global_position = Vector3(cos(0.8) * 34.0 + randf(), 0, sin(0.8) * 34.0 + randf())
			e.global_position.y = m.ground_y(e.global_position.x, e.global_position.z) + 0.6
			e.rally = Vector3.INF
		var t := 0.0
		Engine.time_scale = 2.0
		while t < 50.0 and foes.any(func(e): return is_instance_valid(e) and e.raid != ""):
			await get_tree().create_timer(1.0).timeout
			t += 1.0
			m.hour = 1.0
		Engine.time_scale = 1.0
		var alive: bool = q[2] == null or is_instance_valid(q[2]) and q[2].hp > 0
		print("TEST %s: fertig nach %d s, offen %s, Ziel steht %s (%s von %s), Verluste %s" % [q[0], t, foes.map(func(e): return e.raid if is_instance_valid(e) else "-"), alive,
			roundi(q[2].hp) if q[2] and alive else 0, roundi(hp0), m.raid.lost])
		for e in foes:
			if is_instance_valid(e):
				e.queue_free()
		await get_tree().create_timer(0.3).timeout
	if is_instance_valid(farm):
		print("TEST Hühner übrig ", farm.get_meta("herd").chicken, ", Brot ", food.inv.count("bread") if is_instance_valid(food) else "-")
	m.raid.dawn()
	print("TEST nach dem Morgen ", m.raid.lost, " ", m.raid.shown)
	print("TEST DONE")
	get_tree().quit()
