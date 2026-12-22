extends Node
## Mitspieler: siehe tests/mp_totem_host.gd.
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
	get_tree().create_timer(150.0).timeout.connect(get_tree().quit)
	var w = null
	while w == null or not w.has_method("save_data") or not w.player:
		await get_tree().create_timer(0.3).timeout
		w = get_tree().current_scene
	print("TEST join stand=", w.stall("worker_stall") != null, " wartet=", w.stall_wait(w.stall("worker_stall")) if w.stall("worker_stall") else -1.0)
	var tot = w.get_node("Camp/Totem")
	var seen := false
	var taken := false
	var paid := false
	var asked := false
	var blessed := false
	var g0 := 0
	for i in 260:
		await get_tree().create_timer(0.2).timeout
		seen = seen or tot.vision_t > 0.0
		if w.totem_gold > 0 and not taken:
			taken = true
			g0 = Game.money
			print("TEST join sieht Gold=", w.totem_gold, " haendler=", w.has_node("Haendler"), " briefe=", Game.letters.size())
			tot.interact(w.player)
		if taken and Game.money > g0 and not paid:
			paid = true
			print("TEST join kasse+=", Game.money - g0, " bereit=", w.totem_gold, " aus=", w.fire_out)
		if paid and w.pact == "" and w.hour >= 16.0 and not asked:
			asked = true
			var id: String = tot.offer()
			for k in tot.price(id):
				Game.add_item(k, tot.price(id)[k] + 1)
			w.ask_pact(id)
			w.ask_pact(id)   # doppelt geklickt: nur einmal bezahlt
		if asked and w.pact != "" and not blessed:
			blessed = true
			print("TEST join segen=", w.pact, " übrig (je 1 oder mehr)=", tot.price(w.pact).keys().map(func(k): return Game.count(k)), " anführer=", get_tree().get_nodes_in_group("leaders").map(func(e): return [e.get_meta("boss_name"), roundi(e.hp), roundi(e.get_meta("max_hp")), e.has_node("Banner"), e.puppet]))
		if w.game_over:
			break
	print("TEST join vision=", seen, " stage=", tot.stage, " brot=", "bread" in Game.blueprints, " haendler=", w.has_node("Haendler"), " hp=", tot.hp, " verloren=", w.game_over)
	print("TEST DONE")
	get_tree().quit()
