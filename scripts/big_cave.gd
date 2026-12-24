extends Node3D
## Große Höhlen: zwei je Welt. Oben ein Felsen mit Gang (wildlife.gd den_node), unten ein eigenes Modell (tools/make_bigcave.py) mit
## Eingangshalle, Spinnennest, Rampe um die Kristallhalle, Grotte, Pilzwald, Gruft, Mine mit Schatzkammer, See, Bosshalle und
## Glutkammer. Schmuck und Licht der Räume: cave_deco.gd.
## Das Innere liegt weit außerhalb der Karte (x > HALF + 100): so stören Flüsse, Seen und Hügel darüber nicht.
## Gebaut wird es erst, wenn jemand hineingeht, bei jedem Spieler für sich; Gegner erzeugt nur der Host.

const COUNT := 2
const Y := -42.0
const MODELS := ["res://assets/models/bigcave.glb", "res://assets/models/bigcave2.glb"]   # das zweite ist gespiegelt
const BACK := 5        # Tage, bis Wächter und Kristalle wieder da sind
const Fx := preload("res://scripts/fx.gd")
const Wild := preload("res://scripts/wildlife.gd")
const Spot := preload("res://scripts/big_cave_spot.gd")
const Deco := preload("res://scripts/cave_deco.gd")
const Ledge := preload("res://scripts/cave_ledge.gd")
const Life := preload("res://scripts/cave_life.gd")
## Wer in welchem Raum haust ("" = Kristallhalle)
const FOES := {"": ["spider", "skeleton", "spider", "wraith", "troll"], "nest": ["spider", "spider", "rat"], "wood": ["wraith", "spider", "witch"],
	"crypt": ["skeleton", "skeleton_small", "skeleton", "wraith", "skeleton_small"], "mine": ["troll", "dwarf", "dwarf"], "lava": ["cultist", "troll", "cultist"],
	"vault": ["dark_knight"]}
## Wege: jede Zeile eine Kette von Punkten; zusammen ein Netz mit zwei Rundwegen (Gruft und Mine)
const WAYS := ["start hall gate r0 r1 r2 r3 r4 r5 mid grot0 grot f0 f1 f2 wood u0 u1 u2 crypt t0 t1 t2 t3 t4 boss b1 b0 shore lake lk1 lk0 mid",
	"hall n0 n1 n2 n3 nest", "mid m0 m1 m2 m3 mine d0 d1 d2 d3 d4 d5 d6 lake", "mine w0 w1 w2 vault", "b0 v0 v1 v2 lava"]
## Räume mit Namen: Punkt -> [Reichweite, Name]
const ROOMS := {"P_nest": [8.0, "The Spider Nest"], "P_mid": [11.0, "The Crystal Hall"], "P_wood": [11.0, "The Glowing Grove"], "P_crypt": [8.0, "The Forgotten Crypt"],
	"P_mine": [9.0, "The Lost Mine"], "P_vault": [5.0, "The Dwarven Vault"], "X_water": [13.0, "The Silent Lake"], "P_boss": [10.0, "The Golem's Den"], "P_lava": [8.0, "The Ember Chamber"]}
const NEAR := 34.0    # so nah muss jemand sein, damit ein Gegner da ist
const FAR := 52.0
var world: Node3D
var sites := []        # {at, rot, dead (Boss besiegt), back (Tag), cut: {Kristall-Nr: Tag}, node, pts, live}
var _seen := {}        # Räume, deren Name schon dran war
var _t := 3.0
var _busy := false


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or world.player == null:
		return
	_t = 0.5
	if sites.is_empty() and not Net.is_client() and not world.game_over:
		_settle()
	for i in sites.size():
		var who := false
		for p in world.players():
			who = who or (is_instance_valid(p) and site_at(p.global_position) == i)
		if who and sites[i].node == null:
			_build(i)
		if not Net.is_client():
			_keep(i, who)
	var here := site_at(world.player.global_position)
	if here >= 0 and here < sites.size() and sites[here].node != null:
		for k in ROOMS:
			if not _seen.has([here, k]) and world.player.global_position.distance_to(sites[here].pts[k]) < ROOMS[k][0]:
				_seen[[here, k]] = true
				Game.announce(ROOMS[k][1])


