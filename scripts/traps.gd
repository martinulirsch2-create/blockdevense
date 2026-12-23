extends Node3D
## Fallgrube, Fangnetz und Stammfalle (Kind "Trap" des Bauwerks). Der Host löst aus, alle sehen es (Ereignis "trap").
## Merkmal "sprung": ausgelöst, muss mit E neu gestellt werden (gespeichert).

const FxLib := preload("res://scripts/fx.gd")
const RESET := {"pit_trap": {"stick": 4}, "net_trap": {"stick": 2}, "log_trap": {"wood": 8}}
const HOLD := {"pit_trap": 7.0, "net_trap": 9.0}   # so lange sitzt ein Gegner fest (Anführer und Riesen ein Drittel)
const PIT_DAMAGE := 45.0
const NET_MAX := 5         # so viele fängt ein Netz
const LOGS := 5
const LOG_R := 0.19
const LOG_LEN := 1.9
const LOG_DPV := 8.0       # Schaden je m/s Rolltempo
const SIGHT := 10.0        # so weit vor den Stämmen löst ein Gegner die Falle aus

var s: Node3D
var world: Node
var _t := 0.0
var _logs: Array = []      # {"n", "v", "dir", "wait", "hit", "rest"}


func _ready() -> void:
	s = get_parent()
	world = s.get_parent()
	_show()


func sprung() -> bool:
	return s.get_meta("sprung", false)


## Aussehen: gestellt oder ausgelöst.
func _show() -> void:
	for e in [["Cover", not sprung()], ["Hole", sprung()], ["Logs", not sprung()]]:
		var n := s.find_child(e[0], true, false)
		if n:
			n.visible = e[1]


func _set_sprung(on: bool) -> void:
	s.set_meta("sprung", on)
	_show()


func prompt() -> String:
	var t: String = Game.BLUEPRINTS[s.id].name
	if sprung():
		var need: Dictionary = RESET[s.id]
		return ("[E] Set the trap again  (%s)" if Game.has_items(need) else "Set the trap again: %s") % Game.cost_text(need)
	return "[E] Cut the rope" if s.id == "log_trap" else t


func use() -> void:
	if sprung():
		if Game.has_items(RESET[s.id]) and _logs.all(func(l): return l.rest > 0.0):
			Game.remove_items(RESET[s.id])
			_set_sprung(false)
			Net.send("trap", [s.cells[0], "set"])
			Sfx.play("hit_wood", s.global_position + Vector3.UP * 0.5, -8.0)
	elif s.id == "log_trap":
		fire()


func fire() -> void:
	Net.send("trap", [s.cells[0], "fire"])
	_go()


func net(what: String) -> void:
	if what == "set":
		_set_sprung(false)
	else:
		_go()


## Auslösen: Bild und Ton bei allen.
func _go() -> void:
	if sprung():
		return
	_set_sprung(true)
	var at := s.global_position
	match s.id:
		"pit_trap":
			Sfx.play("chop", at, -2.0, 0.1, 0.05)
			FxLib.burst(world, at + Vector3.UP * 0.2, Color(0.4, 0.3, 0.16), 26, 3.2, 0.07)
		"net_trap":
			Sfx.play("bow", at + Vector3.UP, -3.0, 0.1, 0.05)
		"log_trap":
			Sfx.play("logs", at + Vector3.UP, 2.0)
			_release()


func _process(delta: float) -> void:
	if not _logs.is_empty():
		_roll(delta)
	if sprung() or Net.is_client() or s.has_meta("rival"):
		return
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.12
	var got := []
	var inv := s.global_transform.affine_inverse()
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp <= 0 or e.puppet or e.kind == "wraith":
			continue
		var p: Vector3 = inv * e.global_position
		if s.id == "log_trap":
			if p.z > 0.6 and p.z < SIGHT and absf(p.x) < 1.3 and p.y < 1.0 and p.y > -9.0:
				fire()
				return
		elif absf(p.x) < 0.85 and absf(p.z) < 0.85 and absf(p.y) < 0.8:
			got.append(e)
	if got.is_empty():
		return
	for e in get_tree().get_nodes_in_group("enemies"):   # wer dicht daneben geht, wird mit erwischt
		if e.hp > 0 and not e in got and not e.puppet and e.kind != "wraith" and e.global_position.distance_to(s.global_position) < (1.3 if s.id == "pit_trap" else 2.6):
			got.append(e)
	Net.send("trap", [s.cells[0], "fire"])
	_go()
	for e in got.slice(0, NET_MAX):
		var big: bool = e.is_in_group("bosses") or e.STATS[e.kind].get("heavy", false) or not e.leader.is_empty()
		var secs: float = HOLD[s.id] * (0.33 if big else 1.0)
		if e.engine == null:
			hold(e, secs, s.id == "net_trap", big)
			Net.send("held", [e.net_id, secs, s.id == "net_trap", big])
		if s.id == "pit_trap":
			e.take_damage(PIT_DAMAGE, true)
	take(got.size())


