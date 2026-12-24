extends "res://tests/check_raid.gd"
## Handwerker ohne Werkstatt flickt beschädigte Mauern mit Material aus dem Lager.

func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	Game.give_axe()
	m.autosave_t = -1e9
	m.trickle_timer = 1e9
	m.hour = 9.0
	var store := put("storage", -10, -6)
	store.inv.add("wood", 40)
	store.inv.add("stone", 40)
	var walls := [put("palisade", 14, 4), put("palisade", 18, -6), put("stone_wall", -16, 10), put("ballista", 8, 14)]
	for s in walls:
		s.hp = s.max_hp * 0.4
	var fresh := put("palisade", 6, -16)   # eben erst getroffen: noch nicht
	fresh.take_damage(30.0)
	var w = m.spawn_worker("Flick", {}, true)
	w.set_job("craft", true)
	Engine.time_scale = 4.0
	var seen := {}
	for t in 260:
		await get_tree().create_timer(1.0).timeout
		m.hour = 9.0
		w.hunger = 100.0
		w.thirst = 100.0
		if w.order.get("id", "") == "mend":
			seen[w.status_text() if w.has_method("status_text") else "mend"] = true
		if walls.all(func(s): return s.hp >= s.max_hp):
			print("TEST alles heil nach ", t, " s")
			break
	print("TEST Leben ", walls.map(func(s): return [s.id, roundi(s.hp), roundi(s.max_hp)]), " frisch getroffen ", roundi(fresh.hp), "/", roundi(fresh.max_hp))
	print("TEST Lager Holz ", store.inv.count("wood"), " Stein ", store.inv.count("stone"), " trägt ", w.carry, " Auftrag ", w.order, " ", seen.keys())
	print("TEST DONE")
	get_tree().quit()
