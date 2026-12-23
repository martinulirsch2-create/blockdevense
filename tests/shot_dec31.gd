extends Node
## Bilder zum 23. Dez. (31. Paket): Totem, Endburg, wilder Brunnen, Pyramideneingang, Särge, Wüstenmine. TEIL = Auswahl (Kommas)
var main: Node3D
var cam: Camera3D

func snap(n: String, from: Vector3, to: Vector3, t := .7) -> void:
	cam.global_position = from
	cam.look_at(to)
	await get_tree().create_timer(t).timeout
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/z_%s.jpg" % n, 0.9)


func g(x: float, z: float, h := 0.0) -> Vector3:
	return Vector3(x, main.ground_y(x, z) + h, z)


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 12.0
	var p = main.player
	p.set_physics_process(false)
	p.hud.visible = false
	p.visible = false
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
		e.visible = not OS.has_environment("LEER")
	cam = Camera3D.new()
	cam.far = 900
	main.add_child(cam)
	cam.current = true
	var teil := OS.get_environment("TEIL").split(",", false)
	var will := func(n: String) -> bool: return teil.is_empty() or n in teil
	if will.call("totem"):
		var T: Vector3 = main.get_node("Camp/Totem").global_position
		await snap("totem", T + Vector3(1.5, 2.2, 8), T + Vector3.UP * 2.7, 1.5)
		await snap("totem_nah", T + Vector3(1.6, 4.6, 3.2), T + Vector3.UP * 4.0)
		main.hour = 23.0
		await snap("totem_nacht", T + Vector3(-2.5, 2.0, 7), T + Vector3.UP * 2.7)
		main.hour = 12.0
	if will.call("burg"):
		var m: Node3D = main.get_node("Burg%d" % main.caves.size())
		var at := func(x: float, y: float, z: float) -> Vector3: return m.global_transform * Vector3(x, y, z)
		p.global_position = at.call(0, 3, 0)
		await snap("burg", at.call(9, 9, 32), at.call(0, 7, 0), 1.6)
		await snap("burg_tor", at.call(1.5, 2.2, 14), at.call(0, 4, 3))
		await snap("burg_hof", at.call(8.5, 7.6, 5.4), at.call(-4, 3, -5))
		await snap("burg_oben", at.call(0, 30, 14), at.call(0, 2, -1))
	for l in main.landmarks:
		if l.kind == "well" and will.call("brunnen"):
			var c := Vector2(l.center) + Vector2(.5, .5)
			await snap("brunnen", g(c.x + 3.4, c.y + 3.6, 2.0), g(c.x, c.y, 1.4), 1.2)
			await snap("brunnen2", g(c.x - 4.5, c.y + 1.0, 1.7), g(c.x, c.y, 1.6))
			teil = PackedStringArray(["pyramide", "grab", "mine"]) if teil.is_empty() else teil
			teil.erase("brunnen")
		if l.kind in ["pyramid", "tomb"] and will.call("pyramide" if l.kind == "pyramid" else "grab"):
			var fr: Array = main._desert_frame(l)
			var at := func(x: float, y: float, z: float) -> Vector3:
				var q: Vector2 = Vector2(l.center) + Vector2(.5, .5) + Vector2(fr[1]) * x + Vector2(fr[0]) * z
				return Vector3(q.x, l.h + y, q.y)
			if l.kind == "pyramid":
				p.global_position = at.call(0, 1, 26)
				await snap("pyr_tor", at.call(2.5, 1.8, 30), at.call(0, 2.6, 20), 1.5)
				await snap("pyr_tor2", at.call(.3, 1.7, 22.5), at.call(0, 2.0, 8))
				await snap("pyr_gang", at.call(0, 1.7, 9), at.call(0, 2.2, 21))
				await snap("sarg", at.call(9.4, 1.7, 2.1), at.call(11.2, .6, .6))
				await snap("sarg2", at.call(9.4, 1.7, -2.1), at.call(11.2, .6, -.6))
			else:
				p.global_position = at.call(0, 1, 6)
				await snap("grab", at.call(-.8, 1.9, 1.0), at.call(-2.6, .6, 0), 1.5)
				await snap("grab2", at.call(-1.0, 1.9, -1.4), at.call(-2.6, .6, -.3))
	if will.call("mine"):
		for d in main.dungeons:
			if d.kind == "dwarf":
				await snap("mine", main._dg_pos(d, -main.DG_RAMP - 12, 5, d.h + 6), main._dg_pos(d, -main.DG_RAMP + 4, 0, d.h + 1), 1.4)
	print("TEST DONE")
	get_tree().quit()