# ------------------------------------------------------------ Orte
func _settle() -> void:
	for i in 80:
		if sites.size() >= COUNT:
			return
		var at: Vector3 = world.road.find_place(Vector3.ZERO, 110.0, world.HALF - 35.0, Vector3(13.0, 2.0, 13.0))
		if at == Vector3.INF or world.terrain_locked(floori(at.x), floori(at.z)) != "":
			continue
		if sites.any(func(s): return s.at.distance_to(at) < 150.0) or world.wildlife.dens.any(func(d): return d[0].distance_to(at) < 45.0):
			continue
		add_site([at, randf() * TAU])
		Net.world_event("bigcave", ["site", [at, sites[-1].rot]])


func add_site(a: Array) -> void:
	sites.append({"at": a[0], "rot": a[1], "dead": false, "back": 0, "cut": {}, "node": null, "pts": {}, "live": [], "foes": {}, "fell": {}})
	var n: StaticBody3D = Wild.den_node(a[0], a[1], 1.45)
	world.add_child(n)
	var c := Vector2i(floori(a[0].x), floori(a[0].z))
	for dz in range(-7, 8):
		for dx in range(-7, 8):
			if Vector2(dx, dz).length() < 7.2:
				world._remove_grass(c + Vector2i(dx, dz))
	var b := Basis(Vector3.UP, a[1])
	world.add_child(_spot("in", sites.size() - 1, a[0] + b * Vector3(0, 1.4, 0.4), Vector3(2.6, 2.8, 0.5), a[1]))
	var hole := MeshInstance3D.new()   # schwarzer Schlund am Ende des Gangs
	var q := QuadMesh.new()
	q.size = Vector2(3.4, 3.4)
	hole.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.BLACK
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hole.material_override = m
	hole.position = a[0] + b * Vector3(0, 1.3, 0.1)
	hole.rotation.y = a[1]
	world.add_child(hole)


func _spot(kind: String, i: int, at: Vector3, size: Vector3, rot := 0.0) -> StaticBody3D:
	var s := StaticBody3D.new()
	s.set_script(Spot)
	s.kind = kind
	s.site = i
	s.cave = self
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	s.add_child(cs)
	s.position = at
	s.rotation.y = rot
	return s


func origin(i: int) -> Vector3:
	return Vector3(world.HALF + 2200.0, Y, 160.0 * i - 80.0)


## In welcher großen Höhle liegt p? (-1 = in keiner)
func site_at(p: Vector3) -> int:
	if p.x < world.HALF + 2000.0 or p.y > Y + 30.0:
		return -1
	return 0 if p.z < 0.0 else 1


func mouth(i: int) -> Vector3:
	var o: Vector3 = sites[i].at + Basis(Vector3.UP, sites[i].rot) * Vector3(0, 0, 7.6)
	return Vector3(o.x, world.ground_y(o.x, o.z) + 0.2, o.z)


## Für Karte und Spielstand: unten zählt der Eingang.
func top_pos(p: Vector3) -> Vector3:
	var i := site_at(p)
	return mouth(i) if i >= 0 and i < sites.size() else p


func water(x: float, z: float) -> float:
	var i := 0 if z < 0.0 else 1
	if i >= sites.size() or not sites[i].pts.has("X_water"):
		return -INF
	var w: Vector3 = sites[i].pts.X_water
	return w.y if Vector2(x - w.x, z - w.z).length() < 10.5 else -INF


## Grund unter p (nur im See gefragt).
func bed(p: Vector3) -> float:
	var from := Vector3(p.x, water(p.x, p.z), p.z)
	if from.y == -INF:
		return p.y
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 8.0, 1, [world.player.get_rid()]))
	return h.position.y if h else p.y


# ------------------------------------------------------------ Hinein und hinaus
func enter(i: int) -> void:
	if _busy:
		return
	_busy = true
	if world.player.get("horse"):
		world.player.dismount(true)
	Sfx.play("step_stone", world.player.global_position, -4.0)
	await world.room._fade(func():
		if sites[i].node == null:
			_build(i)
		_put(sites[i].pts.P_start + Vector3.UP * 0.3, 0.0)
		world.cave_dim = 0.85
		world._update_daylight())
	_busy = false
	Game.announce("The Deep Cave")


