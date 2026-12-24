extends Node
## Brückenwache zu zweit: der Mitspieler steht an der Brücke und greift an, der Host bleibt im Lager.
var m


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	Game.reset()
	Net.my_name = "Host"
	Net.host()
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await wait(3.0)
	m.autosave_t = -1e9
	m.hour = 11.0
	m.player.hp = 1.0e6
	m.tax.d.favour = 9.0
	print("TEST host ready lauf ", hash(m.river_z))
	var g: Node = m.get_node("BridgeGuard")
	for i in 90:
		await wait(1.0)
		if i % 6 == 0:
			var up: Array = g.men[0].values().filter(func(e): return is_instance_valid(e) and e.hp > 0)
			print("TEST h wachen ", up.size(), " wach ", up.filter(func(e): return e.alerted).size(), " gunst ", m.tax.d.favour, " ziel ", up.filter(func(e): return e.alerted and e.provoker != null and e.provoker != m.player).size())
	get_tree().quit()
