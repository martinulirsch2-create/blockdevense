extends RefCounted
## Ausbau der Dungeons (world._make_dungeons): gewölbte Wände und Decken vor den flachen Geländewänden, Säulen, Teppiche, Kerzen, Statuen
## im Tempel, Stollenholz, Gleise, Loren und Thronhalle in der Zwergenmine. Entsteht erst, wenn jemand in die Nähe kommt.
## Eigenes Achsenkreuz je Dungeon: z = Tiefe (u), x = Seite, y = Höhe über dem Boden.

const Deco := preload("res://scripts/cave_deco.gd")
const Small := preload("res://scripts/small_look.gd")
const AnimUtil := preload("res://scripts/anim_util.gd")
const PROP := 1 << 11     # stößt nur den Spieler an, Gegner laufen daran vorbei
const WARM := Color(1.0, 0.64, 0.3)
static var _mats := {}


static func dress(w: Node3D, d: Dictionary) -> void:
	d.dressed = true
	Deco._materials()
	var root := Node3D.new()
	root.name = "DungeonDeco%d" % d.idx
	var z := Vector3(d.fwd.x, 0, d.fwd.y)
	root.transform = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), w._dg_pos(d, 0, 0, w._dg_floor(d)))
	w.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31 + d.idx * 7
	var rl: int = w._dg_rl(d)
	for r in w.DG_ROOMS:
		if r > 0:
			await w.get_tree().process_frame   # ein Raum je Bild
			if not is_instance_valid(root):   # Spiel inzwischen verlassen
				return
		var room := Node3D.new()
		room.position.z = r * (rl + 1)
		root.add_child(room)
		var lots := {}
		if d.kind == "temple":
			_temple(w, room, r, rl, lots, rng)
		else:
			_mine(w, room, r, rl, lots, rng)
		Deco._emit(room, lots, Deco.rock(), 45.0)
		_jobs.append(WorkerThreadPool.add_task(_shell.bind(w, d, r, room)))


static var _jobs := []


## Beim Verlassen der Welt: die Rechnungen im Hintergrund lesen noch aus ihr.
static func finish() -> void:
	for id in _jobs:
		WorkerThreadPool.wait_for_task_completion(id)
	_jobs.clear()


# ---------------------------------------------------------------- Wände und Decke
## Höhe des Tempelgewölbes an der Seite x (Mitte 4 m, an den Wänden 3,1 m).
static func arch(x: float) -> float:
	return 4.0 - 0.9 * pow(minf(absf(x) / 4.5, 1.0), 3.0)


## Rechnet im Hintergrund: Wandflächen der Raumzellen als ein zusammenhängendes Netz, nach innen gebeult.
static func _shell(w: Node3D, d: Dictionary, r: int, room: Node3D) -> void:
	var temple: bool = d.kind == "temple"
	var rl: int = w._dg_rl(d)
	var hw: int = w._dg_hw(d)
	var u0: int = r * (rl + 1)
	var ch := float(w._dg_depth(d) - 2)
	var side := 1 if Vector2(d.side).dot(Vector2(d.fwd.y, -d.fwd.x)) > 0.0 else -1   # x-Achse = oben × Tiefe
	var noise := FastNoiseLite.new()
	noise.seed = d.idx * 5 + 3
	noise.frequency = 0.24
	noise.fractal_octaves = 3
	var torches := []
	for tu in ([1.0, (rl - 1) / 2, rl - 2.0] if not temple else [1.0, rl - 2.0]):
		for s in [-1.0, 1.0]:
			torches.append(Vector3(s * (hw + 0.5), 3.0 if not temple else 2.3, tu))
	var at := {}        # gerundeter Ort -> Nummer
	var pos := PackedVector3Array()
	var dir := PackedVector3Array()
	var idx := PackedInt32Array()
	var put := func(p: Vector3, n: Vector3) -> int:
		var k := Vector3i((p * 8.0).round())
		if not at.has(k):
			at[k] = pos.size()
			pos.append(p)
			dir.append(n)
		else:
			var o: Vector3 = dir[at[k]]
			if o.dot(n) < 0.6:   # Ecke: beide Richtungen
				dir[at[k]] = o + n
		return at[k]
	var face := func(o: Vector3, a: Vector3, b: Vector3, na: int, nb: int, n: Vector3) -> void:
		for i in na:
			for j in nb:
				var q := []
				for c in [[0, 0], [1, 0], [1, 1], [0, 1]]:
					q.append(put.call(o + a * (float(i + c[0]) / na) + b * (float(j + c[1]) / nb), n))
				var turn := a.cross(b).dot(n) > 0.0
				for t in ([0, 2, 1, 0, 3, 2] if turn else [0, 1, 2, 0, 2, 3]):
					idx.append(q[t])
	for u in range(-w.DG_RAMP if r == 0 else 0, rl + (1 if r < 3 else 0)):
		for v in range(-hw - 1, hw + 2):
			var own: String = w._dg_type(d, u0 + u, v)
			if own == "" or own == "ramp" and u >= 0:
				continue
			var x := float(v * side)
			var top := ch if own == "room" else (4.0 if own == "door" else float(w._dg_depth(d)) - 0.03)
			var base := 0.0
			if own == "ramp":   # Treppenschacht: oben offen
				base = float(w._dg_depth(d) - roundi((u + w.DG_RAMP + 1) * w._dg_depth(d) / float(w.DG_RAMP + 1))) - 1.0
				var next := float(w._dg_depth(d) - roundi((u + w.DG_RAMP + 2) * w._dg_depth(d) / float(w.DG_RAMP + 1)))
				if next < base + 1.0:   # Stirnseite der Stufe
					face.call(Vector3(x - 0.5, next, u + 0.5), Vector3.RIGHT, Vector3.UP * (base + 1.0 - next), 2, 2, Vector3.BACK)
			else:
				face.call(Vector3(x - 0.5, top, u - 0.5), Vector3.RIGHT, Vector3.BACK, 2, 2, Vector3.DOWN)
			for s: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var t: String = w._dg_type(d, u0 + u + s.x, v + s.y)
				var low := base
				if own == "ramp":
					if t == "room":
						low = ch   # Sturz über dem Eingang
					elif s.y == 0 or t == "ramp":
						continue
				elif own == "door":
					if t != "":
						continue
				elif t == "room" or t == "ramp":
					continue
				elif t == "door":
					low = 4.0
				if low >= top:
					continue
				var n := Vector3(-s.y * side, 0, -s.x)
				var a := Vector3(absf(n.z), 0, absf(n.x))
				face.call(Vector3(x, low, u) - n * 0.5 - a * 0.5, a, Vector3.UP * (top - low), 2, ceili(top - low) * 2, n)
	for i in pos.size():
		var p := pos[i]
		var g := p + Vector3(0, 0, u0)
		var k := clampf(noise.get_noise_3dv(g * (1.0 if not temple else 2.0)) * 0.9 + 0.5, 0.0, 1.0)
		var push := (0.06 + 0.42 * k) if not temple else (0.015 + 0.05 * k)
		if absf(p.x) < 2.7 and (p.z < 0.0 or p.z > rl - 1.0):   # Durchgänge bleiben frei
			push *= maxf(smoothstep(1.55, 2.7, absf(p.x)), smoothstep(4.0, 4.8, p.y))
		for t: Vector3 in torches:
			push *= smoothstep(0.2, 0.9, t.distance_to(p))
		if p.z < -0.4 or p.z > rl - 0.6 and absf(p.x) < 1.6:   # Treppe und Türen: nur ein Hauch
			push = 0.02 + 0.03 * k
		elif not temple and p.y < 0.6:   # Geröllfuß
			push += 0.14 * (0.6 - p.y) * smoothstep(1.55, 2.4, absf(p.x))
		if temple and p.z > -0.4:
			p.y *= arch(p.x) / ch
		pos[i] = p + dir[i] * push
	var nor := PackedVector3Array()
	nor.resize(pos.size())
	for i in range(0, idx.size(), 3):
		var c := (pos[idx[i + 2]] - pos[idx[i]]).cross(pos[idx[i + 1]] - pos[idx[i]])
		for j in 3:
			nor[idx[i + j]] += c
	var col := PackedColorArray()
	for i in pos.size():
		nor[i] = nor[i].normalized()
		var p := pos[i]
		var ao := 0.62 + 0.38 * smoothstep(0.0, 1.1, p.y) * smoothstep(0.0, 0.8, (9.0 if p.z < -0.4 else (arch(p.x) if temple else ch)) + 0.15 - p.y + (0.8 if dir[i].y < -0.9 else 0.0))
		var tone := Color(0.8, 0.74, 0.86) if temple else Color(0.78, 0.7, 0.62)
		col.append(Color(tone.r * ao, tone.g * ao, tone.b * ao))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nor
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	_hang.bind(arr, d.kind, r, room, rl).call_deferred()


