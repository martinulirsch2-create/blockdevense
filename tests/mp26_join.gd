extends Node
## Mehrspieler (Mitspieler) zu mp26_host.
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
			await get_tree().create_timer(2.0).timeout
			w.player.set_physics_process(false)
			w.player.global_position = Vector3(0, w.h_at(0, 6) + 0.3, 6)
			var st = get_tree().get_nodes_in_group("farmhouses")[0].get_node("Stock")
			print("TEST join herd at start ", st.herd(), " area=", st.area, " room=", st.room_for("chicken"), " caps off=", w.structures.values().filter(func(s): return is_instance_valid(s) and s.id == "stone_wall" and not w._has_cap(s)).size())
			st.change("chicken", 1)
			st.change("chicken", 1)
			print("TEST join feed ", st.add_feed(10))
			var dep = get_tree().get_nodes_in_group("ammo_depots")[0]
			dep.set_meta("want", {"hoe": 2})
			Net.send("meta", [dep.cells[0], "want", {"hoe": 2}])
			var g = get_tree().get_nodes_in_group("workers").filter(func(x): return x.worker_name == "Guard")[0]
			var way := PackedVector3Array()
			for x in range(0, 5):
				way.append(Vector3(-4.0 + x * 2.0, w.ground_y(-4.0 + x * 2.0, 16.0), 16.0))
			g.set_area({"patrol": way})
			var seen := {}
			var shots := 0
			for i in 220:
				await get_tree().create_timer(0.25).timeout
				for e in get_tree().get_nodes_in_group("enemies"):
					if e.get("engine") and is_instance_valid(e.engine) and not seen.has(e.kind):
						seen[e.kind] = e.global_position.round()
					if e.kind == "siege_tower" and e.engine and e.engine.bridge and absf(e.engine.bridge.rotation.x - 0.06) < 0.01:
						seen["docked"] = true
				if g.bow_node.visible:
					seen["bow"] = true
				for c in w.get_children():
					if c is Area3D and c.get("visual") and c.get("spin") != null and not c.has_meta("seen"):
						c.set_meta("seen", true)
						shots += 1
				if i % 20 == 19:
					print("TEST join ", i, " seen=", seen, " stones=", shots, " guard ", g.global_position.round(), " ", g.activity(), " area=", g.area.keys(), " herd=", st.herd(), " eladders=", w.enemy_ladders.keys().map(func(k): return [k, w.enemy_ladders[k].lean, w.enemy_ladders[k].top] if w.enemy_ladders[k].get("lean") != null else k), " merlons=", w.structures.values().filter(func(s): return is_instance_valid(s) and s.id == "rampart").map(func(s): return s.get_children().filter(func(c): return c.has_meta("merlon") and not c is CollisionShape3D).size()), " walls=", w.structures.values().filter(func(s): return is_instance_valid(s) and s.id == "stone_wall").size(), " animals=", st._shown.chicken.size(), "/", st._shown.sheep.size())
			print("TEST DONE")
			get_tree().quit()
			return
