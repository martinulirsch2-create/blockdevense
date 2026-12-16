extends Node
## AK-47: von Anfang an in der Hotbar, Kacke-Geschosse, Schaden an einem Gegner. SHOT_DIR = Zielordner.

var dir := ""


func _shot(name: String) -> void:
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")
	print("SHOT ", name)


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	await get_tree().create_timer(0.7).timeout
	print("TEST hotbar=", Game.hotbar, " ak=", Game.count("ak47"), " bp=", "ak47" in Game.blueprints)
	var p = main.player
	Game.select_slot(Game.hotbar.find("ak47"))
	await get_tree().create_timer(0.3).timeout
	print("TEST ak visible=", p.ak.visible, " hand=", p.hand.visible)
	_shot("ak_hold")
	# Gegner vor den Spieler stellen
	var target = null
	if main.has_method("_spawn_enemy"):
		target = main._spawn_enemy("orc", p.global_position - p.global_basis.z * 8.0)
	await get_tree().create_timer(0.4).timeout
	var hp0 = target.hp if target else -1.0
	target.set_physics_process(false)
	var tp: Vector3 = target.global_position + Vector3.UP * 1.0
	p.look_at(Vector3(tp.x, p.global_position.y, tp.z))
	p.cam.look_at(tp)
	for k in 6:
		p.attack_cd = 0.0
		p._fire_ak()
		await get_tree().create_timer(0.12).timeout
	_shot("ak_fire")
	await get_tree().create_timer(0.6).timeout
	print("TEST enemy hp ", hp0, " -> ", target.hp if is_instance_valid(target) else "tot")
	print("TEST DONE")
	get_tree().quit()