## Jede Auslösung nutzt die Falle etwas ab.
func take(_n: int) -> void:
	s.take_damage(s.max_hp * 0.08)


# ---------------------------------------------------------------- festsitzende Gegner
## Gegner steckt fest: in der Grube bis zur Brust im Boden, sonst unter einem Netz. Läuft bei allen (Bild), hält nur beim Host auf.
static func hold(e: Node3D, secs: float, in_net: bool, big := false) -> void:
	var old := e.get_node_or_null("Held")
	if old:
		old.free()
	var h := Node3D.new()
	h.name = "Held"
	h.set_script(load("res://scripts/held.gd"))
	h.left = secs
	h.tall = e.STATS[e.kind].height
	h.wide = e.STATS[e.kind].radius
	h.in_net = in_net
	h.sink = 0.0 if in_net else h.tall * (0.25 if big else 0.55)
	e.add_child(h)


# ---------------------------------------------------------------- rollende Stämme
static var _log_mesh: CylinderMesh


static func _log() -> MeshInstance3D:
	if _log_mesh == null:
		_log_mesh = CylinderMesh.new()
		_log_mesh.top_radius = LOG_R
		_log_mesh.bottom_radius = LOG_R * 1.08
		_log_mesh.height = LOG_LEN
		_log_mesh.radial_segments = 14
		var m := StandardMaterial3D.new()
		m.albedo_texture = preload("res://assets/textures/bark_oak.png")
		m.albedo_color = Color(0.85, 0.75, 0.65)
		m.uv1_scale = Vector3(2, 1.5, 1)
		m.roughness = 1.0
		_log_mesh.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = _log_mesh
	return mi


func _release() -> void:
	for i in LOGS:
		var n := Node3D.new()
		world.add_child(n)
		var mi := _log()
		mi.rotation.z = PI / 2
		n.add_child(mi)
		n.global_transform = Transform3D(s.global_transform.basis, s.global_transform * Vector3(0, 0.35 + i * 0.32, 0.45))
		var dir := s.global_transform.basis.z.rotated(Vector3.UP, (posmod(i * 37 + s.cells[0].x, 7) - 3) * 0.035)
		_logs.append({"n": n, "v": 4.5 + i * 0.35, "dir": dir, "wait": i * 0.14, "hit": {}, "rest": 0.0, "vy": 0.0})


func _roll(delta: float) -> void:
	for l in _logs.duplicate():
		var n: Node3D = l.n
		if l.wait > 0.0:
			l.wait -= delta
			continue
		var p := n.global_position
		if l.v <= 0.0:   # liegt still, versinkt später
			l.rest += delta
			if l.rest > 14.0:
				n.global_position.y -= delta * 0.25
				if l.rest > 16.0:
					n.queue_free()
					_logs.erase(l)
			continue
		var next: Vector3 = p + l.dir * l.v * delta
		var g: float = world.ground_y(next.x, next.z)
		var ahead: float = world.ground_y(p.x + l.dir.x * 0.7, p.z + l.dir.z * 0.7)
		var slope: float = clampf((world.ground_y(p.x, p.z) - ahead) / 0.7, -1.2, 1.2)
		l.v += (slope * 9.0 - 0.9 - (5.0 if world.water_level(next.x, next.z) > g + 0.2 else 0.0)) * delta
		l.v = minf(l.v, 14.0)
		var c := Vector3i(floori(next.x + l.dir.x * 0.3), floori(g + 0.3), floori(next.z + l.dir.z * 0.3))
		var st = world.structures.get(c)
		if st != null and is_instance_valid(st) and st != s and not st.id in ["path", "spikes", "pit_trap", "net_trap", "torch"]:
			if not Net.is_client():
				st.take_damage(l.v * 1.5)
			l.v = 0.0
		l.vy -= 14.0 * delta
		var y: float = p.y + l.vy * delta
		if y <= g + LOG_R:
			y = g + LOG_R
			l.vy = maxf((g + LOG_R - p.y) / maxf(delta, 0.001) * 0.3, 0.0) if g + LOG_R > p.y else 0.0
		n.global_position = Vector3(next.x, y, next.z)
		n.get_child(0).rotate_x(l.v * delta / LOG_R)
		if l.v < 0.4:
			l.v = 0.0
		if Net.is_client():
			continue
		for e in get_tree().get_nodes_in_group("enemies"):
			if e.hp <= 0 or l.hit.has(e.get_instance_id()) or e.kind == "wraith":
				continue
			var d: Vector3 = e.global_position - n.global_position
			var side: float = absf(d.dot(n.global_transform.basis.x))
			if side < LOG_LEN / 2.0 + 0.3 and absf(d.dot(l.dir)) < 0.35 + e.STATS[e.kind].radius and absf(d.y) < 1.4:
				l.hit[e.get_instance_id()] = true
				var big: bool = e.STATS[e.kind].get("heavy", false) or e.is_in_group("bosses") or e.engine != null
				e.knock = l.dir * l.v * (0.5 if big else 1.3)
				e.take_damage(l.v * LOG_DPV, true)
				Sfx.play("hit_wood", e.global_position + Vector3.UP * 0.5, -2.0, 0.15, 0.05)
				l.v *= 0.55 if big else 0.85


