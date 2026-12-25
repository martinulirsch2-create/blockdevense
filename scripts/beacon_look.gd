extends Node3D
## Das Signalfeuer wächst mit jeder Gabe, Stufe um Stufe: eine Feuerstelle, wenig größer als ein Lagerfeuer, ein gemauerter
## Feuerkranz, ein Balkengestell mit Eisenkorb, ein hohes Gestell auf Steinsockel und als Letztes der Steinturm.
## Kein eigener Speicherwert: Aufträge und Abende mit Brennstoff.
## shortcut: die letzten Aufträge zählt jeder Spieler selbst, im Mehrspieler kann das Feuer beim Mitspieler also eine Stufe kleiner wirken.

const Small := preload("res://scripts/small_look.gd")
const Fx := preload("res://scripts/fx.gd")
const Logs := preload("res://scripts/log_look.gd")
const Deco := preload("res://scripts/biome_deco.gd")
const NIGHTS := 6         # so viele Abende mit Brennstoff bis zum Steinturm
const H := 7.15           # Mauerwerk ohne Korb (tools/split_beacon.py)
const RISE := 9.0         # Sekunden, bis der Steinturm steht
## Je Stufe: Boden des Feuers, Größe des Holzstoßes, Flammen, Lichtweite, Halbmesser und Höhe des Körpers, Trümmer, Scheite
const LEVELS := [
	{"seat": 0.0, "pile": 0.66, "fire": 0.4, "light": 12.0, "r": 1.25, "h": 1.4, "rubble": 7, "logs": 7},
	{"seat": 0.7, "pile": 0.7, "fire": 0.6, "light": 15.0, "r": 1.6, "h": 1.7, "rubble": 7, "logs": 13},
	{"seat": 2.95, "pile": 0.56, "fire": 0.72, "light": 18.0, "r": 1.55, "h": 3.4, "rubble": 5, "logs": 18},
	{"seat": 5.0, "pile": 0.56, "fire": 0.85, "light": 21.0, "r": 1.65, "h": 5.0, "rubble": 3, "logs": 24},
	{"seat": 7.115, "pile": 0.56, "fire": 1.0, "light": 26.0, "r": 1.65, "h": 5.0, "rubble": 0, "logs": 26},
]
const GROWN := ["", "The beacon grows\nA hearth of stone keeps the fire together.", "The beacon grows\nAn iron basket on stout timbers lifts the fire.",
	"The beacon grows\nThe tall frame can be seen from the hills.", "The beacon is complete\nThe stone tower stands again, as it did in the days of the kings."]

var totem: Node3D
var tower: Node3D
var basket: Node3D
var stone: ShaderMaterial
var built: Node3D         # Steinkranz und Balkengestell der jetzigen Stufe
var rubble: MultiMeshInstance3D
var wood := MeshInstance3D.new()   # Brennholz daneben
var smoke: CPUParticles3D
var halo: Sprite3D        # Schein ums Feuer, damit man es nachts von weitem sieht
var hatch: OmniLight3D    # Glut hinter der Pforte des Steinturms
var lv := -1              # gezeigte Stufe
var rise := 1.0           # Steinturm: 0 = Baubeginn, 1 = steht
var _tick := 0.0
var _bark: Material
var _rock: Material


## Stufe 0 bis 4. Der Steinturm ist die letzte: alle Aufträge und genug Abende nachgelegt.
func level() -> int:
	var st: int = totem.stage
	if st >= totem.quests.size():
		return 4 if totem.world.story.given >= NIGHTS else 3
	return 2 if st >= 4 else (1 if st >= 2 else 0)


func _ready() -> void:
	tower = load("res://assets/models/beacon_tower.glb").instantiate()
	totem.world.mossy(tower, 0.5, Color(0.88, 0.83, 0.76))
	tower.set_meta("far_view", true)
	totem.body.add_child(tower)
	basket = tower.find_child("Korb*", true, false)
	basket.material_override.set_shader_parameter("moss", 0.0)
	basket.material_override.set_shader_parameter("tint", Color(0.75, 0.62, 0.52))
	basket.reparent(totem.body)
	stone = (tower.find_child("Turm*", true, false) as MeshInstance3D).material_override
	stone.set_shader_parameter("moss", 0.35)
	stone.set_shader_parameter("moss_tint", Vector3(1.0, 1.0, 0.7))
	_rock = Deco._mat(Color(0.3, 0.28, 0.25))
	_bark = Deco._mat(Color(0.42, 0.38, 0.31), "bark")
	rubble = _stones(8, _rock, Small.boulder(3, 0.34, 0.6))   # Reste des alten Turms
	add_child(rubble)
	for i in 8:
		var a := fposmod(i * 2.4, TAU)
		if sin(a) > 0.55:   # vorn bleibt frei
			a += PI
		var s := 0.4 if i % 4 == 0 else 0.16 + 0.13 * fposmod(i * 0.61, 1.0)
		rubble.multimesh.set_instance_transform(i, _lump(i, Vector3(cos(a), 0, sin(a)) * (2.1 + 0.7 * fposmod(i * 0.37, 1.0)) + Vector3.UP * s * 0.2, s))
	wood.material_override = Logs.mat()
	wood.material_override.set_shader_parameter("power", 0.0)
	wood.visibility_range_end = 60.0
	add_child(wood)
	wood.visible = false   # kein Holzstapel neben dem Feuer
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


