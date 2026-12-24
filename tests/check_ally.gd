extends "res://tests/check_raid.gd"
## Diplomatie in den Nächten: Warnung ohne Wachturm, Verrat, gemeinsamer Überfall, Hilfe bei schwachem Signalfeuer.

func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	Game.give_axe()
	Game.add_money(1000)
	m.autosave_t = -1e9
	m.trickle_timer = 1e9
	m.day_count = 8
	m.wave = 6
	m.hour = 10.0
	m.player.hp = 1e6
	Game.notified.connect(func(t): print("TEST meldung ", t))
	Game.announced.connect(func(t): print("TEST ansage ", t))
	var dp = m.diplo
	dp.d.met = true
	dp.d.day = 8
	for i in 6:
		put("palisade", 24, -7 + i)
	dp.d.pact = [0, 3, 0, 0]
	dp.d.rep = [-60.0, 80.0, 0.0, 0.0]
	print("TEST Warner ", dp.scout_for_us(), " Verräter ", dp.traitor(), " gemeinsamer Feind ", dp.common_foe(1))
	m.raid.spy()
	print("TEST Plan ", m.raid.shown.map(func(t): return [t.name, t.tier, snappedf(fposmod(t.a, TAU), 0.01)]), " schwach ", m.raid.weakest())
	m.rivals.camps[0].army = 12
	print("TEST Angebote ", dp.deals(1).map(func(a): return [a.id, a.text, a.why]))
	dp.act(1, "strike")
	print("TEST Heer danach ", m.rivals.camps[0].army, " Ruf ", dp.d.rep)
	dp.d.help[1] = 1
	m.hour = 1.0
	m.wave_alive = 5
	var fire = m.get_node("Camp/Totem")
	fire.hp = fire.max_hp * 0.4
	dp._relief()
	await get_tree().create_timer(1.0).timeout
	print("TEST Helfer ", m.tax.guests(2).size(), " ", m.tax.guests(2).map(func(g): return roundi(Vector2(g.global_position.x, g.global_position.z).length())))
	dp._relief()
	print("TEST danach nicht noch einmal: ", m.tax.guests(2).size())
	print("TEST DONE")
	get_tree().quit()
