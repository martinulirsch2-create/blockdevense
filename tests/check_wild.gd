extends Node
## Wildtiere: Reviere, Rudel folgt/umkreist/greift an/flieht, Jagd auf ein Reh, Bär schläft/warnt/greift an. Bilder s_wild_*.jpg
var m
var cam: Camera3D


func shot(n: String, at: Vector3, off: Vector3) -> void:
	cam.global_position = at + off
	cam.global_position.y = maxf(cam.global_position.y, m.ground_y(cam.global_position.x, cam.global_position.z) + 0.6)
	cam.look_at(at + Vector3.UP * 0.6)
	cam.current = true
	await get_tree().create_timer(0.15).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_wild_%s.jpg" % n)


func put(p: Vector3) -> void:
	m.player.global_position = Vector3(p.x, m.ground_y(p.x, p.z) + 0.3, p.z)


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	cam = Camera3D.new()
	add_child(cam)
	await get_tree().create_timer(2.5).timeout
	var w = m.wildlife
	m.hour = 11.0
	w._settle()
	print("TEST reviere wolf ", w.homes.filter(func(h): return h.kind == "wild_wolf").size(), " baer ", w.dens.size())
	var teil := OS.get_environment("BD_PART")
	if teil != "baer":
		var h = w.homes.filter(func(x): return x.kind == "wild_wolf")[0]
		put(h.home + Vector3(58, 0, 0))
		w._spawn(h)
		put(h.home + Vector3(31, 0, 0))
		await get_tree().create_timer(5.0).timeout
		var lead = h.live[0]
		var far := 0.0
		for e in h.live:
			far = maxf(far, e.global_position.distance_to(lead.global_position))
		print("TEST rudel ", h.live.size(), " mood ", h.mood, " zusammen ", snappedf(far, 0.1))
		await shot("rudel", lead.global_position, Vector3(4, 2, 5))
		# Jagd
		var an := CharacterBody3D.new()
		an.set_script(preload("res://scripts/animal.gd"))
		an.setup("deer")
		an.position = lead.global_position + Vector3(9, 1, 0)
		m.add_child(an)
		h.prey = an
		h.mood = "hunt"
		h.t = 20.0
		for i in 26:
			await get_tree().create_timer(0.5).timeout
			if h.mood != "hunt":
				break
			put(lead.global_position + Vector3(0, 0, 40))
		print("TEST jagd ", h.mood, " reh hp ", an.hp)
		await get_tree().create_timer(1.2).timeout
		await shot("jagd", an.global_position, Vector3(3, 2, 4))
		h.mood = "roam"
		h.t = 0.0
		h.shy = false
		put(lead.global_position + Vector3(14, 0, 0))
		await get_tree().create_timer(3.0).timeout
		print("TEST umkreist ", h.mood)
		await shot("kreis", m.player.global_position, Vector3(9, 6, 9))
		put(lead.global_position + Vector3(3, 0, 0))
		var hp0: float = m.player.hp
		await get_tree().create_timer(5.0).timeout
		print("TEST angriff ", h.mood, " schaden ", hp0 - m.player.hp, " übrig ", h.live.size(), "/", h.n, " Feuer ", w._fire(m.player.global_position), " Spieler ", m.player.global_position)
		m.player.hp = 100.0
		for i in ceili(h.n * 0.5):
			if h.live.is_empty():
				break
			h.live[0].provoker = m.player
			h.live[0].take_damage(999.0)
			await get_tree().create_timer(0.7).timeout
		await get_tree().create_timer(1.5).timeout
		print("TEST flieht ", h.mood, " uebrig ", h.live.size())
	else:
		var h = w.homes.filter(func(x): return x.kind == "bear")[0]
		var out := Vector3.BACK.rotated(Vector3.UP, h.rot)
		m.hour = 22.0
		put(h.home + out * 60.0)
		w._spawn(h)
		put(h.home + out * 25.0)
		m.hour = 5.0
		await get_tree().create_timer(2.0).timeout
		var b = h.live[0]
		print("TEST schlaf ", h.mood, " ", b.anim.current_animation, " im bau ", snappedf(b.global_position.distance_to(h.home), 0.1), " y ", snappedf(b.global_position.y - h.home.y, 0.01))
		m.hour = 12.0
		b.act("sleep")
		await shot("bau", h.home + Vector3.UP, out.rotated(Vector3.UP, 0.4) * 11.0 + Vector3.UP * 2.0)
		for i in 24:
			await get_tree().create_timer(0.5).timeout
			if b.global_position.distance_to(h.home) > 6.0:
				break
		print("TEST heraus ", snappedf(b.global_position.distance_to(h.home), 0.1), " ", h.mood)
		await shot("baer", b.global_position, b.global_transform.basis.z * 3.0 + b.global_transform.basis.x * 3.0 + Vector3.UP * 1.2)
		put(b.global_position + b.global_transform.basis.z * 8.0)
		await get_tree().create_timer(1.6).timeout
		print("TEST warnt ", h.mood, " ", b.anim.current_animation)
		await shot("warnt", b.global_position + Vector3.UP * 0.5, b.global_transform.basis.z * 3.5 + b.global_transform.basis.x * 2.5 + Vector3.UP * 1.0)
		await get_tree().create_timer(4.0).timeout
		print("TEST greift an ", h.mood, " hp ", m.player.hp)
		m.player.hp = 100.0
		b.set_physics_process(false)
		b.anim.play("attack")
		b.anim.seek(0.32, true)
		b.anim.pause()
		await shot("hieb", b.global_position + Vector3.UP * 0.3, b.global_transform.basis.z * 3.0 + b.global_transform.basis.x * 2.5 + Vector3.UP * 0.8)
		b.anim.play("sleep")
		await shot("schlaf", b.global_position, b.global_transform.basis.z * 2.0 + b.global_transform.basis.x * 2.8 + Vector3.UP * 1.2)
		print("TEST speichern ", w.save())
	print("TEST DONE")
	get_tree().quit()
