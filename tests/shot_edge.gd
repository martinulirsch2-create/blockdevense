extends Node
## Waldrand vom Dorf aus herangezoomt: Stammfüße in der Ferne. s_edge_*.jpg
func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.5).timeout
	m.trickle_timer = 9999.0
	m.hour = 13.0
	m.player.set_physics_process(false)
	m.player.hud.visible = false
	var cam := Camera3D.new()
	m.add_child(cam)
	cam.current = true
	cam.global_position = Vector3(3.1, m.CAMP_H + 1.7, 5.9)
	cam.fov = 14
	for i in 6:
		cam.rotation = Vector3(-0.02, deg_to_rad(20 + i * 14), 0)
		await get_tree().create_timer(0.9).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_edge_%d.jpg" % i)
	get_tree().quit()
