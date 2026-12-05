extends Node
## Sichtbarer Test: Kultist mit Stab, Glühen am Häuptlingsstab vor dem Feuerball,
## Flimmern des Schattengeists vor dem Verschwinden. SHOT_DIR = Zielordner.

var dir := ""


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = main.player
	p.set_physics_process(false)
	# freie Stelle mit Blick: Kamera hoch über dem Boden
	var base: Vector3 = p.global_position
	var gy: float = main.h_at(floori(base.x), floori(base.z + 8))
	var mage = main._spawn_enemy("cultist", Vector3(base.x - 1.5, gy + 0.1, base.z + 8))
	var chief = main._spawn_enemy("chief", Vector3(base.x + 2.0, gy + 0.1, base.z + 9))
	for e in [mage, chief]:
		e.set_physics_process(false)
		e.rotation.y = PI
	p.cam.global_position = Vector3(base.x, gy + 3.2, base.z + 1.5)
	p.cam.look_at(Vector3(base.x, gy + 1.6, base.z + 8.5))
	await get_tree().create_timer(0.8).timeout
	_shot("mage")
	mage.anim.play("attack")
	chief._fire(p)
	await get_tree().create_timer(0.4).timeout
	_shot("chief_glow")
	await get_tree().create_timer(0.55).timeout
	_shot("chief_fire")
	# Geist: Flimmern messen
	var w = main._spawn_enemy("wraith", Vector3(base.x, gy + 0.1, base.z + 5))
	w.set_physics_process(false)
	w.cloak_cd = 0.6
	var lo := 1.0
	var hi := 0.0
	for i in 30:   # 0,5 s vor dem Verschwinden
		w._update_cloak(1.0 / 60.0, p)
		lo = minf(lo, w.cloak_alpha)
		hi = maxf(hi, w.cloak_alpha)
		await get_tree().process_frame
	print("TEST wraith warn alpha ", snappedf(lo, 0.01), "..", snappedf(hi, 0.01), " cloaked=", w.cloak_t > 0.0)
	print("TEST DONE")
	get_tree().quit()


func _shot(name: String) -> void:
	get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")