func leave(i: int) -> void:
	if _busy:
		return
	_busy = true
	await world.room._fade(func():
		_put(mouth(i), sites[i].rot + PI)
		world.cave_dim = 0.0
		world._update_daylight())
	_busy = false


func _put(at: Vector3, rot: float) -> void:
	world.player.global_position = at
	world.player.rotation.y = rot
	world.player.velocity = Vector3.ZERO


# ------------------------------------------------------------ Bau
static var _crys: Array = []
static var _wet: StandardMaterial3D


static func _materials() -> void:
	if _wet:
		return
	for c in [Color(0.55, 0.85, 1.0), Color(0.85, 0.6, 1.0), Color(0.55, 1.0, 0.85)]:
		_crys.append(crystal_material(c))
	_wet = StandardMaterial3D.new()
	_wet.albedo_color = Color(0.03, 0.2, 0.24, 0.78)
	_wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wet.roughness = 0.06
	_wet.metallic = 0.25
	_wet.emission_enabled = true
	_wet.emission = Color(0.01, 0.09, 0.11)
	_wet.normal_enabled = true
	_wet.normal_scale = 0.35
	var n := NoiseTexture2D.new()
	n.width = 256
	n.height = 256
	n.seamless = true
	n.as_normal_map = true
	n.bump_strength = 5.0
	n.noise = FastNoiseLite.new()
	n.noise.frequency = 0.02
	_wet.normal_texture = n
	_wet.uv1_scale = Vector3(7, 7, 7)
	_wet.cull_mode = BaseMaterial3D.CULL_DISABLED


static func crystal_mesh() -> Mesh:
	var s: Node = load("res://assets/models/crystal_group.glb").instantiate()
	var m: Mesh = s.find_children("*", "MeshInstance3D", true, false)[0].mesh
	s.free()
	return m


