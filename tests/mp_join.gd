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
	get_tree().create_timer(160.0).timeout.connect(get_tree().quit)   # Test endet sicher
	var t := 0.0
	while t < 90.0:
		await get_tree().create_timer(1.0).timeout
		t += 1.0
		var w := get_tree().current_scene
		if w and w.has_method("save_data") and w.player:
			var p = w.player
			p.global_position = Vector3(1.5, w.h_at(1, 6) + 0.2, 6.5)
			p.rotation.y = -PI / 2   # schaut nach Osten zum Host
			p.cam.rotation.x = -0.1
			for i in 6:
				p.swing_n += 1
				await get_tree().create_timer(0.5).timeout
			await get_tree().create_timer(3.0).timeout   # Zeitabgleich abwarten
			var r = Net.remotes.values()[0] if not Net.remotes.is_empty() else null
			print("TEST join remotes=", Net.remotes.size(), " host_item=", r.item if r else "", " host_label=", r.label.text if r else "", " host_pos=", r.global_position.round() if r else Vector3.ZERO)
			var pal = w.structures.get(Vector3i(14, w.h_at(14, 3), 3))
			print("TEST join seed=", w.world_seed, " structs=", w.structures.size(), " palisade=", pal != null,
				" hour=", snappedf(w.hour, 0.1), " money=", Game.money, " wood=", Game.count("wood"), " axe=", Game.has_axe,
				" client=", Net.is_client(), " player_at=", w.player.global_position.round())
			get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/mp_join.png")
			get_tree().quit()
			return
	print("TEST join FAILED no world")
	get_tree().quit()
