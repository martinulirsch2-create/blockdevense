extends Node3D
## Wohnstube eines Hauses: ein eigener Raum tief unter dem Haus (y = DEEP), den man durch die Haustür betritt.
## Zeigt die aufgestellten Möbel (structure.gd furn) und den Kamin. Es gibt immer nur die Stube, in der der Spieler gerade ist;
## jeder Mitspieler baut sich seine selbst.

const DEEP := -52.0
const Pieces := "res://assets/models/furniture.glb"   # tools/make_rooms.py
const Rooms := "res://assets/models/rooms.glb"
const AnimUtil := preload("res://scripts/anim_util.gd")
const FB := preload("res://scripts/fireball.gd")
## Breite, Tiefe, Höhe; Kamin [Ort, Drehung]; Türmitte x (vorn = +z); Fenster [Ort, Drehung]; Plätze der Möbel
const PLAN := {
	"hut": {"size": Vector3(5.0, 2.5, 4.4), "hearth": [Vector3(1.4, 0, -2.2), 0.0], "door": -0.6,
		"windows": [[Vector3(-2.5, 1.45, 0.7), PI / 2], [Vector3(2.5, 1.45, 0.3), -PI / 2]],
		"Bed": Vector3(-1.75, 0, -1.05), "Cupboard": Vector3(-0.35, 0, -1.9), "Table": Vector3(1.25, 0, 0.75), "Comfort": Vector3(-0.35, 0, 0.35)},
	"house": {"size": Vector3(6.4, 2.8, 5.4), "hearth": [Vector3(3.2, 0, -0.9), -PI / 2], "door": -1.2,
		"windows": [[Vector3(-3.2, 1.55, 0.8), PI / 2], [Vector3(1.0, 1.55, -2.7), 0.0], [Vector3(1.4, 1.55, 2.7), PI]],
		"Bed": Vector3(-2.35, 0, -1.55), "Cupboard": Vector3(-0.75, 0, -2.2), "Table": Vector3(1.0, 0, 1.0), "Comfort": Vector3(-0.9, 0, 0.35)},
	"big_house": {"size": Vector3(8.2, 3.3, 6.6), "hearth": [Vector3(1.4, 0, -3.3), 0.0], "door": -1.2,
		"windows": [[Vector3(-4.1, 1.75, 0.9), PI / 2], [Vector3(4.1, 1.75, -1.2), -PI / 2], [Vector3(4.1, 1.75, 1.3), -PI / 2], [Vector3(1.6, 1.75, 3.3), PI]],
		"Bed": Vector3(-3.1, 0, -2.0), "Cupboard": Vector3(-1.1, 0, -2.9), "Table": Vector3(1.5, 0, 0.4), "Comfort": Vector3(-1.0, 0, 0.4)}}
## Kästen der Möbel, gegen die man läuft (Breite, Höhe, Tiefe); Teppiche und Leuchter halten niemanden auf.
const SOLID := {"straw_bed": Vector3(1.2, 0.6, 2.0), "wood_bed": Vector3(1.35, 0.8, 2.2), "canopy_bed": Vector3(1.55, 2.2, 2.2),
	"stump_table": Vector3(1.3, 0.8, 1.3), "dining_table": Vector3(1.75, 0.9, 1.0), "feast_table": Vector3(2.3, 0.95, 1.0),
	"stick_shelf": Vector3(1.25, 1.5, 0.45), "clothes_chest": Vector3(1.45, 1.05, 0.8), "wardrobe": Vector3(1.45, 2.2, 0.7)}

## Schlafplätze am Boden für alle, die nicht mehr ins Bett passen; Liegehöhe der Betten
const MATS := {"hut": [Vector3(-1.95, 0, 1.15), Vector3(1.9, 0, -0.55)], "house": [Vector3(0.55, 0, -1.55), Vector3(1.5, 0, -1.55), Vector3(-2.6, 0, 1.6)],
	"big_house": [Vector3(3.3, 0, -2.1), Vector3(-3.4, 0, 1.9), Vector3(-2.45, 0, 1.9), Vector3(3.5, 0, 2.1), Vector3(2.55, 0, 2.3), Vector3(0.3, 0, 2.2)]}
const BED_Y := {"straw_bed": 0.44, "wood_bed": 0.5, "canopy_bed": 0.6}
const CLOTH := [Color(0.42, 0.16, 0.12), Color(0.18, 0.26, 0.36), Color(0.27, 0.32, 0.16), Color(0.44, 0.33, 0.17), Color(0.33, 0.2, 0.32)]

