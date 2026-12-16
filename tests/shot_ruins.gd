extends Node
## Ruinen-Modelle und Feindlager-Zelte von nahem (BD_SEED). SHOT_DIR = Zielordner.
var dir := ""
func _shot(name: String, wait := 0.6) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")
func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 10.5
	main.trickle_timer = 9999.0
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	main.player.set_physics_process(false)
	main.player.visible = false
	var cam: Camera3D = get_viewport().get_camera_3d()
	await get_tree().create_timer(1.5).timeout
	var spots := []
	for i in mini(2, main.ruins.size()):
		spots.append(["ruin%d" % i, Vector2(main.ruins[i].center) + Vector2(0.5, 0.5), 16.0])
	if main.camps.size() > 0:
		spots.append(["camp0", Vector2(main.camps[0].center) + Vector2(0.5, 0.5), 9.0])
	for s in spots:
		var c: Vector2 = s[1]
		var gy: float = main.ground_y(c.x, c.y)
		var pos := Vector3(c.x + s[2], gy + s[2] * 0.6, c.y + s[2])
		cam.global_position = pos
		cam.look_at(Vector3(c.x, gy + 1.0, c.y))
		await _shot("rs_" + s[0], 0.8)
		var from := Vector3(c.x, gy + 20.0, c.y)
		var hit = main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 40.0))
		print("TEST ", s[0], " ground=", gy, " centre hit=", hit.get("position", "none"))
	print("TEST DONE")
	get_tree().quit()
