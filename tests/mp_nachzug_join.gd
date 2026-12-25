extends Node
var checker := false


func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true   # überlebt den Szenenwechsel beim Beitreten
	get_tree().root.add_child.call_deferred(c)
	await get_tree().create_timer(2.0).timeout
	Net.my_name = "Gast"
	Net.join("127.0.0.1")


func _check() -> void:
	while true:
		await get_tree().create_timer(0.5).timeout
		var m = get_tree().current_scene
		if m and m.has_method("save_data") and m.player:
			break
	for i in 9:
		await get_tree().create_timer(2.5).timeout
		var w = get_tree().current_scene
		if w == null or not w.has_method("save_data"):
			break
		var foes := get_tree().get_nodes_in_group("enemies").filter(func(e): return e.hp > 0 and not e.guard)
		print("TEST j Gegner ", foes.size(), " Reiter ", foes.filter(func(e): return e.mount != null).size(), " gezählt ", w.wave_alive, " unterwegs ", w.late_troops.size(), " Holz am Boden ", get_tree().get_nodes_in_group("drops").filter(func(o): return o.item == "wood" and o.amount == 7).size())
	print("TEST DONE")
	get_tree().quit()
