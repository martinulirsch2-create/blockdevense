extends Node3D
## Seit 24. Dez 2026 ausgeblendet: das Totem ist ein Signalfeuer (beacon_look.gd). Bleibt für eine mögliche Rückkehr liegen.
## Das Totem wächst mit jeder Gabe: Runen im Stein beginnen zu leuchten, im Moos gehen Blüten auf,
## und Ranken breiten sich vom Fuß über den Boden ins Dorf aus. Kein eigener Speicherwert: Aufträge und Opferabende.
## Anfangs ist es verfallen: schief, rissig, abgebröckelt, von dürrem Gestrüpp überwuchert. Mit den ersten Gaben richtet es sich auf.
## shortcut: die letzten Aufträge zählt jeder Spieler selbst, im Mehrspieler kann das Totem beim Mitspieler also etwas kleiner wirken.

const RUNES := 14
const BLOOMS := 110
const NIGHTS := 12        # so viele Opferabende bis zur vollen Größe
const REACH := 6.0        # so weit kommen die Ranken (m), höchstens bis zur Baulinie (world.SAFE_ZONE)
const RUNE_COL := Color(0.45, 1.0, 0.5)
const PETALS := [Color(0.95, 0.93, 0.88), Color(0.93, 0.6, 0.72), Color(0.98, 0.83, 0.35), Color(0.62, 0.68, 0.98)]

var totem: Node3D
var runes: Array[Node3D] = []
var rune_mat: StandardMaterial3D
var halo_mat: StandardMaterial3D
var blooms: MultiMeshInstance3D
var vines: MeshInstance3D
var vine_mat: ShaderMaterial
var scrub: ShaderMaterial          # dürre Ranken an der Säule
var rubble: MultiMeshInstance3D    # abgebrochene Brocken am Fuß
var _stone: Array[ShaderMaterial] = []
var _moss: StandardMaterial3D
var g := -1.0             # zuletzt gezeigte Größe (0 bis 1)
var shown := 0.0
var _tick := 0.0


func size() -> float:
	return clampf(0.5 * totem.stage / totem.quests.size() + 0.5 * totem.world.story.given / NIGHTS, 0.0, 1.0)


func _ready() -> void:
	_make_runes()
	_make_blooms()
	_make_ruin()


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.5
		var now := size()
		if not is_equal_approx(now, g):
			_grown(now)
	shown = move_toward(shown, g, delta * 0.06)   # wächst sichtbar, statt aufzuspringen
	if vine_mat:
		vine_mat.set_shader_parameter("grow", _length(shown))
	blooms.multimesh.visible_instance_count = int(shown * BLOOMS)
	var d := 1.0 - smoothstep(0.0, 0.4, shown)
	if not is_equal_approx(d, totem.decay):
		_decay(d)
	var end: String = totem.world.story.ending
	var c := Color(1.0, 0.15, 0.08) if end == "feed" else RUNE_COL
	var a := (0.0 if end == "burn" or not totem.is_alive() else 1.0) * (0.75 + 0.25 * sin(totem.t * 1.3)) * (1.8 if totem.vision_t > 0.0 else 1.0)
	var night: float = 1.0 if totem.world.is_night else 0.6
	rune_mat.albedo_color = c * a * night * 1.6
	halo_mat.albedo_color = c * a * night * 0.35


func _length(k: float) -> float:
	return 0.0 if k <= 0.0 else 1.5 + REACH * k


func _grown(now: float) -> void:
	var first := g < 0.0
	g = now
	if first:
		shown = now
	if now > 0.0:
		_make_vines()   # neu verlegen: inzwischen kann gegraben oder gebaut worden sein
	var lit := ceili(now * RUNES)
	for i in RUNES:
		if i < lit and not runes[i].visible:
			runes[i].visible = true
			if not first:
				runes[i].scale = Vector3.ONE * 0.05
				create_tween().tween_property(runes[i], "scale", Vector3.ONE, 1.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT).set_delay(0.3 * i / RUNES)


