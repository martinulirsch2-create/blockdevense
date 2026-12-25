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
	await wait(2.0)
	var p = m.player
	if p.hud.has_method("_pick_class"):
		p.hud._pick_class("krieger")
	for i in 20:
		await wait(0.5)
		if m.farmland.size() == 3:
			break
	print("TEST j beete ", m.farmland.keys())
	if m.farmland.size() < 3:
		get_tree().quit()
		return
	var mid: Vector2i = m.farmland.keys()[1]
	var f := Vector3(mid.x + 0.5, m.h_at(mid.x, mid.y), mid.y + 0.5)
	p.rotation.y = 0.0
	p.global_position = Vector3(f.x, m.ground_y(f.x, f.z + 2.0) + 0.1, f.z + 2.0)
	await wait(0.5)
	var r = Net.remotes.values()[0]
	print("TEST j Host schaut nach ", r.global_transform.basis.z.snapped(Vector3.ONE * 0.1), " (soll 0,0,-1)")
	p.cam.look_at(f)
	await wait(0.5)
	print("TEST j Ziel ", p.ray.is_colliding(), " ", p._field_cell(), " ui ", Game.ui_open)
	Input.action_press("tear_down")
	await wait(1.0)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_feld.jpg", 0.93)
	await wait(3.0)
	Input.action_release("tear_down")
	print("TEST j beete nachher ", m.farmland.keys())
	p.hud.toggle_map()
	await wait(0.6)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_pfeil.jpg", 0.93)
	get_tree().quit()
