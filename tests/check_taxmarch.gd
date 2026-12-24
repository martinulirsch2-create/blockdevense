extends Node
## Strafexpedition ohne Spieler in der Nähe: ziehen die Soldaten bis ins Dorf, kämpfen geliehene Soldaten dagegen, gehen sie abends heim?
var m


func w(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await w(2.0)
	m.trickle_timer = 9999.0
	Game.player_class = "bauer"
	Game.skip_intro(load("res://scripts/totem.gd").QUESTS)
	Game.set_ui_open(false)
	m.camp_level = 3
	Game.camp_level = 3
	var t = m.tax
	m.day_count = 9
	m.hour = 9.6
	t.d.merge({"on": true, "next": 12, "strikes": 1, "army": 9, "debt": {"gold": 10}, "owed": {"gold": 90}}, true)
	m.player.set_physics_process(false)
	m.player.global_position = Vector3(0, 60, 0)
	await w(1.5)
	print("TEST Soldaten ", t.men.size(), " aus ", t.side())
	for i in 14:
		await w(5.0)
		m.hour = 10.0
		m.player.hp = 100.0
		var ds: Array = t.men.filter(func(e): return is_instance_valid(e)).map(func(e): return roundi(Vector2(e.global_position.x, e.global_position.z).length()))
		print("TEST ", (i + 1) * 5, " s Abstand ", ds, " Feuer ", m.get_node("Camp/Totem").hp)
		if i == 7:
			for k in 4:
				t._guest(k, 20)
			print("TEST vier Soldaten geliehen")
	print("TEST geliehene leben ", t.guests().size(), " Gegner ", t.men.size())
	m.hour = 18.1
	await w(12.0)
	print("TEST Heimweg ", t.men.map(func(e): return roundi(Vector2(e.global_position.x, e.global_position.z).length())), " Zug ", t.d.army, " abgewehrt ", t.d.beaten)
	print("TEST fertig")
	get_tree().quit()