func _add_mat(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## Runen rund um die Säule, von unten nach oben; die Vorderseite mit Gesicht und Kreisen bleibt frei.
func _make_runes() -> void:
	var atlas := Image.create(32 * 7, 48, false, Image.FORMAT_RGBA8)
	for i in 7:
		atlas.blit_rect(totem._rune(i).get_image(), Rect2i(0, 0, 32, 48), Vector2i(32 * i, 0))
	atlas.resize(32 * 7 * 3, 48 * 3, Image.INTERPOLATE_CUBIC)
	atlas.generate_mipmaps()
	rune_mat = _add_mat(ImageTexture.create_from_image(atlas))
	halo_mat = _add_mat(totem.TorchFlame.soft_dot())
	for i in RUNES:
		var a := 0.95 + fposmod(i * 2.4, TAU - 1.9)
		var y := 1.15 + 3.2 * i / (RUNES - 1.0)
		var n := Node3D.new()
		n.position = Vector3(sin(a), 0, cos(a)) * 0.715 + Vector3.UP * y
		n.rotation.y = a
		n.visible = false
		totem.body.add_child(n)
		for part in [[Vector2(0.32, 0.48), rune_mat, 0.0], [Vector2(0.95, 1.15), halo_mat, 0.03]]:
			var mi := MeshInstance3D.new()
			mi.mesh = _curved(part[0], 0.715, i % 7 if part[1] == rune_mat else -1)
			mi.material_override = part[1]
			mi.position.z = part[2]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 90.0
			n.add_child(mi)
		runes.append(n)


## Rechteck, das sich um die Säule legt.
func _curved(size2: Vector2, r: float, tile: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		for q in [[0, 0], [0, 1], [1, 0], [1, 0], [0, 1], [1, 1]]:
			var u: float = (i + q[0]) / 8.0
			var an := (u - 0.5) * size2.x / r
			st.set_uv(Vector2((tile + u) / 7.0 if tile >= 0 else u, q[1]))
			st.set_normal(Vector3(sin(an), 0, cos(an)))
			st.add_vertex(Vector3(sin(an) * r, (0.5 - q[1]) * size2.y, cos(an) * r - r))
	return st.commit()


## Kleine Blüte: fünf Blätter um eine gelbe Mitte (Halbmesser 1).
static func _flower(st: SurfaceTool, xf: Transform3D, col: Color, custom: Callable) -> void:
	for i in 5:
		var a := TAU * i / 5.0
		var pts := [Vector3(0, 0.05, 0)]
		for p in [[-0.42, 0.65], [-0.2, 1.0], [0.2, 1.0], [0.42, 0.65]]:
			pts.append(Vector3(sin(a + p[0]) * p[1], 0.12 + 0.2 * p[1], cos(a + p[0]) * p[1]))
		for q in 3:
			for v in [pts[0], pts[q + 2], pts[q + 1]]:
				st.set_uv(Vector2(-1, -1))
				st.set_color(Color(col.darkened(0.25 * (1.0 - v.length())), 1.0))
				st.set_normal((xf.basis * Vector3(v.x * 0.3, 1.0, v.z * 0.3)).normalized())
				custom.call(xf * v)
				st.add_vertex(xf * v)
	for i in 6:
		for v in [Vector3(0, 0.3, 0), Vector3(sin(TAU * (i + 1) / 6.0) * 0.26, 0.14, cos(TAU * (i + 1) / 6.0) * 0.26), Vector3(sin(TAU * i / 6.0) * 0.26, 0.14, cos(TAU * i / 6.0) * 0.26)]:
			st.set_uv(Vector2(-1, -1))
			st.set_color(Color(0.95, 0.7, 0.15, 1.0))
			st.set_normal(xf.basis.y.normalized())
			custom.call(xf * v)
			st.add_vertex(xf * v)


## Blüten sitzen auf dem Moos des Modells: Orte und Richtungen aus dessen Netz.
func _make_blooms() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_flower(st, Transform3D(), Color.WHITE, func(_v): pass)
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.8
	m.backlight_enabled = true
	m.backlight = Color(0.35, 0.35, 0.35)
	mesh.surface_set_material(0, m)
	var moss := totem.find_child("Moos*", true, false) as MeshInstance3D
	var arr := moss.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var to: Transform3D = totem.global_transform.affine_inverse() * moss.global_transform
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = BLOOMS
	var n := 0
	var used: Array[Vector3] = []
	for attempt in 4000:
		if n >= BLOOMS:
			break
		var i := rng.randi() % vs.size()
		var p := to * vs[i]
		var up := (to.basis * ns[i]).normalized()
		if up.y < 0.15 or p.y < 0.12 or Vector2(p.x, p.z).length() < 0.5 or used.any(func(o): return o.distance_squared_to(p) < 0.02):
			continue
		used.append(p)
		var y := up.lerp(Vector3.UP, 0.25).normalized()
		var x := y.cross(Vector3(cos(n), 0.1, sin(n))).normalized()
		mm.set_instance_transform(n, Transform3D(Basis(x, y, x.cross(y)).scaled(Vector3.ONE * rng.randf_range(0.055, 0.095)), p + up * 0.012))
		mm.set_instance_color(n, PETALS[rng.randi() % 4])
		n += 1
	mm.custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 7, 4))   # sonst zählt ein leeres Netz als unsichtbar
	mm.visible_instance_count = 0
	blooms = MultiMeshInstance3D.new()
	blooms.multimesh = mm
	blooms.visibility_range_end = 60.0
	blooms.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	totem.body.add_child(blooms)


