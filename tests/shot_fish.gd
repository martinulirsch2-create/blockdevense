extends Node
## Springender Fisch am See, Staub im Dungeon.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	main.hour = 10.0
	main.player.set_physics_process(false)
	var amb = main.get_node("AmbientFx")
	var cam := Camera3D.new()
	cam.far = 400
	main.add_child(cam)
	cam.current = true
	var l: Dictionary = main.lakes[0]
	var c := Vector3(l.center.x, l.h - 0.15, l.center.y)
	cam.global_position = c + Vector3(l.r + 2.0, 2.0, 0)
	cam.look_at(c)
	await get_tree().create_timer(0.5).timeout
	amb._jump_fish(c + Vector3(l.r * 0.3, 0, 0), c + Vector3(l.r * 0.3 - 1.4, 0, 0.3))
	await get_tree().create_timer(0.38).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/fish_jump.png")
	var d0: Dictionary = main.dungeons[1]
	cam.global_position = main._dg_pos(d0, 2, 0, d0.h - main.DG_DEPTH + 1.8)
	cam.look_at(main._dg_pos(d0, 8, 2, d0.h - main.DG_DEPTH + 1.2))
	main.player.global_position = cam.global_position
	await get_tree().create_timer(2.0).timeout
	print("TEST dust=", amb.dust.emitting)
	get_viewport().get_texture().get_image().save_png(dir + "/dust_dungeon.png")
	print("TEST DONE")
	get_tree().quit()
