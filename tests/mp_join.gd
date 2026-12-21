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
	await get_tree().create_timer(float(OS.get_environment("BD_JOIN_WAIT")) if OS.get_environment("BD_JOIN_WAIT") != "" else 25.0).timeout   # Host braucht etwas, bis die Welt steht
	Net.my_name = "Gast"
	Net.status.connect(func(t): print("TEST join status: ", t))
	Net.join("127.0.0.1")


func _check() -> void:
	get_tree().create_timer(260.0).timeout.connect(get_tree().quit)   # Test endet sicher
	var t := 0.0
	while t < 200.0:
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
			# Schritt 3: eigene Änderungen, dann die des Hosts prüfen
			var tree_pos: Vector3 = _nearest(w, "harvest_wood", Vector3(10, 0, 10)).global_position
			w.place_structure("wood_block", Vector3i(16, w.h_at(16, 6), 6), 0)
			var pal = w.structures.get(Vector3i(14, w.h_at(14, 3), 3))
			if pal:
				w.remove_structure(pal)
			w.dig(18, -16)
			var pick = _nearest(w, "pickups", Vector3(3, 0, 3))
			if pick:
				pick.interact(p)
			await get_tree().create_timer(12.0).timeout
			for i in 60:   # langsamer Rechner: warten, bis der Host seine Bauten gesetzt hat
				if w.structures.has(Vector3i(-12, w.h_at(-12, 4), 4)):
					break
				await get_tree().create_timer(1.0).timeout
			var tr = _nearest(w, "harvest_wood", Vector3(10, 0, 10))
			var box = w.structures.get(Vector3i(-12, w.h_at(-12, 4), 4))
			print("TEST join sees host: stone_wall=", w.structures.has(Vector3i(16, w.h_at(16, 3), 3)),
				" tree_felled=", tr == null or tr.global_position.distance_to(tree_pos) > 0.5 or tr.hp <= 0,
				" dug=", w.dig_log.has(Vector2i(-20, 20)), " ammo_box_arrows=", box.inv.count("arrow") if box else -1)
			# Balken des Hosts: gleiche Zellen und Lage; abreißen und einen eigenen legen
			var by: int = maxi(w.h_at(20, 10), w.h_at(23, 13)) + 2
			var bm = w.structures.get(Vector3i(21, by, 11))
			print("TEST join beam=", bm.id if bm else "-", " cells=", bm.cells if bm else [], " pos=", bm.position if bm else Vector3.ZERO,
				" block_on_beam=", w.structures.has(Vector3i(21, by + 1, 11)), " can_on_beam=", w.can_place("wood_block", Vector3i(22, by + 1, 12), Vector3.ZERO),
				" can_float=", w.can_place("wood_block", Vector3i(22, by + 1, 11), Vector3.ZERO))
			if bm:
				w.remove_structure(bm)
			w.place_structure("wood_block", Vector3i(20, by, 13), 0)
			var bp2: Dictionary = w.beam_plan(Vector3i(20, by, 10), Vector3i(20, by, 13), Vector3.ZERO)
			print("TEST join beam2 why='", bp2.why, "'")
			w.place_structure("beam", bp2.cell, bp2.rot)
			await get_tree().create_timer(2.0).timeout   # der Block auf dem abgerissenen Balken stürzt ein (entscheidet der Host)
			print("TEST join block_fell=", not w.structures.has(Vector3i(21, by + 1, 11)))
			print("TEST join seed=", w.world_seed, " structs=", w.structures.size(), " palisade=", pal != null,
				" hour=", snappedf(w.hour, 0.1), " money=", Game.money, " wood=", Game.count("wood"), " axe=", Game.has_axe,
				" client=", Net.is_client(), " player_at=", w.player.global_position.round())
			# Schritt 4: Abbilder von Gegnern und Arbeitern
			var foes := get_tree().get_nodes_in_group("enemies").filter(func(e): return e.puppet)
			var wps := get_tree().get_nodes_in_group("workers").filter(func(x): return x.puppet)
			print("TEST join step4: enemy_puppets=", foes.size(), " worker_puppets=", wps.size(),
				" worker=", wps[0].worker_name + "/" + wps[0].job if wps else "-", " net_nodes=", w.net_nodes.size())
			if wps:
				wps[0].set_job("wood")   # geht an den Host
				# Schritt 5: Ausrüstung und Tasche aus dem eigenen Rucksack, Gold und Baupläne für alle
				Game.add_item("seed_wheat", 3)
				print("TEST join give: equip_axe=", wps[0].equip("axe"), " seeds_left=", wps[0].bag_put("seed_wheat", 3), " axe_now=", Game.count("axe"))
			Game.add_money(5)
			Game.unlock_blueprint("torch")
			for e in foes:
				if e.kind == "orc":
					e.take_damage(15.0)
					print("TEST join hit orc #", e.net_id, " at ", e.global_position.round())
					break
			await get_tree().create_timer(3.0).timeout
			if wps:
				wps[0].bag_take("seed_wheat", 1)
				await get_tree().create_timer(3.0).timeout
				print("TEST join step5: seeds_back=", Game.count("seed_wheat"), " worker_tool=", wps[0].gear.tool, " bag=", wps[0].bag.count("seed_wheat"), " money=", Game.money)
			# Schritt 6: Chat, Spielstand an den Host, niedergeschlagen werden und Hilfe bekommen
			var heard := []
			Game.chat.connect(func(t): heard.append(t))
			Net.chat_send("Hallo Host")
			Net.send_pstate()
			var saw_down := false
			var tt := 0.0
			while tt < 30.0 and not (saw_down and p.downed <= 0.0):
				await get_tree().create_timer(0.25).timeout
				tt += 0.25
				if p.downed > 0.0:
					saw_down = true
			await get_tree().create_timer(4.0).timeout   # Chat des Hosts abwarten
			print("TEST join step6: was_down=", saw_down, " downed_now=", p.downed, " hp=", p.hp, " heard=", heard)
			get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/mp_join.png")
			get_tree().quit()
			return
	print("TEST join FAILED no world")
	get_tree().quit()


static func _nearest(main: Node, group: String, at: Vector3) -> Node:
	var best: Node = null
	var bd := INF
	for n in main.get_tree().get_nodes_in_group(group):
		var d: float = Vector2(n.global_position.x - at.x, n.global_position.z - at.z).length()
		if d < bd and not n.is_queued_for_deletion():
			bd = d
			best = n
	return best