## Verfall 1 bis 0: Neigung, Risse, dürres Moos, Gestrüpp und Brocken.
func _decay(d: float) -> void:
	totem.decay = d
	totem.body.rotation = Vector3(-0.045, 0.0, 0.075) * d
	totem.body.position.y = -0.16 * d
	for m in _stone:
		m.set_shader_parameter("ruin", d)
		m.set_shader_parameter("moss_tint", Vector3(1.15, 1.2, 0.85).lerp(Vector3(0.95, 0.76, 0.46), d))
	_moss.albedo_color = Color(1.25, 1.3, 0.9).lerp(Color(0.95, 0.76, 0.46), d)   # dürr statt saftig
	scrub.set_shader_parameter("grow", 7.0 * d)
	rubble.multimesh.visible_instance_count = ceili(rubble.multimesh.instance_count * d)


func _make_ruin() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	# Halbmesser der Säule je Richtung und Höhe aus dem Netz, damit das Gestrüpp aufliegt
	const DIRS := 36
	const ROW := 0.16
	var far := {}
	for mi: MeshInstance3D in totem.body.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override is ShaderMaterial and mi.material_override.shader.resource_path.ends_with("mossy.gdshader"):
			_stone.append(mi.material_override)
		elif mi.name.begins_with("Moos"):
			_moss = mi.material_override
		else:
			continue
		var to: Transform3D = totem.body.global_transform.affine_inverse() * mi.global_transform
		for v in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var p: Vector3 = to * v
			var k := Vector2i(posmod(roundi(atan2(p.z, p.x) / TAU * DIRS), DIRS), roundi(p.y / ROW))
			far[k] = maxf(far.get(k, 0.0), Vector2(p.x, p.z).length())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for i in 13:
		var a := TAU * i / 13.0 + rng.randf_range(-0.15, 0.15)
		var y := 0.35
		var top := rng.randf_range(1.6, 4.9)
		var lean := rng.randf_range(-0.5, 0.5)
		var way := 0.0
		var r := 1.0
		var prev: Array = []
		var thick := rng.randf_range(0.018, 0.034)
		while y < top:
			var k := Vector2i(posmod(roundi(a / TAU * DIRS), DIRS), roundi(y / ROW))
			var want := 0.0
			for q in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1)]:
				want = maxf(want, far.get(Vector2i(posmod(k.x + q.x, DIRS), k.y + q.y), 0.0))
			if want <= 0.0:
				break
			r = lerpf(r, want + 0.015, 0.55)
			var out := Vector3(cos(a), 0, sin(a))
			var c := out * r + Vector3.UP * y
			var side := out.cross(Vector3.UP)
			var tr := thick * (1.0 - 0.7 * y / top)
			var ring: Array = []
			for q in 5:
				ring.append(c + (side * cos(TAU * q / 5.0) + out * sin(TAU * q / 5.0)) * tr)
			if not prev.is_empty():
				for q in 5:
					var w := (q + 1) % 5
					for v in [[prev[1][q], prev[0]], [ring[q], c], [prev[1][w], prev[0]], [prev[1][w], prev[0]], [ring[q], c], [ring[w], c]]:
						st.set_uv(Vector2(-1, -1))
						st.set_color(Color(0.3, 0.24, 0.17, 0.0))
						st.set_normal((v[0] - v[1]).normalized())
						_custom(st, v[0] - v[1], way)
						st.add_vertex(v[0])
				if rng.randf() < 0.3:
					_leaf(st, rng, c + out * 0.02, Vector3.DOWN, (side * (1.0 if rng.randf() < 0.5 else -1.0) + Vector3.DOWN * 0.8).normalized(), way)
			prev = [c, ring]
			lean = clampf(lean + rng.randf_range(-0.35, 0.35), -0.8, 0.8)
			a += lean * 0.1
			y += 0.1
			way += 0.12
	scrub = ShaderMaterial.new()
	scrub.shader = preload("res://shaders/vines.gdshader")
	scrub.set_shader_parameter("dead", 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = scrub
	mi.visibility_range_end = 70.0
	totem.body.add_child(mi)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = preload("res://scripts/small_look.gd").boulder(3, 0.34, 0.6)
	mm.instance_count = 26
	for i in mm.instance_count:
		var a := rng.randf() * TAU
		var big := i < 6
		var r := rng.randf_range(1.35, 1.75) if big else rng.randf_range(1.3, 2.9)
		var s := rng.randf_range(0.42, 0.62) if big else rng.randf_range(0.1, 0.28)
		if big and sin(a) > 0.75:   # vor dem Gesicht liegt der Wellenlohn
			a += PI
		mm.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(rng.randf() * 3.0, rng.randf() * TAU, rng.randf() * 3.0)).scaled_local(Vector3(1.0, 0.75, 0.85) * s), Vector3(cos(a) * r, s * 0.18, sin(a) * r)))
	rubble = MultiMeshInstance3D.new()
	rubble.multimesh = mm
	rubble.material_override = preload("res://scripts/biome_deco.gd")._mat(Color(0.24, 0.21, 0.18))
	rubble.visibility_range_end = 70.0
	add_child(rubble)
	totem.decay = -1.0


