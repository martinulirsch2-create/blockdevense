extends Node
## Wer steht wo: Gegnerarten je Burg, Lager, Ruine, Mine und Wüstenort; dazu Trupps mit Rammbock/Leitern über 40 Nächte.
func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	var at := {}
	for q in [["Burg", m.caves], ["Lager", m.camps], ["Ruine", m.ruins], ["Wüste", m.landmarks.filter(func(l): return l.kind in ["pyramid", "tomb"])]]:
		for i in q[1].size():
			at["%s %d %s" % [q[0], i, q[1][i].get("kind", q[1][i].get("style", ""))]] = Vector2(q[1][i].center)
	var got := {}
	for e in get_tree().get_nodes_in_group("enemies"):
		if not e.guard:
			continue
		var p := Vector2(e.global_position.x, e.global_position.z)
		var who := "Mine %d" % e.get_meta("mine") if e.has_meta("mine") else "Verlies %d" % e.get_meta("dungeon") if e.has_meta("dungeon") else ""
		if who == "":
			for k in at:
				if p.distance_to(at[k]) < 32.0 and (who == "" or p.distance_to(at[k]) < p.distance_to(at[who])):
					who = k
		if who == "":
			who = "frei"
		if not got.has(who):
			got[who] = {}
		got[who][e.kind] = got[who].get(e.kind, 0) + 1
	var keys := got.keys()
	keys.sort()
	for k in keys:
		print("TEST ", k, ": ", got[k])
	var bad := []
	for n in range(1, 41):
		var ids: Array = m.wave_themes(n)
		var troops: Array = m._wave_troops(n)
		for i in troops.size():
			if troops[i][1].any(func(k): return k in m.LEADERS):
				if ids[i] in ["rats", "wolves", "spiders", "frost", "desert"]:
					bad.append([n, ids])
	print("TEST Belagerungsgerät bei Tieren: ", bad)
	print("TEST DONE")
	get_tree().quit()
