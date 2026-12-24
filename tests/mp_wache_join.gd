extends Node
var m
var checker := false


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	await wait(2.0)
	Net.my_name = "Gast"
	Net.join("127.0.0.1")


func _check() -> void:
	while true:
		await wait(0.5)
		m = get_tree().current_scene
		if m and m.has_method("save_data") and m.player:
			break
	await wait(3.0)
	print("TEST j fluss ", m.river, " lauf ", hash(m.river_z), " bruecken ", m.road_bridges.filter(func(b): return b.has("w")).size())
	var p = m.player
	p.hud._pick_class("krieger")
	p.hp = 1.0e6
	p.set_physics_process(false)
	var b: Dictionary = m.road_bridges.filter(func(x): return x.has("w"))[0]
	var n: Vector2 = (b.b - b.a).normalized()
	var at: Vector2 = b.a - n * 13.0
	p.global_position = Vector3(at.x, m.ground_y(at.x, at.y) + 0.2, at.y)
	p.look_at(Vector3(b.b.x, p.global_position.y, b.b.y))
	await wait(9.0)
	var men: Array = get_tree().get_nodes_in_group("enemies").filter(func(e): return e.kind.begins_with("royal_"))
	print("TEST j sieht wachen ", men.size(), " leben ", roundi(p.hp))
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_bw_gast.jpg", 0.93)
	men.sort_custom(func(x, y): return x.global_position.distance_to(p.global_position) < y.global_position.distance_to(p.global_position))
	men[0].take_damage(30.0)
	await wait(8.0)
	print("TEST j nach angriff leben ", roundi(p.hp))
	for e in men:
		if is_instance_valid(e):
			e.take_damage(1.0e6)
			await wait(0.3)
	await wait(4.0)
	print("TEST j gunst ", m.tax.d.favour, " zorn ", m.tax.d.wrath, " brief ", m.player.hud.get("letters").size() if m.player.hud.get("letters") is Array else "?")
	get_tree().quit()
