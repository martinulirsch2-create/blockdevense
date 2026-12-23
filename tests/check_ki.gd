extends Node
## Beobachtet eine ganze Welle: wer bleibt irgendwo hängen? BD_PART = Welt-Zahl (0 = ohne Mauer, 1 = Mauerring, 2 = Mauerring mit Tor)
var m
var last := {}     # Gegner -> [Ort, still seit, letzter Angriff]
var bad := {}
var died := [0, 0]
const R := 16


func _ready() -> void:
	get_tree().create_timer(108.0).timeout.connect(func(): _end("Zeit"))
	var part := int(OS.get_environment("BD_PART"))
	Game.reset()
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.5).timeout
	m.autosave_t = -1e9
	m.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	if part > 0:
		for a in range(-R, R + 1, 1):
			for s in [Vector2i(a, -R), Vector2i(a, R), Vector2i(-R, a), Vector2i(R, a)]:
				if not (part == 2 and s.y == R and absi(a) < 2):
					m.place_structure("palisade", Vector3i(s.x, m.h_at(s.x, s.y), s.y), 0 if absi(s.y) == R else 1)
	m.player.set_physics_process(false)
	m.player.global_position = Vector3(0, m.ground_y(0, 4) + 0.3, 4)
	m.player.hp = 1e9
	m.hour = 0.5
	m.wave = [7, 11, 15][part]
	m._start_wave()
	Engine.time_scale = 2.0
	print("TEST Start Welle ", m.wave, " ", m.wave_title, " Gegner ", m.wave_alive)
	var t := 0
	while true:
		await get_tree().create_timer(1.0).timeout
		t += 1
		_look(t)
		if t > 170:
			break
	_end("fertig")


func _look(t: int) -> void:
	for e in get_tree().get_nodes_in_group("wave_foes"):
		if e.hp <= 0:
			continue
		var p: Vector3 = e.global_position
		var l: Array = last.get(e, [p, t, 0.0])
		if l[0].distance_to(p) > 0.8 or e.attack_cd > 0.0 or t < 3 or Time.get_ticks_msec() / 1000.0 < e.rally_until:
			last[e] = [p, t, 0.0]
			continue
		last[e] = l
		if t - l[1] >= 7:
			var k := "%s %s" % [e.kind, Vector3i(p)]
			if not bad.has(k):
				var g = e.path_pts[0] if e.path_pts.size() else null
				bad[k] = "ab s%d Boden %.1f Wasser %.1f Lager %d m Weg %s wand %s hängt %.1f v %s" % [t, m.ground_y(p.x, p.z), m.water_level(p.x, p.z), Vector2(p.x, p.z).length(), g, e.wall_goal, e.stuck_t, e.velocity.snapped(Vector3.ONE * 0.1)]


func _end(why: String) -> void:
	for k in bad:
		print("TEST HÄNGT ", k, " ", bad[k])
	var ds := get_tree().get_nodes_in_group("wave_foes").map(func(e): return roundi(Vector2(e.global_position.x, e.global_position.z).length()))
	ds.sort()
	print("TEST ", why, " übrig ", ds.size(), " Abstände ", ds, " Bauwerke ", get_tree().get_nodes_in_group("structures").size())
	get_tree().quit()
