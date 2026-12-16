extends Node
## Neues Ork-Modell im Spiel: Animationen gehen, rennen, Angriff, Wut, Tod – mit Fotos.
func _ready() -> void:
	var S := OS.get_environment("SHOT_DIR")
	var w = load("res://main.tscn").instantiate()
	add_child(w)
	await get_tree().create_timer(1.5).timeout
	w.hour = 12.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = w.player
	var o = w._spawn_enemy("orc", p.global_position + p.global_basis * Vector3(0, 0, -7))
	print("TEST orc anims=", o.anim.get_animation_list() if o.anim else "none", " model=", o.model.scene_file_path)
	o.look_at(p.global_position, Vector3.UP)
	await get_tree().create_timer(1.2).timeout
	print("TEST moving anim=", o.anim.current_animation)
	get_viewport().get_texture().get_image().save_png(S + "/orc_g_run.png")
	await get_tree().create_timer(2.5).timeout
	print("TEST near anim=", o.anim.current_animation, " dist=", snappedf(o.global_position.distance_to(p.global_position), 0.1))
	get_viewport().get_texture().get_image().save_png(S + "/orc_g_attack.png")
	o.rage_checked = false
	o.hp = 20.0
	seed(1)
	var tries := 0
	while not o.enraged and tries < 40:
		o.rage_checked = false
		o._check_rage()
		tries += 1
	await get_tree().create_timer(0.5).timeout
	print("TEST rage enraged=", o.enraged, " anim=", o.anim.current_animation)
	get_viewport().get_texture().get_image().save_png(S + "/orc_g_rage.png")
	o.take_damage(500.0)
	await get_tree().create_timer(1.5).timeout
	print("TEST dead anim=", o.anim.current_animation if is_instance_valid(o) else "freed")
	get_viewport().get_texture().get_image().save_png(S + "/orc_g_dead.png")
	print("TEST DONE")
	get_tree().quit()
