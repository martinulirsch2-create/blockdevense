extends Node
## Bildschirmfotos: Reh und Hase mit Modell und Animationen (stehen/grasen, fliehen, sterben).
## Nicht headless. SHOT_DIR = Zielordner.

var dir := ""


func _shot(name: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("animals"):
		e.free()
	var p = main.player
	var y: float = main.CAMP_H
	var deer = CharacterBody3D.new()
	deer.set_script(main.AnimalScript)
	deer.setup("deer")
	deer.position = Vector3(2.5, y + 0.3, -9.5)
	deer.rotation.y = PI / 2
	main.add_child(deer)
	var hare = CharacterBody3D.new()
	hare.set_script(main.AnimalScript)
	hare.setup("rabbit")
	hare.position = Vector3(-1.0, y + 0.3, -6.0)
	hare.rotation.y = PI / 2
	main.add_child(hare)
	p.global_position = Vector3(0, y + 0.2, 4.0)
	p.look_at(Vector3(0.5, y + 0.6, -8.0))
	await _shot("animals_idle", 2.5)
	print("TEST models deer_anim=", deer.anim != null, " ", deer.anim.get_animation_list() if deer.anim else [],
		" hare_anim=", hare.anim.get_animation_list() if hare.anim else [], " deer_now=", deer.anim.current_animation, " hare_now=", hare.anim.current_animation)
	# näher ran: beide fliehen
	p.global_position = Vector3(0.5, y + 0.2, -4.0)
	p.look_at(Vector3(0.5, y + 0.6, -12.0))
	await _shot("animals_flee_a", 0.35)
	print("TEST flee deer_now=", deer.anim.current_animation, " hare_now=", hare.anim.current_animation)
	await _shot("animals_flee_b", 0.25)
	# erlegen
	for a in [deer, hare]:
		a.flee_t = 0.0
		a.set_physics_process(false)
		a.velocity = Vector3.ZERO
	deer.global_position = Vector3(1.5, y + 0.05, -9.0)
	hare.global_position = Vector3(-1.0, y + 0.05, -7.0)
	p.global_position = Vector3(0, y + 0.2, -3.0)
	p.look_at(Vector3(0.5, y + 0.3, -8.5))
	deer.set_physics_process(true)
	hare.set_physics_process(true)
	deer.take_damage(100.0)
	hare.take_damage(100.0)
	await _shot("animals_dying", 0.4)
	await _shot("animals_dead", 1.2)
	print("TEST death deer_now=", deer.anim.current_animation, " meat=", Game.count("meat"))
	print("TEST DONE")
	get_tree().quit()