static func _hang(arr: Array, kind: String, r: int, room, rl: int) -> void:
	if not is_instance_valid(room):
		return
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = "Shell"
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = stone(Color(0.62, 0.6, 0.64)) if kind == "temple" else Deco.rock()
	if kind == "dwarf" and r == 2:   # Lavagraben: glühende Risse im Fels
		mi.material_override = Deco.rock().duplicate()
		var c: Vector3 = room.to_global(Vector3(0, -0.5, (rl - 1) / 2))
		mi.material_override.set_shader_parameter("fire", Vector4(c.x, c.y, c.z, 9.0))
	room.add_child(mi)


## Mauerwerk des Tempels, dreiseitig in Weltmaß: Fugen laufen über alle Teile durch.
static func stone(c: Color, scale := 0.42) -> StandardMaterial3D:
	var k := [c, scale]
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_texture = preload("res://assets/textures/wall_stone.png")
		m.normal_enabled = true
		m.normal_texture = preload("res://assets/textures/wall_stone_n.png")
		m.normal_scale = 1.3
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * scale
		m.vertex_color_use_as_albedo = true
		m.albedo_color = c
		m.roughness = 0.72
		_mats[k] = m
	return _mats[k]


## Glatter behauener Stein (Säulen, Altar, Statuen).
static func smooth(c: Color) -> StandardMaterial3D:
	if not _mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_texture = preload("res://assets/textures/stone_grain.jpg")
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 1.4
		m.albedo_color = c * 1.3
		m.roughness = 0.6
		_mats[c] = m
	return _mats[c]


## Holz mit Maserung längs einer Achse (0 = x, 1 = y): das Bild wird quer dazu gestaucht.
static func timber(axis: int) -> StandardMaterial3D:
	var k := "timber%d" % axis
	if not _mats.has(k):
		var m: StandardMaterial3D = Deco._mat.frame.duplicate()
		var v := Vector3.ONE * 2.2
		v[axis] = 0.16
		m.uv1_scale = v
		_mats[k] = m
	return _mats[k]


