extends Node
## Mehrspieler (Mitspieler) zu mp29_host.
var checker := false


func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	Net.my_name = "Gast"
	Net.join("127.0.0.1")


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _check() -> void:
	var w: Node = null
	while w == null:
		await _wait(0.25)
		var c := get_tree().current_scene
		if c and c.has_method("save_data") and c.player:
			w = c
	await _wait(3.0)
	var p = w.player
	p.hp = 1.0e6
	var horses := get_tree().get_nodes_in_group("horses")
	var ws := get_tree().get_nodes_in_group("workers")
	print("TEST join pferde=", horses.size(), " trupp=", ws.map(func(x): return [x.job, x.rank(), x.rank_label.text if x.rank_label else ""]), " look=", Game.look_model())
	Game.add_item("sword", 1)
	Game.add_item("shield", 1)
	Game.equip_player("shield")
	Game.hotbar[0] = "sword"
	Game.select_slot(0)
	p.squad("follow")
	await _wait(1.5)
	var foe = get_tree().get_nodes_in_group("enemies")
	print("TEST join gegner=", foe.size(), " puppe=", foe[0].puppet if foe.size() else null)
	for f in foe:
		if f.kind == "troll":
			f.parried()
			await _wait(0.4)
			print("TEST join parade gesendet")
	horses[0].interact(p)
	await _wait(4.0)
	print("TEST join reitet=", p.horse != null, " ereignisse=", w.road.events.map(func(e): return e.kind))
	p.dismount()
	Game.add_item("bread", 1)
	for e in w.road.events:
		if e.kind == "wounded":
			e.node.interact(p)
	p.squad("hold")
	await _wait(6.0)
	print("TEST join look=", Game.look_model(), " figur=", p.body_fig.model.scene_file_path, " ereignisse=", w.road.events.map(func(e): return [e.kind, e.node.done]), " remotes=", Net.remotes.size())
	var tots: Array = w.castle_guns.filter(func(g): return is_instance_valid(g) and g.kind == "totem")
	print("TEST join alte totems=", tots.size(), " schon gewonnen=", w.citadel_done)
	tots[0].take_damage(9000.0)
	await _wait(2.5)
	print("TEST join endburg=", w.citadel_done, " ende=", p.hud.end_panel != null)
	print("TEST DONE")
	get_tree().quit()
