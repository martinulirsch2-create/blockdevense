extends Node
const Set := preload("res://tests/high_set.gd")
var checker := false


func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	await get_tree().create_timer(2.0).timeout
	Net.my_name = "Gast"
	Net.join("127.0.0.1")


func _check() -> void:
	get_tree().create_timer(200.0).timeout.connect(get_tree().quit)
	var w
	while true:
		await get_tree().create_timer(0.5).timeout
		w = get_tree().current_scene
		if w and w.has_method("save_data") and w.player:
			break
	var p = w.player
	var t: int = Set.top(w)
	p.set_physics_process(false)
	p.global_position = Vector3(Set.X + 3.5, t + 0.1, Set.Z + 0.5)
	await get_tree().create_timer(7.0).timeout
	print("TEST join sees ", Set.sig(w).size())
	var bz = w.structures[Vector3i(Set.X + 6, t, Set.Z + 6)]
	print("TEST join brazier pitch=", bz.get_meta("pitch", "-"), " out=", bz.get_meta("out", "-"), " sent=", Game.load_data.get("structures", []).filter(func(e): return e.id == "brazier"))
	# Geländer um eine Seite ergänzen (weg und neu), wie es der Spieler tut
	var c := Vector3i(Set.X + 1, t, Set.Z)
	var old = w.structures[c]
	var hr: int = int(old.get_meta("hb")) | 4
	w.remove_structure(old)
	w.place_structure("railing", c, hr)
	var wall = w.structures[Vector3i(Set.X + 6, t - 1, Set.Z + 6)]
	var tc: Dictionary = w.high.snap("torch", c, {"point": Vector3(Set.X + 7, t - 1.3, Set.Z + 6.5), "normal": Vector3(1, 0, 0), "node": wall}, Vector3(-1, 0, 0))
	Set.put(w, "torch", tc.cell, tc.rot)
	var pile = w.structures[Vector3i(Set.X + 5, t, Set.Z)]
	pile.interact(p)
	print("TEST join cobble=", Game.count("cobble"), " pile=", pile.get_meta("stones"))
	var orc = get_tree().get_nodes_in_group("enemies")[0] if not get_tree().get_nodes_in_group("enemies").is_empty() else null
	if orc:
		p.global_position = Vector3(Set.X + 3.5, t + 0.1, Set.Z - 0.6)
		p.look_at(Vector3(orc.global_position.x, p.global_position.y, orc.global_position.z))
		p.cam.look_at(orc.global_position + Vector3(0, 0.9, 0))
		Game.selected = Game.hotbar.find("cobble")
		Game.hotbar_changed.emit()
		p._attack()
		await get_tree().create_timer(2.0).timeout
		print("TEST join threw, left=", Game.count("cobble"), " orc=", orc.hp)
	var ws := get_tree().get_nodes_in_group("workers")
	var hud = p.hud
	for i in range(1, w.fog.size(), 2):
		w.fog[i] = 0
	hud.toggle_map()
	hud.map_sel = ws[0]
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = hud._world_to_map(Vector2(w.quarries[0].center))
	hud._map_input(e)
	print("TEST join miner area=", ws[0].area)
	hud.toggle_map()
	await get_tree().create_timer(1.0).timeout
	Set.tower(w)
	await get_tree().create_timer(3.5).timeout
	for l in Set.sig(w):
		print("SIG ", l)
	await get_tree().create_timer(6.5).timeout
	for l in Set.sig(w):
		print("SIG2 ", l)
	print("TEST DONE")
	get_tree().quit()
