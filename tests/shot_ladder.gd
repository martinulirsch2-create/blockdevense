extends Node
## Leiterträger: Palisaden-Viereck ums Lager, Ork-Leiterträger lehnt die Leiter an,
## andere Gegner klettern hinüber, der Spieler zerhackt die Leiter mit der Axt.

var dir := ""
var main: Node3D


func _shot(name: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	if dir != "":
		get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	for n in get_tree().get_nodes_in_group("inhabitants"):
		n.hp = 1.0e6
	for g in ["harvest_wood", "harvest_stone", "harvest_iron", "enemies", "animals"]:
		for t in get_tree().get_nodes_in_group(g):
			var q: Vector3 = t.global_position
			if absf(q.x) < 30 and absf(q.z) < 40:
				t.free()
	for i in range(-12, 13):
		for c in [Vector2i(i, -12), Vector2i(i, 12), Vector2i(-12, i), Vector2i(12, i)]:
			var cell := Vector3i(c.x, main.h_at(c.x, c.y), c.y)
			if not main.structures.has(cell):
				main.place_structure("palisade", cell, 0)
	var p = main.player
	Game.give_axe()
	var e = main._spawn_enemy("ladder", Vector3(0.5, main.h_at(0, 26) + 0.5, 26.5))
	print("TEST carrier carried=", e.carried != null, " anim=", e.anim.has_animation("ladder_walk"))
	p.global_position = Vector3(5.5, main.h_at(5, 20) + 0.2, 20.5)
	p.look_at(Vector3(0.5, p.global_position.y + 0.8, 25))
	p.cam.rotation.x = 0.05
	await _shot("ladder_carry", 1.5)
	var t := 0.0
	while main.enemy_ladders.is_empty() and t < 40.0 and is_instance_valid(e):
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	print("TEST ladder_placed=", not main.enemy_ladders.is_empty(), " after=", t, " carrier_has_ladder=", is_instance_valid(e) and e.carried != null)
	if main.enemy_ladders.is_empty():
		get_tree().quit()
		return
	var lad = main.enemy_ladders.values()[0]
	print("TEST ladder cell=", lad.cell, " dir=", lad.dir, " top=", lad.top, " land=", lad.land)
	p.global_position = Vector3(lad.cell.x + 3.5, main.h_at(lad.cell.x + 3, lad.cell.y + 4) + 0.2, lad.cell.y + 4.5)
	p.look_at(Vector3(lad.cell.x + 0.5, p.global_position.y + 0.5, lad.cell.y + 0.5))
	await _shot("ladder_placed", 0.5)
	# weitere Gegner: nutzen sie die Leiter?
	var others := []
	for k in ["orc", "rat", "skeleton"]:
		others.append(main._spawn_enemy(k, Vector3(randf_range(-3, 3), main.h_at(0, 28) + 0.5, 28.5)))
	var inside := 0
	var shots := 0
	t = 0.0
	while t < 40.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
		for o in others:
			if is_instance_valid(o) and o.climb != null and shots < 3:
				shots += 1
				await _shot("ladder_climb_%d" % shots, 0.0)
		inside = 0
		for o in get_tree().get_nodes_in_group("enemies"):
			if absf(o.global_position.x) < 11.5 and absf(o.global_position.z) < 11.5:
				inside += 1
		if inside >= 3:
			break
	print("TEST inside_after=", t, " inside=", inside, " ladder_alive=", is_instance_valid(lad))
	await _shot("ladder_inside", 0.2)
	# Spieler zerhackt die Leiter: Schwert nicht, Axt schon
	Game.selected = 0
	Game.hotbar[0] = "sword"
	lad.take_damage(50.0)
	print("TEST sword_hp=", lad.hp)
	Game.hotbar[0] = "axe"
	for i in 3:
		lad.take_damage(25.0)
	await get_tree().create_timer(1.5).timeout
	print("TEST ladder_broken=", not is_instance_valid(lad), " ladders=", main.enemy_ladders.size())
	var tp := "user://test_slot.dat"
	print("TEST slot_save=", main.save_game(false, tp), " info='", Game.save_info(tp), "' newest_ok=", Game.newest_save() != tp)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tp))
	get_tree().quit()
