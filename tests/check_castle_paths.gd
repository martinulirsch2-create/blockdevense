extends Node
## Burgwege: von außen zum Wächter im Hof und zurück; der Weg wird wie im Spiel in Etappen verfolgt.
func _ready():
	seed(5)
	var main = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 90: await get_tree().physics_frame
	for pass_n in 2:
		for ci in main.caves.size():
			var cv: Dictionary = main.caves[ci]
			var R: float = main.castle_style(cv).r
			var boss = null
			for e in get_tree().get_nodes_in_group("enemies"):
				if e.get_meta("castle", -1) == ci: boss = e
				elif boss == null and Vector2(e.global_position.x - cv.center.x, e.global_position.z - cv.center.y).length() < R * 0.6 and e.global_position.y < cv.h + 7.0:
					boss = e   # Zitadelle: dort hat keiner das Zeichen, irgendein Wächter im Hof
			var ins: Vector3 = boss.global_position if boss else Vector3(cv.center.x, cv.h + 2, cv.center.y)
			for a in [0.3, 1.9, 3.4, 5.0]:
				var o := Vector3(cv.center.x + cos(a) * (R + 12), 0, cv.center.y + sin(a) * (R + 12))
				o.y = main.ground_y(o.x, o.z)
				for dir in [[o, ins, "rein"], [ins, o, "raus"]]:
					var p: Vector3 = dir[0]
					var r := {}
					var n := 0
					var mx := 0
					var tot := 0
					while n < 25:
						n += 1
						var t0 := Time.get_ticks_msec()
						r = main.enemy_path(p, dir[1], 1.6, 4.0)
						var ms := Time.get_ticks_msec() - t0
						mx = maxi(mx, ms); tot += ms
						if r.pts.size() > 0 and not r.partial and r.get("leg", false): p = r.pts[-1]
						elif r.pts.size() > 0 and not r.partial: p = r.pts[mini(r.pts.size() - 1, 12)]
						if p.distance_to(dir[1]) < 2.6 and r.found: break
					print("TEST castle ", pass_n, " ", ci, " ", cv.get("style", "stone"), " ", dir[2], " ok=", p.distance_to(dir[1]) < 2.6, " rest=", snappedf(p.distance_to(dir[1]), 0.1), " runden=", n, " max_ms=", mx, " sum=", tot, " ziel=", dir[1].round())
	print("TEST DONE")
	get_tree().quit()
