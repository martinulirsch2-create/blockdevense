extends Node
## Mehrspieler (Mitspieler) zu mp28_host.
var checker := false
var log := []


func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	Net.my_name = "Gast"
	Net.status.connect(func(t): print("TEST status ", t))
	var cf := OS.get_environment("BD_CODE_FILE")
	Net.join(FileAccess.get_file_as_string(cf) if cf != "" else "127.0.0.1")


func _check() -> void:
	Game.announced.connect(func(t): log.append(t))
	var w: Node = null
	while w == null:
		await get_tree().create_timer(0.25).timeout
		var c := get_tree().current_scene
		if c and c.has_method("save_data") and c.player:
			w = c
	var rv = w.rivals
	print("TEST join regeln am anfang=", Game.difficulty_name(), " rv_size=", Game.rule("rv_size"))
	print("TEST join weg=", Net._join_try, " peer=", w.multiplayer.multiplayer_peer.get_peer(1).get_remote_address() != "127.0.0.1")
	print("TEST join at=", rv.camps[0].at, " age=", snappedf(rv.camps[0].age, 0.01))
	w.player.set_physics_process(false)
	w.player.global_position = rv._roots[0].position + rv._local(0, 5, 0) + Vector3.UP * 0.3
	w.heating.set_mode(1)
	for k in 14:
		w.player.hp = 1.0e6
		await get_tree().create_timer(1.0).timeout
	w.pause_menu._open_rules()
	var R = w.pause_menu.rules_box.find_child("Rules", true, false)
	print("TEST join regeln=", Game.difficulty_name(), " rv_size=", Game.rule("rv_size"), " gesperrt=", R.sliders.values().all(func(s): return not s.editable) and R.diff_buttons.all(func(b): return b.disabled), " text=", R.diff_label.text)
	w.pause_menu._close_rules()
	var L = w.player.hud.letters
	print("TEST join briefe=", Game.letters, " symbol=", L.icon.visible)
	print("TEST join ui=", Game.ui_open)
	Game.set_ui_open(false)
	L.open()
	await get_tree().create_timer(2.0).timeout
	var was: bool = L.is_open()
	L.put_away()
	await get_tree().create_timer(0.8).timeout
	print("TEST join brief offen=", was, " danach=", L.is_open(), " t=", L.t, " ui=", Game.ui_open, " menue=", w.get_children().filter(func(c): return c is CanvasLayer and c.visible).map(func(c): return c.name))
	var gate = rv._made[0].values().filter(func(s): return is_instance_valid(s) and s.get("id") == "gate")
	var gun = rv._made[0].values().filter(func(s): return is_instance_valid(s) and s.is_in_group("foe_guns"))
	print("TEST join gates=", gate.size(), " guns=", gun.size(), " failed=", rv.failed)
	gate[0].take_damage(1.0e6)
	gun[0].take_damage(1.0e6)
	await get_tree().create_timer(2.0).timeout
	print("TEST join gone=", rv.camps[0].gone.map(func(g): return rv.plans[0][g[0]].id))
	var kinds := {}
	var king: Node = null
	for e in get_tree().get_nodes_in_group("enemies"):
		kinds[e.kind] = kinds.get(e.kind, 0) + 1
		if e.kind == "r0_king":
			king = e
	print("TEST join age=", snappedf(rv.camps[0].age, 0.01), " made=", rv._made[0].size(), " sees=", kinds, " heat=", w.heating.mode, " ", w.heating.text())
	if king:
		king.take_damage(1.0e6)
	for k in 6:
		w.player.hp = 1.0e6
		await get_tree().create_timer(1.0).timeout
	print("TEST join dead=", rv.camps[0].dead, " cleared=", rv._lm(0).cleared, " alive=", get_tree().get_nodes_in_group("enemies").filter(func(e): return String(e.kind).begins_with("r0") and e.hp > 0).size(), " log=", log)
	print("TEST DONE")
	get_tree().quit()