var world: Node
var house: Node3D        # das Haus, dessen Stube steht
var inside := false
var _out := Vector3.ZERO
var _shown := {}
var _t := 0.0
var _fire: OmniLight3D
var _dim := 0.0   # 1 = draußen Nacht: der Kamin leuchtet das Zimmer allein aus
var _glass: Array = []   # [Material, Licht]
var _busy := false
static var _mats := {}


## Haustür: außen vor dem Haus, gedreht mit dem Haus.
static func door_at(s: Node3D) -> Vector3:
	var Y := preload("res://scripts/house_yard.gd")
	var small: bool = s.get_meta("small", false)
	var o: Transform3D = Y.xf(s.id, small)
	return s.global_transform * (o * Vector3(Y.DOOR[s.id], 0, Y.BOX[s.id].z / 2.0 + 0.1))


## Steht der Spieler vor der Tür dieses Hauses und schaut sie an?
static func at_door(s: Node3D, p: Node3D) -> bool:
	var d := door_at(s) - p.global_position
	return Vector2(d.x, d.z).length() < 1.9


func enter(s: Node3D) -> void:
	if _busy or inside:
		return
	house = s
	_out = door_at(s) + s.global_transform.basis.z.normalized() * 0.9
	_build()
	var pl: Dictionary = PLAN[s.id]
	Sfx.play("hit_wood", s.global_position + Vector3.UP, -10.0)
	await _fade(func():
		inside = true
		world.player.global_position = global_transform * Vector3(pl.door, 0.1, pl.size.z / 2.0 - 0.9)
		world.player.rotation.y = global_rotation.y
		world.player.velocity = Vector3.ZERO
		world.cave_dim = 0.8
		world._update_daylight())


func leave() -> void:
	if _busy or not inside:
		return
	await _fade(func(): _put_out())


func _put_out() -> void:
	inside = false
	var p: Node3D = world.player
	p.global_position = Vector3(_out.x, world.ground_y(_out.x, _out.z) + 0.15, _out.z)
	if is_instance_valid(house):
		p.rotation.y = house.global_rotation.y + PI
	p.velocity = Vector3.ZERO
	world.cave_dim = 0.0
	world._update_daylight()
	for c in get_children():
		c.queue_free()
	_fire = null
	_glass.clear()
	house = null


## Wohin der Spielstand die Figur setzen soll (drinnen: vor die Tür).
func save_pos(p: Vector3) -> Vector3:
	return Vector3(_out.x, world.ground_y(_out.x, _out.z) + 0.15, _out.z) if inside else p


func _fade(mid: Callable) -> void:
	_busy = true
	var cl := CanvasLayer.new()
	cl.layer = 90
	add_sibling(cl)
	var r := ColorRect.new()
	r.color = Color(0, 0, 0, 0)
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(r)
	var tw := cl.create_tween()
	tw.tween_property(r, "color:a", 1.0, 0.22)
	tw.tween_callback(mid)
	tw.tween_interval(0.12)
	tw.tween_property(r, "color:a", 0.0, 0.35)
	await tw.finished
	cl.queue_free()
	_busy = false


# ---------------------------------------------------------------- Aufbau
static func _skin(mi: MeshInstance3D) -> void:
	for i in mi.mesh.get_surface_count():
		var m: BaseMaterial3D = mi.mesh.surface_get_material(i)
		var kind := m.resource_name.get_slice("_", 0)
		var key := [kind, m.albedo_color]
		if not _mats.has(key):
			var n: BaseMaterial3D = m.duplicate()
			n.cull_mode = BaseMaterial3D.CULL_BACK
			n.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			match kind:
				"wood":
					n.albedo_texture = preload("res://assets/textures/wood_grain.jpg")
					n.albedo_color = m.albedo_color.lightened(0.12)
				"stone", "plain":
					n.albedo_texture = preload("res://assets/textures/stone_grain.jpg") if kind == "stone" else preload("res://assets/textures/plaster_grain.jpg")
					n.roughness = 1.0
				"glow":
					n.emission_enabled = true
					n.emission = Color(1, 0.6, 0.2)
					n.emission_energy_multiplier = 2.5
			_mats[key] = n
		mi.set_surface_override_material(i, _mats[key])


static func piece(path: String, id: String) -> MeshInstance3D:
	var sc: Node = load(path).instantiate()
	var n: MeshInstance3D = sc.find_child(id, true, false)
	n.get_parent().remove_child(n)
	n.owner = null
	sc.free()
	_skin(n)
	return n


