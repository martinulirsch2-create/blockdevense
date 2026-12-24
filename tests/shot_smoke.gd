extends Node
## Rauch: Kamin, Lagerfeuer, Meiler, beschädigtes Haus, Einschlagstaub, Kanone. s_sm_<n>.jpg
const Fx := preload("res://scripts/fx.gd")


func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	m.autosave_t = -1e9
	Game.give_axe()
	m.player.set_physics_process(false)
	m.player.visible = false
	m.player.hud.visible = false
	m.player.cam.visible = false
	var cam := Camera3D.new()
	cam.fov = 60
	m.add_child(cam)
	cam.current = true
	var at := {}
	for s in [["house", 14, 4], ["campfire", 9, 12], ["charcoal_kiln", 2, 17], ["hut", 22, 10]]:
		if not Game.BLUEPRINTS.has(s[0]):
			print("TEST fehlt ", s[0])
			continue
		m.place_structure(s[0], Vector3i(s[1], m.h_at(s[1], s[2]), s[2]), 0)
		at[s[0]] = Vector3(s[1], m.ground_y(s[1], s[2]), s[2])
	await get_tree().create_timer(1.0).timeout
	for s in get_tree().get_nodes_in_group("structures"):
		if s.has_node("Smoke"):
			s.get_node("Smoke").emitting = true
			s.get_node("Smoke").name = "Rauch"   # sonst schaltet das leere Haus ihn ab
		if s.id == "hut":
			s.hp = s.max_hp * 0.25
			Fx.damage_smoke(s, 0.75, 3.0, true)
		if s.has_node("KilnSmoke"):
			var k = s.get_node("KilnSmoke")
			k.set_meta("on", true)
			k.visible = true
			k.mesh.material.albedo_color.a = 1.0
			k.get_child(0).stop()
	for h in [11.0, 21.5]:
		m.hour = h
		await get_tree().create_timer(7.0).timeout
		var n := 0
		for id in at:
			var p: Vector3 = at[id]
			cam.global_position = p + Vector3(-7, 3.2, 9)
			cam.look_at(p + Vector3.UP * (4.5 if id == "house" else 2.0))
			if id == "campfire":
				Fx.puff(m, p + Vector3(2, 0.4, 2), Color(0.55, 0.45, 0.33), 14, 1.4, 0.3)
				Fx.muzzle_smoke(m, p + Vector3(-1, 1.2, 0), Vector3(-1, 0, 0))
			await get_tree().create_timer(0.7).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_sm_%d%d.jpg" % [int(h), n], 0.92)
			n += 1
	print("TEST OK licht ", Fx.smoke_light, " fps ", Engine.get_frames_per_second())
	get_tree().quit()
