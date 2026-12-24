extends Node
## Aus Spielersicht: Bauvorschau (frei, belegt, zu teuer) und ein Nachtkampf. Bilder sp_*.jpg
var m


func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_sp_%s.jpg" % n, 0.92)


func _ready() -> void:
	Game.set_language("de", false)
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	Game.give_axe()
	m.pause_menu._unlock_all()
	m.autosave_t = -1e9
	m.trickle_timer = 1e9
	m.hour = 10.0
	m.day_count = 6
	var p = m.player
	Game.ui_open = false
	p.global_position = Vector3(6.37, m.h_at(6, 16) + 0.2, 16.21)
	p.rotation.y = PI + 0.13
	p.cam.rotation.x = -0.38
	await get_tree().create_timer(4.0).timeout
	for id in ["house", "stone_wall", "rampart", "ballista", "sawmill", "palisade"]:
		Game.hold_blueprint(id)
		var lang := 0.0
		for i in 40:
			var t0 := Time.get_ticks_usec()
			await get_tree().process_frame
			lang = maxf(lang, (Time.get_ticks_usec() - t0) / 1000.0)
		print("TEST laengstes Bild %s %.0f ms" % [id, lang])
		print("TEST vorschau ", id, " held=", Game.selected_item(), " ghost=", p.ghost_id, " da=", p.ghost != null and p.ghost.visible, " strahl=", p.ray.is_colliding(), " ok=", p.ghost_ok, " schaut ", p.cam.rotation.x)
		await snap("bau_" + id)
	Game.remove_items({"wood": Game.count("wood"), "plank": Game.count("plank")})
	Game.hold_blueprint("house")
	await get_tree().create_timer(0.7).timeout
	await snap("bau_arm")
	Game.hold_blueprint("")
	Game.add_item("iron_sword", 1)
	Game.put_in_hotbar("iron_sword")
	Game.select_slot(Game.hotbar.find("iron_sword"))
	m.hour = 23.0
	m.wave_alive = 6
	p.cam.rotation.x = -0.05
	for i in 6:
		var a: float = p.rotation.y + (i - 2.5) * 0.35
		var at: Vector3 = p.global_position - Vector3(sin(a), 0, cos(a)) * (6.0 + i % 3 * 2.0)
		m._spawn_enemy(["orc", "skeleton", "orc", "wolf", "orc_archer", "troll"][i], Vector3(at.x, m.h_at(floori(at.x), floori(at.z)) + 0.5, at.z))
	for i in 14:
		await get_tree().create_timer(0.35).timeout
		if i % 3 == 0:
			Input.action_press("attack")
		else:
			Input.action_release("attack")
		if i > 2 and i % 2 == 1:
			await snap("kampf%d" % (i / 2))
	print("TEST DONE hp ", p.hp)
	get_tree().quit()