static func _add(room: Node3D, mesh: Mesh, m: Material, at: Vector3, turn := Vector3.ZERO, size := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.transform = Transform3D(Basis.from_euler(turn).scaled_local(size), at)
	mi.visibility_range_end = 60.0
	room.add_child(mi)
	return mi


static func _block(room: Node3D, size: Vector3, m: Material, at: Vector3, turn := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(room, b, m, at, turn)


static func _solid(room: Node3D, size: Vector3, at: Vector3, turn := 0.0) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = PROP
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	b.add_child(cs)
	b.position = at
	b.rotation.y = turn
	room.add_child(b)


static func _lot(lots: Dictionary, room: String, kind: String, at: Vector3, k := 1.0, turn := 0.0, tilt := Vector3.ZERO) -> void:
	Deco._add(lots, room, kind, Transform3D(Basis.from_euler(tilt) * Basis(Vector3.UP, turn).scaled(Vector3.ONE * k), at))


static func _glow(w: Node3D, room: Node3D, at: Vector3, c: Color, r: float, e: float) -> void:
	Deco._light(w.bigcave, room, at, c, r, e)


## Versteinerte Figur: das Modell in Ruhe, ganz aus Stein.
static func _statue(room: Node3D, model: String, at: Vector3, turn: float, k: float, c: Color) -> void:
	var fig: Node3D = load("res://assets/models/%s.glb" % model).instantiate()
	room.add_child(fig)
	fig.position = at
	fig.rotation.y = turn
	fig.scale = Vector3.ONE * k
	var ap := AnimUtil.setup(fig, "melee")
	if ap:
		ap.seek(0.0, true)
		ap.pause()
	for mi: MeshInstance3D in fig.find_children("*", "MeshInstance3D", true, false):
		var m := StandardMaterial3D.new()   # Falten und Gesicht bleiben über das Relief des Modells erhalten
		m.albedo_texture = preload("res://assets/textures/stone_grain.jpg")
		m.uv1_scale = Vector3.ONE * 5.0
		m.albedo_color = c * 1.25
		m.roughness = 0.8
		var o := mi.get_active_material(0) as BaseMaterial3D
		if o and o.normal_texture:
			m.albedo_texture = null
			m.albedo_color = c * 0.95
			m.normal_enabled = true
			m.normal_texture = o.normal_texture
			m.normal_scale = 1.8
		elif o and o.albedo_texture:
			var p := ShaderMaterial.new()
			p.shader = preload("res://shaders/stone_figure.gdshader")
			p.set_shader_parameter("paint", o.albedo_texture)
			p.set_shader_parameter("grain", m.albedo_texture)
			p.set_shader_parameter("tint", c)
			mi.material_override = p
			mi.visibility_range_end = 60.0
			continue
		mi.material_override = m
		mi.visibility_range_end = 60.0


# ---------------------------------------------------------------- Tempel
static func _temple(w: Node3D, room: Node3D, r: int, rl: int, lots: Dictionary, rng: RandomNumberGenerator) -> void:
	var dark := Color(0.27, 0.24, 0.3)
	var mid := (rl - 1) / 2.0
	var h := arch(3.0)
	var col := _mesh("column", func():
		return Small.lathe([[0.42, 0.0], [0.42, 0.16], [0.36, 0.2], [0.39, 0.27], [0.36, 0.34], [0.27, 0.4], [0.265, 1.2], [0.25, 2.6], [0.24, 2.98], [0.29, 3.03], [0.25, 3.08], [0.3, 3.2], [0.42, 3.36], [0.43, 3.5]], 20))
	for pz in [1.5, 4.0, 6.5]:
		for s in [-3.0, 3.0]:
			_add(room, col, smooth(dark), Vector3(s, 0, pz))
			_block(room, Vector3(0.98, 0.14, 0.98), smooth(dark.darkened(0.2)), Vector3(s, 0.05, pz))
			_block(room, Vector3(0.92, 0.3, 0.92), smooth(dark.darkened(0.1)), Vector3(s, h - 0.12, pz))
			_solid(room, Vector3(0.62, 3.6, 0.62), Vector3(s, 1.8, pz))
			for k in 8:   # Riefen im Schaft
				var a := (k + 0.5) * TAU / 8.0
				_block(room, Vector3(0.045, 2.4, 0.03), smooth(dark.darkened(0.45)), Vector3(s + cos(a) * 0.254, 1.7, pz + sin(a) * 0.254), Vector3(0, PI / 2 - a, 0))
		_add(room, _mesh("rib", _rib), smooth(dark.lightened(0.05)), Vector3(0, 0, pz))
	for s in [-1.0, 1.0]:   # Tücher zwischen den Säulen
		for pz in [2.75, 5.25]:
			if r != 1:
				var cloth: MeshInstance3D = w._flag(Vector2(1.9, 0.8), Color(0.2, 0.05, 0.3), Vector3(s * 4.3, 2.95, pz))
				cloth.basis = Basis(Vector3.RIGHT, PI / 2)
				cloth.material_override.set_shader_parameter("sway", 0.05)
				cloth.visibility_range_end = 45.0
				room.add_child(cloth)
	_carpet(room, rl)
	for s in [-1.0, 1.0]:   # Türrahmen
		for z in ([-0.35, rl - 0.65] if r < 3 else [-0.35]):
			_block(room, Vector3(0.45, 3.5, 0.5), smooth(dark), Vector3(s * 1.72, 1.75, z))
			_block(room, Vector3(0.6, 0.3, 0.62), smooth(dark.darkened(0.2)), Vector3(s * 1.72, 0.15, z))
	for s in [-1.0, 1.0]:   # Spinnweben in den Ecken, Kerzen und Krüge an den Wänden
		_lot(lots, "crypt", "web", Vector3(s * 4.2, 2.8, -0.2), 0.8, 0.0, Vector3(PI / 2 - 0.5, 0, s * 0.7))
		for n in 3:
			var z := rng.randf_range(0.4, rl - 1.6)
			_lot(lots, "crypt", "candles", Vector3(s * rng.randf_range(3.65, 4.1), 0.02, z), rng.randf_range(0.9, 1.3), rng.randf() * TAU)
			if n == 0:
				_glow(w, room, Vector3(s * 3.6, 0.7, z), WARM, 4.5, 1.3)
			_lot(lots, "crypt", ["urn", "bones", "skull", "rock"][rng.randi() % 4], Vector3(s * rng.randf_range(3.7, 4.05), 0.01, rng.randf_range(0.0, rl - 1.0)), rng.randf_range(0.7, 1.05), rng.randf() * TAU)
	for n in 3:
		_lot(lots, "crypt", "chain", Vector3(rng.randf_range(-2.0, 2.0), 4.0, rng.randf_range(0.5, rl - 1.5)), rng.randf_range(0.8, 1.2), rng.randf() * TAU)
	Deco._motes(room, Vector3(0, 1.8, mid), Vector3(4, 1.6, 4), Color(0.6, 0.35, 0.95), 26, 0.035, Vector3(0, 0.12, 0))
	match r:
		0:
			for s in [-1.0, 1.0]:
				_statue(room, "cultist", Vector3(s * 2.05, 0.45, 0.35), -s * 0.35, 1.05, Color(0.36, 0.33, 0.38))
				_block(room, Vector3(0.9, 0.45, 0.9), smooth(dark), Vector3(s * 2.05, 0.225, 0.35))
				_solid(room, Vector3(0.9, 2.2, 0.9), Vector3(s * 2.05, 1.1, 0.35))
		1:
			for z in [2.75, 5.25]:
				for s in [-1.0, 1.0]:
					var g: Node3D = load("res://assets/models/sarcophagus.glb").instantiate()
					g.scale = Vector3.ONE * 0.76
					g.rotation.y = PI / 2
					g.position = Vector3(s * 3.75, -0.02, z)
					room.add_child(g)
					_solid(room, Vector3(1.0, 0.85, 1.75), Vector3(s * 3.75, 0.42, z))
					_lot(lots, "crypt", "candles", Vector3(s * 3.75, 0.8, z + 0.5), 0.6, rng.randf() * TAU)
		2:
			var disc := PlaneMesh.new()
			disc.size = Vector2(5.4, 5.4)
			var m := ShaderMaterial.new()
			m.shader = preload("res://shaders/rune_circle.gdshader")
			_add(room, disc, m, Vector3(0, 0.075, mid)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_glow(w, room, Vector3(0, 0.8, mid), Color(0.62, 0.25, 1.0), 6.0, 2.0)
			for k in 7:
				var a := k * TAU / 7.0
				_lot(lots, "crypt", "candles" if k % 2 == 0 else "skull", Vector3(cos(a) * 2.62, 0.03, mid + sin(a) * 2.62), 0.85, -a + PI / 2)
		3:
			_altar(w, room, rl - 2.2, dark, lots)


static func _altar(w: Node3D, room: Node3D, z: float, dark: Color, lots: Dictionary) -> void:
	_block(room, Vector3(4.2, 0.16, 2.6), smooth(dark.darkened(0.1)), Vector3(0, 0.08, z))
	_block(room, Vector3(3.0, 0.72, 1.1), stone(Color(0.5, 0.46, 0.54), 0.8), Vector3(0, 0.5, z))
	_block(room, Vector3(3.4, 0.17, 1.45), smooth(dark.lightened(0.08)), Vector3(0, 0.94, z))
	_solid(room, Vector3(3.2, 1.05, 1.3), Vector3(0, 0.52, z))
	var cloth := _carpet_mat()
	var run := PlaneMesh.new()   # Altartuch mit Überhang nach vorn
	run.size = Vector2(1.2, 1.5)
	_add(room, run, cloth, Vector3(0, 1.032, z))
	var fall := QuadMesh.new()
	fall.size = Vector2(1.2, 0.72)
	_add(room, fall, cloth, Vector3(0, 0.67, z - 0.745), Vector3(0, PI, 0))
	for a in [[-1.35, 1.0], [1.35, 1.1], [-0.95, 0.7], [1.0, 0.75]]:
		_lot(lots, "crypt", "candles", Vector3(a[0], 1.02, z + 0.2 * signf(a[1] - 0.9)), a[1], a[0] * 4.0)
	for x in [-0.72, 0.72]:
		_lot(lots, "crypt", "skull", Vector3(x, 1.02, z - 0.35), 0.9, PI + x * 0.5)
	var gem := _add(room, Deco.mesh("gem"), preload("res://scripts/big_cave.gd").crystal_material(Color(0.68, 0.3, 1.0)), Vector3(0, 1.5, z), Vector3.ZERO, Vector3.ONE * 0.55)
	var tw := gem.create_tween().set_loops()
	tw.tween_property(gem, "position:y", 1.68, 2.4).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(gem, "rotation:y", PI, 2.4).from(0.0)
	tw.tween_property(gem, "position:y", 1.5, 2.4).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(gem, "rotation:y", TAU, 2.4)
	_glow(w, room, Vector3(0, 2.1, z), Color(0.7, 0.3, 1.0), 7.5, 2.4)
	for s in [-1.0, 1.0]:   # Feuerschalen auf Ständern und Kapuzenstatuen hinter dem Altar
		var at := Vector3(s * 2.45, 0, 2.0)
		_add(room, _mesh("bowl", func(): return Small.lathe([[0.2, 0.0], [0.16, 0.05], [0.045, 0.12], [0.05, 0.75], [0.09, 0.82], [0.24, 0.92], [0.3, 1.06], [0.27, 1.06], [0.12, 0.96], [0.0, 0.94]], 16)), smooth(Color(0.12, 0.11, 0.13)), at)
		_solid(room, Vector3(0.45, 1.1, 0.45), at + Vector3.UP * 0.55)
		_statue(room, "cultist", Vector3(s * 1.75, 0.0, z + 1.35), PI - s * 0.1, 1.35, Color(0.3, 0.27, 0.33))


static func _mesh(k: String, make: Callable) -> Mesh:
	if not _mats.has(k):
		_mats[k] = make.call()
	return _mats[k]


## Gewölberippe: kantiger Bogen unter der Decke von Wand zu Wand.
static func _rib() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	const N := 20
	for i in N:
		var c := []
		for k in 2:
			var x := lerpf(-4.5, 4.5, float(i + k) / N)
			var y := arch(x) + 0.05
			c.append([Vector3(x, y, -0.2), Vector3(x, y - 0.2, -0.2), Vector3(x, y - 0.3, -0.1), Vector3(x, y - 0.3, 0.1), Vector3(x, y - 0.2, 0.2), Vector3(x, y, 0.2)])
		for j in 5:
			for v in [c[0][j], c[1][j + 1], c[1][j], c[0][j], c[0][j + 1], c[1][j + 1]]:
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()


static func _carpet(room: Node3D, rl: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var len := rl - 0.5
	var n := rl * 4
	for i in 6:
		for k in n:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var u: float = (i + q[0]) / 6.0
				var v := float(k + q[1]) / n
				st.set_smooth_group(0)
				st.set_uv(Vector2(u, v * len / 2.2))
				st.add_vertex(Vector3((u - 0.5) * 2.2, 0.045 + 0.012 * sin(v * 41.0 + u * 3.0) + 0.01 * sin(u * 9.0 + v * 17.0), v * len - 0.25))
	st.index()
	st.generate_normals()
	_add(room, st.commit(), _carpet_mat(), Vector3.ZERO)


## Gewebter Läufer: Goldborte, Rauten mit Auge, abgetretene Mitte.
static func _carpet_mat() -> StandardMaterial3D:
	if not _mats.has("carpet"):
		const N := 256
		var img := Image.create(N, N, false, Image.FORMAT_RGB8)
		var ns := FastNoiseLite.new()
		ns.frequency = 0.03
		ns.fractal_octaves = 4
		var base := Color(0.17, 0.05, 0.26)
		var gold := Color(0.5, 0.36, 0.13)
		for y in N:
			for x in N:
				var u := absf(x - 127.5) / 128.0
				var v := absf(y - 127.5) / 128.0
				var c := base
				if u > 0.78 and u < 0.82 or u > 0.93 and u < 0.97:
					c = gold
				elif u >= 0.82 and u <= 0.93:   # Zackenborte
					c = gold.darkened(0.25) if fposmod(y / 16.0, 1.0) < absf(u - 0.875) * 18.0 else Color(0.3, 0.04, 0.12)
				else:
					var g := u / 0.7 + v
					if absf(g - 0.92) < 0.035 or absf(g - 0.45) < 0.03:
						c = gold
					elif g < 0.42:
						var e := Vector2(u * 1.1, v * 2.0).length()
						c = Color(0.42, 0.05, 0.1) if e < 0.12 else (gold if e < 0.17 else Color(0.27, 0.09, 0.4))
				var worn := clampf(ns.get_noise_2d(x, y) * 0.8 + 0.25 * (1.0 - u), 0.0, 1.0)
				c = c.lerp(Color(0.2, 0.16, 0.18), worn * 0.55) * (0.88 + 0.12 * float((x + y) % 2)) * (0.9 + 0.1 * sin(y * 1.6))
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
		var m := StandardMaterial3D.new()
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m.roughness = 1.0
		m.metallic_specular = 0.1
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats.carpet = m
	return _mats.carpet


# ---------------------------------------------------------------- Zwergenmine
static func _mine(w: Node3D, room: Node3D, r: int, rl: int, lots: Dictionary, rng: RandomNumberGenerator) -> void:
	const HW := 7.0
	const CH := 6.0
	var mid := (rl - 1) / 2
	var frame := _mesh("frame", _timber.bind(false))
	var beam := _mesh("beam", _timber.bind(true))
	var n := 0
	for z in [0.6, float(mid), rl - 1.6]:   # Stollenholz mit Streben, daran hängen Laternen
		_add(room, frame, timber(1), Vector3(0, 0, z))
		_add(room, beam, timber(0), Vector3(0, 0, z))
		var s := -1.0 if n % 2 == 0 else 1.0
		var at := Vector3(s * 2.7, CH - 1.5, z)
		_lot(lots, "mine", "lantern", at, 1.5)
		_glow(w, room, at + Vector3.DOWN * 0.3, WARM, 9.0, 2.4)
		n += 1
	for z in rl:
		if r == 2 and absi(z - mid) <= 1:
			continue
		if r != 3 or z < rl - 4:
			_lot(lots, "mine", "rail", Vector3(0, -0.01, z))
	for k in 16:   # Decke
		var at := Vector3(rng.randf_range(-HW, HW), CH - 0.1, rng.randf_range(0.0, rl - 1.0))
		_lot(lots, "mine_c", ["drop0", "drop1", "drop0", "root"][k % 4], at, rng.randf_range(0.7, 1.7), rng.randf() * TAU)
	for k in 14:   # entlang der Wände
		var s := -1.0 if k % 2 == 0 else 1.0
		var at := Vector3(s * rng.randf_range(5.9, 7.0), -0.02, (k + rng.randf()) * (rl - 1) / 14.0)
		if r == 2 and absf(at.z - mid) < 2.4:
			continue
		_lot(lots, "mine", ["rock", "spike", "ore", "rock", "barrel", "crate", "bones"][rng.randi() % 7], at, rng.randf_range(0.85, 1.35), rng.randf() * TAU)
	for s in [-1.0, 1.0]:
		_lot(lots, "crys", "gem", Vector3(s * 7.0, 0.0, rng.randf_range(2.0, rl - 3.0)), rng.randf_range(0.5, 0.8), rng.randf() * TAU)
		_lot(lots, "mine", "web", Vector3(s * 7.0, 5.2, -0.1), 1.2, 0.0, Vector3(PI / 2 - 0.5, 0, s * 0.7))
		_lot(lots, "mine", "chain", Vector3(s * rng.randf_range(2.0, 5.0), CH, rng.randf_range(2.0, rl - 3.0)), 1.4)
		for z in ([-0.4, rl - 0.6] if r < 3 else [-0.4]):   # Türpfosten
			_add(room, _mesh("jamb", func(): return Small.lathe([[0.2, 0.0], [0.17, 0.3], [0.165, 2.4], [0.18, 4.15]], 9, 0.03, 0.07, 1.0)), timber(1), Vector3(s * 1.72, 0, z))
	Deco._motes(room, Vector3(0, 2.6, mid), Vector3(6, 2.4, 6), Color(0.9, 0.7, 0.45), 30, 0.022, Vector3(0, -0.05, 0))
	match r:
		0:
			_cart(room, Vector3(2.6, 0, 3.0), 0.5, lots)
			for a in [[-4.6, 2.2, "crate"], [-5.3, 2.7, "crate"], [-4.4, 3.2, "barrel"], [4.9, 9.4, "barrel"], [5.5, 9.0, "barrel"], [5.0, 8.4, "crate"]]:
				_lot(lots, "mine", a[2], Vector3(a[0], 0, a[1]), 1.15, a[1])
				_solid(room, Vector3(0.65, 0.8, 0.65), Vector3(a[0], 0.4, a[1]))
		1:
			_cart(room, Vector3(0, 0.06, mid + 2.0), 0.0, lots)
			_cart(room, Vector3(0, 0.06, mid + 3.7), 0.0, lots)
		2:
			for s in [-1.0, 1.0]:   # Geländer der Brücke, Geröll am Grabenrand
				for z in [-1.5, 0.0, 1.5]:
					_add(room, _mesh("post", func(): return Small.post(1.0, 0.06, 2.0)), timber(1), Vector3(s * 0.55, 0, mid + z))
				for z in [-1.5, 0.0]:
					_add(room, _mesh("rope", func(): return Small.arc(Vector3(0, 0.86, 0), Vector3(0, 0.86, 1.5), -0.14, 0.018)), Deco._mat.frame, Vector3(s * 0.55, 0, mid + z))
				for k in 9:
					for e in [-1.0, 1.0]:
						_lot(lots, "mine", "rock", Vector3(s * (1.1 + k * 0.72), -0.06, mid + e * rng.randf_range(1.62, 1.95)), rng.randf_range(0.5, 1.0), rng.randf() * TAU)
			for i in 7:
				_block(room, Vector3(1.24, 0.08, 0.4), timber(0), Vector3(rng.randf_range(-0.03, 0.03), 0.07, mid - 1.32 + i * 0.44), Vector3(0, rng.randf_range(-0.04, 0.04), 0))
			for a in [["forge", Vector3(-4.6, 0, rl - 3.2), PI / 2], ["anvil", Vector3(-3.0, 0, rl - 2.9), 0.6]]:
				var v: Node3D = w.make_visual(a[0])
				room.add_child(v)
				v.position = a[1]
				v.rotation.y = a[2]
				v.scale = Vector3.ONE * 1.2
				_solid(room, Vector3(1.1, 1.2, 1.1), a[1] + Vector3.UP * 0.6)
			_glow(w, room, Vector3(-4.0, 1.4, rl - 3.2), Color(1.0, 0.45, 0.15), 6.0, 2.0)
			Deco._motes(room, Vector3(0, 0.8, mid), Vector3(6, 0.5, 1.4), Color(1.0, 0.45, 0.12), 34, 0.05, Vector3(0, 0.9, 0))
		3:
			_throne(w, room, rl - 2.3, lots, rng)


static func _cart(room: Node3D, at: Vector3, turn: float, lots: Dictionary) -> void:
	var g: Node3D = load("res://assets/models/mine_cart.glb").instantiate()
	room.add_child(g)
	g.position = at
	g.rotation.y = turn
	_lot(lots, "mine", "ore", at + Vector3.UP * 0.78, 1.1, turn)
	_solid(room, Vector3(1.2, 1.1, 1.2), at + Vector3.UP * 0.55, turn)


## Stollenholz über die ganze Breite: Pfosten, Querbalken, Streben und zwei Stützen neben dem Gleis.
static func _timber(across: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var c := Color(0.62, 0.45, 0.3)
	if across:
		Deco._tube(st, [Vector3(-7.4, 5.62, 0), Vector3(-3.5, 5.56, 0.03), Vector3(0, 5.6, -0.02), Vector3(3.6, 5.55, 0.02), Vector3(7.4, 5.63, 0)], [0.2, 0.18, 0.19, 0.18, 0.2], 9, c, 0.05)
		return st.commit()
	for s in [-1.0, 1.0]:
		Deco._tube(st, [Vector3(s * 7.0, -0.1, 0), Vector3(s * 6.93, 2.5, 0.03), Vector3(s * 6.86, 5.6, 0)], [0.21, 0.19, 0.18], 9, c.lightened(0.05), 0.05)
		Deco._tube(st, [Vector3(s * 6.9, 3.7, 0), Vector3(s * 5.2, 5.55, 0)], [0.12, 0.11], 7, c.darkened(0.1), 0.05)
		for y in [0.5, 3.6, 5.2]:   # Eisenbänder
			Deco._tube(st, [Vector3(s * (7.0 - y * 0.025), y, 0.01), Vector3(s * (7.0 - y * 0.025), y + 0.14, 0.01)], [0.225, 0.225], 9, Color(0.16, 0.15, 0.15))
	return st.commit()


static func _velvet() -> StandardMaterial3D:
	if not _mats.has("velvet"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.3, 0.03, 0.03)
		m.roughness = 0.95
		m.rim_enabled = true
		m.rim = 0.4
		_mats.velvet = m
	return _mats.velvet


## Quader mit gerundeten Kanten (Radius c): glatte Kisten sahen nach Bauklötzen aus.
static func _slab(room: Node3D, size: Vector3, m: Material, at: Vector3, turn := Vector3.ZERO, c := 0.04) -> MeshInstance3D:
	return _add(room, _mesh("slab%s%s" % [size, c], func():
		var b := BoxMesh.new()
		b.size = Vector3.ONE
		b.subdivide_width = 5
		b.subdivide_height = 5
		b.subdivide_depth = 5
		var a := b.get_mesh_arrays()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var core := size / 2.0 - Vector3.ONE * c
		for i in v.size():
			var q := Vector3.ZERO
			for k in 3:   # sechs Abschnitte je Kante: außen je zwei für die Rundung, innen gerade
				q[k] = [-1.0, -0.45, 0.0, 0.0, 0.0, 0.45, 1.0][roundi((v[i][k] + 0.5) * 6.0)] * c
			var side := (v[i] * 6.0).round() / 3.0
			var at_core := Vector3(signf(side.x) * core.x * (1.0 if absf(side.x) > 0.5 else absf(side.x)), signf(side.y) * core.y * (1.0 if absf(side.y) > 0.5 else absf(side.y)), signf(side.z) * core.z * (1.0 if absf(side.z) > 0.5 else absf(side.z)))
			n[i] = q.normalized()
			v[i] = at_core + n[i] * c
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TANGENT] = null
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return out), m, at, turn)


static func _throne(w: Node3D, room: Node3D, z: float, lots: Dictionary, rng: RandomNumberGenerator) -> void:
	var rock := Color(0.36, 0.33, 0.3)
	var gold: StandardMaterial3D = smooth(Color(0.62, 0.42, 0.12)).duplicate()
	gold.metallic = 0.85
	gold.roughness = 0.35
	for k in 3:   # Stufen
		_block(room, Vector3(5.2 - k * 1.0, 0.2, 3.0 - k * 0.7), smooth(rock.darkened(0.08 * k)), Vector3(0, 0.1 + k * 0.2, z + 0.1 + k * 0.3))
	var black: StandardMaterial3D = smooth(Color(0.15, 0.135, 0.13)).duplicate()   # behauener Basalt
	black.normal_enabled = true
	black.normal_texture = preload("res://assets/ground/rock_n.webp")
	black.normal_scale = 0.55
	black.roughness = 0.5
	_slab(room, Vector3(1.7, 0.55, 1.0), black, Vector3(0, 0.87, z + 0.4))
	_slab(room, Vector3(1.24, 0.2, 0.86), _velvet(), Vector3(0, 1.19, z + 0.36), Vector3.ZERO, 0.09)
	_slab(room, Vector3(2.0, 2.9, 0.34), black, Vector3(0, 2.0, z + 0.95))
	_slab(room, Vector3(1.05, 1.5, 0.16), _velvet(), Vector3(0, 2.05, z + 0.77), Vector3.ZERO, 0.07)
	_slab(room, Vector3(1.42, 1.42, 0.3), black, Vector3(0, 3.45, z + 0.95), Vector3(0, 0, PI / 4))
	for y in 4:   # Knöpfe im Polster, versetzt
		for x in 3 - y % 2:
			_add(room, _mesh("rivet", _rivet), gold, Vector3((x - (2 - y % 2) / 2.0) * 0.34, 1.52 + y * 0.35, z + 0.69), Vector3.ZERO, Vector3(0.8, 0.8, 0.6))
	var ruby := SphereMesh.new()
	ruby.radius = 0.24
	ruby.height = 0.48
	ruby.radial_segments = 8
	ruby.rings = 3
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.7, 0.05, 0.03)
	glow.roughness = 0.1
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.12, 0.05)
	glow.emission_energy_multiplier = 1.6
	_add(room, ruby, glow, Vector3(0, 3.55, z + 0.78))
	_add(room, _mesh("crown", func(): return Small.ring(0.32, 0.07)), gold, Vector3(0, 3.55, z + 0.78), Vector3(PI / 2, 0, 0))
	for k in 3:
		_block(room, Vector3(5.24 - k * 1.0, 0.05, 0.06), gold, Vector3(0, 0.185 + k * 0.2, z + 0.1 + k * 0.3 - (3.0 - k * 0.7) * 0.5))
	for y in [1.28, 2.84]:
		_block(room, Vector3(1.25, 0.09, 0.14), gold, Vector3(0, y, z + 0.76))
	for s in [-1.0, 1.0]:
		_slab(room, Vector3(0.34, 0.5, 1.0), black, Vector3(s * 0.84, 1.35, z + 0.36))
		_slab(room, Vector3(0.4, 0.1, 1.08), gold, Vector3(s * 0.84, 1.64, z + 0.36), Vector3.ZERO, 0.03)
		_slab(room, Vector3(0.44, 0.3, 0.2), gold, Vector3(s * 0.84, 1.52, z - 0.2), Vector3.ZERO, 0.08)   # Knauf der Lehne
		for k in 3:   # Pfeiler daneben, nach oben schmaler, mit Goldbändern und Winkelmuster
			var wide := 0.62 - k * 0.12
			var y := 0.6 + k * 1.0
			_slab(room, Vector3(wide, 1.0, wide), black, Vector3(s * 1.42, y + 0.5, z + 0.95), Vector3.ZERO, 0.05)
			_slab(room, Vector3(wide + 0.05, 0.08, wide + 0.05), gold, Vector3(s * 1.42, y + 0.97, z + 0.95), Vector3.ZERO, 0.025)
			for e in 2:
				for t in [-1.0, 1.0]:
					_slab(room, Vector3(wide * 0.56, 0.045, 0.03), gold, Vector3(s * 1.42 + t * wide * 0.19, y + 0.36 + e * 0.2, z + 0.95 - wide * 0.5), Vector3(0, 0, -t * PI / 4), 0.012)
		_add(room, ruby, glow, Vector3(s * 1.42, 3.78, z + 0.95), Vector3.ZERO, Vector3(0.75, 1.1, 0.75))
		_block(room, Vector3(0.1, 1.64, 0.14), gold, Vector3(s * 0.6, 2.06, z + 0.76))
		_block(room, Vector3(0.12, 2.92, 0.4), gold, Vector3(s * 1.0, 2.0, z + 0.95))
		_block(room, Vector3(1.5, 0.12, 0.36), gold, Vector3(s * 0.5, 3.95, z + 0.95), Vector3(0, 0, -s * PI / 4))
		_statue(room, "dwarf", Vector3(s * 4.4, 0.5, z - 0.2), PI - s * 0.45, 1.75, Color(0.42, 0.37, 0.32))
		_block(room, Vector3(1.7, 0.5, 1.7), smooth(rock.darkened(0.15)), Vector3(s * 4.4, 0.25, z - 0.2))
		_solid(room, Vector3(1.7, 3.4, 1.7), Vector3(s * 4.4, 1.7, z - 0.2))
		for k in 5:   # Goldhaufen
			_lot(lots, "vault", "coins", Vector3(s * rng.randf_range(1.7, 3.1), 0.0 if k > 1 else 0.02, z - rng.randf_range(0.9, 2.6)), rng.randf_range(1.4, 2.6), rng.randf() * TAU)
		_lot(lots, "vault", "crate", Vector3(s * 3.3, 0, z + 0.7), 1.2, s)
	_solid(room, Vector3(1.7, 3.0, 1.2), Vector3(0, 1.5, z + 0.6))
	_glow(w, room, Vector3(0, 3.2, z - 1.2), Color(1.0, 0.75, 0.35), 9.0, 2.2)


# ---------------------------------------------------------------- Türen, Eingang, Fackeln
## Türblatt: im Tempel ein Fallgitter mit Schädel, in der Mine schwere Bohlen mit Eisenbändern. Das Schloss trägt die Farbe des Schlüssels.
static func gate(leaf: Node3D, kind: String, r: int) -> void:
	Deco._materials()
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.17, 0.16, 0.17)
	iron.metallic = 0.6
	iron.roughness = 0.5
	var lock: StandardMaterial3D = iron.duplicate()
	lock.albedo_color = [Color(0.6, 0.36, 0.16), Color(0.7, 0.72, 0.76), Color(0.85, 0.62, 0.18)][r]
	lock.metallic = 0.85
	lock.roughness = 0.35
	if kind == "temple":
		for k in 9:
			_add(leaf, _mesh("bar", func(): return Small.lathe([[0.004, 0.0], [0.07, 0.18], [0.045, 0.24], [0.045, 3.95]], 8)), iron, Vector3(-1.32 + k * 0.33, 0.02, 0))
		for y in [0.55, 1.5, 2.6, 3.6]:
			_block(leaf, Vector3(3.0, 0.11, 0.13), iron, Vector3(0, y, 0))
			for k in 9:
				_add(leaf, _mesh("rivet", _rivet), iron, Vector3(-1.32 + k * 0.33, y, 0), Vector3.ZERO, Vector3(1, 1, 1.7))
		for s in [-1.0, 1.0]:
			_add(leaf, Deco.mesh("skull"), Deco._mat.skull, Vector3(0, 2.62, s * 0.1), Vector3(0, PI if s < 0.0 else 0.0, 0), Vector3.ONE * 1.25)
	else:
		for k in 7:
			_block(leaf, Vector3(0.415, 3.96, 0.17), timber(1), Vector3(-1.29 + k * 0.43, 1.99, 0.008 * (k % 3)))
		for y in [0.5, 2.0, 3.5]:
			_block(leaf, Vector3(3.02, 0.2, 0.24), iron, Vector3(0, y, 0))
			for k in 7:
				_add(leaf, _mesh("rivet", _rivet), iron, Vector3(-1.29 + k * 0.43, y, 0), Vector3.ZERO, Vector3(1, 1, 2.9))
		_block(leaf, Vector3(3.25, 0.17, 0.21), iron, Vector3(0, 2.75, 0), Vector3(0, 0, 0.44))
	_block(leaf, Vector3(0.62, 0.72, 0.28), iron, Vector3(0, 1.45, 0))
	_add(leaf, _mesh("lock", func(): return Small.lathe([[0.0, -0.2], [0.17, -0.2], [0.24, -0.17], [0.24, 0.17], [0.17, 0.2], [0.0, 0.2]], 20)), lock, Vector3(0, 1.45, 0), Vector3(PI / 2, 0, 0))
	_block(leaf, Vector3(0.045, 0.16, 0.42), iron, Vector3(0, 1.41, 0))
	_add(leaf, _mesh("hole", func(): return Small.lathe([[0.0, -0.21], [0.05, -0.21], [0.05, 0.21], [0.0, 0.21]], 12)), iron, Vector3(0, 1.5, 0), Vector3(PI / 2, 0, 0))


static func _rivet() -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = 0.055
	s.height = 0.11
	s.radial_segments = 8
	s.rings = 4
	return s


static var _bowl: ArrayMesh
static var _bowl_mat: StandardMaterial3D


## Geschmiedete Fackelschale mit Stiel (world._torch_light), die Flamme sitzt darüber.
static func torch_bowl() -> MeshInstance3D:
	if _bowl == null:
		_bowl = Small.lathe([[0.004, -0.4], [0.035, -0.36], [0.028, -0.16], [0.06, -0.12], [0.13, -0.05], [0.155, 0.05], [0.135, 0.05], [0.1, 0.02], [0.05, 0.1], [0.0, 0.11]], 14)
		_bowl_mat = StandardMaterial3D.new()
		_bowl_mat.albedo_color = Color(0.13, 0.12, 0.115)
		_bowl_mat.metallic = 0.5
		_bowl_mat.roughness = 0.55
	var mi := MeshInstance3D.new()
	mi.mesh = _bowl
	mi.material_override = _bowl_mat
	mi.visibility_range_end = 90.0
	return mi


## Glimmendes Runenband (Vorderseite +Z des Knotens).
static func _runes(parent: Node3D, size: Vector2, count: float, t: Transform3D) -> void:
	var q := QuadMesh.new()
	q.size = size
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/rune_band.gdshader")
	m.set_shader_parameter("count", count)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 70.0
	mi.transform = t
	parent.add_child(mi)


## Einfassung des Treppenschachts: behauene Platten am Tempel, Balken auf kurzen Pfosten an der Mine.
static func kerb(w: Node3D, d: Dictionary) -> void:
	Deco._materials()
	var root := Node3D.new()
	root.name = "Kerb"
	var z := Vector3(d.fwd.x, 0, d.fwd.y)
	root.transform = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), w._dg_pos(d, 0, 0, d.h))
	w.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = d.origin.x * 31 + d.origin.y
	var mine: bool = d.kind != "temple"
	var stones := []
	for s in [-1.0, 1.0, 0.0]:   # links, rechts, hinten quer
		var long := 9.4 if s != 0.0 else 3.7
		var n := 2 if mine and s != 0.0 else (1 if mine else roundi(long / 0.95))
		for k in n:
			var part := long / n
			var along := (k + 0.5) * part
			var at := Vector3(s * 1.6, 0.03, -9.75 + along) if s != 0.0 else Vector3(-long * 0.5 + along, 0.035, -0.4)
			var turn := 0.0 if s != 0.0 else PI / 2
			if mine:
				_add(root, _mesh("kerb_beam", func():
					var st := SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
					Deco._tube(st, [Vector3(0, 0, -0.52), Vector3(0.01, 0.01, 0), Vector3(0, 0, 0.52)], [0.19, 0.2, 0.18], 9, Color(0.62, 0.47, 0.33), 0.03)
					for q in [-1.0, 1.0]:   # Schnittflächen
						for a in 9:
							var l := [Vector3.ZERO, Vector3(cos(TAU * a / 9.0), sin(TAU * a / 9.0), 0) * 0.17, Vector3(cos(TAU * (a + 1) / 9.0), sin(TAU * (a + 1) / 9.0), 0) * 0.17]
							if q > 0.0:
								l.reverse()
							for v: Vector3 in l:
								st.set_color(Color(0.78, 0.62, 0.44))
								st.set_normal(Vector3(0, 0, q))
								st.add_vertex(v + Vector3(0, 0, q * 0.518))
					return st.commit()), Deco._mat.frame, at, Vector3(0, turn, rng.randf() * TAU), Vector3(1, 1, part))
			else:
				stones.append([Vector3(0.5, 0.3, part - 0.03), Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.015, 0.015), turn + rng.randf_range(-0.03, 0.03), rng.randf_range(-0.03, 0.03))), at + Vector3(0, rng.randf_range(-0.03, 0.03), 0))])
	_stairs(w, d, root, mine, rng)
	if mine:
		for s in [-1.0, 1.0]:
			for q in [-9.8, -5.05, -0.4]:   # Pfosten mit Kappe halten die Balken
				_block(root, Vector3(0.3, 0.75, 0.3), timber(1), Vector3(s * 1.72, 0.12, q), Vector3(0, rng.randf_range(-0.1, 0.1), 0))
	else:
		_add(root, preload("res://scripts/cave_tomb.gd")._boxes(stones), smooth(Color(0.3, 0.27, 0.33)), Vector3.ZERO)