func _build() -> void:
	for c in get_children():
		c.queue_free()
	_glass.clear()
	var pl: Dictionary = PLAN[house.id]
	var sz: Vector3 = pl.size
	global_transform = Transform3D(Basis(Vector3.UP, house.global_rotation.y), Vector3(house.global_position.x, DEEP, house.global_position.z))
	add_child(piece(Rooms, "room_" + house.id))
	var walls := StaticBody3D.new()
	walls.name = "Walls"
	walls.set_meta("step", "wood")
	add_child(walls)
	for w in [[Vector3(sz.x + 1, 0.5, sz.z + 1), Vector3(0, -0.25, 0)], [Vector3(sz.x + 1, 0.5, sz.z + 1), Vector3(0, sz.y + 0.2, 0)],
			[Vector3(0.6, sz.y, sz.z + 1), Vector3(-sz.x / 2 - 0.2, sz.y / 2, 0)], [Vector3(0.6, sz.y, sz.z + 1), Vector3(sz.x / 2 + 0.2, sz.y / 2, 0)],
			[Vector3(sz.x + 1, sz.y, 0.6), Vector3(0, sz.y / 2, -sz.z / 2 - 0.2)], [Vector3(sz.x + 1, sz.y, 0.6), Vector3(0, sz.y / 2, sz.z / 2 + 0.2)]]:
		_col(walls, w[0], w[1])
	# Kamin mit Feuer
	var h := piece(Rooms, "hearth_" + house.id)
	h.transform = Transform3D(Basis(Vector3.UP, pl.hearth[1]), pl.hearth[0])
	add_child(h)
	var hb := StaticBody3D.new()
	hb.transform = h.transform
	add_child(hb)
	_col(hb, Vector3(1.7, 2.4, 0.85), Vector3(0, 1.2, 0.4))
	var fl := preload("res://scripts/torch_flame.gd").new()
	fl.tongues = true
	fl.with_light = false
	fl.size = 1.0
	fl.position = Vector3(0, 0.2, 0.32)
	h.add_child(fl)
	_fire = OmniLight3D.new()
	_fire.light_color = Color(1, 0.58, 0.26)
	_fire.omni_range = 9.0
	_fire.shadow_enabled = true
	_fire.position = Vector3(0, 0.55, 0.95)
	h.add_child(_fire)
	Sfx.loop(h, "fire_loop", -14.0, 2.5)
	# Tür
	var d := piece(Pieces, "door")
	d.position = Vector3(pl.door, 0, sz.z / 2)
	add_child(d)
	d.rotation.y = PI
	_spot("door", d.position + Vector3(0, 1.0, -0.1), Vector3(1.2, 2.1, 0.3))
	for w in pl.windows:
		var wi := piece(Pieces, "window")
		wi.transform = Transform3D(Basis(Vector3.UP, w[1]), w[0] + Basis(Vector3.UP, w[1]) * Vector3(0, 0, 0.1))
		add_child(wi)
		for i in wi.mesh.get_surface_count():
			if wi.mesh.surface_get_material(i).resource_name.begins_with("glass"):
				var gm := ShaderMaterial.new()
				gm.shader = preload("res://shaders/window_glass.gdshader")
				wi.set_surface_override_material(i, gm)
				var sp := SpotLight3D.new()
				sp.spot_range = 6.0
				sp.spot_angle = 48.0
				sp.position = Vector3(0, 0.2, 0.1)
				sp.rotation = Vector3(-0.55, PI, 0)
				wi.add_child(sp)
				_glass.append([gm, sp])
	_shown = {}
	_folk_key = ""
	_furnish()
	_folk()
	_daylight()