static func crystal_material(c: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = crystal_mesh().surface_get_material(0).duplicate()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission_texture = m.albedo_texture
	m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	m.emission = c
	m.emission_energy_multiplier = 1.1
	return m


## Kristallleuchte (Bauwerk): Kristall auf einem Steinsockel, leuchtet ohne Brennstoff.
static func lamp(root: Node3D, box: Callable) -> void:
	root.add_child(box.call(Vector3(0.5, 0.16, 0.5), Color(0.42, 0.42, 0.45), Vector3(0, 0.08, 0)))
	root.add_child(box.call(Vector3(0.36, 0.5, 0.36), Color(0.5, 0.5, 0.53), Vector3(0, 0.4, 0)))
	root.add_child(box.call(Vector3(0.48, 0.1, 0.48), Color(0.42, 0.42, 0.45), Vector3(0, 0.7, 0)))
	var mi := MeshInstance3D.new()
	mi.mesh = crystal_mesh()
	mi.material_override = crystal_material(Color(0.6, 0.88, 1.0))
	mi.scale = Vector3.ONE * 0.36
	mi.position.y = 0.73
	root.add_child(mi)
	root.add_child(_glow(Color(0.55, 0.85, 1.0), 10.0, 3.6, 1.5))


static func _glow(c: Color, r: float, e: float, y: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = e
	l.omni_range = r
	l.omni_attenuation = 1.3
	l.position.y = y
	l.distance_fade_enabled = true
	l.distance_fade_begin = 38.0
	l.distance_fade_length = 10.0
	return l


func _build(i: int) -> void:
	_materials()
	var s: Dictionary = sites[i]
	var root: Node3D = load(MODELS[i]).instantiate()
	root.position = origin(i)
	add_child(root)
	s.node = root
	var mi: MeshInstance3D = root.find_children("*", "MeshInstance3D", true, false)[0]
	s.rock = ShaderMaterial.new()
	s.rock.shader = preload("res://shaders/cave_rock.gdshader")
	for t in ["rock_c", "rock_n", "moss_c"]:
		s.rock.set_shader_parameter(t, load("res://assets/ground/%s.webp" % t))
	var lk: Vector3 = root.get_node("X_water").global_position
	s.rock.set_shader_parameter("lake", Vector4(lk.x, lk.y, lk.z, 17.0))
	lk = root.get_node("X_lava").global_position
	s.rock.set_shader_parameter("fire", Vector4(lk.x, lk.y, lk.z, 21.0))
	var zones := PackedVector4Array()   # eigener Fels je Raum (cave_rock.gdshader), Reihenfolge wie dort
	for z in [["P_crypt", 11.0], ["P_vault", 8.0], ["P_nest", 11.0], ["P_mid", 17.0], ["X_boss", 14.0], ["P_mine", 13.0], ["P_wood", 15.0]]:
		var zn: Node3D = root.get_node(z[0])
		zones.append(Vector4(zn.global_position.x, zn.global_position.y, zn.global_position.z, z[1]))
	s.rock.set_shader_parameter("rooms", zones)
	Deco.dress(self, i, root)
	s.net = _net(s.pts)
	mi.material_override = s.rock
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mi.mesh.create_trimesh_shape()
	body.add_child(cs)
	mi.add_child(body)
	var pool := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 12.0
	disc.bottom_radius = 12.0
	disc.height = 0.01
	pool.mesh = disc
	pool.material_override = _wet
	root.add_child(pool)
	pool.global_position = s.pts.X_water
	var n := 0
	for k: String in s.pts:
		if k.begins_with("K_"):
			_crystal(i, k, n)
			n += 1
		elif k.begins_with("M_"):
			_shroom(root, s.pts[k], n)
			n += 1
		elif k.begins_with("O_"):
			_ore(i, k, n)
			n += 1
	root.add_child(_spot("out", i, root.to_local(s.pts.P_start) + Vector3(0, 1.4, 2.6), Vector3(4.0, 3.0, 0.6)))
	root.add_child(_shaft(root.to_local(s.pts.P_start) + Vector3(0, 0, 2.4)))
	root.add_child(_spot("climb", i, root.to_local(s.pts.X_out) + Vector3(0, 1.2, 0), Vector3(1.6, 2.4, 1.6)))
	root.add_child(_shaft(root.to_local(s.pts.X_out)))
	for k in ["P_mid", "X_boss", "P_shore"]:   # Dämmerlicht unter den hohen Decken, sonst sieht man die Größe nicht
		var l := _glow(Color(0.6, 0.75, 1.0), 19.0, 1.5, 7.5)
		l.distance_fade_begin = 60.0
		root.add_child(l)
		l.global_position = s.pts[k] + Vector3.UP * (7.5 if k != "P_shore" else 5.0)
	s.stir = preload("res://scripts/cave_stir.gd").new()
	s.stir.cave = self
	for mm in root.get_meta("shrooms", []):
		s.stir.shrooms.append({"n": mm, "t": 0.0, "size": mm.scale})
	root.add_child(s.stir)
	Ledge.raise(self, i, root)
	Life.rise(self, i, root)
	# Truhen: Schlüssel ist der Ort, jeder Spieler öffnet sie einmal für sich
	world._make_chest(s.pts.X_chest, {"gold": 90, "crystal": 5, "silver_ore": 6}, "crystal_lamp")
	world._make_chest(s.pts.X_nestchest, {"gold": 70, "hide": 8, "feather_arrow": 20}, "")
	world._make_chest(s.pts.X_wood, {"gold": 80, "crystal": 6, "pitch": 6}, "")
	world._make_chest(s.pts.X_crypt, {"gold": 130, "silver_bar": 4, "iron": 14}, "")
	world._make_chest(s.pts.X_vault, {"gold": 380, "silver_bar": 10, "copper_bar": 14, "iron": 24}, "")
	world._make_chest(s.pts.X_hoard, {"gold": 420, "crystal": 14, "silver_bar": 8, "ring_strength" if i == 0 else "ring_life": 1}, "")


## Lichtschacht: hier fällt etwas Tageslicht herein, hier geht es hinaus.
func _shaft(at: Vector3) -> Node3D:
	var l := SpotLight3D.new()
	l.position = at + Vector3(0, 4.2, 0)
	l.rotation.x = -PI / 2
	l.light_color = Color(0.85, 0.92, 1.0)
	l.light_energy = 3.0
	l.spot_range = 7.0
	l.spot_angle = 32.0
	l.light_volumetric_fog_energy = 3.0
	return l


func _crystal(i: int, k: String, n: int) -> void:
	var s: Dictionary = sites[i]
	if s.cut.has(k) and world.day_count < s.cut[k]:
		return
	var b := StaticBody3D.new()
	b.set_script(world.TreeScript)
	b.item = "crystal"
	b.hp = 7
	b.every = 4
	b.bonus = 1
	b.chip_h = 0.9
	var sz := 0.9 + 0.75 * fposmod(n * 0.381, 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = crystal_mesh()
	mi.material_override = _crys[(n + i) % 3]
	mi.scale = Vector3.ONE * sz
	mi.rotation.y = n * 2.4
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.1, 1.3, 1.1) * sz
	cs.shape = bx
	cs.position.y = 0.65 * sz
	b.add_child(cs)
	b.add_child(_glow(_crys[(n + i) % 3].albedo_color, 8.5, 1.5, 1.6 * sz))
	b.tree_exiting.connect(func():
		if b.hp <= 0:
			s.cut[k] = world.day_count + BACK)
	s.node.add_child(b)
	b.global_position = s.pts[k] - Vector3.UP * 0.06


## Erzbrocken der alten Mine: Kupfer, Eisen und Silber, wachsen wie die Kristalle nach.
func _ore(i: int, k: String, n: int) -> void:
	var s: Dictionary = sites[i]
	if s.cut.has(k) and world.day_count < s.cut[k]:
		return
	var b: StaticBody3D = world._rock_lump(world._block_material(), s.pts[k] - Vector3.UP * 0.08, 0.75 + 0.3 * fposmod(n * 0.381, 1.0), ["copper", "iron", "silver"][n % 3], n * 2.4)
	b.remove_from_group("harvest_" + b.item)   # Bergleute der Siedlung kommen hier nicht her
	b.tree_exiting.connect(func():
		if b.hp <= 0:
			s.cut[k] = world.day_count + BACK)


static var _shroom_mat: ShaderMaterial


func _shroom(root: Node3D, at: Vector3, n: int) -> void:
	var mm := MeshInstance3D.new()
	mm.mesh = world._glb_mesh("res://assets/models/glow_shroom.glb")
	if _shroom_mat == null:
		_shroom_mat = ShaderMaterial.new()
		_shroom_mat.shader = preload("res://shaders/cave_shroom.gdshader")
		_shroom_mat.set_shader_parameter("albedo_tex", load("res://assets/models/glow_shroom_Image_0.jpg"))
	mm.material_override = _shroom_mat
	mm.scale = Vector3.ONE * (0.45 + 0.75 * fposmod(n * 0.71 + at.x, 1.0))
	mm.rotation.y = at.z
	mm.visibility_range_end = 48.0
	root.add_child(mm)
	mm.global_position = at - Vector3.UP * 0.03
	root.set_meta("shrooms", root.get_meta("shrooms", []) + [mm])


# ------------------------------------------------------------ Gegner (nur beim Host)
func _keep(i: int, who: bool) -> void:
	var s: Dictionary = sites[i]
	if not who:
		if s.get("out", false):
			for e in s.live:
				if is_instance_valid(e) and e.hp > 0:
					e.queue_free()
			s.live = []
			s.foes = {}
			s.out = false
		return
	if s.get("out", false):
		_wake(s, i)
		if s.boss != null and (not is_instance_valid(s.boss) or s.boss.hp <= 0):
			s.boss = null
			s.dead = true
			Net.world_event("bigcave", ["dead", i])
		return
	s.out = true
	s.boss = null
	_wake(s, i)
	if not s.dead:
		s.boss = _foe("golem", s.pts.X_boss)
		s.boss.set_meta("drops", {"crystal": 8, "silver_bar": 4})
		s.live.append(s.boss)


## Gegner gibt es nur um die Spieler herum; wer fiel, bleibt BACK Tage weg. Spinneneier platzen auf, wenn jemand nahe kommt.
func _wake(s: Dictionary, i: int) -> void:
	var who: Array = world.players().filter(func(p): return is_instance_valid(p) and site_at(p.global_position) == i).map(func(p): return p.global_position)
	var n := 0
	for k: String in s.pts:
		var nest := k.begins_with("G_nest")
		if not (nest or k.begins_with("E_") or k in ["P_gate", "P_grot", "P_shore", "P_b1", "P_f1", "P_u1", "P_m1", "P_d3", "P_v1"]):
			continue
		n += 1
		if s.fell.get(k, 0) > world.day_count:
			continue
		var at: Vector3 = s.pts[k]
		var d: float = who.reduce(func(a, p): return minf(a, p.distance_to(at)), INF)
		if nest:
			if d < 4.5:
				s.fell[k] = world.day_count + BACK
				Fx.burst(world, at + Vector3.UP * 0.8, Color(0.8, 0.85, 0.6), 26, 3.5, 0.09)
				for a in 2:
					var e: Node3D = _foe("spider", at + Vector3(1.3 - 2.6 * a, 0.3, 1.2), 1)
					e.alerted = true
					s.live.append(e)
			continue
		if s.foes.has(k):
			var e = s.foes[k]
			if not is_instance_valid(e) or e.hp <= 0:
				s.foes.erase(k)
				s.fell[k] = world.day_count + BACK
			elif d > FAR and who.all(func(p): return p.distance_to(e.global_position) > FAR):
				s.live.erase(e)
				s.foes.erase(k)
				e.queue_free()
		elif d < (NEAR if not k.begins_with("E_vault") else 17.0):   # der Ritter erst in Sichtweite: seine Lebensleiste zeigt sich sonst durch die Wand
			var room = k.get_slice("_", 1) if k.count("_") > 1 else ({"f": "wood", "u": "crypt", "m": "mine", "d": "mine", "v": "lava"}.get(k[2], "") if k.length() == 4 and k != "P_b1" else "")
			var from: Array = FOES[room]
			s.foes[k] = _foe(from[(n + i) % from.size()], at)
			s.live.append(s.foes[k])


func _foe(kind: String, at: Vector3, lv := 3) -> Node3D:
	var e = world._guard_at(kind, at + Vector3.UP * 0.4)
	e.set_level(lv)
	e.set_meta("mine", true)   # merkt nur, wer auf seiner Ebene ist
	return e


static func _net(pts: Dictionary) -> AStar3D:
	var net := AStar3D.new()
	var id := {}
	for w: String in WAYS:
		var last := -1
		for k in w.split(" "):
			if not id.has(k):
				id[k] = id.size()
				net.add_point(id[k], pts["P_" + k])
			if last >= 0:
				net.connect_points(last, id[k])
			last = id[k]
	return net


## Nächster Wegpunkt für einen Gegner von a nach b.
func step(a: Vector3, b: Vector3, seen: bool) -> Vector3:
	var i := site_at(a)
	if seen or i < 0 or i >= sites.size() or site_at(b) != i or sites[i].node == null:
		return b
	var way: PackedVector3Array = sites[i].net.get_point_path(sites[i].net.get_closest_point(a), sites[i].net.get_closest_point(b))
	if way.size() < 2:
		return b
	var p0: Vector3 = way[0]
	var p1: Vector3 = way[1]
	return p1 if a.distance_to(p1) < p0.distance_to(p1) + 0.5 or a.distance_to(p0) < 1.3 else p0


# ------------------------------------------------------------ Netz und Spielstand
func net(a: Array) -> void:
	if a[0] == "site":
		add_site(a[1])
	elif a[0] == "dead" and a[1] < sites.size():
		sites[a[1]].dead = true


func save() -> Array:
	return sites.map(func(s): return [s.at, s.rot, s.dead, s.back, s.cut, s.fell])


func load_state(d: Array) -> void:
	for x in d:
		add_site(x)
		sites[-1].dead = x[2]
		sites[-1].back = x[3]
		sites[-1].cut = x[4]
		if x.size() > 5:
			sites[-1].fell = x[5]
