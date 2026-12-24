extends Node
## Mitspieler: siehe tests/mp_tax_host.gd.
var checker := false

func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	await get_tree().create_timer(1.0).timeout
	Net.my_name = "Gast"
	Net.join("127.0.0.1")


func _check() -> void:
	get_tree().create_timer(180.0).timeout.connect(get_tree().quit)
	var w = null
	while w == null or not w.has_method("save_data") or not w.player:
		await get_tree().create_timer(0.3).timeout
		w = get_tree().current_scene
	var t = w.tax
	for i in 150:
		await get_tree().create_timer(0.2).timeout
		if t.waiting() and w.hour >= 11.5 and t.has_node("Collector"):
			break
	print("TEST join briefe=", Game.letters.map(func(l): return l.title if l is Dictionary else l), " fordert=", t.d.owed, " stelle=", t.get_node("Collector").global_position.round() if t.has_node("Collector") else "-")
	Game.add_item("wood", 9)
	t.choose("pay")
	t.choose("pay")   # doppelt geklickt
	await get_tree().create_timer(2.0).timeout
	print("TEST join holz übrig=", Game.count("wood"), " stand=", t.d.state, " angebot=", t.d.offer)
	t.choose("troops")
	await get_tree().create_timer(4.0).timeout
	var gs: Array = t.guests()
	print("TEST join soldaten=", gs.size(), " figur=", gs.map(func(g): return g.model_key), " ", gs[0].get_prompt() if gs else "")
	var most := []
	for i in 70:
		await get_tree().create_timer(0.3).timeout
		var r := get_tree().get_nodes_in_group("enemies").filter(func(e): return is_instance_valid(e) and str(e.kind).begins_with("royal"))
		if r.size() > most.size():
			most = r.map(func(e): return e.kind)
			if most.size() > 5:
				print("TEST join sieht hauptmann level=", r[0].level, " abbild=", r[0].puppet)
		if t.d.beaten > 0:
			break
	print("TEST join trupp=", most.size(), " ", most, " abgewehrt=", t.d.beaten, " briefe=", Game.letters.map(func(l): return l.title))
	print("TEST DONE")
	get_tree().quit()
