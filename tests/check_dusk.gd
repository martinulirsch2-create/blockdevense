extends Node
## Abendablauf: Fackelring füllt sich nach und nach, morgens aus, stille Nacht ohne; Totem wächst nur mit Gaben; Endburg-Augen nur nachts
var bad := 0

func ok(n: String, v: bool, info := "") -> void:
	print("TEST %s %s %s" % [n, "OK" if v else "FEHLER", info])
	bad += 0 if v else 1


func _ready() -> void:
	get_tree().create_timer(70.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	main.player.set_physics_process(false)
	Game.has_axe = true
	var d = main.dusk
	var lit := func(h: float) -> int:
		main.hour = h
		await get_tree().create_timer(0.35).timeout
		return d.torches.filter(func(t): return t[2].visible).size()
	var n: Array = []
	for h in [12.0, 21.0, 22.5, 23.2, 23.93, 2.0, 5.95, 7.0]:
		n.append(await lit.call(h))
	ok("fackeln", n[0] == 0 and n[1] == 0 and n[2] > 0 and n[3] > n[2] and n[4] > n[3] and n[4] >= 20 and n[5] == n[4] and n[6] == 0 and n[7] == 0, str(n))
	var day := 0
	for k in range(3, 40):
		main.day_count = k
		if main.nights.tonight() == "calm":
			day = k
			break
	ok("stille nacht", day > 0 and await lit.call(23.9) == 0, "Tag %d" % day)
	main.day_count = 1
	var tot = main.get_node("Camp/Totem")
	var gr = tot.get_node("Growth")
	var on := func() -> int: return gr.runes.filter(func(r): return r.visible).size()
	ok("totem klein", gr.g == 0.0 and on.call() == 0)
	tot.stage = 1
	await get_tree().create_timer(0.7).timeout
	var a: int = on.call()
	main.story.given = 5
	await get_tree().create_timer(0.7).timeout
	ok("totem waechst", a > 0 and on.call() > a and gr.vines != null, "%d -> %d Runen" % [a, on.call()])
	main.hour = 23.999
	await get_tree().create_timer(1.0).timeout
	ok("horn", main.hour < 1.0 and tot.flare_t > 5.0 and main.wave_alive > 0, "%.2f %.1f" % [main.hour, tot.flare_t])
	if main.citadel:
		ok("endburg nachts", d.far.size() == 2 and d.far[0].visible)
		main.citadel_done = true
		await get_tree().create_timer(0.3).timeout
		ok("endburg gefallen", not d.far[0].visible)
	print("TEST ergebnis ", "ALLES OK" if bad == 0 else "%d FEHLER" % bad)
	print("TEST DONE")
	get_tree().quit()
