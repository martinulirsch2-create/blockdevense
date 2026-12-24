extends Node3D
## Das Signalfeuer wächst mit jeder Gabe: anfangs ein halb eingestürzter Turm mit einer kleinen Glut im Schutt, dann Lage um
## Lage höher (mossy.gdshader "stand"), eingerüstet, bis der Eisenkorb auf der Turmplatte sitzt und das Feuer weit ins Land leuchtet.
## Kein eigener Speicherwert: Aufträge und Abende mit Brennstoff.
## shortcut: die letzten Aufträge zählt jeder Spieler selbst, im Mehrspieler kann der Turm beim Mitspieler also etwas niedriger wirken.

const Small := preload("res://scripts/small_look.gd")
const Fx := preload("res://scripts/fx.gd")
const Deco := preload("res://scripts/biome_deco.gd")
const NIGHTS := 12        # so viele Abende mit Brennstoff bis zur vollen Höhe
const H := 7.15           # Mauerwerk ohne Korb (tools/split_beacon.py)
const LOW := 2.0          # so hoch steht die Ruine noch
const RIM := 44           # Steine auf der Abbruchkante
const LOGS := 26          # Brennholz neben der Pforte

var totem: Node3D
var tower: Node3D
var basket: Node3D
var stone: ShaderMaterial
var rim: MultiMeshInstance3D
var core: Node3D          # Schutt im Turm, darauf steht der Korb
var rubble: MultiMeshInstance3D
var wood: MultiMeshInstance3D
var scaffold: MeshInstance3D
var smoke: CPUParticles3D
var halo: Sprite3D        # Schein ums Feuer, damit man es nachts von weitem sieht
var hatch: OmniLight3D    # Glut hinter der Pforte
var g := -1.0             # zuletzt gezeigte Größe (0 bis 1)
var shown := 0.0
var _drawn := -1.0
var _tick := 0.0
var _far := {}            # Halbmesser des Turms je Höhe (0,25 m)


func size() -> float:
	return clampf(0.5 * totem.stage / totem.quests.size() + 0.5 * totem.world.story.given / NIGHTS, 0.0, 1.0)


func _ready() -> void:
	tower = load("res://assets/models/beacon_tower.glb").instantiate()
	totem.world.mossy(tower, 0.5, Color(0.88, 0.83, 0.76))
	tower.set_meta("far_view", true)
	totem.body.add_child(tower)
	var wall := tower.find_child("Turm*", true, false) as MeshInstance3D
	basket = tower.find_child("Korb*", true, false)
	basket.material_override.set_shader_parameter("moss", 0.0)
	basket.material_override.set_shader_parameter("tint", Color(0.75, 0.62, 0.52))
	stone = wall.material_override
	for v in wall.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var k := roundi(v.y * 4.0)
		_far[k] = maxf(_far.get(k, 0.0), Vector2(v.x, v.z).length())
	var rock := Deco._mat(Color(0.3, 0.28, 0.25))
	rim = _stones(RIM * 2, rock, Small.boulder(5, 0.4, 0.62))
	totem.body.add_child(rim)
	core = Node3D.new()
	totem.body.add_child(core)
	var heap := _stones(34, rock, Small.boulder(3, 0.36, 0.6))
	for i in 34:   # flacher Schutthügel, dicht genug, dass man nicht in den hohlen Turm sieht
		var r := sqrt((i + 0.5) / 34.0)
		heap.multimesh.set_instance_transform(i, _lump(i, Vector3(cos(i * 2.4) * r, -0.1 - 0.12 * r, sin(i * 2.4) * r), 0.3))
	core.add_child(heap)
	rubble = _stones(26, rock, Small.boulder(3, 0.34, 0.6))
	add_child(rubble)
	for i in 26:
		var a := fposmod(i * 2.4, TAU)
		if sin(a) > 0.55:   # vor der Pforte bleibt frei
			a += PI
		var r := 1.95 + 0.9 * fposmod(i * 0.37, 1.0)
		var s := 0.42 if i % 5 == 0 else 0.14 + 0.13 * fposmod(i * 0.61, 1.0)
		rubble.multimesh.set_instance_transform(i, _lump(i, Vector3(cos(a) * r, s * 0.2, sin(a) * r), s))
	_make_wood()
	scaffold = MeshInstance3D.new()
	scaffold.material_override = Deco._mat(Color(0.27, 0.25, 0.21), "bark")
	scaffold.visibility_range_end = 160.0
	totem.body.add_child(scaffold)
	smoke = _make_smoke()
	totem.body.add_child(smoke)
	var soft := Gradient.new()
	soft.offsets = PackedFloat32Array([0.0, 0.12, 0.3, 0.6, 1.0])
	soft.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.25), Color(1, 1, 1, 0.06), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = soft
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 128
	tex.height = 128
	halo = totem._glow(14.0, Color(1.0, 0.5, 0.16, 0.0), tex)
	halo.set_meta("far_view", true)
	totem.body.add_child(halo)
	hatch = OmniLight3D.new()
	hatch.light_color = Color(1.0, 0.45, 0.12)
	hatch.omni_range = 4.0
	hatch.position = Vector3(0, 0.7, 1.9)
	totem.add_child(hatch)
	totem.decay = -1.0


