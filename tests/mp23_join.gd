extends Node
## Mehrspieler (Mitspieler) zu mp23_host.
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
	Net.status.connect(func(t): print("TEST join status: ", t))
	Net.join("127.0.0.1")


func _check() -> void:
	get_tree().create_timer(240.0).timeout.connect(get_tree().quit)
	while true:
		await get_tree().create_timer(0.5).timeout
		var w := get_tree().current_scene
		if w and w.has_method("save_data") and w.player:
			await get_tree().create_timer(1.0).timeout
			print("TEST join start research=", Game.research.keys())
			w.finish_research("beams")   # geht an den Host
			await get_tree().create_timer(10.0).timeout
			Game.chest_inv().add("wood", 3)
			print("TEST join chest=", Game.chest_inv().contents(), " (soll nur Holz sein) there=", w.has_structure("personal_chest"), " wall=", w.structures[Vector3i(12, w.h_at(12, 3), 3)].get_prompt())
			print("TEST join research=", Game.research.keys())
			for k in 6:
				print("TEST t", k, " ", get_tree().get_nodes_in_group("planted_trees").map(func(t): return [t.get_meta("planted"), snappedf(t.age, 0.1)]), " unix=", Time.get_unix_time_from_system())
				await get_tree().create_timer(1.0).timeout
			print("TEST join trees=", get_tree().get_nodes_in_group("planted_trees").map(func(t): return [t.get_meta("planted"), snappedf(t.age, 1.0), snappedf(t.scale.x, 0.01)]), " ruin0=", w.place_done(w.ruins[0]))
			print("TEST DONE")
			get_tree().quit()
			return
