extends Node
## Zwölf Rammböcke (BD_PART=1: Häuptling, Troll, Wolf ...) aus allen Richtungen: kommen alle am Lager an? Und sind sie zu treffen?
var m


func _ready() -> void:
	get_tree().create_timer(115.0).timeout.connect(func(): print("TEST ZEIT"); get_tree().quit())
	Game.reset()
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.5).timeout
	m.autosave_t = -1e9
	m.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	m.player.hp = 1e9
	m.player.set_physics_process(false)
	m.player.global_position = Vector3(0, m.ground_y(0, 6) + 0.3, 6)
	m.hour = 0.5
	for a in range(-14, 15):   # Mauerring: Rammböcke sollen ans Holz, nicht außen herum irren
		for s in [Vector2i(a, -14), Vector2i(a, 14), Vector2i(-14, a), Vector2i(14, a)]:
			m.place_structure("palisade", Vector3i(s.x, m.h_at(s.x, s.y), s.y), 0 if absi(s.y) == 14 else 1)
	var walls := get_tree().get_nodes_in_group("structures").size()
	var kinds: Array = ["ram"] if OS.get_environment("BD_PART") != "1" else ["troll", "wolf", "orc", "spider", "rat", "orc_archer"]
	var es := []
	for i in 12:
		var e = m._spawn_enemy(kinds[i % kinds.size()], m._edge_pos(TAU * i / 12.0))
		if e:
			es.append([e, e.global_position, 0])
	print("TEST treffbar ", es.map(func(l): return (l[0].collision_layer & 512) != 0))
	Engine.time_scale = 2.0
	for t in 48:
		await get_tree().create_timer(2.0).timeout
		for l in es:
			var e = l[0]
			if not is_instance_valid(e) or e.hp <= 0:
				continue
			var p: Vector3 = e.global_position
			var d := Vector2(p.x, p.z).length()
			l[2] = l[2] + 1 if p.distance_to(l[1]) < 0.7 and maxf(absf(p.x), absf(p.z)) > 18.0 else 0
			l[1] = p
			if l[2] == 4:
				var hit := []
				for q in e.get_slide_collision_count():
					var c = e.get_slide_collision(q).get_collider()
					hit.append([c.name if c else null, e.get_slide_collision(q).get_normal().snapped(Vector3.ONE * 0.1)])
				print("TEST HÄNGT ", e.kind, " ", p.snapped(Vector3.ONE * 0.1), " ", roundi(d), " m t", t * 2, " Boden ", snappedf(m.ground_y(p.x, p.z), 0.1), " Wasser ", m.water_level(p.x, p.z), " bank ", e._bank(), " Weg ", e.path_pts.slice(0, 2), " stößt an ", hit, " cd ", snappedf(e.attack_cd, 0.1))
	print("TEST Mauern vorher ", walls, " nachher ", get_tree().get_nodes_in_group("structures").size())
	print("TEST Abstand am Ende ", es.map(func(l): return -1 if not is_instance_valid(l[0]) else roundi(Vector2(l[0].global_position.x, l[0].global_position.z).length())))
	get_tree().quit()
