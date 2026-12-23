extends Node
## Große Höhle: Eingang, Räume, See, Kristall, Leuchte, Wegfindung (PART=a) und Boss (PART=b). Bilder s_bc_*.jpg
var m
var cam: Camera3D


func shot(n: String, at: Vector3, from: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at)
	cam.current = true
	await get_tree().create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_bc_%s.jpg" % n)


func secs(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	cam = Camera3D.new()
	add_child(cam)
	await secs(2.0)
	m.hour = 11.0
	var bc = m.bigcave
	bc._settle()
	print("TEST Orte ", bc.sites.size(), " ", bc.sites.map(func(s): return s.at.round()))
	var i := 0 if OS.get_environment("BD_PART") != "b" else 1
	var s: Dictionary = bc.sites[i]
	var out := Basis(Vector3.UP, s.rot) * Vector3(0, 0, 1)
	m.player.global_position = bc.mouth(i)
	await secs(0.6)
	if i == 0:
		await shot("eingang", s.at + Vector3.UP * 1.6, s.at + out * 13.0 + Vector3.UP * 2.6 + out.cross(Vector3.UP) * 3.0)
	var t0 := Time.get_ticks_msec()
	bc.enter(i)
	await secs(1.2)
	print("TEST drin ", bc.site_at(m.player.global_position), " steht ", m.player.is_on_floor(), " ms ", Time.get_ticks_msec() - t0, " y ", snappedf(m.player.global_position.y, 0.1))
	m.player.hp = 100000.0
	var P: Dictionary = s.pts
	await secs(0.8)
	print("TEST Gegner ", s.live.size(), " Boss ", s.boss != null, " Boden ", s.live.map(func(e): return snappedf(e.global_position.y - bc.Y, 0.1)))
	var up := Vector3.UP
	if i == 0:
		await shot("halle", P.P_hall + up * 1.5, P.P_start + up * 1.7)
		await shot("rampe", P.P_mid + up * 2.0, P.P_r1 + up * 2.2)
		await shot("kristall", P.P_r2 + up * 1.0, P.P_mid + up * 1.7)
		await shot("grotte", P.X_chest + up * 0.8, P.P_grot0 + up * 1.8)
		await shot("see", P.X_water + up * 0.5, P.P_lake + up * 2.0)
		await shot("see2", P.P_lake + up * 0.5, P.P_shore + up * 2.0)
		# Weg von der Bosshalle zum Eingang
		var p: Vector3 = P.P_boss
		var hops := []
		for k in 40:
			var q: Vector3 = bc.step(p, P.P_start, false)
			hops.append(q)
			p = q
			if q.distance_to(P.P_start) < 0.5:
				break
		print("TEST Weg Boss->Eingang ", hops.size(), " Schritte, angekommen ", p.distance_to(P.P_start) < 0.5)
		# ein Gegner läuft wirklich
		for e in s.live:
			if e != s.boss:
				e.global_position = P.P_grot + up
				e.alerted = true
				e.provoked = 60.0
				break
		m.player.global_position = P.P_r3 + up * 0.3
		var foe = s.live[0]
		var way := []
		for k in 9:
			await secs(1.5)
			way.append(roundi(foe.global_position.distance_to(m.player.global_position)))
		print("TEST Gegner kommt näher ", way, " ", foe.kind)
		m.player.global_position = P.X_water + up * 0.3
		await secs(2.0)
		print("TEST schwimmt ", snappedf(P.X_water.y - m.player.global_position.y, 0.1), " Grund ", snappedf(P.X_water.y - bc.bed(m.player.global_position), 0.1))
		var c0 = get_tree().get_nodes_in_group("harvest_crystal")[0]
		var n0: int = get_tree().get_nodes_in_group("harvest_crystal").size()
		for k in 20:
			if is_instance_valid(c0) and c0.hp > 0:
				c0.chop("iron_pickaxe")
		await secs(0.8)
		print("TEST Kristalle ", n0, " -> ", get_tree().get_nodes_in_group("harvest_crystal").size(), " weg ", s.cut)
	else:
		for e in s.live:
			if e != s.boss:
				e.queue_free()
		m.player.global_position = P.P_b1 + up * 0.3
		m.player.rotation.y = PI
		await secs(1.0)
		var b = s.boss
		await shot("bosshalle", P.X_boss + up * 1.5, P.P_b1 + up * 2.4)
		await shot("golem", b.global_position + up * 1.7, b.global_position + b.global_basis.z * 5.5 + b.global_basis.x * 2.5 + up * 1.9)
		m.player.global_position = P.X_boss + b.global_basis.z * 8.0 + up * 0.5
		var seen := {}
		var h0: float = m.player.hp
		for k in 34:
			await secs(0.3)
			if not is_instance_valid(b) or b.anim == null:
				break
			var a: String = b.anim.current_animation
			if a in ["attack", "attack2", "sp_quake", "sp_boulder", "walk", "run"] and not seen.has(a):
				await secs(0.35)
				var f: Vector3 = b.global_basis.z
				await shot("boss_" + a, b.global_position + up * 1.7, b.global_position + f * 4.0 + b.global_basis.x * 4.5 + up * 2.2)
			seen[a] = true
			m.player.hp = maxf(m.player.hp, 5000.0)
		print("TEST Boss Clips ", b.anim.get_animation_list())
		print("TEST Boss Bewegungen ", seen.keys(), " Treffer ", h0 != m.player.hp)
		b.take_damage(b.hp * 0.7)
		await secs(1.0)
		print("TEST Boss Stufe ", b.boss_phase)
		b.take_damage(999999.0)
		await secs(1.4)
		if is_instance_valid(b):
			await shot("boss_tot", b.global_position + up * 0.5, b.global_position + Vector3(5, 3.5, 5))
		print("TEST Boss tot ", s.dead)
		await shot("hort", P.X_hoard + up * 0.5, P.X_hoard + Vector3(3, 2, 3))
		bc.leave(i)
		await secs(1.0)
		print("TEST draußen ", bc.site_at(m.player.global_position), " Abstand Eingang ", roundi(m.player.global_position.distance_to(s.at)), " Gegner weg ", s.live.size())
		var d = bc.save()
		print("TEST Spielstand ", d)
		m.place_structure("crystal_lamp", Vector3i(6, m.h_at(6, 8), 8), 0)
		m.hour = 23.0
		await secs(1.0)
		await shot("lampe", Vector3(6.5, m.h_at(6, 8) + 0.7, 8.5), Vector3(8.6, m.h_at(6, 8) + 2.0, 11))
	get_tree().quit()
