extends Node
## Bilder: Bettler, Schild vorn und von außen, Reiten, Trupp im Kampf mit Heilstrahl und Rang, Ereignisse, Ausrüstungsfenster.
var main
var p
var cam: Camera3D
var dir := OS.get_environment("SHOT_DIR")


func _shot(n: String, wait := 0.5) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(dir + "/y_" + n + ".jpg", 0.9)
	print("TEST bild ", n)


func _at(x: float, z: float) -> Vector3:
	return Vector3(x, main.ground_y(x, z) + 0.2, z)


func _look(at: Vector3, off: Vector3) -> void:
	cam.current = true
	cam.global_position = at + off
	cam.look_at(at)


func _ready() -> void:
	Game.reset()
	seed(5)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.hour = 11.0
	p = main.player
	cam = Camera3D.new()
	add_child(cam)
	seed(5)
	var pl: Vector3 = main.road.find_place(Vector3(110, 0, 40), 0.0, 60.0)
	p.global_position = pl + Vector3.UP * 0.3
	p.rotation.y = 0.0
	Game.add_item("sword", 1)
	Game.add_item("shield", 1)
	Game.equip_player("shield")
	Game.hotbar[0] = "sword"
	Game.select_slot(0)
	await _shot("schild_ich", 1.5)
	Input.action_press("demolish")
	await _shot("schild_hoch", 0.6)
	print("TEST blockt=", p.blocking)
	Input.action_release("demolish")
	# Mitspieler von außen, auf dem freien Platz
	p.global_position = _at(pl.x - 8, pl.z + 8)
	var rp := preload("res://scripts/remote_player.gd").new()
	add_child(rp)
	rp.setup(7)
	rp.global_position = pl
	rp.target_pos = rp.global_position
	rp.apply(rp.global_position, 0.0, "sword", 0, 100.0, "", 0.45, ["", 1.0])
	_look(rp.global_position + Vector3.UP, Vector3(1.2, 0.5, 2.6))
	await _shot("bettler", 0.8)
	rp.apply(rp.global_position, 0.0, "sword", 0, 100.0, "", 0.45, ["guard", 1.0])
	await _shot("bettler_deckt", 0.6)
	# Stall und Pferd
	var c := Vector3i(floori(pl.x) - 10, 0, floori(pl.z) - 2)
	c.y = main.anchor_height("stable", c)
	main.place_structure("stable", c, 0)
	await get_tree().create_timer(0.5).timeout
	var ho = main.structures[c].get_node("Horse")
	_look(main.structures[c].global_position + Vector3.UP * 1.4, Vector3(5, 2.5, 8))
	await _shot("stall", 0.5)
	ho.rider = rp
	ho.peer = 7
	rp.riding = true
	_look(rp.global_position + Vector3.UP * 1.5, Vector3(3.6, 0.8, 1.6))
	await _shot("reiter", 0.7)
	ho.rider = null
	ho.peer = 0
	rp.riding = false
	rp.queue_free()
	ho.home()
	ho.interact(p)
	p.cam.current = true
	p.cam.rotation.x = -0.35
	await _shot("reiten_ich", 1.0)
	p.dismount()
	p.cam.rotation.x = 0.0
	p.global_position = pl + Vector3.UP * 0.3
	# Trupp
	var foes := []
	var ws := []
	for j in ["warrior", "warrior", "archer", "healer"]:
		var w = main.spawn_worker(j.capitalize(), {}, true)
		w.global_position = _at(pl.x + ws.size() * 1.5 - 2, pl.z - 1)
		w.set_job(j, true)
		ws.append(w)
	ws[3].gear.weapon = "heal_staff"
	ws[3]._refresh_gear()
	ws[2].bag.add("arrow", 30)
	ws[0].fights = 12
	ws[1].fights = 3
	ws[0].hp = 25.0
	for w in ws:
		w._update_label()
	for i in 2:
		var e = main._spawn_enemy("orc", _at(pl.x + i * 2.0 - 1, pl.z - 9))
		e.hp = 400.0
		foes.append(e)
	for i in 3:
		await get_tree().create_timer(1.0).timeout
		_look(ws[0].global_position + Vector3.UP, Vector3(5.5, 2.6, 4.0))
		await _shot("trupp%d" % i, 0.1)
	print("TEST kampf krieger=%.1f bogen=%.1f heil=%.1f leben=%.0f pfeile=%d" % [ws[0]._flat(foes[0].global_position), ws[2]._flat(foes[0].global_position), ws[3]._flat(foes[0].global_position), ws[0].hp, ws[2].bag.count("arrow")])
	_look(ws[3].global_position + Vector3.UP, Vector3(1.6, 0.6, 2.2))
	await _shot("heilerin", 0.1)
	for e in foes:
		e.queue_free()
	for w in ws:
		w.queue_free()
	for kind in ["wounded", "wagon", "treasure"]:
		var q: Vector3 = main.road.find_place(pl, 12.0, 60.0)
		main.road.start(kind, q)
		var n = main.road.events[-1].node
		_look(n.global_position + Vector3.UP * 0.6, Vector3(2.4, 1.6, 3.0) * (2.0 if kind == "wagon" else 0.8))
		await _shot(kind, 0.8)
	p.cam.current = true
	p.hud.toggle_inventory() if p.hud.has_method("toggle_inventory") else null
	await _shot("inventar", 1.0)
	print("TEST DONE")
	get_tree().quit()