## Treppe hinab. Das Gelände fällt in Absätzen von einem Meter: darüber liegt eine begehbare Schräge, sichtbar sind Stufen.
static func _stairs(w: Node3D, d: Dictionary, root: Node3D, mine: bool, rng: RandomNumberGenerator) -> void:
	var deep: float = w._dg_depth(d)
	var line := [Vector2(-9.5, 0.0)]
	for k in range(1, 10):   # Vorderkanten der Absätze; nur wer aus der Linie ragt, zählt (obere Hülle)
		line.append(Vector2(k - 9.5, -roundf(k * deep / 10.0)))
	line.append(Vector2(0.75, -deep))
	var k := 1
	while k < line.size() - 1:
		var a: Vector2 = line[k - 1]
		var b: Vector2 = line[k + 1]
		if line[k].y <= lerpf(a.y, b.y, (line[k].x - a.x) / (b.x - a.x)) + 0.001:
			line.remove_at(k)
			k = maxi(1, k - 1)
		else:
			k += 1
	for n in line.size() - 1:
		var a: Vector2 = line[n]
		var b: Vector2 = line[n + 1]
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(3.0, 0.4, a.distance_to(b) + 0.02)
		cs.shape = bx
		body.add_child(cs)
		var t := Basis(Vector3.RIGHT, atan2(a.y - b.y, b.x - a.x))
		body.transform = Transform3D(t, Vector3(0, (a.y + b.y) * 0.5, (a.x + b.x) * 0.5) - t.y * 0.2)
		root.add_child(body)
	var at := func(u: float) -> float:
		for n in line.size() - 1:
			if u <= line[n + 1].x:
				return lerpf(line[n].y, line[n + 1].y, (u - line[n].x) / (line[n + 1].x - line[n].x))
		return -deep
	const GO := 0.341
	var treads := []
	var edges := []
	for n in 30:
		var u := -9.5 + (n + 0.5) * GO
		var y: float = at.call(u) + 0.03
		var cut := 0.4 if n % 2 == 0 else -0.35
		for h in ([[-1.47, 1.47]] if mine else [[-1.47, cut - 0.008], [cut + 0.008, 1.47]]):
			var lift := 0.0 if mine else rng.randf_range(-0.012, 0.012)
			treads.append([Vector3(h[1] - h[0], 1.5, GO + 0.01), Transform3D(Basis(Vector3.BACK, lift), Vector3((h[0] + h[1]) * 0.5, y - 0.75 + lift, u))])
		edges.append([Vector3(2.92, 0.24, 0.07), Transform3D(Basis.from_euler(Vector3(0, rng.randf_range(-0.012, 0.012), rng.randf_range(-0.008, 0.008))), Vector3(0, y - 0.105, u + GO * 0.5))])
	const Tomb := preload("res://scripts/cave_tomb.gd")
	_add(root, Tomb._boxes(treads), Tomb._hewn() if mine else smooth(Color(0.26, 0.23, 0.29)), Vector3.ZERO)
	_add(root, Tomb._boxes(edges), timber(0) if mine else smooth(Color(0.47, 0.43, 0.52)), Vector3.ZERO)   # Bohle oder helle Kante je Stufe