func _stones(n: int, mat: Material, mesh: Mesh) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.visibility_range_end = 160.0
	return mi


static func _lump(i: int, at: Vector3, s: float) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(i * 1.7, i * 2.9, i * 0.8)).scaled_local(Vector3(1.0, 0.75, 0.88) * s), at)


## Gestapelte Scheite links der Pforte.
func _make_wood() -> void:
	var m := Small.lathe([[0.0, 0.0], [0.085, 0.004], [0.095, 0.4], [0.088, 0.85], [0.0, 0.854]], 8, 0.008, 0.04, 3.0)
	wood = _stones(LOGS, Deco._mat(Color(0.3, 0.27, 0.22), "bark"), m)
	wood.visibility_range_end = 60.0
	add_child(wood)
	var i := 0
	var row := 0
	while i < LOGS:
		var n := 7 - row
		for q in n:
			if i >= LOGS:
				break
			var at := Vector3(-1.05 - 0.19 * (q + row * 0.5), 0.09 + row * 0.165, 1.72 + 0.03 * sin(i * 4.0))
			wood.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.RIGHT, PI / 2) * Basis(Vector3.UP, i * 1.3), at).rotated_local(Vector3.FORWARD, 0.03 * sin(i * 2.0)))
			i += 1
		row += 1