## Gestapeltes Brennholz neben dem Feuer: zwei Unterleger, darauf n runde und gespaltene Scheite, die helle Spaltfläche nach außen.
func _stack_wood(n: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 21
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in [1.95, 2.45]:
		Logs.add(st, r, Vector3(-1.0, 0.05, z), Vector3(-2.5, 0.05, z), 0.05)
	var i := 0
	var row := 0
	while i < n and row < 6:
		for q in 7 - row:
			if i >= n:
				break
			var x := -1.12 - 0.205 * (q + row * 0.5) + r.randf_range(-0.015, 0.015)
			var y := 0.19 + row * 0.172
			var z := 1.75 + r.randf_range(-0.06, 0.06)
			var part: float = [1.0, 0.5, 1.0, 0.3, 0.5][(i * 3 + row) % 5]
			Logs.add(st, r, Vector3(x, y, z), Vector3(x + r.randf_range(-0.02, 0.02), y, z + r.randf_range(0.86, 0.98)), 0.1 if part >= 1.0 else 0.125, part, r.randf() * TAU)
			i += 1
		row += 1
	st.generate_normals()
	wood.mesh = st.commit()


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
		var now := level()
		if now != lv:
			var first := lv < 0
			var up := now > lv
			lv = now
			_build()
			if not first and up:
				_celebrate()
	if rise < 1.0:
		rise = minf(1.0, rise + delta / RISE)
		stone.set_shader_parameter("stand", 1000.0 if rise >= 1.0 else lerpf(0.0, H + 0.9, rise))
		_seat(lerpf(LEVELS[3].seat, LEVELS[4].seat, smoothstep(0.5, 1.0, rise)))
		if rise > 0.2:
			for c in built.get_children():   # der alte Steinkranz steckt jetzt in der Mauer
				c.visible = c.visible and not c is MultiMeshInstance3D
		if rise >= 1.0:
			built.visible = false
	var o: Dictionary = LEVELS[lv]
	var pyre: Node = totem.world.pyre
	var out: bool = totem.world.story.ending == "burn"
	var glow: float = pyre.level() * (0.35 if out else 1.0)
	var blaze: float = 1.0 + 0.5 * smoothstep(0.0, 3.0, totem.flare_t) + 0.35 * smoothstep(0.0, 1.0, totem.vision_t)
	pyre.fire = o.fire * blaze * (1.4 if totem.world.story.ending == "feed" else 1.0) * (0.45 if out else 1.0)
	halo.position.y = totem.fire_y + 0.8
	halo.scale = Vector3.ONE * (0.25 + 0.75 * pyre.fire)
	halo.modulate.a = 0.4 * glow * (1.0 if totem.world.is_night else 0.3) * (0.92 + 0.08 * sin(totem.t * 6.0))
	smoke.emitting = totem.is_alive() and (glow > 0.05 or totem.stage > 0)
	hatch.light_energy = glow * (0.8 + 0.12 * sin(totem.t * 7.0)) if lv == 4 else 0.0
	var l: OmniLight3D = totem.world.fire_light
	l.omni_range = o.light * (1.0 + 0.25 * (blaze - 1.0))


## Feuer, Korb, Rauch und Licht auf diese Höhe setzen.
func _seat(y: float) -> void:
	basket.position.y = y
	totem.fire_y = y + 0.08
	totem.world.pyre.lift(y + (0.08 if lv >= 2 else 0.0))
	totem.world.fire_light.position.y = totem.fire_y + 1.5
	smoke.position.y = totem.fire_y + 1.0
	totem.set_label_height(maxf(2.6, y + 2.2) if lv < 2 else y + 0.8 if lv == 2 else totem.HEIGHT + 0.5)


func _build() -> void:
	var o: Dictionary = LEVELS[lv]
	if built:
		if lv == 4:   # das Gestell bleibt stehen, bis die Mauer es verdeckt
			rise = 0.0
		else:
			built.queue_free()
			built = null
	if built == null:
		built = Node3D.new()
		built.set_meta("far_view", true)
		totem.body.add_child(built)
		match lv:
			0:
				_hearth(1, 1.12, 0.3)
			1:
				_hearth(3, 1.4, 0.34)
			2:
				_hearth(1, 1.5, 0.27)
				_timber(0.0, o.seat, 1)
			3:
				_hearth(3, 1.6, 0.34)
				_timber(0.7, o.seat, 2)
	tower.visible = lv == 4
	basket.visible = lv >= 2
	stone.set_shader_parameter("stand", 1000.0 if rise >= 1.0 else 0.0)
	totem.world.pyre.holder.scale = Vector3.ONE * o.pile
	smoke.scale = Vector3.ONE * lerpf(0.5, 1.25, lv / 4.0)
	rubble.multimesh.visible_instance_count = o.rubble
	_stack_wood(o.logs)
	totem.world.pyre.stack(lv < 2)
	totem.set_body(o.r, o.h)
	_seat(LEVELS[3].seat if rise < 1.0 else o.seat)


## Neue Stufe: Staub, Funken, Ansage; Kranz und Gestell wachsen aus dem Boden.
func _celebrate() -> void:
	Game.announce(GROWN[lv])
	Sfx.play("hit_stone", totem.global_position + Vector3.UP, 0.0)
	for i in 6:
		Fx.puff(totem.world, totem.global_position + Vector3(cos(i * TAU / 6), 0.1, sin(i * TAU / 6)) * 1.7 + Vector3.UP * 0.3, Color(0.5, 0.45, 0.38), 8, 1.6, 0.3)
	if lv < 4:
		built.scale = Vector3(1.0, 0.05, 1.0)
		create_tween().tween_property(built, "scale", Vector3.ONE, 1.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Kranz aus Feldsteinen, rows Lagen, innen mit flachem Schutt gefüllt.
func _hearth(rows: int, r: float, s: float) -> void:
	var n := roundi(TAU * r / (s * 1.25))
	var ring := _stones(n * rows, _rock, Small.boulder(5, 0.42, 0.66))
	for row in rows:
		for i in n:
			var k := row * n + i
			var a := TAU * (i + 0.5 * (row % 2)) / n + 0.05 * sin(k * 5.0)
			var q := s * (1.0 + 0.14 * sin(k * 3.7))
			ring.multimesh.set_instance_transform(k, _lump(k, Vector3(cos(a), 0, sin(a)) * (r - 0.05 * row) + Vector3.UP * (s * 0.3 + row * s * 0.68), q * 1.15))
	built.add_child(ring)
	if rows < 2:
		return
	var heap := _stones(40, _rock, Small.boulder(3, 0.36, 0.6))
	for i in 40:
		var q := (r - s * 0.6) * sqrt((i + 0.5) / 40.0)
		heap.multimesh.set_instance_transform(i, _lump(i, Vector3(cos(i * 2.4) * q, 0.55, sin(i * 2.4) * q), 0.36))
	built.add_child(heap)


## Balkengestell: vier schräge Pfosten, Streben, Bühne aus Bohlen und eine Wiege aus Rundhölzern, in der der Eisenkorb sitzt.
func _timber(y0: float, top: float, floors: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var deck := top - 0.3
	var at := func(i: int, h: float) -> Vector3:   # Ecke i in Höhe h
		var a := PI / 4 + PI / 2 * i
		return Vector3(cos(a), 0, sin(a)) * lerpf(1.5, 1.12, (h - y0) / (deck - y0)) + Vector3.UP * h
	for i in 4:
		_pole(st, at.call(i, y0 - 0.15), at.call(i, deck + 0.1), 0.12)
		for f in floors:
			var lo := lerpf(y0, deck, f / float(floors)) + 0.12
			var hi := lerpf(y0, deck, (f + 1) / float(floors)) - 0.12
			_pole(st, (at.call(i, hi) as Vector3) * Vector3(1.06, 1, 1.06), (at.call(i + 1, hi) as Vector3) * Vector3(1.06, 1, 1.06), 0.075)
			if i != 0 or f > 0:   # vorn unten bleibt offen: dort liegt das Brennholz
				_pole(st, at.call(i, lo), at.call(i + 1, hi - 0.05), 0.055)
				_pole(st, (at.call(i + 1, lo) as Vector3) * Vector3(0.95, 1, 0.95), (at.call(i, hi - 0.05) as Vector3) * Vector3(0.95, 1, 0.95), 0.055)
	for k in 9:   # Bühne
		var x := -1.08 + 0.27 * k
		var l := 1.16 + 0.07 * sin(k * 4.0)
		_plank(st, Vector3(x, deck + 0.05, -l), Vector3(x + 0.02 * sin(k * 2.0), deck + 0.05, l), 0.25)
	for k in 4:   # Wiege
		var o := -0.62 if k % 2 == 0 else 0.62
		var h := deck + 0.16 + (0.0 if k < 2 else 0.13)
		if k < 2:
			_pole(st, Vector3(-0.92, h, o), Vector3(0.92, h, o), 0.075)
		else:
			_pole(st, Vector3(o, h, -0.92), Vector3(o, h, 0.92), 0.075)
	var side := Vector3(0.2, 0, 0)   # Leiter hinten
	var a0 := Vector3(0.35, 0.0, -1.95 if y0 < 0.1 else -2.15)
	var a1 := Vector3(0.35, deck + 0.55, -1.2)
	_pole(st, a0 - side, a1 - side, 0.035)
	_pole(st, a0 + side, a1 + side, 0.035)
	var steps := int(deck / 0.3)
	for q in steps:
		var c := a0.lerp(a1, (q + 0.7) / (steps + 1.0))
		_pole(st, c - side * 1.1, c + side * 1.1, 0.022)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _bark
	mi.set_meta("far_view", true)
	built.add_child(mi)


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
