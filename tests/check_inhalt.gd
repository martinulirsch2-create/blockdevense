extends Node
## Abreißen, Zerschlagen: der Inhalt fällt heraus, der Stab vom Altar behält seine Abnutzung; ein fremdes Lager gibt nur seine Beute her.
var m: Node3D
var bad := 0


func ok(what: String, good: bool, more := "") -> void:
	bad += int(not good)
	print("TEST ", "OK " if good else "FEHLER ", what, " ", more)


func lying() -> Dictionary:
	var out := {}
	for d in get_tree().get_nodes_in_group("drops"):
		if is_instance_valid(d):
			out[d.item] = out.get(d.item, 0) + d.amount
	return out


func clear() -> void:
	for d in get_tree().get_nodes_in_group("drops"):
		if is_instance_valid(d):
			d.queue_free()
	await get_tree().process_frame


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	Game.skip_intro(load("res://scripts/totem.gd").QUESTS)
	m.set_process(false)
	m.player.set_physics_process(false)
	m.player.global_position = Vector3(-60, 60, 0)
	m.hour = 2.0
	m.raid.lost = {}
	for way in ["abreißen", "zerschlagen", "Einsturz"]:
		await clear()
		m.place_structure("storage", m.plot_cell("storage"), 0)
		var s: Node = m.structures.get(m.plot_cell("storage"))
		s.inv.add("wood", 40)
		match way:
			"abreißen":
				var ray: RayCast3D = m.player.ray
				m.player.global_position = s.global_position + Vector3(0, 0, 2.5)
				ray.top_level = true
				ray.global_position = s.global_position + Vector3(0, 0.5, 2.5)
				ray.global_rotation = Vector3.ZERO
				ray.target_position = Vector3(0, 0, -4)
				await get_tree().physics_frame
				ray.force_raycast_update()
				m.player._demolish()
				m.player.global_position = Vector3(-60, 60, 0)
			"zerschlagen": s.take_damage(1.0e6)
			"Einsturz": m._fall([s])
		var n: int = lying().get("wood", 0)
		ok("Nachtbericht " + way, m.raid.lost.get("storage", 0) == ["abreißen", "zerschlagen", "Einsturz"].find(way), str(m.raid.lost))
		ok(way, n >= 40 and s.is_queued_for_deletion(), str(lying()))
		await get_tree().create_timer(0.3).timeout
	await clear()
	var c := Vector3i(9, 0, 9)
	c.y = m.h_at(c.x, c.z)
	m.place_structure("altar", c, 0)
	var a: Node = m.structures.get(c)
	a.set_meta("wands", [["wand_fire", 12.0, 3]])
	a.take_damage(1.0e6)
	var w: Array = get_tree().get_nodes_in_group("drops").filter(func(d): return d.item == "wand_fire")
	ok("Stab vom Altar", w.size() == 1 and is_equal_approx(w[0].wear, 3012.0), str(w.map(func(d): return d.wear)))
	await clear()
	c = Vector3i(16, 0, 14)
	c.y = m.h_at(c.x, c.z)
	m.place_structure("farmhouse", c, 0)
	var fh: Node = get_tree().get_first_node_in_group("farmhouses")
	fh.set_meta("herd", {"chicken": 2, "egg": 7})
	fh.take_damage(1.0e6)
	ok("Eier und Fleisch vom Bauernhof", lying() == {"egg": 7, "meat": 2, "feather": 6}, str(lying()))
	await clear()
	for way in ["stirbt", "geht"]:
		var wk: Node = m.spawn_worker("Test", {}, true)
		wk.set_job("wood", true)
		wk.set_physics_process(false)
		wk.carry = {"wood": 7}
		wk.bag.add("bread", 2)
		wk.gear.tool = "axe"
		wk.global_position = Vector3(-50, 60, 0)
		var row: Dictionary = m.save_data().workers.filter(func(e): return e.name == "Test")[0]
		ok("Last im Spielstand", row.carry == {"wood": 7})
		if way == "stirbt":
			wk.take_damage(1.0e6)
		else:
			wk.leave_camp()
		ok("Arbeiter " + way, lying() == {"wood": 7, "bread": 2, "axe": 1} and wk.carry.is_empty(), str(lying()))
		var far: float = get_tree().get_nodes_in_group("drops").map(func(d): return Vector2(d.global_position.x, d.global_position.z).length()).max()
		ok("Ort", far > 40.0 if way == "stirbt" else far < 20.0, str(far))
		wk.queue_free()
		await clear()
	m.place_structure("hut", Vector3i(20, m.h_at(20, 8), 8), 0)
	m.room.enter(m.structures.values().filter(func(s): return is_instance_valid(s) and s.id == "hut")[0])   # im Haus gestorben
	await get_tree().create_timer(1.0).timeout
	Game.inventory = {"axe": 1, "wood": 30}
	Game.wear["axe"] = 9.0
	Game.body_temp = 41.0
	Game.rules["death"] = 1.0
	ok("in der Stube", m.room.inside and m.player.global_position.y < -40.0)
	m.player._respawn()
	await get_tree().create_timer(2.0).timeout
	var axe: Array = get_tree().get_nodes_in_group("drops").filter(func(d): return d.item == "axe")
	ok("Habe liegt vor der Tür", lying() == {"axe": 1, "wood": 30} and axe[0].global_position.y > -5.0 and axe[0].wear == 9.0, str(lying()))
	ok("gesund aufgewacht", Game.body_temp == 37.0 and m.player.hp == Game.hp_max() and not m.room.inside)
	await clear()
	var rv: Node = m.rivals
	m.diplo.d.pact = [0, 0, 0, 0]
	rv.camps[0].age = 9.0
	rv._economy(0, 0.0)
	rv._dirty[0] = true
	m.player.global_position = rv._roots[0].position + Vector3(0, 80, 0)
	for i in 900:
		rv._raise(0)
		if rv._ready_once[0]:
			break
		await get_tree().process_frame
	var k := -1
	for q in rv._made[0]:
		if rv.plans[0][q].id == "storage":
			k = q
	var st: Node = rv._made[0].get(k)
	var want: Dictionary = rv.loot(0, k)
	st.take_damage(1.0e6)
	ok("fremdes Lager", lying() == want and rv.stock(0, k) < 0.05, "%s statt %s" % [lying(), want])
	print("TEST Fehler ", bad)
	print("TEST DONE")
	get_tree().quit()
