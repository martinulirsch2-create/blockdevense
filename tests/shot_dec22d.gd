extends Node
## Feuer nach Uhrzeit, Gold am Totem, Meldungen links, Zeitung, Schmetterling, Marktplatz, Hände beim Sprinten, Faustkeil. Bilder nach SHOT_DIR.

var main: Node3D
var p


func snap(n: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/d_%s.png" % n)


func look(from: Vector3, to: Vector3) -> void:
	p.global_position = from
	p.velocity = Vector3.ZERO
	p.rotation = Vector3(0, atan2(from.x - to.x, from.z - to.z), 0)
	var d := to - from - Vector3.UP * 1.6
	p.cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func ground(x: float, z: float) -> Vector3:
	return Vector3(x, main.ground_y(x, z) + 0.05, z)


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.autosave_t = -1e9
	p = main.player
	Game.player_class = "krieger"
	p.set_physics_process(false)
	var tot = main.get_node("Camp/Totem")
	var hud = p.hud
	main.hour = 13.0
	look(ground(0.5, 7), Vector3(0, main.CAMP_H + 2.4, 0))
	await wait(1.5)
	await snap("tag")
	var ks := []
	for h in [12.0, 19.0, 20.0, 21.5, 23.0, 0.1, 5.0, 6.5, 8.0]:
		main.hour = h
		ks.append("%s:%.2f" % [h, main.totem_fire()])
	print("TEST feuer ", ks)
	main.hour = 21.0
	main.pyre.power = -1.0
	await wait(0.8)
	await snap("abend")
	main.hour = 1.0
	main.wave = 1
	main.wave_paid = 0
	var g0: int = Game.money
	main._pay_wave()
	Game.alert("⚠ Totem is under attack!")
	Game.announce("Chest looted!")
	Game.notify("Missing: 3 Wood")
	await wait(3.0)
	await snap("gold")
	print("TEST lohn bereit=", main.totem_gold, " kasse+=", Game.money - g0, " prompt=", tot.get_prompt(), " zeitung=", hud.news_log.map(func(n): return n[1]))
	main.hour = 9.0
	print("TEST feuer mit Gold am Morgen=", main.totem_fire())
	main.hour = 1.0
	tot.interact(p)
	print("TEST geholt kasse+=", Game.money - g0, " bereit=", main.totem_gold, " feuer soll=", main.totem_fire(), " prompt=", tot.get_prompt())
	await wait(4.0)
	print("TEST erloschen=", main.pyre.power)
	await snap("aus")
	var d: Dictionary = main.save_data()
	print("TEST gespeichert ", d.totem_gold, " ", d.fire_out)
	# Schmetterling
	main.hour = 12.0
	main.is_night = false
	var amb = main.get_node("AmbientFx")
	look(ground(20, 20), ground(25, 25) + Vector3.UP)
	await wait(1.0)
	var fwd: Vector3 = -p.cam.global_transform.basis.z
	var n0: int = amb.butterflies.size()
	var daneben: bool = amb.swat(p.cam.global_position, Vector3.UP)
	if n0 > 0:
		amb.butterflies[0].n.global_position = p.cam.global_position + fwd * 1.6
	print("TEST schmetterlinge=", n0, " daneben=", daneben, " getroffen=", p._swat(), " danach=", amb.butterflies.size())
	await wait(0.12)
	await snap("blut")
	# Marktplatz
	Game.unlock_blueprint("market_post")
	var c: Vector3i = main.find_spot("market_post", Vector2(4, 24))
	print("TEST stand ohne markt: ", main.stall_block("worker_stall", c))
	var m := Vector3(c) + Vector3(0.5, 0, 0.5)
	main.preview_market(m)
	look(ground(m.x + 7, m.z + 7) + Vector3.UP * 2.0, m)
	main.set_process(false)
	p.set_process(false)
	await wait(0.4)
	await snap("vorschau")
	p.set_process(true)
	main.set_process(true)
	main.place_structure("market_post", c, 0)
	main._market_tick()
	var sc: Vector3i = main.find_spot("worker_stall", Vector2(m.x + 5, m.z - 3))
	print("TEST markt=", main.market_center(), " zweiter: ", main.stall_block("market_post", c), " | stand weit weg: ", main.stall_block("worker_stall", c + Vector3i(40, 0, 0)), " | stand im markt: '", main.stall_block("worker_stall", sc), "'")
	main.place_structure("worker_stall", sc, 2)
	main._market_tick()
	var vor: bool = main.has_node("Haendler")
	main.stall("worker_stall").set_meta("built", main.clock() - 24.1)
	main._market_tick()
	print("TEST haendler vorher=", vor, " nachher=", main.has_node("Haendler"), " briefe=", Game.letters.map(func(l): return l.title))
	look(ground(m.x + 1, m.z + 5.5), m + Vector3(1.5, 1.6, 0))
	await wait(0.6)
	await snap("markt")
	# Hände
	for l in main.get_children():
		if l is CanvasLayer:
			l.visible = false
	Game.add_item("hand_axe", 1)
	Game.add_item("iron_axe", 1)
	look(ground(0.5, 14), Vector3(0, main.CAMP_H + 1.6, 0))
	for id in ["hand_axe", "iron_axe", ""]:
		Game.set_hotbar_slot(0, id)
		Game.select_slot(0)
		p._on_hotbar_changed()
		await wait(0.5)
		await snap("steht_" + id)
		var sk: Skeleton3D = p.get_node("Schatten").pose.get_skeleton()
		var b: Dictionary = p.get_node("Schatten").pose._r.b
		var ha := sk.get_bone_global_pose(b["ha.R"])
		var lo := sk.get_bone_global_pose(b["lo.R"])
		var r_ha := sk.get_bone_global_rest(b["ha.R"])
		var r_lo := sk.get_bone_global_rest(b["lo.R"])
		var bend: float = (lo.basis.orthonormalized().inverse() * ha.basis.orthonormalized() * (r_lo.basis.orthonormalized().inverse() * r_ha.basis.orthonormalized()).inverse()).get_rotation_quaternion().get_angle()
		print("TEST handgelenk ", id, " knick=", roundi(rad_to_deg(bend)))
		for ph in 2:
			for i in 40:
				p.running = true
				p.velocity = Vector3(0, 0, -7)
				p._run_k = 1.0
				p._step = [PI / 2, -PI / 2][ph]
				if i > 2:
					break
				await get_tree().process_frame
			p._step = [PI / 2, -PI / 2][ph] - 0.15
			await snap("lauf%d_%s" % [ph, id])
		p.running = false
		p.velocity = Vector3.ZERO
	print("TEST DONE")
	get_tree().quit()
