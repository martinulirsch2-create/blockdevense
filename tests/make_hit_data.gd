extends Node
## Misst an jedem Gegner und Tier, welche Punkte an welchem Knochen hängen, und schreibt scripts/hit_data.gd (höchstens MAX Kästen je Modell).
const MAX := 14


func _ready() -> void:
	var scenes := {}
	var E = load("res://scripts/enemy.gd")
	for k in E.STATS:
		if E.STATS[k].has("scene") and not E.STATS[k].get("ram", false) and not E.STATS[k].get("engine", false):
			scenes[E.STATS[k].scene] = 1
	for v in load("res://scripts/animal.gd").MODELS.values():
		scenes[v] = 1
	var out := "extends RefCounted\n## Erzeugt von tests/make_hit_data.gd: Modell -> [[Knochen, Mitte, Größe], ...] im Raum des Knochens. Nicht von Hand ändern.\nconst D := {\n"
	for path in scenes:
		if not ResourceLoader.exists(path):
			continue
		var m: Node = load(path).instantiate()
		add_child(m)
		var list := _measure(m)
		if path.ends_with("orc_rage.glb"):
			var sk0: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
			for b in sk0.get_bone_count():
				print("TEST knochen ", sk0.get_bone_name(b), " < ", sk0.get_bone_name(sk0.get_bone_parent(b)) if sk0.get_bone_parent(b) >= 0 else "-", " ", sk0.get_bone_global_rest(b).origin.snappedf(0.01))
		print("TEST ", path.get_file(), " ", list.size(), " ", list.map(func(e): return e[0]))
		if not list.is_empty():
			out += "\t\"%s\": [\n" % path.get_file().get_basename()
			for e in list:
				out += "\t\t[\"%s\", %s, %s],\n" % [e[0], _v(e[1]), _v(e[2])]
			out += "\t],\n"
		m.free()
	var f := FileAccess.open("res://scripts/hit_data.gd", FileAccess.WRITE)
	f.store_string(out + "}\n")
	f.close()
	print("TEST DONE")
	get_tree().quit()


func _v(v: Vector3) -> String:
	return "Vector3(%s, %s, %s)" % [String.num(v.x, 5), String.num(v.y, 5), String.num(v.z, 5)]


func _measure(m: Node) -> Array:
	var sks := m.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return []
	var sk: Skeleton3D = sks[0]
	var pts := {}   # Knochen -> Punkte im Knochenraum
	var total := 0
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or mi.get_node_or_null(mi.skeleton) != sk:
			continue
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bs = a[Mesh.ARRAY_BONES]
			var ws = a[Mesh.ARRAY_WEIGHTS]
			if bs == null or vs.is_empty():
				continue
			var per: int = bs.size() / vs.size()
			for i in range(0, vs.size(), maxi(1, vs.size() / 6000)):
				var bi := 0
				for j in per:
					if ws[i * per + j] > ws[i * per + bi]:
						bi = j
				var bind: int = bs[i * per + bi]
				var bone := mi.skin.get_bind_bone(bind)
				if bone < 0 or mi.skin.get_bind_name(bind) != &"":
					bone = sk.find_bone(mi.skin.get_bind_name(bind))
				if bone < 0:
					continue
				if not pts.has(bone):
					pts[bone] = PackedVector3Array()
				pts[bone].append(mi.skin.get_bind_pose(bind) * vs[i])
				total += 1
	# kleine Teile (Finger, Zehen, Ohren) zum nächsten Elternknochen schlagen
	while pts.size() > 1:
		var least := -1
		var few := INF
		for b in pts:   # links und rechts gleich behandeln
			var nm := sk.get_bone_name(b)
			var tw := nm.replace(".L", ".#").replace(".R", ".L").replace(".#", ".R") if "." in nm else nm.replace("Left", "#").replace("Right", "Left").replace("#", "Right")
			var other := sk.find_bone(tw)
			var n: float = (pts[b].size() + pts[other].size()) / 2.0 if pts.has(other) else float(pts[b].size())
			if sk.get_bone_parent(b) >= 0 and n < few:
				few = n
				least = b
		if least < 0 or (pts.size() <= MAX and pts[least].size() > total * 0.02):
			break
		var up := sk.get_bone_parent(least)
		var xf := sk.get_bone_global_rest(up).affine_inverse() * sk.get_bone_global_rest(least)
		var moved: PackedVector3Array = pts[up] if pts.has(up) else PackedVector3Array()
		for v in pts[least]:
			moved.append(xf * v)
		pts.erase(least)
		pts[up] = moved
	var out := []
	for b in pts:
		var lo := Vector3.ZERO
		var hi := Vector3.ZERO
		for ax in 3:
			var l := []
			for v in pts[b]:
				l.append(v[ax])
			l.sort()
			var cut := 0.1 if sk.get_bone_name(b) == "head" and m.scene_file_path.ends_with("deer.glb") else 0.02   # Geweih zählt nur knapp
			lo[ax] = l[int(l.size() * cut)]
			hi[ax] = l[mini(l.size() - 1, int(l.size() * (1.0 - cut)))]
		out.append([sk.get_bone_name(b), (lo + hi) / 2.0, hi - lo])
	return out
