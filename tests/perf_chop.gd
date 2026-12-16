extends Node
## Ruckler beim Bäumefällen: Zeit je Schlag und längster Frame danach.
var worst := 0.0
var last := 0
func _process(_d: float) -> void:
	var now := Time.get_ticks_usec()
	if last > 0:
		worst = maxf(worst, (now - last) / 1000.0)
	last = now
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(3.0).timeout
	var p = main.player
	Game.give_axe()
	for k in 4:
		var best: Node = null
		var bd := INF
		for n in get_tree().get_nodes_in_group("harvest_wood"):
			var d: float = n.global_position.distance_to(p.global_position)
			if d < bd:
				bd = d
				best = n
		p.global_position = best.global_position + Vector3(1.5, 0.3, 0)
		await get_tree().create_timer(1.5).timeout
		worst = 0.0
		var t_hit := 0.0
		var t_max := 0.0
		var fell_ms := 0.0
		var hits := 0
		while is_instance_valid(best) and best.hp > 0 and hits < 80:
			var t0 := Time.get_ticks_usec()
			best.chop("iron_axe", false, null, 1.0)
			var dt := (Time.get_ticks_usec() - t0) / 1000.0
			hits += 1
			t_hit += dt
			t_max = maxf(t_max, dt)
			if best.hp <= 0:
				fell_ms = dt
			await get_tree().create_timer(0.25).timeout
		var w_hit := worst
		worst = 0.0
		await get_tree().create_timer(4.0).timeout
		print("TEST tree ", k, " hits=", hits, " chop_avg=", snappedf(t_hit / hits, 0.01), "ms chop_max=", snappedf(t_max, 0.01), " fell=", snappedf(fell_ms, 0.01), " worst_frame_hitting=", snappedf(w_hit, 0.1), " worst_frame_after=", snappedf(worst, 0.1))
	get_tree().quit()