func _exit_tree() -> void:
	for l in _logs:
		if is_instance_valid(l.n):
			l.n.queue_free()


# ---------------------------------------------------------------- Aussehen
static var _cache := {}


## Netz aus Seil: gerechnetes Bild mit Löchern.
static func net_material() -> StandardMaterial3D:
	if not _cache.has("net"):
		var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
		for y in 128:
			for x in 128:
				var a := absf(fposmod((x + y) / 16.0, 1.0) - 0.5)   # schräge Maschen
				var b := absf(fposmod((x - y) / 16.0, 1.0) - 0.5)
				var k := maxf(a, b)
				var twist := 0.85 + 0.15 * sin((x if a > b else y) * 1.6)
				img.set_pixel(x, y, Color(0.62 * twist, 0.52 * twist, 0.36 * twist, 1.0 if k > 0.41 else 0.0))
		img.generate_mipmaps()
		var m := StandardMaterial3D.new()
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.35
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 1.0
		_cache.net = m
	return _cache.net


static func visual(root: Node3D, id: String, box: Callable, cyl: Callable) -> void:
	if id == "log_trap":
		return   # Modell log_rack.glb (world.gd)
	var cover := Node3D.new()
	cover.name = "Cover"
	root.add_child(cover)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	if id == "pit_trap":
		var q := PlaneMesh.new()
		q.size = Vector2.ONE * 1.8
		var hm := ShaderMaterial.new()
		hm.shader = preload("res://shaders/pit_hole.gdshader")
		q.material = hm
		var hole := MeshInstance3D.new()
		hole.name = "Hole"
		hole.mesh = q
		hole.position.y = 0.05
		hole.visible = false
		root.add_child(hole)
		for i in 26:   # Äste kreuz und quer, darauf Laub
			var len := rng.randf_range(1.3, 1.95)
			var st: MeshInstance3D = cyl.call(0.018, 0.03, len, Color(0.34, 0.25, 0.15).darkened(rng.randf() * 0.35), Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.05, 0.1), -0.85 + (i % 13) * 0.14))
			st.rotation = Vector3(0, (0.0 if i < 13 else PI / 2) + rng.randf_range(-0.2, 0.2), PI / 2)
			if i >= 13:
				st.position = Vector3(st.position.z, st.position.y + 0.03, st.position.x)
			cover.add_child(st)
		cover.add_child(_litter(rng, 110))
	else:
		var pm := PlaneMesh.new()
		pm.size = Vector2.ONE * 1.8
		pm.subdivide_width = 10
		pm.subdivide_depth = 10
		var am := ArrayMesh.new()
		var arr := pm.get_mesh_arrays()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in vs.size():
			vs[i].y = 0.05 + 0.035 * sin(vs[i].x * 7.0) * cos(vs[i].z * 6.0)
		arr[Mesh.ARRAY_VERTEX] = vs
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var nm := net_material().duplicate()
		nm.uv1_scale = Vector3(1.6, 1.6, 1)
		am.surface_set_material(0, nm)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		cover.add_child(mi)
		cover.add_child(_litter(rng, 45))
		for sx in [-1, 1]:
			for sz in [-1, 1]:   # Pflöcke mit Seilwicklung
				var peg: Node3D = cyl.call(0.03, 0.045, 0.42, Color(0.4, 0.29, 0.17), Vector3(sx * 0.92, 0.16, sz * 0.92))
				peg.rotation = Vector3(sz * 0.25, 0, -sx * 0.25)
				root.add_child(peg)
				root.add_child(cyl.call(0.055, 0.055, 0.06, Color(0.66, 0.56, 0.38), Vector3(sx * 0.91, 0.2, sz * 0.91)))


## Laub zum Tarnen: ein Netz aus kleinen liegenden Blättern.
static func _litter(rng: RandomNumberGenerator, n: int) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var c := Vector3(rng.randf_range(-0.88, 0.88), rng.randf_range(0.1, 0.16), rng.randf_range(-0.88, 0.88))
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))
		var col: Color = [Color(0.42, 0.27, 0.1), Color(0.32, 0.22, 0.1), Color(0.28, 0.32, 0.12), Color(0.5, 0.36, 0.14)][i % 4]
		var r := rng.randf_range(0.06, 0.11)
		var pts := [Vector3(0, 0, -r * 1.5), Vector3(r * 0.7, 0.01, 0), Vector3(0, 0, r * 1.5), Vector3(-r * 0.7, 0.01, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.set_normal(b * Vector3.UP)
			st.add_vertex(c + b * pts[k])
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	return mi
