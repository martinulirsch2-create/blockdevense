extends Node
## Holz im Startfeuer aus der Nähe: kalt, Stapel daneben, brennend. s_wood_*.jpg
var m
var cam := Camera3D.new()


func _shot(i: int, from: Vector3, to: Vector3) -> void:
	cam.global_position = Vector3(from.x, m.CAMP_H + from.y, from.z)
	cam.look_at(Vector3(to.x, m.CAMP_H + to.y, to.z))
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_wood_%d.jpg" % i)


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.trickle_timer = 9999.0
	m.player.set_physics_process(false)
	m.player.hud.visible = false
	m.add_child(cam)
	cam.current = true
	m.hour = 12.0
	m._update_daylight()
	await get_tree().create_timer(3.0).timeout
	await _shot(0, Vector3(1.3, 1.6, 2.2), Vector3(0, 0.4, 0))
	await _shot(1, Vector3(-1.2, 1.2, 4.0), Vector3(-1.6, 0.3, 2.0))
	m.hour = 22.5
	m._update_daylight()
	await get_tree().create_timer(3.0).timeout
	await _shot(2, Vector3(1.3, 1.6, 2.2), Vector3(0, 0.5, 0))
	m.hour = 12.0
	m._update_daylight()
	m.get_node("Camp/Totem").stage = 4
	await get_tree().create_timer(3.5).timeout
	await _shot(3, Vector3(2.2, 4.6, 3.6), Vector3(0, 3.3, 0))
	get_tree().quit()
