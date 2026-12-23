extends Node
## Totem und Marktplatz: Bilder (SHOT_DIR) und Prüfungen (Aufträge, Händler nach einem Tag, Dorfstatus, Angriff, Niederlage).

var main: Node3D
var p

func snap(n: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/totem_%s.png" % n)


func look(from: Vector3, to: Vector3) -> void:
	p.global_position = from
	p.velocity = Vector3.ZERO
	p.rotation = Vector3(0, atan2(from.x - to.x, from.z - to.z), 0)
	var d := to - from - Vector3.UP * 1.6
	p.cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func ground(x: float, z: float) -> Vector3:
	return Vector3(x, main.ground_y(x, z) + 0.05, z)


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	p = main.player
	Game.player_class = "krieger"
	p.set_physics_process(false)
	var tot = main.get_node("Camp/Totem")
	main.hour = 13.0
	print("TEST start bp=", Game.blueprints, " axe=", Game.has_axe, " figuren=", main.has_node("Camp/Boy"), " hp=", tot.hp)
	look(ground(0.5, 7), Vector3(0, main.CAMP_H + 2.6, 0))
	await get_tree().create_timer(1.5).timeout
	await snap("tag")
	look(ground(2.2, 3.4), Vector3(0, main.CAMP_H + 1.4, 0))
	await get_tree().create_timer(0.6).timeout
	await snap("feuer")
	look(ground(0.5, 7), Vector3(0, main.CAMP_H + 2.6, 0))
	main.hour = 21.5
	main.is_night = true
	tot.interact(p)
	await get_tree().create_timer(0.8).timeout
	await snap("nacht")
	print("TEST quests=", Game.quests)
	tot.stage = 3
	tot.talked = true
	Game.add_item("wood", 20)
	Game.add_item("stone", 20)
	print("TEST prompt=", tot.get_prompt())
	look(ground(0.3, 5.5), Vector3(0, main.CAMP_H + 2.6, 0))
	tot.interact(p)
	await get_tree().create_timer(2.6).timeout
	await snap("vision")
	await get_tree().create_timer(1.6).timeout
	await snap("vision2")
	print("TEST stage=", tot.stage, " stall_bp=", "worker_stall" in Game.blueprints)
	# Markt
	main.hour = 12.0
	main.is_night = false
	main.place_structure("market_post", main.find_spot("market_post", Vector2(-15, 7)), 0)
	var c: Vector3i = main.find_spot("worker_stall", Vector2(-18, 4))
	print("TEST resource weit weg: ", main.stall_block("resource_stall", c + Vector3i(60, 0, 0)), " kann=", main.can_place("worker_stall", c, Vector3.ZERO))
	main.place_structure("worker_stall", c, 1)
	main._market_tick()
	print("TEST haendler sofort=", main.has_node("Haendler"), " wartet=", main.stall_wait(main.stall("worker_stall")), " prompt=", main.stall("worker_stall").get_prompt())
	main.day_count += 1
	main.hour = 11.0
	main._market_tick()
	print("TEST nach 23 h=", main.has_node("Haendler"))
	main.hour = 12.1
	main._market_tick()
	print("TEST nach 24 h=", main.has_node("Haendler"), " prompt=", main.stall("worker_stall").get_prompt(), " zweiter=", main.stall_block("worker_stall", c))
	var mc: Vector3 = main.market_center()
	for i in 3:
		main.place_structure("hut", main.find_spot("hut", Vector2(mc.x - 6 + i * 5, mc.z - 8)), 0)
	main.place_structure("hut", main.find_spot("hut", Vector2(mc.x - 26, mc.z)), 0)
	main.place_structure("well", main.find_spot("well", Vector2(mc.x + 6, mc.z + 4)), 0)
	for i in 3:
		main.hire_worker("W%d" % i, {})
	print("TEST fortschritt=", main.camp_progress())
	main._camp_t = 0.0
	main._check_camp_level(0.1)
	print("TEST stufe=", Game.camp_name, " resource_bp=", "resource_stall" in Game.blueprints)
	var rc: Vector3i = main.find_spot("resource_stall", Vector2(mc.x + 1, mc.z + 7))
	print("TEST resource weit weg: ", main.stall_block("resource_stall", rc + Vector3i(60, 0, 0)))
	main.place_structure("resource_stall", rc, 1)
	main.stall("resource_stall").set_meta("built", main.clock() - 24.0)
	main._market_tick()
	print("TEST resource=", main.has_node("Markthaendler"))
	main.stall("worker_stall").interact(p)
	print("TEST laden offen=", p.hud.shop_panel.visible)
	p.hud.close_menus()
	main.stall("resource_stall").interact(p)
	print("TEST handel offen=", p.hud.trade_panel.visible)
	p.hud.close_menus()
	p.hud.trade_panel.hide()
	Game.set_ui_open(false)
	for id in main.OLD_PLOTS:
		main.place_structure(id, main.plot_cell(id), 0)
	look(ground(mc.x + 9, mc.z + 5) + Vector3.UP * 3, mc + Vector3.UP)
	await get_tree().create_timer(1.5).timeout
	await snap("markt")
	look(ground(mc.x + 5, mc.z + 1), mc + Vector3.UP * 1.5)
	await get_tree().create_timer(0.5).timeout
	await snap("stand")
	for s in get_tree().get_nodes_in_group("water_sources"):
		if s.id == "well":
			look(ground(s.position.x + 3.5, s.position.z + 3.5), s.position + Vector3.UP * 1.5)
	await get_tree().create_timer(0.5).timeout
	await snap("brunnen")
	look(Vector3(0, main.CAMP_H + 9, 13), Vector3(0, main.CAMP_H, -1))
	await get_tree().create_timer(0.5).timeout
	await snap("plaetze")
	# Arbeiter trinkt am großen Brunnen
	var w0 = get_tree().get_nodes_in_group("workers")[0]
	w0.global_position = ground(mc.x + 6, mc.z + 9)
	w0.thirst = 5.0
	# Angriff: alle Sorten schlagen auf das Totem
	look(ground(6, 9) + Vector3.UP * 2, Vector3(0, main.CAMP_H + 2, 0))
	p.global_position.y += 40
	var hp0: float = tot.hp
	var foes := []
	for k in ["orc", "rat", "skeleton", "troll", "king", "ram"]:
		var a := TAU * foes.size() / 6.0
		var e = main._spawn_enemy(k, ground(sin(a) * 5.0, cos(a) * 5.0 + 0.0))
		foes.append(e)
	var acts := {}
	for i in 28:
		await get_tree().create_timer(0.25).timeout
		for e in foes:
			if e.act_n > 0:
				acts[e.kind] = e.act_n
	print("TEST angriff hp ", hp0, " -> ", tot.hp, " schlagen=", acts, " durst=", w0.thirst)
	for e in foes:
		e.queue_free()
	var h1: float = tot.hp
	await get_tree().create_timer(2.0).timeout
	print("TEST heilt=", tot.hp - h1)
	main.remove_structure(main.stall("worker_stall"))
	main.remove_structure(main.stall("market_post"))
	await get_tree().process_frame
	main._market_tick()
	print("TEST ohne Stand: haendler=", main.has_node("Haendler"), " markt=", main.market_center() != Vector3.INF)
	tot.hp = 1.0
	tot.take_damage(99999)
	print("TEST niederlage=", main.game_over)
	print("TEST DONE")
	get_tree().quit()
