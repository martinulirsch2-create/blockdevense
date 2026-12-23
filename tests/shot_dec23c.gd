extends Node
## Äxte in der Hand (Ich-Ansicht, Schlag, Figur von außen), Marktstand gebaut und als Vorschau, Marktfläche.
const W := 640
const H := 400
var pics: Array[Image] = []
var main: Node3D
var p: CharacterBody3D


func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _s(1.0)
	Engine.max_fps = 30
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.hour = 11.0
	main.weather_t = 9999.0
	p = main.player
	p.hud.visible = false
	Game.unlock_blueprint("worker_stall")
	Game.unlock_blueprint("market_post")
	for id in ["iron_axe", "axe", "wood_axe", "hand_axe"]:
		Game.add_item(id, 1)
	for id in ["iron_axe", "axe", "wood_axe"]:
		await _take(id)
		await _pic()
	await _take("iron_axe")
	p._swing_view(p.tools["iron_axe"])
	await _s(0.22)
	await _pic()
	await _s(0.8)
	# von außen
	var cam := Camera3D.new()
	main.add_child(cam)
	var f: Vector3 = -p.global_transform.basis.z
	cam.global_position = p.global_position + f * 1.7 + p.global_transform.basis.x * 0.9 + Vector3.UP * 1.5
	cam.look_at(p.global_position + Vector3.UP * 1.1)
	cam.current = true
	await _pic()
	# Marktplatz
	var post: Vector3i = main.find_spot("market_post", Vector2(-22, 6))
	main.place_structure("market_post", post, 0)
	main._market_tick()
	var mc: Vector3 = main.market_center()
	var c: Vector3i = main.find_spot("worker_stall", Vector2(mc.x + 5, mc.z + 4))
	main.place_structure("worker_stall", c, 0)
	print("TEST Prompt ", main.stall("worker_stall").get_prompt(), " | ", main.stall("market_post").get_prompt())
	var before: int = Game.letters.size()
	for i in 6:
		main._market_tick()
	print("TEST Brief neu=", Game.letters.size() - before, " ", Game.letters[-1] if Game.letters.size() > before else "-", " Haendler da=", main.has_node("Haendler"))
	main.stall("market_post").interact(p)
	print("TEST Rand aus: ", not main.has_node("Market"), " ", main.stall("market_post").get_prompt())
	main.stall("market_post").interact(p)
	print("TEST Rand an: ", main.has_node("Market"), " Ecke im Markt=", main.in_market(main.market_center() + Vector3(15.5, 0, 15.5)))
	var sc: Vector3 = main.structure_center("worker_stall", c)
	print("TEST Stand y=", main.stall("worker_stall").position.y, " Boden=", main.ground_y(sc.x, sc.z), " Ecken=", [[-1.2, -0.8], [1.2, -0.8], [-1.2, 0.8], [1.2, 0.8]].map(func(o): return snappedf(main.ground_y(sc.x + o[0], sc.z + o[1]), 0.01)))
	cam.global_position = sc + Vector3(1.5, 1.8, 4.5)
	cam.look_at(sc + Vector3.UP)
	await _pic()
	main.stall("worker_stall").free()
	cam.global_position = mc + Vector3(20, 4, 20)
	cam.look_at(mc + Vector3(8, 0, 8))
	await _pic()
	# Vorschau
	cam.current = false
	# Vorschau am Hang: Stelle mit Höhenunterschied im Markt suchen
	for x in range(-13, 13):
		for z in range(-13, 13):
			var k := Vector3i(floori(mc.x) + x, 0, floori(mc.z) + z)
			k.y = main.anchor_height("worker_stall", k)
			var m: Vector3 = main.structure_center("worker_stall", k)
			if main.can_place("worker_stall", k, Vector3(0, -99, 0)) and main.ground_y(m.x - 1.4, m.z - 1.4) > k.y + 0.4:
				sc = m
				print("TEST Hangstelle ", k, " Boden hinten=", main.ground_y(m.x - 1.4, m.z - 1.4))
				break
	p.cam.current = true
	p.global_position = sc + Vector3(0, 0.5, 4.5)
	p.rotation.y = 0.0
	p.cam.rotation.x = -0.42
	for id in Game.BLUEPRINTS.worker_stall.cost:
		Game.add_item(id, 99)
	Game.set_hotbar_slot(0, "worker_stall")
	Game.select_slot(0)
	p._on_hotbar_changed()
	await _s(0.8)
	print("TEST Vorschau ", p.ghost_id, " sichtbar=", p.ghost and p.ghost.visible, " y=", p.ghost.position.y if p.ghost else 0.0)
	await _pic()
	# Oberfläche: Effekte, Frost, Hitze, Lager
	p.hud.visible = true
	p.set_physics_process(false)
	Game.set_hotbar_slot(0, "")
	main.pact = "greed"
	Game.food_left = 20.0
	Game.drink_left = 20.0
	p.dash_cd = 5.0
	p.tar_slow = 5.0
	for k in ["poison_until", "chill_until"]:
		p.set_meta(k, Time.get_ticks_msec() / 1000.0 + 60.0)
	Game.body_temp = 35.8
	await _pic()
	print("TEST Klima ", p.hud.climate_fx.visible, " ", p.hud.climate_fx.get_global_rect(), " ", p.hud.climate_fx.material.get_shader_parameter("cold"), " Kamera ", p.cam.global_transform, " Flash ", p.hud.hurt_flash)
	Game.body_temp = 35.0
	await _pic()
	Game.body_temp = 39.4
	await _pic()
	Game.body_temp = 37.0
	var sp: Vector3i = main.find_spot("storage", Vector2(20, 20))
	main.place_structure("storage", sp, 0)
	var st: Node = main.structures[sp]
	for q in [["wood", 150], ["stone", 90], ["coal", 30], ["iron", 12]]:
		st.inv.add(q[0], q[1])
	st.set_meta("want", {"stone": 40, "wood": 100, "nail": 20})
	print("TEST frei Holz=", st.spare("wood"), " Kohle=", st.spare("coal"), " Nagel=", st.spare("nail"))
	p.hud.open_store(st)
	await _s(0.3)
	var g: GridContainer = p.hud.store_box.find_children("*", "GridContainer", true, false)[0]
	p.hud._store_lock(g.get_child(0), st, "wood")
	await _pic()
	var pop: PopupPanel = p.hud.find_children("*", "PopupPanel", true, false)[0]
	pop.find_children("*", "VSlider", true, false)[0].value = 77
	pop.hide()
	await _s(0.2)
	print("TEST Regler: ", st.get_meta("want"), " frei Holz=", st.spare("wood"))
	var out := Image.create(W * 4, H * 3, false, Image.FORMAT_RGB8)
	for i in pics.size():
		out.blit_rect(pics[i], Rect2i(0, 0, W, H), Vector2i(i % 4 * W, i / 4 * H))
	out.save_png(OS.get_environment("SHOT_DIR") + "/dec23c.png")
	print("TEST DONE")
	get_tree().quit()


func _s(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _take(id: String) -> void:
	Game.set_hotbar_slot(0, id)
	Game.select_slot(0)
	p._on_hotbar_changed()
	await _s(0.5)


func _pic() -> void:
	await _s(0.3)
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.resize(W, H, Image.INTERPOLATE_LANCZOS)
	im.convert(Image.FORMAT_RGB8)
	pics.append(im)