func _make_vines() -> void:
	if vines == null:
		vine_mat = ShaderMaterial.new()
		vine_mat.shader = preload("res://shaders/vines.gdshader")
		vines = MeshInstance3D.new()
		vines.material_override = vine_mat
		vines.visibility_range_end = 90.0
		vines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(vines)
	vine_mat.set_shader_parameter("dead", 1.0 if totem.world.story.ending == "burn" else 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = totem.world.world_seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for i in 11:
		_vine(st, rng, Vector2.from_angle(TAU * i / 11.0 + rng.randf_range(-0.2, 0.2)) * 0.95, TAU * i / 11.0, 0.0, 1.5 + REACH, 0.034)
	vines.mesh = st.commit()


## Eine Ranke am Boden entlang: Stängel, Blätter zu beiden Seiten, hier und da eine Blüte, ab und zu ein Seitentrieb.
func _vine(st: SurfaceTool, rng: RandomNumberGenerator, at: Vector2, dir: float, way: float, until: float, thick: float) -> void:
	const STEP := 0.16
	var bend := 0.0
	var prev: Array = []
	var last := INF
	var phase := rng.randf() * TAU
	var edge: float = totem.world.SAFE_ZONE - 0.25   # nie über die Baulinie hinaus
	while way < until and maxf(absf(totem.global_position.x + at.x), absf(totem.global_position.z + at.y)) < edge:
		var y: float = totem.world.ground_y(totem.global_position.x + at.x, totem.global_position.z + at.y) - totem.global_position.y
		if last != INF and absf(y - last) > 0.5:   # Kante oder Grube: hier endet sie
			return
		last = y
		var r := thick * (1.0 - 0.7 * way / until)
		var c := Vector3(at.x, y + r * 0.6 + 0.012 * (1.0 + sin(way * 5.0 + phase)), at.y)
		var side := Vector3(-sin(dir), 0, cos(dir))
		var ring: Array = []
		for q in 5:
			ring.append(c + (side * cos(TAU * q / 5.0) + Vector3.UP * sin(TAU * q / 5.0)) * r)
		if not prev.is_empty():
			for q in 5:
				var w := (q + 1) % 5
				for v in [[prev[1][q], prev[0]], [ring[q], c], [prev[1][w], prev[0]], [prev[1][w], prev[0]], [ring[q], c], [ring[w], c]]:
					st.set_uv(Vector2(-1, -1))
					st.set_color(Color(0.27, 0.24, 0.12, 0.0))
					st.set_normal((v[0] - v[1]).normalized())
					_custom(st, v[0] - v[1], way)
					st.add_vertex(v[0])
			for s in [-1.0, 1.0]:
				if rng.randf() < 0.72:
					_leaf(st, rng, c, Vector3(cos(dir), 0, sin(dir)), side * s, way)
			if way > 1.0 and rng.randf() < 0.07:
				var col: Color = PETALS[rng.randi() % 4]
				var base := c + side * rng.randf_range(-0.05, 0.05)
				var xf := Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))).scaled(Vector3.ONE * rng.randf_range(0.045, 0.07)), base + Vector3.UP * 0.05)
				var d := way
				_flower(st, xf, col, func(v): _custom(st, v - base, d))
			if thick > 0.03 and way > 2.0 and rng.randf() < 0.05:
				_vine(st, rng, at, dir + (0.8 if rng.randf() < 0.5 else -0.8), way, minf(until, way + rng.randf_range(1.5, 4.0)), thick * 0.65)
		prev = [c, ring]
		bend = clampf(bend + rng.randf_range(-0.12, 0.12), -0.22, 0.22)
		dir += bend
		dir = lerp_angle(dir, at.angle(), 0.15)   # im Großen weg vom Totem
		at += Vector2.from_angle(dir) * STEP
		way += STEP


