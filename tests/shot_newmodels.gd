extends Node
## Neue Modelle nebeneinander: Schaf, Huhn, Zwerg, Skelett, Burghändler, Sklavenhändler (sitzend).
func _shot(name: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + name + ".png")


func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("animals"):
		e.free()
	var y: float = main.CAMP_H
	var base := Vector3(0, y, -12)
	var an := []
	for i in 2:
		var a = CharacterBody3D.new()
		a.set_script(main.AnimalScript)
		a.setup(["sheep", "chicken"][i])
		a.position = base + Vector3(-4.5 + i * 1.6, 0.3, 0)
		main.add_child(a)
		a.set_physics_process(false)
		an.append(a)
	var foes := []
	for i in 2:
		var e = main._spawn_enemy(["dwarf", "skeleton"][i], base + Vector3(-0.8 + i * 1.6, 0.3, 0))
		e.set_physics_process(false)
		e.rotation.y = 0.0
		foes.append(e)
	var tr := StaticBody3D.new()
	tr.set_script(preload("res://scripts/trader.gd"))
	tr.position = base + Vector3(3.2, 0, -0.5)
	main.add_child(tr)
	var me := StaticBody3D.new()
	me.set_script(preload("res://scripts/merchant.gd"))
	me.position = base + Vector3(7.0, 0, -0.5)
	main.add_child(me)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	cam.global_position = base + Vector3(1.2, 1.8, 7.5)
	cam.look_at(base + Vector3(1.2, 0.8, 0))
	await _shot("newmodels_idle", 2.0)
	for a in an:
		print("TEST ", a.kind, " anims ", a.anim.get_animation_list() if a.anim else [])
	for e in foes:
		print("TEST ", e.kind, " anims ", e.anim.get_animation_list() if e.anim else [])
	an[0].anim.play("graze")
	an[1].anim.play("walk")
	foes[0].anim.play("attack")
	foes[1].anim.play("walk")
	cam.global_position = base + Vector3(-1.5, 1.3, 4.0)
	cam.look_at(base + Vector3(-1.5, 0.6, 0))
	await _shot("newmodels_action", 0.35)
	foes[1].take_damage(9999.0)
	await _shot("newmodels_shatter", 0.8)
	cam.global_position = base + Vector3(5.1, 1.7, 4.5)
	cam.look_at(base + Vector3(5.1, 1.1, 0))
	await _shot("newmodels_traders", 0.3)
	print("TEST DONE")
	get_tree().quit()
