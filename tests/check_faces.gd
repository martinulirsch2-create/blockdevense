extends Node
## Sucht in der ganzen Welt und an allen Bauwerken Netze, deren Flächen nach innen zeigen (wirken wie hohle Schalen).
var seen := {}
var bad := []


func look(n: Node, where: String) -> void:
	for x in ([n] if n is GeometryInstance3D else []) + n.find_children("*", "GeometryInstance3D", true, false):
		var m: Mesh = x.mesh if x is MeshInstance3D else (x.multimesh.mesh if x is MultiMeshInstance3D and x.multimesh else null)
		if not m is ArrayMesh or seen.has(m):
			continue
		seen[m] = true
		for s in m.get_surface_count():
			if m.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var a := m.surface_get_arrays(s)
			if a.is_empty() or a[1] == null:
				continue
			var v: PackedVector3Array = a[0]
			var nn: PackedVector3Array = a[1]
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
			if ix.size() > 90000 or nn.size() != v.size():
				continue
			var good := 0.0
			var wrong := 0.0
			for t in range(0, ix.size() - 2, 3):
				var g := (v[ix[t + 2]] - v[ix[t]]).cross(v[ix[t + 1]] - v[ix[t]])
				if g.dot(nn[ix[t]] + nn[ix[t + 1]] + nn[ix[t + 2]]) >= 0.0:
					good += g.length()
				else:
					wrong += g.length()
			if wrong > (good + wrong) * 0.3 and good + wrong > 0.0001:
				var mat: Material = x.material_override if x.material_override else (x.get_active_material(s) if x is MeshInstance3D else m.surface_get_material(s))
				var cull := "zweiseitig" if mat is BaseMaterial3D and mat.cull_mode == BaseMaterial3D.CULL_DISABLED or mat is ShaderMaterial and "cull_disabled" in mat.shader.code else "EINSEITIG"
				bad.append("%s %d%% %s %s fläche %.2f %s" % [cull, roundi(100.0 * wrong / (good + wrong)), where, str(x.get_path()).right(70), (good + wrong) * 0.5, mat.shader.resource_path.get_file() if mat is ShaderMaterial and mat.shader else m.resource_path.get_file()])


func _ready() -> void:
	var m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(3.0).timeout
	m.autosave_t = -1e9
	look(m, "Welt")
	var W: Node3D = load("res://scripts/world.gd").new()
	for id in Game.BLUEPRINTS:
		if not Game.BLUEPRINTS[id].has("item"):
			var v: Node3D = W.make_visual(id)
			if v:
				m.add_child(v)
				look(v, "Bau:" + id)
				v.free()
	for k in load("res://scripts/enemy.gd").STATS:
		var e = m._spawn_enemy(k, m.player.global_position + Vector3(12, 1, 0))
		look(e, "Gegner:" + k)
		e.free()
	for i in 2:
		m.bigcave._settle()
		m.bigcave._build(i)
	await get_tree().create_timer(1.0).timeout
	look(m.bigcave, "Höhle")
	look(m, "Rest")
	bad.sort()
	print("TEST Netze ", seen.size(), " auffällig ", bad.size())
	for b in bad:
		print("TEST ", b)
	get_tree().quit()