func _col(b: Node3D, size: Vector3, at: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	cs.position = at
	b.add_child(cs)


## Anschaubare Stelle (Tür, Möbelplatz): nicht im Weg.
func _spot(kind: String, at: Vector3, size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.set_script(preload("res://scripts/room_spot.gd"))
	b.kind = kind
	b.room = self
	b.name = "Spot" + kind
	b.position = at
	b.collision_layer = 2
	b.collision_mask = 0
	_col(b, size, Vector3.ZERO)
	add_child(b)
	return b


## Möbel hinstellen, die sich seit dem letzten Mal geändert haben.
func _furnish() -> void:
	var pl: Dictionary = PLAN[house.id]
	var f: Dictionary = house.furn()
	for kind in Game.FURNITURE:
		var it: String = f.get(kind, "")
		if _shown.has(kind) and _shown[kind] == it:
			continue
		_shown[kind] = it
		for n in ["F" + kind, "Spot" + kind]:
			var old := get_node_or_null(n)
			if old:
				old.name = "weg"
				old.queue_free()
		var at: Vector3 = pl[kind]
		var box: Vector3 = SOLID.get(it, Vector3(1.3, 0.3, 1.6))
		if it != "":
			var root := Node3D.new()
			root.name = "F" + kind
			root.position = at + (Vector3(0, pl.size.y - 1.95, 0) if it == "chandelier" else Vector3(0, 0.005, 0))
			root.add_child(piece(Pieces, it))
			add_child(root)
			if SOLID.has(it):
				var b := StaticBody3D.new()
				root.add_child(b)
				_col(b, box, Vector3(0, box.y / 2.0, 0))
			if it in ["dining_table", "feast_table", "chandelier"]:
				var l := OmniLight3D.new()
				l.light_color = Color(1, 0.7, 0.38)
				l.light_energy = 1.1 if it == "chandelier" else 0.45
				l.omni_range = 7.0 if it == "chandelier" else 3.5
				l.position.y = 1.0 if it == "chandelier" else 1.35
				root.add_child(l)
		_spot(kind, at + Vector3(0, box.y / 2.0, 0), box * 1.06)


## Bewohner, die gerade zu Hause sind: Schlafende im Bett (zwei nebeneinander) oder auf Matten, bei Angriff stehen sie an den Fenstern.
var _folk_key := ""


func _folk() -> void:
	var home: Array = house.hut_residents().filter(func(w): return w.sleeping in [1, 3])
	var bed: String = house.furn().get("Bed", "")
	var key := bed + str(home.map(func(w): return [w.get_instance_id(), w.sleeping, w.model_key]))
	if key == _folk_key:
		return
	_folk_key = key
	var old := get_node_or_null("Folk")
	if old:
		old.name = "weg"
		old.queue_free()
	var all := Node3D.new()
	all.name = "Folk"
	add_child(all)
	var pl: Dictionary = PLAN[house.id]
	var spots := []
	if bed != "":
		for x in [-0.31, 0.31]:
			spots.append(pl.Bed + Vector3(x if bed != "straw_bed" else x * 0.9, BED_Y[bed], 0.05))
	spots.append_array(MATS[house.id])
	var n := 0
	var win := 0
	for w: Node3D in home:
		var up: bool = w.sleeping == 3
		if not up and n >= spots.size():
			break
		var who := Node3D.new()
		all.add_child(who)
		var fig: Node3D = load("res://assets/models/%s.glb" % w.model_key).instantiate()
		who.add_child(fig)
		var an: AnimationPlayer = AnimUtil.setup(fig, "worker")
		if up:   # hält am Fenster Ausschau
			var q: Array = pl.windows[win % pl.windows.size()]
			who.transform = Transform3D(Basis(Vector3.UP, q[1] + PI), Vector3(q[0].x, 0, q[0].z) + Basis(Vector3.UP, q[1]) * Vector3(0.45 * (win / pl.windows.size()), 0, 0.75))
			win += 1
			AnimUtil.loop(an, "idle")
			continue
		var at: Vector3 = spots[n]
		who.position = at
		if at.y == 0.0:   # Strohmatte
			var mat_ := MeshInstance3D.new()
			mat_.mesh = _sheet(0.78, 1.95, 0.09, 1.0)
			mat_.material_override = _cloth(Color(0.5, 0.4, 0.2))
			mat_.position.z = -0.97
			who.add_child(mat_)
			var pillow := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = 0.2
			sp.height = 0.14
			pillow.mesh = sp
			pillow.scale = Vector3(1.25, 1, 0.8)
			pillow.material_override = _cloth(Color(0.6, 0.55, 0.45))
			pillow.position = Vector3(0, 0.13, -0.78)
			who.add_child(pillow)
			at.y = 0.1
		fig.rotation = Vector3(-PI / 2 + 0.09, 0, 0)   # Kopf etwas höher: liegt auf dem Kissen
		fig.position = Vector3(0, at.y - who.position.y + 0.1, 0.9)
		if an:
			AnimUtil.loop(an, "idle")
			an.advance(0.0)
			an.pause()
		_rest(fig)
		var cover := MeshInstance3D.new()   # Decke bis zur Brust, hebt und senkt sich mit dem Atem
		cover.mesh = _sheet(0.74, 1.44, 0.46 if w.model_key == "worker_chef" else 0.36, 0.45)
		cover.material_override = _cloth(CLOTH[hash(w.worker_name) % CLOTH.size()])
		cover.position = Vector3(0, at.y - who.position.y, -0.44)
		who.add_child(cover)
		var tw := cover.create_tween().set_loops()
		tw.tween_property(cover, "scale:y", 1.07, 1.7 + 0.13 * n).set_trans(Tween.TRANS_SINE)
		tw.tween_property(cover, "scale:y", 1.0, 1.9 + 0.13 * n).set_trans(Tween.TRANS_SINE)
		n += 1


## Arme an den Körper, Füße gestreckt: nichts schaut durch die Decke.
static func _rest(fig: Node3D) -> void:
	var sk: Skeleton3D = fig.find_children("*", "Skeleton3D", true, false)[0]
	for side in [["L", 1.0], ["R", -1.0]]:
		for b in [["upperarm01.", "wrist.", Vector3(side[1] * 0.02, -1, 0.12)], ["lowerarm01.", "wrist.", Vector3(-side[1] * 0.12, -1, 0.25)], ["foot.", "", Vector3.ZERO]]:
			var i := sk.find_bone(b[0] + side[0])
			if i < 0:
				continue
			var g := sk.get_bone_global_pose(i)
			var turn := Quaternion(Vector3.RIGHT, 0.8)
			if b[1] != "":
				var e := sk.find_bone(b[1] + side[0])
				if e < 0:
					continue
				turn = Quaternion((sk.get_bone_global_pose(e).origin - g.origin).normalized(), (b[2] as Vector3).normalized())
			var par := sk.get_bone_parent(i)
			var up := sk.get_bone_global_pose(par).basis.get_rotation_quaternion() if par >= 0 else Quaternion.IDENTITY
			sk.set_bone_pose_rotation(i, (up.inverse() * turn * g.basis.get_rotation_quaternion()).normalized())


static func _cloth(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = preload("res://assets/textures/plaster_grain.jpg")
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 3.0
	m.albedo_color = c * 1.3
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Gewölbtes Tuch von z = 0 bis lang, in der Mitte hoch, mit Falten; flat = wie kantig die Wölbung ist (1 = Matte).
static func _sheet(wide: float, long: float, high: float, flat_: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const NX := 14
	const NZ := 18
	var p := func(i: int, k: int) -> Vector3:
		var x := float(i) / NX * 2.0 - 1.0
		var z := float(k) / NZ
		var arch := pow(maxf(0.0, 1.0 - pow(absf(x), lerpf(2.6, 9.0, flat_))), 0.6)
		var fold := (sin(z * 23.0 + x * 4.0) * 0.4 + sin(x * 11.0 + z * 7.0) * 0.6) * 0.012
		var body := 1.0 if flat_ >= 1.0 else lerpf(1.0, 0.78, smoothstep(0.25, 0.75, z)) + 0.12 * smoothstep(0.86, 0.95, z)
		var end := 1.0 - 0.85 * smoothstep(0.95, 1.0, z) if flat_ < 1.0 else 1.0
		return Vector3(x * wide * 0.5 * (1.0 + 0.05 * sin(z * 9.0)), arch * (high * body * end + fold), z * long)
	for i in NX:
		for k in NZ:
			for q in [[0, 0], [1, 1], [1, 0], [0, 0], [0, 1], [1, 1]]:
				st.set_smooth_group(0)
				st.add_vertex(p.call(i + q[0], k + q[1]))
	st.index()
	st.generate_normals()
	return st.commit()


## Tageslicht durch die Scheiben.
func _daylight() -> void:
	var day: float = clampf(world.sun.light_energy / world.SUN_MAX, 0.0, 1.0) if world.sun.visible else 0.0
	var at := house.global_position
	var green := Color(0.42, 0.47, 0.27)
	var land := green.lerp(Color(0.86, 0.9, 0.95), world.season_amount(at.x, at.z, world.BIOME_SNOW)).lerp(Color(0.8, 0.66, 0.42), world.season_amount(at.x, at.z, world.BIOME_DESERT))
	_dim = 1.0 - day
	for g in _glass:
		g[0].set_shader_parameter("day", day)
		g[0].set_shader_parameter("sun", Color.WHITE.lerp(world.sun.light_color, 0.5))
		g[0].set_shader_parameter("land", land)
		g[1].light_color = Color(1.0, 0.95, 0.84)
		g[1].light_energy = 2.4 * day


func _process(delta: float) -> void:
	if _fire:
		_fire.light_energy = 2.1 + 1.6 * _dim + 0.25 * sin(world.t * 9.0) + 0.18 * sin(world.t * 23.0)
	if not inside:
		return
	if not is_instance_valid(house) or house.hp <= 0 or not house.is_inside_tree():
		_put_out()   # Haus zerstört oder umgebaut: wieder draußen
		return
	if world.player.global_position.y > DEEP + 20.0:   # gestorben und am Totem aufgewacht
		_out = world.player.global_position
		_put_out()
		return
	_t -= delta
	if _t <= 0.0:
		_t = 0.4
		_furnish()
		_folk()
		_daylight()
