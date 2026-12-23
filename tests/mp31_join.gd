extends Node
## Mehrspieler (Mitspieler) zu mp31_host.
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
	Net.join("127.0.0.1")


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _check() -> void:
	var w: Node = null
	while w == null:
		await _wait(0.25)
		var c := get_tree().current_scene
		if c and c.has_method("save_data") and c.player:
			w = c
	await _wait(3.0)
	var p = w.player
	p.hp = 1.0e6
	print("TEST join hoehlen=", w.bigcave.sites.size(), " bauten=", w.wildlife.dens.size())
	await _wait(5.0)
	print("TEST join falle zu sehen=", get_tree().get_nodes_in_group("structures").filter(func(s): return s.id == "pit_trap").map(func(s): return s.get_meta("sprung", false)))
	w.film.pour(p.global_position + p.global_basis.z * -4.0) if w.film.has_method("pour") else print("TEST join pour fehlt")
	await _wait(1.0)
	w.bigcave.enter(0)
	await _wait(4.0)
	var s: Dictionary = w.bigcave.sites[0]
	var near: Array = get_tree().get_nodes_in_group("enemies").filter(func(e): return w.bigcave.site_at(e.global_position) == 0)
	print("TEST join unten=", w.bigcave.site_at(p.global_position), " steht=", p.is_on_floor(), " gegner=", near.size(), " puppen=", near.all(func(e): return e.puppet), " kristalle=", get_tree().get_nodes_in_group("harvest_crystal").size())
	p.global_position = s.pts.P_b1 + Vector3.UP * 0.3
	var cr = get_tree().get_nodes_in_group("harvest_crystal")[0]
	for i in 12:
		if is_instance_valid(cr) and cr.hp > 0:
			cr.chop("iron_pickaxe")
	for e in near:
		if e.kind == "golem":
			e.take_damage(99999.0)
	await _wait(2.5)
	for t in 3:
		print("TEST join golem ", get_tree().get_nodes_in_group("enemies").filter(func(e): return e.kind == "golem").map(func(e): return [e.hp, e.anim.current_animation, w.bigcave.site_at(e.global_position)]), " tot gemeldet ", s.dead)
		await _wait(1.5)
	print("TEST join boss weg=", get_tree().get_nodes_in_group("enemies").filter(func(e): return e.kind == "golem" and w.bigcave.site_at(e.global_position) == 0).size() == 0)
	w.bigcave.leave(0)
	await _wait(1.5)
	print("TEST join draussen=", w.bigcave.site_at(p.global_position) < 0)
	print("TEST DONE")
	get_tree().quit()
