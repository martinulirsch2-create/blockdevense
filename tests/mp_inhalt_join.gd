extends Node
## Mitspieler: siehe tests/mp_inhalt_host.gd.
const Host := preload("res://tests/mp_inhalt_host.gd")
var checker := false


func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	await get_tree().create_timer(1.0).timeout
	Net.my_name = "Gast"
	Net.join("127.0.0.1")


func _check() -> void:
	get_tree().create_timer(160.0).timeout.connect(get_tree().quit)
	var w = null
	while w == null or not w.has_method("save_data") or not w.player:
		await get_tree().create_timer(0.3).timeout
		w = get_tree().current_scene
	var s: Node = null
	for i in 200:
		await get_tree().create_timer(0.2).timeout
		w = get_tree().current_scene   # beim Beitreten wird die Welt noch einmal geladen
		if w == null or not w.has_method("save_data") or not w.player:
			continue
		s = w.structures.get(w.plot_cell("storage"))
		if s and s.inv.count("pebble") == 37:
			break
	print("TEST join sieht im Lager ", s.inv.count("pebble") if s else -1)
	w.player.set_physics_process(false)
	var ray: RayCast3D = w.player.ray
	w.player.global_position = s.global_position + Vector3(0, 0, 2.5)
	ray.top_level = true
	ray.global_position = s.global_position + Vector3(0, 0.5, 2.5)
	ray.global_rotation = Vector3.ZERO
	ray.target_position = Vector3(0, 0, -4)
	await get_tree().physics_frame
	ray.force_raycast_update()
	w.player._demolish()
	w.player.global_position = Vector3(-30, 60, 0)
	await get_tree().create_timer(1.0).timeout
	print("TEST join nach Lager ", Host.lying(get_tree()).get("pebble", 0))
	for i in 40:
		await get_tree().create_timer(0.2).timeout
		if Host.lying(get_tree()).has("wand_fire"):
			break
	print("TEST join Stab ", Host.lying(get_tree()).get("wand_fire", 0), " Abnutzung ", get_tree().get_nodes_in_group("drops").filter(func(d): return d.item == "wand_fire").map(func(d): return d.wear))
	print("TEST DONE")
	get_tree().quit()
