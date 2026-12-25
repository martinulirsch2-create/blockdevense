extends Node
## Ferne Figuren denken nur in jedem zweiten Schritt und bewegen sich seltener: sie müssen trotzdem gleich schnell sein.
var main: Node3D
var bad := 0


func _walk(cam: Camera3D, off: float) -> Array:
	var from := Vector3(-14, 0, 14)
	from.y = main.ground_y(from.x, from.z) + 0.3
	var e: Node3D = main._spawn_enemy("orc", from)
	e.hp = 1e6
	cam.global_position = from + Vector3(0, 3.0 + off * 0.5, off)
	cam.look_at(from)
	await get_tree().create_timer(0.8).timeout
	var manual: bool = e.anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var sum := 0.0
	var last := e.global_position
	var ticks := Engine.get_physics_frames()
	var pos0: float = e.anim.current_animation_position
	var turned := false
	while Engine.get_physics_frames() - ticks < 90:
		await get_tree().physics_frame
		sum += Vector2(e.global_position.x - last.x, e.global_position.z - last.z).length()
		last = e.global_position
		if absf(e.anim.current_animation_position - pos0) > 0.05:
			turned = true
	var out := [sum, manual, turned, e._far]
	e.queue_free()
	await get_tree().create_timer(0.3).timeout
	return out


func _ready() -> void:
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.5).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 1e9
	main.hour = 9.0
	main.player.set_physics_process(false)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	var near: Array = await _walk(cam, 5.0)
	var far: Array = await _walk(cam, 30.0)
	print("TEST nah [Weg, von Hand, bewegt, fern] ", near, "  fern ", far)
	if near[1] or near[3] or not far[1] or not far[3]:
		bad += 1
	if not near[2] or not far[2]:
		bad += 1
	if near[0] < 0.5 or absf(far[0] / near[0] - 1.0) > 0.15:
		bad += 1
	print("TEST Fehler: ", bad)
	print("TEST DONE")
	get_tree().quit()
