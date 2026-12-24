extends Node
## Alter Spielstand ohne "river": bekommt keinen Fluss, Straßen enden trotzdem am Strand. Neuer Stand: gleicher Fluss, Wachen-Stand bleibt.
func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	m.tax.d.posts[1] = {"dead": [0, 3], "back": 9}
	var d: Dictionary = m.save_data()
	var z: PackedFloat32Array = m.river_z
	d.seed = m.world_seed
	for old in [false, true]:
		m.queue_free()
		await get_tree().create_timer(1.0).timeout
		var s := d.duplicate(true)
		if old:
			s.erase("river")
			s.tax.erase("posts")
			s.tax.erase("wrath")
		Game.load_data = s
		Game.load_pending = true
		m = load("res://main.tscn").instantiate()
		add_child(m)
		await get_tree().create_timer(3.0).timeout
		m.autosave_t = -1e9
		var sea := 0
		for pl in m.road_lines():
			for q in pl:
				sea += int(m.coast_d(q.x, q.y) > m.HALF - 19.0 and m.bridge_y(q.x, q.y) == -INF)
		print("TEST alt=%s fluss=%s wache=%s strasse_im_meer=%d gleicher_lauf=%s posten=%s zorn=%s %s" % [old, m.river, m.has_node("BridgeGuard"), sea, not old and m.river_z == z, m.tax.d.posts, m.tax.d.wrath, "OK" if m.river == not old and sea == 0 else "FEHLER"])
	print("TEST DONE")
	get_tree().quit()