## Tempeleingang im Freien: Säulentor mit Giebel, Tücher, Feuerschalen und Obelisken an den Ecken.
static func portal(w: Node3D, d: Dictionary, u0: float) -> void:
	Deco._materials()
	var root := Node3D.new()
	root.name = "TemplePortal"
	var z := Vector3(d.fwd.x, 0, d.fwd.y)
	root.transform = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), w._dg_pos(d, 0, 0, d.h))
	w.add_child(root)
	var dark := Color(0.3, 0.27, 0.33)
	for s in [-1.0, 1.0]:
		_block(root, Vector3(1.25, 0.5, 1.25), smooth(dark.darkened(0.15)), Vector3(s * 2.1, 0.2, u0))
		_add(root, _mesh("gatepillar", func(): return Small.lathe([[0.5, 0.0], [0.5, 0.12], [0.43, 0.18], [0.46, 0.26], [0.4, 0.34], [0.38, 1.6], [0.33, 3.0], [0.4, 3.08], [0.35, 3.15], [0.44, 3.3], [0.55, 3.42], [0.55, 3.5]], 22)), smooth(dark), Vector3(s * 2.1, 0.42, u0))
		_solid(root, Vector3(0.9, 4.2, 0.9), Vector3(s * 2.1, 2.1, u0))
		var cloth: MeshInstance3D = w._flag(Vector2(2.3, 0.75), Color(0.24, 0.06, 0.34), Vector3(s * 2.1, 3.6, u0 - 0.7))
		cloth.basis = Basis(Vector3.UP, PI / 2) * Basis(Vector3.RIGHT, PI / 2)
		cloth.material_override.set_shader_parameter("sway", 0.12)
		root.add_child(cloth)
		_add(root, _mesh("bowl2", func(): return Small.lathe([[0.32, 0.0], [0.26, 0.08], [0.09, 0.18], [0.1, 0.7], [0.16, 0.78], [0.36, 0.92], [0.42, 1.08], [0.38, 1.08], [0.18, 0.98], [0.0, 0.96]], 18)), smooth(Color(0.14, 0.13, 0.15)), Vector3(s * 3.4, 0, u0 - 1.2))
		w._torch_light(root.to_global(Vector3(s * 3.4, 1.08, u0 - 1.2)), Color(0.7, 0.3, 1.0), 8.0)
		for oz in [2.0, w._dg_len(d) - 1.0]:
			var ob := CylinderMesh.new()
			ob.top_radius = 0.34
			ob.bottom_radius = 0.6
			ob.height = 3.6
			ob.radial_segments = 4
			ob.rings = 1
			_add(root, ob, smooth(Color(0.2, 0.18, 0.23)), Vector3(s * 5.5, 1.8, oz), Vector3(0, PI / 4, 0))
			_block(root, Vector3(1.2, 0.4, 1.2), smooth(Color(0.24, 0.22, 0.27)), Vector3(s * 5.5, 0.1, oz))
			for k in 4:   # auf jeder Seite Runen, die Fläche ist leicht nach innen geneigt
				var out := Basis(Vector3.UP, k * PI / 2)
				_runes(root, Vector2(0.34, 2.7), 7.0, Transform3D(out * Basis(Vector3.RIGHT, -0.051), Vector3(s * 5.5, 1.85, oz) + out.z * 0.336))
			_add(root, Deco.mesh("gem"), preload("res://scripts/big_cave.gd").crystal_material(Color(0.68, 0.3, 1.0)), Vector3(s * 5.5, 3.55, oz), Vector3.ZERO, Vector3.ONE * 0.4)
	_block(root, Vector3(5.6, 0.55, 1.15), smooth(dark.darkened(0.05)), Vector3(0, 4.18, u0))
	for k in 9:   # Schriftzug über dem Tor
		_runes(root, Vector2(0.3, 0.36), 1.0, Transform3D(Basis(Vector3.UP, PI), Vector3((k - 4) * 0.52, 4.18, u0 - 0.582)))
	_block(root, Vector3(6.0, 0.18, 1.4), smooth(dark.lightened(0.06)), Vector3(0, 4.54, u0))
	var tri := PrismMesh.new()
	tri.size = Vector3(5.7, 1.2, 0.95)
	_add(root, tri, smooth(dark), Vector3(0, 5.22, u0))
	_add(root, Deco.mesh("skull"), Deco._mat.skull, Vector3(0, 4.85, u0 - 0.5), Vector3(0, PI, 0), Vector3.ONE * 2.2)
