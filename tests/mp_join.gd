extends Node
## Mehrspieler-Test (Mitspieler): tritt 127.0.0.1 bei und prüft die geladene Welt.

var checker := false


func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)   # überlebt den Szenenwechsel
	await get_tree().create_timer(25.0).timeout   # Host braucht etwas, bis die Welt steht
	Net.my_name = "Gast"
	Net.status.connect(func(t): print("TEST join status: ", t))
	Net.join("127.0.0.1")


func _check() -> void:
	var t := 0.0
	while t < 90.0:
		await get_tree().create_timer(1.0).timeout
		t += 1.0
		var w := get_tree().current_scene
		if w and w.has_method("save_data") and w.player:
			await get_tree().create_timer(6.0).timeout   # Zeitabgleich abwarten
			var pal = w.structures.get(Vector3i(14, w.h_at(14, 3), 3))
			print("TEST join seed=", w.world_seed, " structs=", w.structures.size(), " palisade=", pal != null,
				" hour=", snappedf(w.hour, 0.1), " money=", Game.money, " wood=", Game.count("wood"), " axe=", Game.has_axe,
				" client=", Net.is_client(), " player_at=", w.player.global_position.round())
			get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/mp_join.png")
			get_tree().quit()
			return
	print("TEST join FAILED no world")
	get_tree().quit()
