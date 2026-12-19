extends Node
## Alle Berufe arbeiten wirklich (eigene Wege, eigenes Werkzeug, Waren aus dem Lager). Läuft als Host, damit mp_jobs_join zuschauen kann.
const Watch := preload("res://tests/jobs_watch.gd")
const GOODS := {"wood": 90, "stone": 60, "stick": 30, "pebble": 30, "iron_ore": 20, "coal": 20}
var main
var ws := {}


func _site(id: String, x: int, z: int) -> void:
	var c := Vector3i(x, 0, z)
	c.y = main.anchor_height(id, c)
	main.place_structure(id, c, 0)


func _man(n: String, job: String, tool := "", area := {}) -> void:
	var w = main.spawn_worker(n, {"accuracy": 4, "speed": 9, "wood": 4, "stone": 4, "farm": 2, "fish": 4, "cook": 4, "craft": 5}, true)
	w.worker_name = n
	w.gear.tool = tool
	w.set_job(job, true)
	w.area = area
	w._refresh_gear()
	ws[n] = w


func _ready() -> void:
	Game.reset()
	Net.my_name = "Host"
	print("TEST host ok=", Net.host())
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.trickle_timer = 9999.0
	main.autosave_t = -1e9
	main.pause_menu._unlock_all()
	main.player.set_physics_process(false)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	for i in range(1, main.fog.size(), 2):
		main.fog[i] = 0
	main.reveal(0, 0, 400)
	for id in ["storage", "food_storage", "ammo_depot", "oven"]:
		main.place_structure(id, main.plot_cell(id), main.PLOTS[id].rot)
	_site("sawmill", -16, 12)
	_site("stonemason", 14, 14)
	_site("arrow_workshop", 4, 20)
	_site("charcoal_kiln", -6, 22)
	_site("foundry", 16, 24)
	_site("farmhouse", -18, 24)
	var st = get_tree().get_nodes_in_group("storages")[0]
	for k in GOODS:
		st.inv.add(k, GOODS[k])
	var fs = get_tree().get_nodes_in_group("food_storages")[0]
	fs.inv.add("fish", 30)
	fs.inv.add("seed_wheat", 30)
	get_tree().get_nodes_in_group("ammo_depots")[0].inv.add("arrow", 60)
	for j in ["saw", "mason", "fletch", "coal", "smelt", "cook"]:
		_man(j, j)
	_man("fish", "fish", "fishing_rod", {"lake": 0})
	_man("wood", "wood", "axe", {"circle": Vector2.ZERO, "r": 60.0})
	_man("stone", "stone", "pickaxe", {"circle": Vector2.ZERO, "r": 70.0})
	_man("farm", "farm", "hoe", {"lake": 0})
	_man("farm2", "farm", "hoe", {"lake": 1})
	_man("hunt", "hunt", "bow", {"circle": Vector2(-34, -12), "r": 45.0})
	for n in ["farm", "farm2"]:
		ws[n].bag.add("seed_wheat", 8)
	for i in 10:   # reife Beete am ersten See
		var c: Vector2i = main.next_plot_cell(0)
		if c.x != 99999 and main.till(Vector3(c.x + 0.5, main.h_at(c.x, c.y), c.y + 0.5)):
			main.plant_crop("wheat", Vector3(c.x + 0.5, 0, c.y + 0.5))
	_keep()
	print("TEST host seed ready plots=", main.planted.size())
	var cam := Camera3D.new()
	cam.fov = 50.0
	main.add_child(cam)
	cam.current = true
	for e in Watch.LIST:
		await Watch.watch(main, cam, e[0], e[1], "h")
	print("TEST host watched")
	var t := 0.0
	while t < 200.0 and (t < 60.0 or not Net.remotes.is_empty()):
		await get_tree().create_timer(1.0).timeout
		t += 1.0
	print("TEST DONE")
	get_tree().quit()


## Nachschub, damit jede Arbeit weitergeht: reife Beete, Wild im Jagdgebiet, Tageszeit, satte Arbeiter.
func _keep() -> void:
	while is_inside_tree():
		main.hour = 11.0
		for w in ws.values():
			if is_instance_valid(w):
				w.hunger = 100.0
				w.thirst = 100.0
		var l: Dictionary = main.lakes[0]
		for c in main.planted.values():
			if is_instance_valid(c) and not c.ripe and Vector2(c.global_position.x - l.center.x, c.global_position.z - l.center.y).length() < l.r + 14.0:
				c.ripe = true
		if not get_tree().get_nodes_in_group("animals").any(func(a): return Vector2(a.global_position.x + 34, a.global_position.z + 12).length() < 40.0 and (a.hp > 0 or not a.loot_left.is_empty())):
			var an := CharacterBody3D.new()
			an.set_script(main.AnimalScript)
			an.setup("deer")
			an.hp = 70.0
			an.position = Vector3(-34, main.ground_y(-34, -12) + 0.3, -12)
			main.add_child(an)
		await get_tree().create_timer(3.0).timeout
