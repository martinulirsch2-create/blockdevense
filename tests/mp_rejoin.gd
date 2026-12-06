extends Node
## Mehrspieler-Test (Gast): beitreten, Sachen sammeln, gehen, wieder beitreten – alles muss noch da sein.

var checker := false


func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)   # überlebt den Szenenwechsel
	await get_tree().create_timer(25.0).timeout   # Host baut erst seine Welt
	Net.my_name = "Rückkehrer"
	Net.join("127.0.0.1")


func _world() -> Node:
	var w := get_tree().current_scene
	return w if w and w.has_method("save_data") and w.player else null


func _wait_world(old: Node) -> Node:
	var t := 0.0
	while t < 90.0:
		await get_tree().create_timer(1.0).timeout
		t += 1.0
		var w := _world()
		if w and w != old and not Game.load_pending:
			await get_tree().create_timer(2.0).timeout
			return w
	return null


func _check() -> void:
	get_tree().create_timer(200.0).timeout.connect(func(): print("TEST rejoin TIMEOUT"); get_tree().quit())
	var w := await _wait_world(null)
	if w == null:
		print("TEST rejoin FAILED no world")
		get_tree().quit()
		return
	print("TEST rejoin first: seeds=", Game.count("seed_wheat"), " stone=", Game.count("stone"), " client=", Net.is_client())
	Game.add_item("seed_wheat", 5)
	Game.add_item("stone", 7)
	Game.skill_xp["archery"] = 33.0
	var spot := Vector3(-6.5, w.h_at(-7, 9) + 0.2, 9.5)
	w.player.global_position = spot
	w.player.velocity = Vector3.ZERO
	await get_tree().create_timer(1.0).timeout
	spot = w.player.global_position
	Net.leave()   # schickt den letzten Stand an den Host
	print("TEST rejoin left at ", spot.round())
	await get_tree().create_timer(5.0).timeout
	Game.reset()   # wie ein frisch gestartetes Spiel: Rucksack leer
	Net.join("127.0.0.1")
	var w2 := await _wait_world(w)
	if w2 == null:
		print("TEST rejoin FAILED no world after rejoin")
		get_tree().quit()
		return
	var p: Node3D = w2.player
	print("TEST rejoin back: seeds=", Game.count("seed_wheat"), " stone=", Game.count("stone"), " archery_xp=", Game.skill_xp.get("archery", 0.0),
		" axe=", Game.count("axe"), " pos=", p.global_position.round(), " near_spot=", p.global_position.distance_to(spot) < 2.0)
	get_tree().quit()