func _custom(st: SurfaceTool, off: Vector3, way: float) -> void:
	st.set_custom(0, Color(off.x, off.y, off.z, way))


## Efeublatt: geknicktes Viereck, den gelappten Umriss und die Adern zeichnet der Shader (UV, Grundseite unten).
func _leaf(st: SurfaceTool, rng: RandomNumberGenerator, c: Vector3, fwd: Vector3, out: Vector3, way: float) -> void:
	var d := (out + fwd * rng.randf_range(-0.2, 0.9)).normalized()
	var w := d.cross(Vector3.UP)
	var s := rng.randf_range(0.13, 0.25)
	var col := Color(0.12, 0.28, 0.07).lerp(Color(0.27, 0.43, 0.13), rng.randf())
	var b := c + Vector3.UP * rng.randf_range(0.015, 0.06)
	var lift := rng.randf_range(0.1, 0.45)
	var tilt := rng.randf_range(-0.2, 0.2)
	for sx in [-1, 1]:
		for z in 2:
			for q in [[0, 0], [1, 0], [0, 1], [0, 1], [1, 0], [1, 1]]:
				var u := Vector2(sx * q[0] * 0.5, (z + q[1]) * 0.5)
				var v := b + (w * u.x + d * u.y + Vector3.UP * (absf(u.x) * 0.3 + u.x * tilt + lift * u.y * (1.0 - 0.75 * u.y))) * s
				st.set_uv(Vector2(u.x + 0.5, u.y))
				st.set_color(Color(col, 1.0))
				st.set_normal((Vector3.UP - w * sx * 0.3 - d * lift * (1.0 - 1.5 * u.y)).normalized())
				_custom(st, v - c, way)
				st.add_vertex(v)
