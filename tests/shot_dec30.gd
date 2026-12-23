extends Node
## Bilder: Endburg von vorn, von oben, Totems im Hof, Forschungsbaum.
var dir := OS.get_environment("SHOT_DIR")
var cam: Camera3D


func _shot(n: String, wait := 0.7) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(dir + "/v_" + n + ".jpg", 0.9)
	print("TEST bild ", n)


func _ready() -> void:
	Game.reset()
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.hour = 10.0
	var p = main.player
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
	for g in main.castle_guns:
		if g.kind != "totem":
			g.process_mode = Node.PROCESS_MODE_DISABLED
	var ci: int = main.caves.size() - 1
	var m: Node3D = main.get_node("Burg%d" % (ci + 1))
	p.set_physics_process(false)
	p.hud.visible = false
	cam = Camera3D.new()
	cam.far = 600
	add_child(cam)
	cam.current = true
	p.global_position = m.to_global(Vector3(0, 8, 14))
	await get_tree().create_timer(3.0).timeout
	for v in [["vorn", Vector3(2, 3, 21), Vector3(0, 3, 0)], ["oben", Vector3(14, 22, 20), Vector3(0, 2, 0)], ["hof", Vector3(0.6, 5.0, 4.6), Vector3(0, 3.2, -4)], ["totem", Vector3(-6.4, 1.6, 13.2), Vector3(-8.5, 1.6, 10.5)]]:
		cam.global_position = m.to_global(v[1])
		cam.look_at(m.to_global(v[2]))
		await _shot(v[0])
	Game.skip_intro(load("res://scripts/totem.gd").QUESTS)
	Game.xp_unlocked = true
	p.hud.visible = true
	p.hud.open_research(null)
	await _shot("baum", 1.0)
	print("TEST DONE")
	get_tree().quit()
