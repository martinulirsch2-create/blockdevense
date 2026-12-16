extends Node
## Steinhauer in der Höhle: bringen sie Stein ins Lager, ohne festzuhängen? Dazu Beruf-Sperre und Pfeilart.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	main.player.global_position = Vector3(60, 40, 60)
	main.place_structure("storage", main.plot_cell("storage"), 0)
	var store = get_tree().get_nodes_in_group("storages")[0]
	var ws := []
	for i in 3:
		var w = main.spawn_worker("M%d" % i, {}, true)
		w.gear.tool = "pickaxe"
		w.set_job("stone", true)
		w.set_area({"mine": 0})
		ws.append(w)
	# Sperre: vom Spieler vergeben -> 3 Tage kein Wechsel
	var lw = ws[0]
	var ok1: bool = lw.set_job("wood", true, true)
	print("TEST lock change_ok=", ok1, " job=", lw.job, " lock_h=", snappedf(lw.job_lock_h(), 0.1), " craft=", lw.stats.has("craft"))
	main.hour = 7.0
	Engine.time_scale = 4.0
	await get_tree().create_timer(300.0).timeout
	Engine.time_scale = 1.0
	var log := []
	for w in ws:
		log.append([w.worker_name, w.activity(), w.unstuck_n, main.in_mine(w.global_position).is_empty()])
	print("TEST mine store_stone=", store.inv.count("stone"), " workers=", log, " hour=", snappedf(main.hour, 0.1))
	print("TEST DONE")
	get_tree().quit()
