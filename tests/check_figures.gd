extends Node
## Neue Figuren im Ablauf: Zwerg läuft an, schlägt zu, stirbt; Spielerschatten schlägt, schießt, fällt und steht auf;
## Rüstung im Inventarbild (gear.png in SHOT_DIR).
var main: Node3D


func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.hour = 10.5
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var pl: Node3D = main.player
	var d: Node3D = main._spawn_enemy("dwarf", pl.global_position + Vector3(7, 0.5, 0))
	var seen := {}
	var hp0: float = pl.hp
	var t := 0.0
	while t < 12.0 and not (seen.has("attack") or seen.has("attack2")) and is_instance_valid(d):
		await get_tree().process_frame
		t += get_process_delta_time()
		seen[d.anim.current_animation] = true
	await get_tree().create_timer(1.6).timeout
	print("TEST zwerg ", "OK" if seen.has("run") or seen.has("walk") else "FEHLER", " ", seen.keys(), " leben ", hp0, " -> ", pl.hp)
	d.take_damage(9999.0)
	await get_tree().create_timer(0.5).timeout
	print("TEST zwerg stirbt ", "OK" if is_instance_valid(d) and d.anim.current_animation.begins_with("dead") and absf(d.rotation.x) < 0.01 else "FEHLER")
	seed(7)
	for k in ["orc", "orc_archer", "cultist", "skeleton", "skeleton_small", "troll", "wolf", "rat", "spider", "scorpion", "wraith", "chief", "dark_knight", "witch", "r0_warrior"]:
		var how := {}
		for i in 6:
			var e: Node3D = main._spawn_enemy(k, pl.global_position + Vector3(9 + i, 1, 6))
			e._death_fx()
			how["nach hinten" if e.anim and e.anim.current_animation == "dead2" else "bisher"] = true
			await get_tree().process_frame
			if i < 5:
				e.queue_free()
		print("TEST tod ", k, " ", "OK" if how.size() == 2 or k in ["spider", "scorpion"] else "FEHLER", " ", how.keys())
	pl.hp = 100.0
	var sh: Node3D = get_tree().root.find_child("Schatten", true, false)
	print("TEST schatten ", "OK" if sh else "FEHLER")
	if sh:
		sh.set_process(false)
		for v in [["iron_pickaxe", "mine"], ["iron_axe", "chop"], ["bow", ""], ["iron_sword", ""]]:
			sh.item = v[0]
			sh._show_item()
			sh._swing()
			await get_tree().create_timer(0.15).timeout
			var ok: bool = sh.pose.act == v[1] and (sh.pose.aim == 1.0) == (v[0] == "bow") and (absf(sh.pose.swing) > 0.1) == (v[0] == "iron_sword")
			await get_tree().create_timer(1.5).timeout
			ok = ok and sh.pose.act == "" and sh.pose.aim == 0.0 and absf(sh.pose.swing) < 0.01
			print("TEST schlag ", v[0], " ", "OK" if ok else "FEHLER")
		sh.down = true
		sh._fall()
		await get_tree().create_timer(0.3).timeout
		var a: String = sh.anim.current_animation
		sh.down = false
		sh._fall()
		await get_tree().create_timer(0.3).timeout
		print("TEST fallen ", "OK" if a.begins_with("dead") and sh.anim.current_animation == "idle" else "FEHLER")
	var gear: Dictionary = Game.player_gear.duplicate()
	var ids := {"head": "iron_helmet", "chest": "iron_chest", "legs": "iron_legs", "feet": "iron_boots"}
	for s in ids:
		Game.player_gear[s] = ids[s]
	var cl := CanvasLayer.new()
	cl.layer = 100
	add_child(cl)
	var pics: Array[Image] = []
	for k in 2:
		var cp: Control = preload("res://scripts/char_preview.gd").new()
		cl.add_child(cp)
		cp.scale = Vector2(2, 2)
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		pics.append(get_viewport().get_texture().get_image().get_region(Rect2i(0, 0, 460, 560)))
		cp.queue_free()
		Game.player_gear = gear
	var out := Image.create(920, 560, false, pics[0].get_format())
	for k in 2:
		out.blit_rect(pics[k], Rect2i(0, 0, 460, 560), Vector2i(k * 460, 0))
	out.save_png(OS.get_environment("SHOT_DIR") + "/gear.png")
	print("TEST DONE")
	get_tree().quit()
