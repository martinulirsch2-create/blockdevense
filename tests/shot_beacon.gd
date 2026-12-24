extends Node
## Signalfeuer: alle fünf Stufen bei Tag und Nacht, dazu der Turm im Entstehen. s_beacon_*.jpg
var m


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_beacon_%s.jpg" % n)


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.trickle_timer = 9999.0
	m.player.set_physics_process(false)
	m.player.hud.visible = false
	var tot = m.get_node("Camp/Totem")
	var look = tot.get_node("Look")
	var cam := Camera3D.new()
	m.add_child(cam)
	cam.current = true
	for i in 5:
		tot.stage = [0, 2, 4, 5, 5][i]
		m.story.given = 6 if i == 4 else 0
		var hi: float = [1.0, 1.4, 3.0, 4.6, 6.0][i]
		cam.global_position = Vector3(2.2 + i * 0.9, m.CAMP_H + 1.7, 4.4 + i * 1.5)
		cam.look_at(Vector3(0, m.CAMP_H + hi * 0.75, 0))
		m.hour = 13.0
		m._update_daylight()
		await get_tree().create_timer(5.0 if i == 4 else 2.4).timeout
		if i == 4:
			await _shot("bau")
			await get_tree().create_timer(5.5).timeout
		await _shot("%d_tag" % i)
		print("TEST Stufe ", look.lv, " Feuer ", tot.fire_y, " Körper ", tot.cyl.radius, "/", tot.cyl.height)
		m.hour = 22.5
		m._update_daylight()
		await get_tree().create_timer(3.5).timeout
		await _shot("%d_nacht" % i)
	get_tree().quit()
