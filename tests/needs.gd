extends Node
## Prüft: Hütte, Durst/Brunnen, Zufriedenheit, Schlafzeiten, Gegner nur nachts. SHOT_DIR = Bilder.

var dir := ""
var main: Node3D


func _shot(name: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _ready() -> void:
	get_tree().create_timer(300.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	dir = OS.get_environment("SHOT_DIR")
	Game.reset()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait(1.0)
	main.hour = 12.0
	Game.give_axe()
	main._spawn_merchant(true)
	print("TEST hut_bp=", "hut" in Game.blueprints)
	main.place_structure("well", Vector3i(9, main.h_at(9, 1), 1), 0)
	var hc := Vector3i(-3, main.h_at(-3, 4), 4)
	main.place_structure("hut", hc, 1)
	var hut = main.structures.get(hc)
	print("TEST hut placed=", hut != null, " cells=", hut.cells if hut else [], " in_group=", hut.is_in_group("huts") if hut else false)
	var hc2 := Vector3i(-6, main.h_at(-6, 4), 4)
	main.place_structure("hut", hc2, 1)
	var hut2 = main.structures.get(hc2)
	var a = main.spawn_worker("Anna", {}, true)
	var b = main.spawn_worker("Bodo", {}, true)
	var c = main.spawn_worker("Carl", {}, true)
	b.set_job("warrior", true)
	b.toggle_hold()
	await _wait(2.0)
	print("TEST homes a=", a.home != null, " b=", b.home != null, " different=", a.home != b.home, " c=", c.home != null, " (eine Hütte je Arbeiter)")
	if a.home != hut:   # Rest des Tests: Anna wohnt in "hut", Bodo in "hut2"
		var t0 = hut
		hut = hut2
		hut2 = t0
	# Durst: Arbeiter geht zum Brunnen
	a.thirst = 20.0
	a.water_q = 0.7
	var t := 0.0
	while a.thirst < 99.0 and t < 40.0:
		await _wait(0.5)
		t += 0.5
	print("TEST drink thirst=", int(a.thirst), " water_q=", a.water_q, " took=", t)
	print("TEST mood a: ", a.mood_text(), " mult=", a.mood_mult())
	print("TEST mood c (keine Hütte): ", c.mood_text())
	# Mittag: Krieger schläft, Arbeiter wach
	t = 0.0
	while b.sleeping == 0 and t < 40.0:
		await _wait(0.5)
		t += 0.5
	print("TEST noon: warrior_sleeping=", b.sleeping, " worker_sleeping=", a.sleeping, " zzz=", hut2.get_node("Zzz").visible, " took=", t)
	print("TEST hut prompt: ", hut.get_prompt())
	# Nacht: Arbeiter schlafen, Krieger wach
	main.hour = 22.0
	t = 0.0
	while (a.sleeping == 0 or c.sleeping == 0) and t < 50.0:
		await _wait(0.5)
		t += 0.5
	print("TEST night: a_doing=", a.activity(), " errand=", a.errand, " threat=", a.threat_t, " wake_t=", a._wake_t - a.clock, " worker_a=", a.sleeping, " worker_c=", c.sleeping, " warrior=", b.sleeping, " a_visible=", a.visible, " took=", t)
	var p = main.player
	p.global_position = Vector3(-1.5, main.h_at(-1, 8) + 0.3, 8.5)
	p.rotation.y = atan2(-(hut.global_position.x - p.global_position.x), -(hut.global_position.z - p.global_position.z))
	p.cam.rotation.x = -0.15
	main.hour = 22.0
	await _shot("needs_night")
	# Gegner nur nachts
	Game.waves_done = 1
	main.hour = 12.0
	main.trickle_timer = 0.0
	var before: int = main.trickle_alive
	await _wait(3.0)
	print("TEST day trickle_spawned=", main.trickle_alive - before)
	main.hour = 23.0
	await _wait(0.5)
	main.trickle_timer = 0.0
	await _wait(2.0)
	print("TEST night trickle_spawned=", main.trickle_alive - before)
	main.hour = 9.5
	await _wait(1.0)
	t = 0.0
	while a.sleeping != 0 and t < 10.0:
		await _wait(0.5)
		t += 0.5
	p.global_position = Vector3(-1.5, main.h_at(-1, 8) + 0.3, 8.5)
	await _shot("needs_day")
	print("TEST morning: worker_a=", a.sleeping, " a_visible=", a.visible, " warrior=", b.sleeping)
	var d: Dictionary = main.save_data()
	print("TEST save thirst=", d.workers[0].has("thirst"), " mood=", d.workers[0].get("mood"))
	print("TEST DONE")
	get_tree().quit()
