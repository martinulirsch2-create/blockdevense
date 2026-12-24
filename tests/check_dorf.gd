extends Node
## Ein Tag in einem echten Dorf (SAVE = Kopie eines Spielstands): wer steht lange herum, warum, und wer hängt fest?
var m
var seen := {}
var acts := {}


func _ready() -> void:
	get_tree().create_timer(112.0).timeout.connect(_end)
	Game.reset()
	Game.load_pending = true
	Game.load_path = OS.get_environment("SAVE")
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	m.trickle_timer = 9999.0
	m.player.hp = 1e9
	m.hour = 7.0
	Engine.time_scale = 3.0
	print("TEST Dorf Tag ", m.day_count, " Arbeiter ", get_tree().get_nodes_in_group("workers").size(), " Bauwerke ", get_tree().get_nodes_in_group("structures").size())
	while true:
		await get_tree().create_timer(3.0).timeout
		for w in get_tree().get_nodes_in_group("workers"):
			var p: Vector3 = w.global_position
			var a: String = w.activity()
			var k := "%s | %s | %s" % [w.job, a, w.idle_reason()]
			acts[k] = acts.get(k, 0) + 1
			var l: Array = seen.get(w, [p, 0])
			l[1] = l[1] + 1 if l[0].distance_to(p) < 0.5 else 0
			l[0] = p
			seen[w] = l
			if l[1] == 8:
				print("TEST STEHT ", w.worker_name, " ", k, " ", p.snapped(Vector3.ONE * 0.1), " h ", snappedf(m.hour, 0.1), " Weg ", w.path.size(), " ok ", w.way_ok, " no_way ", w.no_way, " Auftrag ", w.errand.get("kind", ""), "/", w.errand.get("id", ""), " hängt ", snappedf(w.stuck_t, 0.1), " trägt ", w.carry)


func _end() -> void:
	var ks := acts.keys()
	ks.sort_custom(func(a, b): return acts[a] > acts[b])
	for k in ks.slice(0, 45):
		print("TEST ", acts[k], "x ", k)
	print("TEST Ende h ", m.hour, " Tag ", m.day_count, " befreit ", get_tree().get_nodes_in_group("workers").map(func(w): return w.unstuck_n))
	get_tree().quit()
