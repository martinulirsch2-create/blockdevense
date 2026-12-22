extends Node
## Talentbaum: kein Knoten liegt auf einem anderen, keine Äste kreuzen sich. Mit SHOT_DIR auch ein Bild des ganzen Baums.
func _ready() -> void:
	var nd := Game.tree_data()
	var t: Control = load("res://scripts/skill_tree.gd").new()
	t.zoom = 1.0
	var paths := []   # [a, b, Punkte]
	for a in nd:
		for b in nd[a].links:
			if String(a) < String(b):
				paths.append([a, b, t._path(a, b)])
	var bad := []
	var ids := nd.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var need: float = t._radius(nd[ids[i]]) + t._radius(nd[ids[j]]) + 6.0
			if nd[ids[i]].pos.distance_to(nd[ids[j]].pos) < need:
				bad.append("knoten %s / %s" % [ids[i], ids[j]])
	for p in paths:
		for id in nd:
			if id == p[0] or id == p[1]:
				continue
			for k in p[2].size() - 1:
				if Geometry2D.get_closest_point_to_segment(nd[id].pos, p[2][k], p[2][k + 1]).distance_to(nd[id].pos) < t._radius(nd[id]) + 6.0:
					bad.append("weg %s-%s ueber %s" % [p[0], p[1], id])
					break
	for i in paths.size():
		for j in range(i + 1, paths.size()):
			var p: Array = paths[i]
			var q: Array = paths[j]
			if p[0] in q or p[1] in q:
				continue
			var hit := false
			for k in p[2].size() - 1:
				for m in q[2].size() - 1:
					if Geometry2D.segment_intersects_segment(p[2][k], p[2][k + 1], q[2][m], q[2][m + 1]) != null:
						hit = true
			if hit:
				bad.append("kreuzung %s-%s x %s-%s" % [p[0], p[1], q[0], q[1]])
	print("TEST knoten=", nd.size(), " fehler=", bad.size())
	for b in bad:
		print("TEST ", b)
	t.free()
	Game.level = 30
	Game.talent_points = 5
	Game.money = 1000
	for e in Game.elements:
		Game.elements[e] = 500
	Game.tree = {"magic_t": true, "magic_hub": true}
	for i in 3:
		var id := "magic_11_%d" % i
		var bp: String = Game.TreeData.STAFFS[nd[id].stat][0]
		var cost := Game.tree_cost_text(id)
		var before := bp in Game.blueprints
		print("TEST stab ", nd[id].name, ": ", cost, " | vorher=", before, " gelernt=", Game.learn_node(id), " bauplan=", bp in Game.blueprints, " punkte=", Game.talent_points, " gold=", Game.money)
	Game.tree.erase("magic_11_2")
	print("TEST schon bekannt: ", Game.tree_cost_text("magic_11_2"), " gelernt=", Game.learn_node("magic_11_2"), " gold=", Game.money)
	if OS.get_environment("SHOT_DIR") != "":
		for id in nd:
			Game.tree[id] = true
		var layer := CanvasLayer.new()
		add_child(layer)
		var v: Control = load("res://scripts/skill_tree.gd").new()
		layer.add_child(v)
		v.show()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.zoom = 0.75
		for h in ["magic", "bow", "xp"]:
			v.offset = -nd[h + "_hub"].pos * v.zoom * (1.45 if h != "xp" else 1.2)
			v.queue_redraw()
			for i in 20:
				await get_tree().process_frame
			var img := get_viewport().get_texture().get_image()
			img.resize(img.get_width() / 2, img.get_height() / 2)
			img.save_png(OS.get_environment("SHOT_DIR") + "/treelay_%s.png" % h)
	print("TEST DONE")
	get_tree().quit()
