extends Node
## Listet alle sichtbaren nackten Grundformen (BoxMesh/CylinderMesh/SphereMesh ohne Textur) nach Besitzer, größte zuerst.
func _dorf(m: Node3D) -> void:
	Game.give_axe()
	m.player.hp = 1.0e6
	var r := 7.0
	var a := 0.0
	var n := 0
	for id in Game.BLUEPRINTS:
		if Game.BLUEPRINTS[id].has("item") or id == "rope_bridge":
			continue
		for tries in 90:
			a += 0.37
			r = 7.0 + fmod(r - 7.0 + 0.11, 34.0)
			var c := Vector3i(roundi(cos(a) * r), 0, roundi(sin(a) * r))
			c.y = m.h_at(c.x, c.z)
			if m.can_place(id, c, Vector3(999, 0, 999)):
				m.place_structure(id, c, 0)
				n += 1
				break
	print("TEST gebaut ", n, " von ", Game.BLUEPRINTS.size())
	for j in load("res://scripts/worker.gd").JOBS:
		var w = m.spawn_worker("W" + j, {}, true)
		w.global_position = Vector3(randf_range(-4, 4), m.CAMP_H + 1.0, randf_range(-4, 4))
		w.set_job(j, true)
	await get_tree().create_timer(12.0).timeout


func _ready() -> void:
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(4.0).timeout
	m.hour = 11.0
	if m.has_method("_spawn_caravan"):
		m._spawn_caravan()
	await get_tree().create_timer(3.0).timeout
	if OS.get_environment("BD_PART") == "dorf":
		await _dorf(m)
	var seen := {}
	for n in m.find_children("*", "MeshInstance3D", true, false):
		if n.mesh == null or not n.is_visible_in_tree() or not (n.mesh is PrimitiveMesh):
			continue
		if n.mesh is QuadMesh or n.mesh is PlaneMesh:
			continue
		var mat = n.get_active_material(0)
		if mat is ShaderMaterial or (mat is BaseMaterial3D and mat.albedo_texture != null):
			continue
		var o: Node = n
		while o and o.get_script() == null and o != m:
			o = o.get_parent()
		var s: Vector3 = n.mesh.get_aabb().size * n.global_transform.basis.get_scale()
		var key: String = (o.get_script().resource_path.get_file() if o and o.get_script() else "?") + " " + str(o.name).rstrip("0123456789") + " / " + str(n.get_parent().name).rstrip("0123456789@") + " " + n.mesh.get_class()
		if not seen.has(key):
			seen[key] = [0, s, mat.albedo_color if mat is BaseMaterial3D else Color.WHITE, n.global_position]
		seen[key][0] += 1
	var keys := seen.keys()
	keys.sort_custom(func(a, b): return seen[a][1].length() > seen[b][1].length())
	for k in keys.slice(0, 60):
		print("TEST ", k, " x", seen[k][0], " ", seen[k][1].snapped(Vector3.ONE * .01), " ", seen[k][2].to_html(), " ", seen[k][3].snapped(Vector3.ONE))
	print("TEST DONE ", keys.size())
	get_tree().quit()
