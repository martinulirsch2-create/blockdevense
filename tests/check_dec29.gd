extends Node
## Trupp (Heilerin mit Stab, Bogenschütze, Befehle, Rang), Schild, Reiten, Ereignisse unterwegs, Kleidung.
var main
var p


func _w(job: String, at: Vector3) -> Node:
	var w = main.spawn_worker(job.capitalize(), {}, true)
	w.global_position = at
	w.set_job(job, true)
	return w


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	Game.reset()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait(1.0)
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.hour = 10.0
	p = main.player
	Engine.time_scale = 2.0
	var at := func(x: float, z: float) -> Vector3: return Vector3(x, main.ground_y(x, z) + 0.3, z)
	print("TEST look start=", Game.look_model(), " figur=", p.body_fig.model.scene_file_path)
	# freier Platz unterwegs
	var pl: Vector3 = main.road.find_place(Vector3(110, 0, 40), 0.0, 60.0)
	print("TEST platz ", pl)
	p.global_position = pl + Vector3.UP * 0.4
	var k = _w("warrior", at.call(pl.x + 2, pl.z))
	var b = _w("archer", at.call(pl.x + 3, pl.z + 1))
	var h = _w("healer", at.call(pl.x + 3, pl.z - 1))
	Game.add_item("heal_staff", 1)
	Game.add_item("sword", 1)
	print("TEST stab_heilerin=", h.can_equip("heal_staff"), " stab_krieger=", k.can_equip("heal_staff"), " schwert_heilerin=", h.can_equip("sword"), " ohne_stab: ", h.activity())
	h.equip("heal_staff")
	k.equip("sword")
	b.bag.add("arrow", 40)
	k.hp = 20.0
	p.hp = 60.0
	await _wait(3.0)
	print("TEST heilt krieger=", k.hp, " spieler=", p.hp, " ", h.activity(), " strahl=", h._beam != null and h._beam.visible, " stab=", h.tool_holder.has_node("Sword/Tip"))
	# nachlaufen
	p.global_position = at.call(pl.x + 14, pl.z)
	await _wait(6.0)
	print("TEST abstand k=%.1f b=%.1f h=%.1f" % [k._flat(p.global_position), b._flat(p.global_position), h._flat(p.global_position)])
	# Kampf
	k.hp = k.MAX_HP
	var foes := []
	for i in 3:
		var e = main._spawn_enemy("orc", at.call(pl.x + 14 + i * 1.5, pl.z + 9))
		e.hp = 90.0
		foes.append(e)
	for i in 5:
		await _wait(2.0)
		var f = foes.filter(func(e): return is_instance_valid(e) and e.hp > 0)
		if f.is_empty():
			break
		var o: Vector3 = f[0].global_position
		print("TEST kampf gegner=%d k=%.1f b=%.1f h=%.1f pfeile=%d lebenK=%.0f" % [f.size(), k._flat(o), b._flat(o), h._flat(o), b.bag.count("arrow"), k.hp], " gegnerleben=", f.map(func(x): return roundi(x.hp)), " bogen: ziel=", b._pat_foe != null, " zug=%.1f" % b.work_t, " bx=", b.moving)
	for f in foes:
		if is_instance_valid(f) and f.hp > 0:
			f.take_damage(999.0)
	await _wait(18.0)
	print("TEST kaempfe k=", k.fights, " b=", b.fights, " h=", h.fights)
	k.fights = 5
	k._update_label()
	print("TEST rang=", k.rank(), " maxhp=", k.MAX_HP, " schild=", k.rank_label.text)
	p.squad("hold")
	p.global_position = at.call(pl.x - 6, pl.z)
	await _wait(3.0)
	print("TEST halten k=%.1f h=%.1f" % [k._flat(k.hold_pos), h._flat(h.hold_pos)], " ", k.activity())
	p.squad("attack")
	print("TEST angriff t=", k.attack_t, " hold=", k.hold)
	# Speichern
	var d: Dictionary = main.save_data()
	print("TEST save fights=", d.workers.map(func(x): return x.get("fights")), " horses=", d.horses, " road=", d.road)
	# Schild
	Game.add_item("shield", 1)
	Game.add_item("iron_sword", 1)
	print("TEST schild angelegt=", Game.equip_player("shield"), " ", Game.player_gear.shield)
	Game.hotbar[0] = "iron_sword"
	Game.select_slot(0)
	await _wait(0.3)
	print("TEST schild sichtbar=", p.shield_view.visible)
	var e = main._spawn_enemy("orc", p.global_position - p.global_transform.basis.z * 2.0)
	e.set_physics_process(false)
	p.set_physics_process(false)
	p.hp = 100.0
	p.blocking = true
	p._block_at = Time.get_ticks_msec() / 1000.0
	p.take_damage(20.0, e.global_position)
	print("TEST pariert hp=", p.hp, " stun=", e.stun)
	p._block_at = -9.0
	p.take_damage(20.0, e.global_position)
	print("TEST geblockt hp=", p.hp)
	p.take_damage(20.0, p.global_position + p.global_transform.basis.z * 2.0)
	print("TEST von hinten hp=", p.hp)
	p.blocking = false
	p.set_physics_process(true)
	e.take_damage(9999.0)
	# Stall und Pferd
	var c := Vector3i(floori(pl.x) - 2, 0, floori(pl.z) - 2)
	c.y = main.anchor_height("stable", c)
	main.place_structure("stable", c, 0)
	await _wait(0.5)
	var s = main.structures[c]
	var ho = s.get_node("Horse")
	print("TEST pferd ", ho.global_position - s.global_position, " ", ho.get_prompt(), " | ", s.get_prompt())
	ho.interact(p)
	await _wait(0.6)
	print("TEST reitet=", p.horse != null, " kamera=%.2f" % p.cam.position.y, " abstand=%.2f" % ho.global_position.distance_to(p.global_position))
	var a0: Vector3 = p.global_position
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _wait(1.5)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	print("TEST ritt %.1f m in 1.5 s, ausdauer=%.0f" % [Vector2(p.global_position.x - a0.x, p.global_position.z - a0.z).length(), p.stamina])
	p.dismount()
	await _wait(0.6)
	print("TEST abgesessen kamera=%.2f abstand=%.2f" % [p.cam.position.y, ho.global_position.distance_to(p.global_position)], " save=", main.save_data().horses)
	ho.place(at.call(pl.x + 30, pl.z), 0.0)
	print("TEST ruf ", s.get_prompt())
	s.interact(p)
	print("TEST wieder da %.1f" % ho.global_position.distance_to(s.global_position))
	# Ereignisse
	for kind in ["wounded", "wagon", "treasure"]:
		var q: Vector3 = main.road.find_place(p.global_position, 25.0, 60.0)
		if q == Vector3.INF:
			print("TEST kein platz")
			continue
		main.road.start(kind, q)
		await _wait(0.3)
		var ev: Dictionary = main.road.events[-1]
		if kind == "wounded":
			Game.add_item("bread", 1)
		if kind == "treasure":
			Game.add_item("shovel", 1)
		print("TEST ", kind, " ", ev.node.get_prompt(), " save=", main.road.save().size(), " marks=", main.road.marks().size())
		if kind == "wagon":
			for en in get_tree().get_nodes_in_group("enemies"):
				if en.global_position.distance_to(q) < 25.0:
					en.take_damage(99999.0)
			print("TEST danach ", ev.node.get_prompt())
		ev.node.interact(p)
		print("TEST fertig=", ev.node.done, " brot=", Game.count("bread"))
	main.set_camp_level(2)
	await _wait(0.3)
	print("TEST look ", Game.look_model(), " figur=", p.body_fig.model.scene_file_path)
	print("TEST DONE")
	get_tree().quit()
