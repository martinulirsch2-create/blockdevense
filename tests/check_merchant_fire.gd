extends Node
## "Alles bekommen": Einleitung fertig + Stufe 50; Händler sitzt am Lagerfeuer, sein Tod beendet das Spiel.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.trickle_timer = 99999.0
	main.pause_menu._unlock_all()
	await get_tree().create_timer(0.5).timeout
	print("TEST stufe=", Game.level, " tp=", Game.talent_points, " xp_unlocked=", Game.xp_unlocked, " intro_done=", Game.intro_done(), " quests=", Game.quests)
	var m = main.get_node_or_null("Haendler")
	print("TEST haendler pos=", m.position, " gruppe=", m.is_in_group("inhabitants"), " hp=", m.hp)
	var p = main.player
	for v in [[Vector3(2.4, 0.5, 5.5), "merchant_fire.png"], [Vector3(-4.6, 0.5, 1.2), "merchant_side.png"]]:
		p.global_position = v[0] + Vector3(0, main.CAMP_H, 0)
		p.look_at(Vector3(-1.2, main.CAMP_H + 0.9, 2.0))
		p.rotation.x = 0
		await get_tree().create_timer(3.0).timeout
		if DisplayServer.get_name() != "headless":
			get_viewport().get_texture().get_image().save_png(dir + "/" + v[1])
	print("TEST save ok=", not main.save_data().is_empty())
	m.take_damage(30.0)
	print("TEST nach 30 schaden hp=", m.hp, " game_over=", main.game_over)
	m.take_damage(80.0)
	await get_tree().create_timer(0.5).timeout
	print("TEST tot: game_over=", main.game_over)
	print("TEST DONE")
	get_tree().quit()