## Rauchfahne: bei Tag dünn, nachts dichter; zieht mit dem Wind weg und löst sich auf.
func _make_smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.set_meta("far_view", true)
	p.amount = 80
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.local_coords = true
	p.direction = Vector3.UP
	p.spread = 7.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.35
	p.initial_velocity_min = 1.1
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0.16, 0.05, 0.07)
	p.scale_amount_min = 1.0
	p.scale_amount_max = 1.7
	p.color_ramp = Fx._ramp([Color(0.3, 0.28, 0.26, 0.0), Color(0.36, 0.35, 0.34, 0.3), Color(0.48, 0.48, 0.49, 0.16), Color(0.55, 0.55, 0.57, 0.0)])
	p.mesh = Fx._soft_quad(2.0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Fx.smoky(p)
	return p


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.5
		var now := size()
		if not is_equal_approx(now, g):
			if g < 0.0:
				shown = now
			g = now
	shown = move_toward(shown, g, delta * 0.05)   # wächst sichtbar, statt aufzuspringen
	if absf(shown - _drawn) > 0.002 or (shown == g and _drawn != g):
		_drawn = shown
		_build(shown)
	var pyre: Node = totem.world.pyre
	var out: bool = totem.world.story.ending == "burn"
	var glow: float = pyre.level() * (0.35 if out else 1.0)
	var blaze: float = 1.0 + 0.5 * smoothstep(0.0, 3.0, totem.flare_t) + 0.35 * smoothstep(0.0, 1.0, totem.vision_t)
	pyre.fire = lerpf(0.42, 1.0, shown) * blaze * (1.4 if totem.world.story.ending == "feed" else 1.0) * (0.45 if out else 1.0)
	halo.position.y = totem.fire_y + 1.0
	halo.scale = Vector3.ONE * (0.5 + 0.5 * pyre.fire)
	halo.modulate.a = 0.4 * glow * (1.0 if totem.world.is_night else 0.3) * (0.92 + 0.08 * sin(totem.t * 6.0))
	smoke.emitting = totem.is_alive() and (glow > 0.05 or totem.stage > 0)
	hatch.light_energy = glow * (0.8 + 0.12 * sin(totem.t * 7.0))
	var l: OmniLight3D = totem.world.fire_light
	l.omni_range = lerpf(13.0, 26.0, shown) * (1.0 + 0.25 * (blaze - 1.0))


## Obere Abbruchkante in Richtung a (Winkel im Modell): dieselbe Rechnung steht in mossy.gdshader (edge).
static func _edge(cut: float, a: float) -> float:
	return cut + 0.55 * sin(a + 1.0) + 0.24 * sin(3.0 * a + 2.0) + 0.1 * sin(7.0 * a)


func _radius(y: float) -> float:
	if y < 2.7:   # zwischen den Strebepfeilern liegt die Wand weiter innen
		return 1.42
	return _far.get(clampi(roundi(y * 4.0), 0, roundi(H * 4.0)), 1.3)


func _build(k: float) -> void:
	var full := k > 0.97
	var cut := lerpf(LOW, H + 0.2, k)
	stone.set_shader_parameter("stand", 1000.0 if full else cut)
	var d := 1.0 - smoothstep(0.0, 0.4, k)
	totem.decay = d
	stone.set_shader_parameter("ruin", d * 0.85)
	stone.set_shader_parameter("moss", 0.35 + 0.4 * d)
	stone.set_shader_parameter("moss_tint", Vector3(1.0, 1.0, 0.7).lerp(Vector3(0.85, 0.78, 0.5), d))
	var mm := rim.multimesh
	rim.visible = not full
	for i in RIM * 2:
		var a := TAU * i / RIM + 0.05 * sin(i * 5.0)
		var inner := i >= RIM
		var y := minf(_edge(cut, a), H) - (0.34 if inner else 0.13)
		var s := 0.19 + 0.05 * sin(i * 3.7)
		mm.set_instance_transform(i, _lump(i, Vector3(cos(a), 0, sin(a)) * (_radius(y) - (0.42 if inner else 0.16)) + Vector3.UP * y, s * (1.25 if inner else 1.0)))
	var top := minf(cut - 0.62, H - 0.3)   # Schutt reicht bis knapp unter die Kante, damit die Glut geschützt liegt
	core.position.y = top
	var r := _radius(top) - 0.2
	core.scale = Vector3(r, 1.0, r)
	core.visible = not full
	# der Korb liegt anfangs schief im Schutt und richtet sich mit dem Bau auf
	var seat := H - 0.035 if full else top + 0.06
	basket.position.y = seat
	basket.rotation = Vector3(0.1, 0.0, -0.16) * d
	var fire_y := seat + 0.08
	totem.world.pyre.lift(fire_y)
	totem.world.fire_light.position.y = fire_y + 1.5
	smoke.position.y = fire_y + 1.3
	smoke.scale = Vector3.ONE * lerpf(0.7, 1.25, k)
	totem.fire_y = fire_y
	rubble.multimesh.visible_instance_count = ceili(26 * (1.0 - smoothstep(0.1, 0.8, k)))
	wood.multimesh.visible_instance_count = int(LOGS * smoothstep(0.0, 0.7, k))
	scaffold.visible = k > 0.04 and k < 0.97
	if scaffold.visible:
		_make_scaffold(cut)


## Gerüst aus Stangen und Bohlen rings um den Turm, wächst mit der Mauer.
func _make_scaffold(cut: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 7
	var top := minf(cut + 1.0, H + 0.9)
	var floors := []
	var y := 1.7
	while y < cut + 0.3:
		floors.append(y)
		y += 1.7
	var at := func(i: int, h: float, out: float) -> Vector3:
		var a := TAU * (i + 0.5) / N + PI / 2   # Pforte (+z) liegt zwischen zwei Stangen
		return Vector3(cos(a), 0, sin(a)) * (lerpf(2.05, 1.95, h / H) + out) + Vector3.UP * h
	for i in N:
		_pole(st, at.call(i, -0.1, 0.0), at.call(i, top - 0.25 * (i % 3), 0.0), 0.05)
		for f in floors:
			_pole(st, at.call(i, f, 0.04), at.call(i + 1, f, 0.04), 0.035)
			var a := TAU * (i + 0.5) / N + PI / 2
			_pole(st, at.call(i, f - 0.05, 0.14), Vector3(cos(a), 0, sin(a)) * (_radius(f) - 0.08) + Vector3.UP * (f - 0.05), 0.035)
			if (i + int(f)) % 3 == 0:
				_pole(st, at.call(i, f - 1.6, 0.05), at.call(i + 1, f - 0.05, 0.05), 0.028)
			for q in 3:   # Bohlen
				var o := -0.1 - 0.17 * q
				var p0: Vector3 = at.call(i, f + 0.045, o)
				var p1: Vector3 = at.call(i + 1, f + 0.045, o)
				_plank(st, p0 + (p0 - p1) * 0.04, p1 + (p1 - p0) * 0.04 + Vector3.UP * 0.015 * (i % 2), 0.15)
	for f in floors:   # Leiter je Boden
		var i := floors.find(f) * 2 + 2
		var a0: Vector3 = (at.call(i, f - 1.65, 0.28) as Vector3).lerp(at.call(i + 1, f - 1.65, 0.28), 0.35)
		var a1: Vector3 = (at.call(i, f + 0.5, 0.1) as Vector3).lerp(at.call(i + 1, f + 0.5, 0.1), 0.35)
		var side: Vector3 = ((at.call(i + 1, f, 0.0) as Vector3) - at.call(i, f, 0.0)).normalized() * 0.2
		_pole(st, a0 - side, a1 - side, 0.028)
		_pole(st, a0 + side, a1 + side, 0.028)
		for q in 7:
			var c := a0.lerp(a1, (q + 0.6) / 7.6)
			_pole(st, c - side * 1.1, c + side * 1.1, 0.018)
	st.generate_normals()
	scaffold.mesh = st.commit()


static func _pole(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	const N := 7
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := ax.cross(u)
	st.set_smooth_group(0)
	for i in N:
		var d0 := (u * cos(TAU * i / N) + v * sin(TAU * i / N)) * r
		var d1 := (u * cos(TAU * (i + 1) / N) + v * sin(TAU * (i + 1) / N)) * r
		for p in [a + d0, b + d0 * 0.85, b + d1 * 0.85, a + d0, b + d1 * 0.85, a + d1]:
			st.add_vertex(p)
	st.set_smooth_group(-1)
	for i in N:
		var d0 := (u * cos(TAU * i / N) + v * sin(TAU * i / N)) * r
		var d1 := (u * cos(TAU * (i + 1) / N) + v * sin(TAU * (i + 1) / N)) * r
		for p in [a, a + d0, a + d1, b, b + d1 * 0.85, b + d0 * 0.85]:
			st.add_vertex(p)


static func _plank(st: SurfaceTool, a: Vector3, b: Vector3, w: float) -> void:
	var side := (b - a).cross(Vector3.UP).normalized() * w * 0.5
	var up := Vector3.UP * 0.035
	st.set_smooth_group(-1)
	var c := [a - side, a + side, b + side, b - side, a - side + up, a + side + up, b + side + up, b - side + up]
	for f in [[4, 5, 6, 7], [3, 2, 1, 0], [0, 1, 5, 4], [2, 3, 7, 6], [1, 2, 6, 5], [3, 0, 4, 7]]:
		for q in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(c[f[q]])
