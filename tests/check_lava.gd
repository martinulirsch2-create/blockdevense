extends Node
## Zwergenmine: Wachen im Lavaraum leben nach 12 s Ruhe noch, dann jagen sie den Spieler über Brücke und Graben.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	var d: Dictionary = main.dungeons.filter(func(o): return o.kind == "dwarf")[0]
	var u0: float = 2 * (main._dg_rl(d) + 1)
	var f: float = main._dg_floor(d)
	var p = main.player
	p.global_position = main._dg_pos(d, u0 - 6.0, 0, f + 0.2)   # vor der Tür: wach, aber außer Sicht
	var foes := get_tree().get_nodes_in_group("enemies").filter(func(e):
		var l: Vector2i = main._dg_local(d, floori(e.global_position.x), floori(e.global_position.z))
		return e.has_meta("dungeon") and e.get_meta("dungeon") == d.idx and l.x >= u0 and l.x < u0 + main._dg_rl(d))
	var show := func(t: String) -> void:
		for e in foes:
			if not is_instance_valid(e):
				print("TEST ", t, " weg")
				continue
			var l: Vector2i = main._dg_local(d, floori(e.global_position.x), floori(e.global_position.z))
			print("TEST ", t, " ", e.kind, " u=", l.x - u0, " v=", l.y, " y=", snappedf(e.global_position.y - f, 0.1), " hp=", e.hp)
	show.call("start")
	for i in 24:
		p.hp = 100.0
		await get_tree().create_timer(0.5).timeout
	show.call("ruhe")
	p.global_position = main._dg_pos(d, u0 + 1.0, 0, f + 0.2)
	for i in 30:
		p.hp = 100.0
		p.global_position = main._dg_pos(d, u0 + 1.0, 0, f + 0.2)   # nicht wegstoßen lassen
		await get_tree().create_timer(0.5).timeout
	show.call("jagd")
	print("TEST spieler ", p.global_position - main._dg_pos(d, u0, 0, f))
	print("TEST DONE")
	get_tree().quit()
