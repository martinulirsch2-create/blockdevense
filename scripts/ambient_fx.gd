extends Node3D
## Stimmung in der Welt (nur Optik, jeder Spieler sieht seine eigene):
## - Blätter lösen sich aus den Baumkronen in der Nähe, trudeln zu Boden und bleiben kurz liegen.
## - Nachts tanzen Glühwürmchen über Wiesen und Ufern.
## - Tagsüber flattern Schmetterlinge über die Wiesen, ab und zu zieht ein Vogelschwarm vorbei.
## - In Seen springt ab und zu ein Fisch, in Höhlen und Dungeons schwebt Staub im Fackellicht.
## - Nachts funkeln Sterne am Himmel, dazu ein blasser Mond (bei Regen verdeckt).
## - Bei Regen sammeln sich Pfützen auf ebenem Boden, danach trocknen sie langsam.
## - In klaren Nächten zieht ab und zu eine Sternschnuppe über den Himmel.
## - Hört es tagsüber auf zu regnen, steht eine Weile ein Regenbogen gegenüber der Sonne.
## - Im Wald fallen tagsüber bei klarem Wetter Lichtstrahlen schräg durch die Kronen.
## Laufstaub und Landewolken macht der Spieler selbst (player.gd), Wasser hat einen eigenen Shader.

const LEAF_MAX := 70
const LEAF_RANGE := 28.0
const LEAF_EVERY := 0.09

var world: Node
var leaves: Array = []          # [mesh, vel, spin, phase, rest]
var _leaf_mats: Array = []
var _leaf_mesh: QuadMesh
var _near_trees: Array = []
var _scan_t := 0.0
var _leaf_t := 0.0
var fireflies: CPUParticles3D
var shafts: CPUParticles3D
var pollen: CPUParticles3D
var ground_fog: FogVolume
const SHAFTS_ON := false
var _shaft_k := 0.0
var stars: MultiMeshInstance3D
var star_mat: StandardMaterial3D
var moon_disc: MeshInstance3D
var moon_mat: ShaderMaterial
var milky: MeshInstance3D
var milky_mat: ShaderMaterial
const MILKY := Vector3(0.55, 0.35, -0.76)   # Achse der Milchstraße (gleich in shaders/night_sky.gdshader)
const BUTTERFLY_MAX := 14
var butterflies: Array = []   # {"n": Node3D, "l": wing, "r": wing, "home": Vector3, "ph": float, "spd": float}
var birds: Array = []         # {"n": Node3D, "wings": [..], "vel": Vector3, "life": float}
var _bird_t := 20.0
var _fish_t := 6.0
var fish_jumps: Array = []    # {"n": Node3D, "from": Vector3, "to": Vector3, "t": float, "splashed": bool}
var dust: CPUParticles3D
var _sky_k := 0.0       # wie stark Sterne gerade zu sehen sind
var meteor: MeshInstance3D
var meteor_mat: StandardMaterial3D
var _meteor_t := 25.0
var _meteor := {}        # {"from": Vector3 (Richtung), "dir": Vector3, "t": float}
var puddles: MultiMeshInstance3D
var puddle_mat: StandardMaterial3D
var wet := 0.0            # 0 trocken .. 1 nass (folgt dem Regen, trocknet langsamer)
var _puddle_at := Vector3(INF, 0, INF)
const PUDDLE_MAX := 48
const SHOW_PUDDLES := false   # Regenpfützen ausgeblendet (auf Wunsch)
var rainbow: MeshInstance3D
var rainbow_mat: ShaderMaterial
var rainbow_t := 0.0     # Sekunden, die der Regenbogen noch steht
var _was_wet := false
var aurora: MeshInstance3D
var aurora_mat: ShaderMaterial
var _aurora_k := 0.0
const RAINBOW_TIME := 110.0


func _ready() -> void:
	world = get_parent()
	_leaf_mesh = QuadMesh.new()
	_leaf_mesh.size = Vector2(0.11, 0.16)
	var tex := _leaf_tex()
	for c in [Color(0.33, 0.55, 0.2), Color(0.45, 0.62, 0.22), Color(0.62, 0.6, 0.2), Color(0.72, 0.45, 0.16), Color(0.26, 0.45, 0.18),
			Color(0.85, 0.62, 0.12), Color(0.82, 0.4, 0.08), Color(0.62, 0.17, 0.07)]:   # die letzten drei: Herbst
		var m := StandardMaterial3D.new()
		m.albedo_color = c.lightened(0.15)
		m.albedo_texture = tex
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.9
		m.backlight_enabled = true   # Sonne scheint durchs Blatt
		m.backlight = Color(0.35, 0.4, 0.2)
		_leaf_mats.append(m)
	_make_fireflies()
	_make_pollen()
	_make_ground_fog()
	_make_shafts()
	_make_stars()
	_make_dust()
	_make_rainbow()
	_make_aurora()


## Blattform: spitzes Oval mit Stiel und heller Mittelrippe, leicht unregelmäßige Färbung.
func _leaf_tex() -> ImageTexture:
	var W := 32
	var H := 48
	var img := Image.create(W, H, true, Image.FORMAT_RGBA8)
	for y in H:
		for x in W:
			var v := 1.0 - float(y) / (H - 1)   # 0 = Stielende unten, 1 = Spitze oben
			var u := (x + 0.5 - W / 2.0) / (W / 2.0)
			var half := sin(clampf((v - 0.12) / 0.88, 0.0, 1.0) * PI) * 0.92 * (1.0 - 0.25 * v)   # Blattbreite
			var a := 0.0
			var shade := 0.78 + 0.22 * sin(x * 0.9 + y * 0.4) * 0.3 + v * 0.12
			if absf(u) < half:
				a = 1.0
				if absf(u) < 0.07:
					shade += 0.22   # Mittelrippe
				elif fposmod(v * 6.0 - absf(u) * 2.5, 1.0) < 0.12:
					shade += 0.1    # Seitenadern
			elif v < 0.14 and absf(u) < 0.06:
				a = 1.0             # Stiel
				shade = 0.6
			img.set_pixel(x, y, Color(shade, shade, shade, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _cam() -> Camera3D:
	return get_viewport().get_camera_3d()


func _process(delta: float) -> void:
	var cam := _cam()
	if cam == null:
		return
	var at := cam.global_position
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 1.5
		_near_trees.clear()
		for t in get_tree().get_nodes_in_group("harvest_wood"):
			if t.hp > 0 and not t.has_meta("evergreen") and t.global_position.distance_squared_to(at) < LEAF_RANGE * LEAF_RANGE \
					and world.season_amount(t.global_position.x, t.global_position.z, world.BIOME_SNOW) < 0.6:   # Fichten und kahle Winterbäume verlieren kein Laub
				_near_trees.append(t)
	var wind: float = 0.4 + 1.6 * float(world.get("weather_k") if world.get("weather_k") != null else 0.0)
	_leaf_t -= delta
	if _leaf_t <= 0.0 and not _near_trees.is_empty():
		_leaf_t = LEAF_EVERY / clampf(_near_trees.size() / 12.0, 0.25, 1.5) / (1.0 + 1.5 * world.autumn_k)
		if leaves.size() < LEAF_MAX * (1.0 + world.autumn_k):
			_spawn_leaf(_near_trees.pick_random())
	_move_leaves(delta, wind)
	_update_sky(cam)
	_update_rainbow(cam, delta)
	_update_meteor(cam, delta)
	_update_aurora(cam, delta)
	_update_puddles(cam, delta)
	_update_butterflies(cam, delta)
	_update_birds(cam, delta)
	_update_fish(cam, delta)
	dust.emitting = not _outside(at)
	if dust.emitting:
		dust.global_position = at
	# Glühwürmchen: nachts, draußen, um die Kamera herum
	var hour: float = world.get("hour") if world.get("hour") != null else 12.0
	var night := hour >= 20.0 or hour < 6.0
	var outside: bool = world.has_method("in_mine") and world.in_mine(at).is_empty()
	fireflies.emitting = night and outside and float(world.get("weather_k") if world.get("weather_k") != null else 0.0) < 0.5
	if fireflies.emitting:
		var gy: float = world.ground_y(at.x, at.z) if world.has_method("ground_y") else at.y - 1.6
		fireflies.global_position = Vector3(at.x, gy + 1.3, at.z)
	_update_shafts(at, hour, outside, delta)
	var wk: float = world.weather_k
	pollen.emitting = outside and wk < 0.2 and _daylight_k() > 0.6 and world.biome_amount(at.x, at.z, world.BIOME_SNOW) < 0.3 and _outside(at)
	pollen.visible = pollen.emitting
	if pollen.emitting:
		pollen.global_position = Vector3(at.x, at.y + 0.6, at.z)
	var mist: float = world.morning_mist() if _outside(at) else 0.0
	ground_fog.visible = mist > 0.02 and world.env.volumetric_fog_enabled
	if ground_fog.visible:
		ground_fog.global_position = Vector3(at.x, world.ground_y(at.x, at.z) + 2.5, at.z)
		ground_fog.material.density = mist * 0.07
		ground_fog.material.emission = world.env.fog_light_color * 0.35 * _daylight_k()   # Himmelslicht in der Schwade: sonst wäre sie dunkler als das Land


## Lichtstrahlen: nur im Wald (Vegetationsrauschen), tagsüber, bei wenig Wolken; weich ein- und ausblenden.
func _update_shafts(at: Vector3, hour: float, outside: bool, delta: float) -> void:
	if not SHAFTS_ON:   # ausgeblendet: wirkten wie durchsichtige Säulen in der Luft
		shafts.emitting = false
		return
	var want := 0.0
	var vn = world.get("veg_noise")
	if vn != null and outside and hour > 7.0 and hour < 17.5 and float(world.get("weather_k") if world.get("weather_k") != null else 0.0) < 0.3:
		var forest: float = clampf((vn.get_noise_2d(at.x, at.z) - 0.1) / 0.2, 0.0, 1.0)
		want = forest * clampf(minf(hour - 7.0, 17.5 - hour) / 1.5, 0.0, 1.0)
	_shaft_k = move_toward(_shaft_k, want, delta * 0.25)
	shafts.emitting = _shaft_k > 0.05
	if shafts.emitting:
		var gy: float = world.ground_y(at.x, at.z) if world.has_method("ground_y") else at.y - 1.6
		shafts.global_position = Vector3(at.x, gy + 4.5, at.z)
		shafts.mesh.material.albedo_color.a = 0.11 * _shaft_k


func _make_shafts() -> void:
	shafts = CPUParticles3D.new()
	shafts.amount = 14
	shafts.lifetime = 9.0
	shafts.preprocess = 6.0
	shafts.local_coords = false
	shafts.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	shafts.emission_box_extents = Vector3(18, 0.5, 18)
	shafts.direction = Vector3.RIGHT
	shafts.spread = 180.0
	shafts.initial_velocity_min = 0.02
	shafts.initial_velocity_max = 0.08
	shafts.gravity = Vector3.ZERO
	shafts.scale_amount_min = 0.7
	shafts.scale_amount_max = 1.4
	var curve := Curve.new()   # langsam auf- und abblenden
	curve.add_point(Vector2(0, 0))
	curve.add_point(Vector2(0.35, 1))
	curve.add_point(Vector2(0.65, 1))
	curve.add_point(Vector2(1, 0))
	shafts.scale_amount_curve = curve
	var qm := QuadMesh.new()
	qm.size = Vector2(1.3, 9.0)
	var g := Gradient.new()   # oben hell, unten auslaufend, seitlich weich
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.25, Color(1, 1, 1, 1))
	g.add_point(0.55, Color(1, 1, 1, 0.55))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0.5, 0.0)
	gt.fill_to = Vector2(0.5, 1.0)
	gt.width = 16
	gt.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.albedo_texture = gt
	m.albedo_color = Color(1.0, 0.93, 0.7, 0.0)
	m.no_depth_test = false
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.material = m
	shafts.mesh = qm
	shafts.emitting = false
	add_child(shafts)


func _spawn_leaf(tree) -> void:
	if not is_instance_valid(tree):
		return
	var th: float = tree.get_meta("crown_h", -1.0)
	if th < 0.0:   # Kronenhöhe = Höhe der Hitbox (Stamm)
		th = 4.0
		for c in tree.get_children():
			if c is CollisionShape3D and c.shape is BoxShape3D:
				th = c.shape.size.y
		tree.set_meta("crown_h", th)
	var mi := MeshInstance3D.new()
	mi.mesh = _leaf_mesh
	mi.material_override = _leaf_mats[5 + randi() % 3] if randf() < world.autumn_k else _leaf_mats[randi() % 5]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var a := randf() * TAU
	var r := randf_range(0.8, 3.2)   # unter dem Rand der Krone, damit man sie fallen sieht
	mi.global_position = tree.global_position + Vector3(cos(a) * r, th - randf_range(0.1, 0.9), sin(a) * r)
	mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	leaves.append({"mi": mi, "vel": Vector3(randf_range(-0.2, 0.2), -randf_range(0.5, 0.9), randf_range(-0.2, 0.2)),
		"spin": Vector3(randf_range(-2, 2), randf_range(-1.2, 1.2), randf_range(-2, 2)), "ph": randf() * TAU, "rest": -1.0,
		"yaw": randf() * TAU, "rock": randf_range(2.2, 3.4)})


func _move_leaves(delta: float, wind: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for i in range(leaves.size() - 1, -1, -1):
		var l: Dictionary = leaves[i]
		var mi: MeshInstance3D = l.mi
		if l.rest >= 0.0:   # liegt am Boden und verblasst
			l.rest += delta
			mi.scale = Vector3.ONE * clampf(1.0 - (l.rest - 4.0) / 1.5, 0.0, 1.0)
			if l.rest > 5.5:
				mi.queue_free()
				leaves.remove_at(i)
			continue
		var p := mi.global_position
		# Blatt segelt wie ein Pendel hin und her: kippt zur Seite, gleitet dorthin, fällt dabei langsamer
		var ph: float = t * l.rock + l.ph
		var tilt := sin(ph)
		l.yaw += l.spin.y * delta
		var side := Vector3(cos(l.yaw), 0, sin(l.yaw))
		var sway := side * cos(ph) * 0.9
		var drop := 1.0 - 0.45 * absf(cos(ph))   # in der Mitte des Schwungs am schnellsten seitwärts, unten kurz bremsen
		p += (Vector3(l.vel.x, l.vel.y * drop, l.vel.z) + sway + Vector3(wind * 0.35, 0, wind * 0.15)) * delta
		mi.rotation = Vector3(-PI / 2 + tilt * 0.75, l.yaw, tilt * 0.3)
		var gy: float = world.ground_y(p.x, p.z) if world.has_method("ground_y") else -INF
		if p.y <= gy + 0.03:
			p.y = gy + 0.03
			mi.rotation = Vector3(-PI / 2, randf() * TAU, 0)   # flach am Boden
			l.rest = 0.0
		mi.global_position = p


## Pollen und Flusen: treiben bei Sonne langsam durch die Luft und leuchten im Licht auf.
func _make_pollen() -> void:
	pollen = CPUParticles3D.new()
	pollen.amount = 90
	pollen.lifetime = 9.0
	pollen.preprocess = 6.0
	pollen.local_coords = false
	pollen.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	pollen.emission_box_extents = Vector3(12, 2.2, 12)
	pollen.direction = Vector3(1, 0.15, 0.4)
	pollen.spread = 60.0
	pollen.initial_velocity_min = 0.08
	pollen.initial_velocity_max = 0.35
	pollen.gravity = Vector3(0.02, -0.012, 0.01)
	pollen.scale_amount_min = 0.5
	pollen.scale_amount_max = 1.3
	pollen.color_ramp = Fx._ramp([Color(1, 0.95, 0.75, 0), Color(1, 0.95, 0.75, 0.75), Color(1, 0.93, 0.7, 0.75), Color(1, 0.93, 0.7, 0)])
	pollen.mesh = Fx._soft_quad(0.03)
	pollen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pollen.emitting = false
	add_child(pollen)


## Bodennebel: flache Schwade, die am Morgen über den Wiesen liegt (nur mit Volumen-Dunst, also ab "Mittel").
func _make_ground_fog() -> void:
	ground_fog = FogVolume.new()
	ground_fog.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	ground_fog.size = Vector3(140, 9, 140)
	var m := FogMaterial.new()
	m.density = 0.0
	m.albedo = Color(0.9, 0.93, 1.0)
	m.height_falloff = 0.55
	m.edge_fade = 0.25
	var n := NoiseTexture3D.new()   # Schwaden statt gleichmäßiger Suppe
	n.noise = FastNoiseLite.new()
	n.noise.frequency = 0.05
	n.seamless = true
	n.width = 48
	n.height = 24
	n.depth = 48
	m.density_texture = n
	ground_fog.material = m
	ground_fog.visible = false
	add_child(ground_fog)


func _make_fireflies() -> void:
	fireflies = CPUParticles3D.new()
	fireflies.amount = 60
	fireflies.lifetime = 5.0
	fireflies.preprocess = 3.0
	fireflies.local_coords = false
	fireflies.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fireflies.emission_box_extents = Vector3(16, 1.0, 16)
	fireflies.direction = Vector3.UP
	fireflies.spread = 180.0
	fireflies.initial_velocity_min = 0.1
	fireflies.initial_velocity_max = 0.4
	fireflies.gravity = Vector3.ZERO
	fireflies.angular_velocity_min = 0.0
	fireflies.scale_amount_min = 0.6
	fireflies.scale_amount_max = 1.2
	var curve := Curve.new()   # sanftes Auf- und Abglimmen
	curve.add_point(Vector2(0, 0))
	curve.add_point(Vector2(0.2, 1))
	curve.add_point(Vector2(0.5, 0.4))
	curve.add_point(Vector2(0.75, 1))
	curve.add_point(Vector2(1, 0))
	fireflies.scale_amount_curve = curve
	fireflies.mesh = Fx._soft_quad(0.17, true)   # weicher Lichtpunkt statt harter Kugel
	var fm: StandardMaterial3D = fireflies.mesh.material
	fm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA   # dicht vor dem Gesicht verblassen statt als Ball im Bild zu stehen
	fm.distance_fade_min_distance = 1.0
	fm.distance_fade_max_distance = 4.0
	fireflies.color = Color(0.75, 1.0, 0.25)
	fireflies.emitting = false
	add_child(fireflies)


func _make_stars() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 9001
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = qm
	mm.instance_count = 3200
	for i in mm.instance_count:
		# gleichmäßig auf der oberen Halbkugel (etwas unter dem Horizont beginnend)
		var y := r.randf_range(0.05, 1.0)
		var a := r.randf() * TAU
		var dir := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
		if i % 2 == 0:   # jeder zweite Stern sammelt sich zur Milchstraße hin
			var ax := MILKY.normalized()
			dir = (dir - ax * dir.dot(ax) * r.randf_range(0.7, 1.0)).normalized()
			if dir.y < 0.05:
				dir = Vector3(dir.x, 0.05 - dir.y, dir.z).normalized()
		var lum := pow(r.randf(), 9.0)   # wenige helle, viele schwache
		var sz := 0.0026 + lum * 0.0042
		var t := Transform3D(Basis.looking_at(-dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD).scaled(Vector3.ONE * sz), dir)
		mm.set_instance_transform(i, t)
		var tint := Color(0.85, 0.9, 1.0).lerp(Color(1.0, 0.9, 0.75), r.randf())
		mm.set_instance_color(i, Color(tint, lerpf(r.randf_range(0.16, 0.6), 1.0, lum)))
	stars = MultiMeshInstance3D.new()
	stars.multimesh = mm
	star_mat = StandardMaterial3D.new()
	star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	star_mat.vertex_color_use_as_albedo = true
	star_mat.disable_fog = true
	star_mat.no_depth_test = false
	star_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	star_mat.render_priority = -10
	var tex := GradientTexture2D.new()   # runder, weicher Punkt
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	tex.gradient = g
	tex.width = 32
	tex.height = 32
	star_mat.albedo_texture = tex
	stars.material_override = star_mat
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stars.visible = false
	add_child(stars)
	var qm2 := QuadMesh.new()
	qm2.size = Vector2.ONE
	moon_disc = MeshInstance3D.new()
	moon_disc.mesh = qm2
	moon_mat = ShaderMaterial.new()
	moon_mat.shader = preload("res://shaders/moon.gdshader")
	moon_mat.render_priority = -9
	moon_disc.material_override = moon_mat
	moon_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	moon_disc.visible = false
	add_child(moon_disc)
	milky_mat = ShaderMaterial.new()
	milky_mat.shader = preload("res://shaders/night_sky.gdshader")
	milky_mat.render_priority = -11
	milky = MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = 1.0
	dome.height = 2.0
	milky.mesh = dome
	milky.material_override = milky_mat
	milky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	milky.visible = false
	add_child(milky)


## Sterne und Mond: sichtbar je dunkler es ist, ausgeblendet bei Regen und unter der Erde.
func _update_sky(cam: Camera3D) -> void:
	var hour: float = world.get("hour") if world.get("hour") != null else 12.0
	var elev := sin((hour - 6.0) / 12.0 * PI)
	var night := 1.0 - smoothstep(-0.45, -0.12, elev)   # Sterne erst nach der Dämmerung
	var wk: float = float(world.get("weather_k") if world.get("weather_k") != null else 0.0)
	var dim: float = float(world.get("cave_dim") if world.get("cave_dim") != null else 0.0)
	var k := night * clampf(1.0 - wk * 1.5, 0.0, 1.0) * (1.0 - dim)
	if world.get("nights") and world.nights.tonight() == "fog":   # Nebelnacht: kein Stern zu sehen
		k *= 1.0 - world.nights.strength()
	_sky_k = k
	stars.visible = k > 0.01
	moon_disc.visible = k > 0.01
	milky.visible = k > 0.01
	if not stars.visible:
		return
	stars.visibility_range_end = 0.0   # die Sparregel der Welt (kleine Teile ab 70 m weg) löschte Mond und Sterne
	moon_disc.visibility_range_end = 0.0
	milky.visibility_range_end = 0.0
	var rad := cam.far * 0.96   # hinter allem, was man sieht
	var at := cam.global_position
	stars.global_transform = Transform3D(Basis.from_euler(Vector3(0, hour / 24.0 * TAU * 0.25, 0)).scaled(Vector3.ONE * rad), at)
	milky.global_transform = Transform3D(stars.global_basis.scaled(Vector3.ONE * 1.01), at)
	milky_mat.set_shader_parameter("strength", k)
	var tw := 0.85 + 0.15 * sin(Time.get_ticks_msec() / 700.0)
	star_mat.albedo_color = Color(1, 1, 1, k * tw)
	var ml = world.get("moon")
	var mdir := Vector3(0.3, 0.8, 0.5).normalized()
	if ml is Node3D:
		mdir = ml.global_transform.basis.z.normalized()
		if mdir.y < 0.15:
			mdir = Vector3(mdir.x, 0.15, mdir.z).normalized()
	var mp := at + mdir * rad * 0.9
	moon_disc.global_transform = Transform3D(Basis.looking_at(at - mp, Vector3.UP).scaled(Vector3.ONE * rad * 0.16), mp)
	var blood: float = world.nights.strength() if world.get("nights") and world.nights.tonight() == "blood" else 0.0
	moon_mat.set_shader_parameter("tint", Vector3.ONE.lerp(Vector3(1.0, 0.2, 0.1), blood))
	moon_mat.set_shader_parameter("strength", k)


func _daylight_k() -> float:
	var hour: float = world.get("hour") if world.get("hour") != null else 12.0
	return smoothstep(-0.05, 0.3, sin((hour - 6.0) / 12.0 * PI))


func _outside(at: Vector3) -> bool:
	if world.has_method("in_mine") and not world.in_mine(at).is_empty():
		return false
	if world.has_method("in_dungeon") and not world.in_dungeon(at).is_empty():
		return false
	return true


func _wing_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.8
	return m


const BF_COLORS := [Color(0.95, 0.72, 0.15), Color(0.95, 0.95, 0.88), Color(0.25, 0.5, 0.95), Color(0.95, 0.42, 0.12), Color(0.75, 0.42, 0.85)]
const BF_TEX := 48
var _bf_mats := {}     # Farbe (Nummer) -> Material, erst beim ersten Schmetterling dieser Farbe gemalt
var _bf_wings := {}    # Seite (-1/1) -> Mesh
var _bf_body: Node3D   # Vorlage: Kopf, Brust, Hinterleib, Fühler


## Flügelbild: spitzer Vorderflügel, runder Hinterflügel, Adern, dunkler Saum mit hellen Punkten und Augenflecken.
func _bf_mat(kind: int) -> StandardMaterial3D:
	if _bf_mats.has(kind):
		return _bf_mats[kind]
	var col: Color = BF_COLORS[kind]
	var dark := Color(0.09, 0.07, 0.07)
	var root := Vector2(0.0, 0.46)   # hier sitzt der Flügel am Körper, von hier laufen die Adern aus
	var img := Image.create(BF_TEX, BF_TEX, false, Image.FORMAT_RGBA8)
	for y in BF_TEX:
		for x in BF_TEX:
			var p := Vector2(x + 0.5, y + 0.5) / BF_TEX   # x: 0 = Körper, 1 = Spitze; y: 0 = vorn, 1 = hinten
			var q1 := (p - Vector2(0.5, 0.28)).rotated(0.42)
			var q2 := (p - Vector2(0.36, 0.7)).rotated(-0.5)
			var fore := Vector2(q1.x / 0.56, q1.y / 0.23).length()
			var hind := Vector2(q2.x / 0.4, q2.y / 0.25).length()
			var d := minf(fore, hind)
			if d > 1.0:
				img.set_pixel(x, y, Color(dark, 0.0))
				continue
			var v := p - root
			var r := v.length()
			var c := col.darkened(0.35).lerp(col.lightened(0.2), clampf(r * 1.6, 0.0, 1.0))   # am Körper dunkler
			var a := v.angle()
			if r > 0.12 and absf(fposmod(a * 4.5, 1.0) - 0.5) < 0.05 + 0.02 / r:   # Adern
				c = c.lerp(dark, 0.65)
			if fore < 1.0 and hind < 1.0 and absf(fore - hind) < 0.08:   # Kante zwischen Vorder- und Hinterflügel
				c = c.lerp(dark, 0.6)
			if d > 0.76:
				c = dark
				if d < 0.93 and r > 0.4 and fposmod(a * 5.5, 1.0) < 0.4:   # helle Punkte im Saum
					c = Color(1.0, 0.97, 0.88)
			for e in [[Vector2(0.66, 0.24), 1.0], [Vector2(0.42, 0.74), 0.8]]:   # Augenflecken
				var m: float = p.distance_to(e[0]) / e[1]
				if m < 0.035:
					c = Color(0.85, 0.92, 1.0)
				elif m < 0.075:
					c = dark
				elif m < 0.1:
					c = col.lightened(0.65)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.4
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.7
	_bf_mats[kind] = mat
	return mat


## Ein Flügel, leicht gewölbt; side = 1 rechts (+X), -1 links. Vorn ist +Z. Zwei echte Meshes statt negativer Skalierung.
func _bf_wing(side: int) -> ArrayMesh:
	if _bf_wings.has(side):
		return _bf_wings[side]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var quad := [Vector2(i, 0), Vector2(i + 1, 0), Vector2(i + 1, 1), Vector2(i, 0), Vector2(i + 1, 1), Vector2(i, 1)]
		if side > 0:   # Vorderseite bei beiden oben, sonst wäre ein Flügel falsch beleuchtet
			quad.reverse()
		for uv: Vector2 in quad:
			var u := uv.x / 4.0
			st.set_uv(Vector2(u, uv.y))
			st.set_normal(Vector3(side * u * 0.3, 1, 0).normalized())
			st.add_vertex(Vector3(side * (0.006 + u * 0.11), -0.014 * u * u, 0.055 - uv.y * 0.12))
	_bf_wings[side] = st.commit()
	return _bf_wings[side]


func _bf_part(parent: Node3D, r: float, h: float, at: Vector3, tilt: float, mat: Material) -> void:
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = h
	cm.radial_segments = 6
	cm.rings = 2
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.position = at
	mi.rotation.x = tilt
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _new_butterfly() -> Dictionary:
	if _bf_body == null:
		_bf_body = Node3D.new()
		var fur := _wing_mat(Color(0.2, 0.15, 0.1))
		var black := _wing_mat(Color(0.07, 0.06, 0.06))
		_bf_part(_bf_body, 0.009, 0.034, Vector3(0, 0, 0.008), PI / 2, fur)         # Brust
		_bf_part(_bf_body, 0.0065, 0.056, Vector3(0, -0.004, -0.03), PI / 2 - 0.14, black)   # Hinterleib, hängt etwas
		_bf_part(_bf_body, 0.0075, 0.016, Vector3(0, 0.002, 0.029), PI / 2, black)   # Kopf
		for s in [-1, 1]:   # Fühler mit Kolben
			var f := Node3D.new()
			f.position = Vector3(s * 0.003, 0.006, 0.033)
			f.rotation = Vector3(0, s * 0.4, 0)
			_bf_body.add_child(f)
			_bf_part(f, 0.001, 0.036, Vector3(0, 0.007, 0.015), PI / 2 - 0.45, black)
			_bf_part(f, 0.0024, 0.008, Vector3(0, 0.0145, 0.031), PI / 2 - 0.45, black)
	var n: Node3D = _bf_body.duplicate()
	var mat := _bf_mat(randi() % BF_COLORS.size())
	var wings := []
	for side in [-1, 1]:
		var w := MeshInstance3D.new()
		w.mesh = _bf_wing(side)
		w.material_override = mat
		w.position.y = 0.004
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(w)
		wings.append(w)
	n.scale = Vector3.ONE * randf_range(0.85, 1.2)
	add_child(n)
	return {"n": n, "l": wings[0], "r": wings[1], "home": Vector3.ZERO, "ph": randf() * TAU, "spd": randf_range(0.7, 1.3)}


func _exit_tree() -> void:
	if _bf_body:
		_bf_body.free()


## Schlag in Blickrichtung: trifft er einen Schmetterling, gibt es einen kleinen Blutspritzer und er ist weg.
func swat(from: Vector3, dir: Vector3, reach := 2.8) -> bool:
	for b in butterflies:
		var to: Vector3 = b.n.global_position - from
		var along := to.dot(dir)
		if along > 0.0 and along < reach and (to - dir * along).length() < 0.32:
			preload("res://scripts/fx.gd").burst(world, b.n.global_position, Color(0.5, 0.02, 0.03), 9, 1.3, 0.022)
			Sfx.play("hit", b.n.global_position, -14.0)
			b.n.queue_free()
			butterflies.erase(b)
			return true
	return false


## Nur Wiese und Wald, mit Abstand zu Schnee und Wüste (sie fliegen ein paar Meter herum).
func _meadow(x: float, z: float) -> bool:
	return not world.has_method("biome_amount") or (world.biome_amount(x, z, world.BIOME_SNOW) < 0.03 and world.biome_amount(x, z, world.BIOME_DESERT) < 0.03)


## Schmetterlinge: tagsüber bei trockenem Wetter in der Nähe der Kamera über Gras.
func _update_butterflies(cam: Camera3D, delta: float) -> void:
	var at := cam.global_position
	var wk: float = float(world.get("weather_k") if world.get("weather_k") != null else 0.0)
	var want := BUTTERFLY_MAX if _daylight_k() > 0.6 and wk < 0.3 and _outside(at) else 0
	while butterflies.size() < want:
		butterflies.append(_new_butterfly())
		butterflies[-1].home = Vector3(INF, 0, 0)
	while butterflies.size() > want:
		butterflies.pop_back().n.queue_free()
	var t := Time.get_ticks_msec() / 1000.0
	for b in butterflies:
		var n: Node3D = b.n
		if Vector2(b.home.x - at.x, b.home.z - at.z).length() > 26.0:
			# neuer Platz über einer Wiese in der Nähe (nicht im Wasser)
			var a := randf() * TAU
			var r := randf_range(5.0, 22.0)
			var hx := at.x + cos(a) * r
			var hz := at.z + sin(a) * r
			var gy: float = world.ground_y(hx, hz) if world.has_method("ground_y") else at.y - 1.6
			if (world.has_method("water_level") and world.water_level(hx, hz) > gy) or not _meadow(hx, hz):
				n.visible = false   # nächstes Bild ein neuer Versuch
				b.home = Vector3(INF, 0, 0)
				continue
			n.visible = true
			b.home = Vector3(hx, gy, hz)
			n.global_position = b.home + Vector3(0, 0.8, 0)
		var ph: float = b.ph
		var spd: float = b.spd
		var off := Vector3(sin(t * 0.37 * spd + ph) * 2.5 + sin(t * 1.1 + ph * 2.0) * 0.6, 0.0, cos(t * 0.29 * spd + ph) * 2.5 + cos(t * 0.9 + ph) * 0.6)
		var target: Vector3 = b.home + off
		var gy: float = world.ground_y(target.x, target.z) if world.has_method("ground_y") else b.home.y
		target.y = gy + 0.6 + 0.4 * sin(t * 1.7 * spd + ph) + 0.3
		var prev := n.global_position
		n.global_position = prev.lerp(target, minf(1.0, delta * 2.0))
		var mv := n.global_position - prev
		if Vector2(mv.x, mv.z).length() > 0.001:
			n.rotation.y = lerp_angle(n.rotation.y, atan2(mv.x, mv.z), minf(1.0, delta * 8.0))   # Kopf (+Z) voran
		# beide Flügel zugleich hoch und runter (spiegelbildlich), zwischendurch kurz gleiten
		var beat := smoothstep(-0.75, -0.45, sin(t * 0.9 * spd + ph * 3.0))
		var flap := 0.35 + sin(t * 18.0 * spd + ph) * 0.95 * beat
		b.r.rotation.z = flap
		b.l.rotation.z = -flap


## Vogelschwarm: alle ein bis zwei Minuten tagsüber, hoch am Himmel, in V-Form.
func _update_birds(cam: Camera3D, delta: float) -> void:
	var at := cam.global_position
	_bird_t -= delta
	if _bird_t <= 0.0:
		_bird_t = randf_range(50.0, 110.0)
		var wk: float = float(world.get("weather_k") if world.get("weather_k") != null else 0.0)
		if _daylight_k() > 0.5 and wk < 0.6 and _outside(at):
			_spawn_flock(at)
	var t := Time.get_ticks_msec() / 1000.0
	for i in range(birds.size() - 1, -1, -1):
		var b: Dictionary = birds[i]
		b.life -= delta
		var n: Node3D = b.n
		n.global_position += b.vel * delta
		for k in b.wings.size():
			var w: Node3D = b.wings[k]
			w.rotation.z = sin(t * 7.0 + (k / 2) * 0.7) * 0.6
		if b.life <= 0.0:
			n.queue_free()
			birds.remove_at(i)


func _spawn_flock(at: Vector3) -> void:
	var dir := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	var side := dir.cross(Vector3.UP)
	var start := at - dir * 140.0 + side * randf_range(-40.0, 40.0)
	start.y = at.y + randf_range(35.0, 55.0)
	var flock := Node3D.new()
	add_child(flock)
	flock.global_position = start
	flock.look_at(start + dir, Vector3.UP)
	var mat := _wing_mat(Color(0.12, 0.12, 0.14))
	var st := SurfaceTool.new()   # Flügel: vorn gerade, nach außen spitz und nach hinten gezogen
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector3(0, 0, -0.12), Vector3(0.42, 0.05, -0.16), Vector3(0, 0, 0.16), Vector3(0, 0, 0.16), Vector3(0.42, 0.05, -0.16), Vector3(0.36, 0.04, 0.1),
			Vector3(0.42, 0.05, -0.16), Vector3(0.95, 0.0, 0.14), Vector3(0.36, 0.04, 0.1)]:
		st.set_normal(Vector3.UP)
		st.add_vertex(v)
	var bm := st.commit()
	st = SurfaceTool.new()   # Rumpf mit Schnabel und gefächertem Schwanz
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in [-0.05, 0.05]:
		for v in [Vector3(0, 0, -0.42), Vector3(0.07, y, -0.18), Vector3(-0.07, y, -0.18), Vector3(0.07, y, -0.18), Vector3(0.0, 0, 0.3), Vector3(-0.07, y, -0.18),
				Vector3(0, 0, 0.16), Vector3(0.12, 0, 0.42), Vector3(-0.12, 0, 0.42)]:
			st.set_normal(Vector3(0, signf(y), 0))
			st.add_vertex(v)
	var body := st.commit()
	var wings := []
	var count := randi_range(5, 9)
	for i in count:
		var row := (i + 1) / 2
		var sgn := -1 if i % 2 == 1 else 1
		var bird := Node3D.new()
		bird.position = Vector3(sgn * row * 1.6, randf_range(-0.3, 0.3), row * 1.9)   # V-Form (Spitze vorn)
		var bdy := MeshInstance3D.new()
		bdy.mesh = body
		bdy.material_override = mat
		bird.add_child(bdy)
		for s in [-1, 1]:
			var piv := Node3D.new()
			piv.scale.x = s
			var w := MeshInstance3D.new()
			w.mesh = bm
			w.material_override = mat
			w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			piv.add_child(w)
			bird.add_child(piv)
			wings.append(piv)
		bdy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flock.add_child(bird)
	birds.append({"n": flock, "wings": wings, "vel": dir * 9.0, "life": 32.0})


## Springender Fisch: kurzer Bogen aus dem Wasser, Spritzer beim Auftauchen und Eintauchen.
func _update_fish(cam: Camera3D, delta: float) -> void:
	var at := cam.global_position
	_fish_t -= delta
	if _fish_t <= 0.0:
		_fish_t = randf_range(4.0, 11.0)
		var lakes = world.get("lakes")
		if lakes != null and _daylight_k() > 0.2:
			for l in lakes:
				var c := Vector2(l.center)
				if c.distance_to(Vector2(at.x, at.z)) < l.r + 35.0:
					var a := randf() * TAU
					var r: float = randf() * l.r * 0.7
					var y: float = l.h - world.WATER_DROP
					var p := Vector3(c.x + cos(a) * r, y, c.y + sin(a) * r)
					var d := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(0.9, 1.6)
					_jump_fish(p, p + d)
					break
	for i in range(fish_jumps.size() - 1, -1, -1):
		var f: Dictionary = fish_jumps[i]
		f.t += delta / 0.85
		var n: Node3D = f.n
		var k: float = clampf(f.t, 0.0, 1.0)
		var p: Vector3 = f.from.lerp(f.to, k)
		p.y += sin(k * PI) * 0.9
		var vel: Vector3 = (f.to - f.from) + Vector3(0, cos(k * PI) * PI * 0.9, 0)
		n.global_position = p
		if vel.length() > 0.01:
			n.look_at(p + vel, Vector3.UP)
		if k >= 1.0 and not f.splashed:
			f.splashed = true
			_splash(f.to)
		if f.t > 1.15:
			n.queue_free()
			fish_jumps.remove_at(i)


var _fish_mat: StandardMaterial3D


func _jump_fish(from: Vector3, to: Vector3) -> void:
	if _fish_mat == null:
		_fish_mat = StandardMaterial3D.new()
		_fish_mat.albedo_color = Color(0.55, 0.62, 0.66)
		_fish_mat.metallic = 0.5
		_fish_mat.roughness = 0.35
	var n := Node3D.new()
	if ResourceLoader.exists("res://assets/models/fish.glb"):   # dein Fischmodell; Kästchen-Fisch bleibt als Ersatz
		var fm: Node3D = load("res://assets/models/fish.glb").instantiate()
		fm.position.y = -0.1
		fm.rotation.y = PI   # Modell schaut nach +Z, look_at richtet -Z nach vorn
		n.add_child(fm)
		add_child(n)
		n.global_position = from
		fish_jumps.append({"n": n, "from": from, "to": to, "t": 0.0, "splashed": false})
		_splash(from)
		return
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.09, 0.12, 0.36)
	body.mesh = bm
	body.material_override = _fish_mat
	n.add_child(body)
	var tail := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.02, 0.14, 0.1)
	tail.mesh = tm
	tail.material_override = _fish_mat
	tail.position.z = 0.22
	n.add_child(tail)
	add_child(n)
	n.global_position = from
	fish_jumps.append({"n": n, "from": from, "to": to, "t": 0.0, "splashed": false})
	_splash(from)


func _splash(p: Vector3) -> void:
	var sp := CPUParticles3D.new()
	sp.one_shot = true
	sp.emitting = true
	sp.amount = 14
	sp.lifetime = 0.6
	sp.explosiveness = 0.95
	sp.direction = Vector3.UP
	sp.spread = 35.0
	sp.initial_velocity_min = 1.2
	sp.initial_velocity_max = 2.4
	sp.gravity = Vector3(0, -7.0, 0)
	sp.scale_amount_min = 0.5
	sp.scale_amount_max = 1.0
	var sm := SphereMesh.new()
	sm.radius = 0.03
	sm.height = 0.06
	sm.radial_segments = 6
	sm.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.93, 1.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = m
	sp.mesh = sm
	add_child(sp)
	sp.global_position = p + Vector3.UP * 0.05
	get_tree().create_timer(1.0, false).timeout.connect(sp.queue_free)
	Sfx.play("splash", p, -14.0)


## Staub, der in Höhlen und Dungeons langsam durch die Luft treibt.
func _make_dust() -> void:
	dust = CPUParticles3D.new()
	dust.amount = 90
	dust.lifetime = 7.0
	dust.preprocess = 4.0
	dust.local_coords = false
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(7, 2.5, 7)
	dust.direction = Vector3(1, 0.2, 0)
	dust.spread = 180.0
	dust.initial_velocity_min = 0.02
	dust.initial_velocity_max = 0.12
	dust.gravity = Vector3(0, -0.01, 0)
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0))
	curve.add_point(Vector2(0.3, 1))
	curve.add_point(Vector2(0.7, 1))
	curve.add_point(Vector2(1, 0))
	dust.scale_amount_curve = curve
	var qm := QuadMesh.new()
	qm.size = Vector2(0.035, 0.035)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.92, 0.75, 0.7)
	m.albedo_texture = preload("res://scripts/torch_flame.gd").soft_dot()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.emission_enabled = true
	m.emission = Color(0.5, 0.42, 0.3)
	qm.material = m
	dust.mesh = qm
	dust.emitting = false
	add_child(dust)


func _make_rainbow() -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE
	rainbow = MeshInstance3D.new()
	rainbow.mesh = qm
	rainbow_mat = ShaderMaterial.new()
	rainbow_mat.shader = load("res://shaders/rainbow.gdshader")
	rainbow_mat.render_priority = -8
	rainbow.material_override = rainbow_mat
	rainbow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rainbow.visible = false
	add_child(rainbow)


## Nach einem Regen am Tag: Regenbogen um den Punkt gegenüber der Sonne (blendet ein und aus).
func _update_rainbow(cam: Camera3D, delta: float) -> void:
	var wk: float = float(world.get("weather_k") if world.get("weather_k") != null else 0.0)
	if wk > 0.7:
		_was_wet = true
	elif _was_wet and wk < 0.45 and str(world.get("weather")) == "clear":
		_was_wet = false
		if _daylight_k() > 0.5:
			rainbow_t = RAINBOW_TIME
	rainbow_t = maxf(0.0, rainbow_t - delta)
	var sun = world.get("sun")
	var at := cam.global_position
	var k := smoothstep(0.0, 15.0, rainbow_t) * smoothstep(RAINBOW_TIME, RAINBOW_TIME - 20.0, rainbow_t)
	k *= _daylight_k() * clampf(1.0 - (wk - 0.25) * 3.0, 0.0, 1.0) * (1.0 if _outside(at) else 0.0)
	rainbow.visible = k > 0.01 and sun is Node3D
	if not rainbow.visible:
		return
	var to_sun: Vector3 = (sun as Node3D).global_transform.basis.z.normalized()
	var anti := -to_sun
	anti.y = clampf(anti.y, -0.35, -0.02)   # Mitte knapp unter dem Horizont: schöner Bogen
	anti = anti.normalized()
	var rad := cam.far * 0.55   # Bogen liegt schräg weiter weg: muss vor der Sichtgrenze bleiben
	var c := at + anti * rad
	var size := rad * 2.0   # Quad reicht bis 45 Grad um die Mitte
	rainbow.global_transform = Transform3D(Basis.looking_at(at - c, Vector3.UP).scaled(Vector3.ONE * size), c)
	rainbow_mat.set_shader_parameter("strength", k)
	rainbow_mat.set_shader_parameter("cam_y", at.y)


## Sternschnuppe: heller Strich mit Schweif, fliegt in einer knappen Sekunde schräg über den Himmel.
func _update_meteor(cam: Camera3D, delta: float) -> void:
	if meteor == null:
		var qm := QuadMesh.new()
		qm.size = Vector2.ONE
		meteor = MeshInstance3D.new()
		meteor.mesh = qm
		meteor_mat = StandardMaterial3D.new()
		meteor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		meteor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		meteor_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		meteor_mat.disable_fog = true
		meteor_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		meteor_mat.render_priority = -9
		var tex := GradientTexture2D.new()   # Kopf rechts hell, Schweif nach links verblassend
		tex.fill_from = Vector2(1, 0.5)
		tex.fill_to = Vector2(0, 0.5)
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.08, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(0.85, 0.92, 1.0, 0.8), Color(0.6, 0.75, 1.0, 0.0)])
		tex.gradient = g
		tex.width = 64
		tex.height = 4
		meteor_mat.albedo_texture = tex
		meteor.material_override = meteor_mat
		meteor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		meteor.visible = false
		add_child(meteor)
	if _meteor.is_empty():
		meteor.visible = false
		if _sky_k < 0.6:
			return
		_meteor_t -= delta
		if _meteor_t > 0.0:
			return
		_meteor_t = randf_range(18.0, 50.0)
		var a := randf() * TAU
		var from := Vector3(cos(a), randf_range(0.35, 0.8), sin(a)).normalized()
		var side := from.cross(Vector3.UP).normalized() * (1.0 if randf() < 0.5 else -1.0)
		_meteor = {"from": from, "dir": (side - Vector3.UP * 0.45).normalized(), "t": 0.0, "len": randf_range(0.7, 1.1)}
		return
	_meteor.t += delta
	var life: float = _meteor.len
	if _meteor.t >= life:
		_meteor = {}
		meteor.visible = false
		return
	var u: float = _meteor.t / life
	var rad := cam.far * 0.9
	var at := cam.global_position
	var head: Vector3 = (_meteor.from + _meteor.dir * u * 0.5).normalized()
	var p := at + head * rad
	var tail_dir: Vector3 = -_meteor.dir
	var to_cam := (at - p).normalized()
	var x := -tail_dir   # Quad-X zeigt zum Kopf
	var y := to_cam.cross(x).normalized()
	var length := rad * 0.12
	var b := Basis(x * length, y * rad * 0.005, to_cam)
	meteor.global_transform = Transform3D(b, p - x * length * 0.5)
	meteor.visible = true
	meteor_mat.albedo_color = Color(1, 1, 1, sin(u * PI) * _sky_k)


func _make_aurora() -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE
	aurora = MeshInstance3D.new()
	aurora.mesh = qm
	aurora_mat = ShaderMaterial.new()
	aurora_mat.shader = load("res://shaders/aurora.gdshader")
	aurora_mat.render_priority = -9
	aurora.material_override = aurora_mat
	aurora.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aurora.visible = false
	add_child(aurora)


## Ist heute eine Nordlicht-Nacht? Etwa jede dritte Nacht, für alle Mitspieler gleich (Weltsamen + Nacht).
func aurora_night() -> bool:
	var day := int(world.get("day_count") if world.get("day_count") != null else 0)
	var hr := float(world.get("hour") if world.get("hour") != null else 12.0)
	var night := day if hr >= 12.0 else day - 1
	var seed_v := int(world.get("world_seed") if world.get("world_seed") != null else 0)
	return absi(hash(seed_v * 53 + night * 7 + 3)) % 3 == 0


## Nordlicht: breiter Lichtvorhang tief am Nordhimmel, nur in klaren Nordlicht-Nächten.
func _update_aurora(cam: Camera3D, delta: float) -> void:
	var want := _sky_k if aurora_night() else 0.0
	_aurora_k = move_toward(_aurora_k, want, delta * 0.15)
	aurora.visible = _aurora_k > 0.01
	if not aurora.visible:
		return
	var at := cam.global_position
	var rad := cam.far * 0.8
	var dir := Vector3(0, 0.32, -1).normalized()   # Norden ist -z
	var c := at + dir * rad
	var b := Basis.looking_at(at - c, Vector3.UP)
	aurora.global_transform = Transform3D(b.scaled(Vector3(rad * 2.6, rad * 0.9, 1.0)), c)
	aurora_mat.set_shader_parameter("strength", _aurora_k)


func _make_puddles() -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE
	qm.orientation = PlaneMesh.FACE_Y
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = qm
	mm.instance_count = PUDDLE_MAX
	mm.visible_instance_count = 0
	puddles = MultiMeshInstance3D.new()
	puddles.multimesh = mm
	puddle_mat = StandardMaterial3D.new()
	puddle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puddle_mat.albedo_color = Color(0.22, 0.27, 0.32, 0.0)
	puddle_mat.metallic = 0.7
	puddle_mat.roughness = 0.06
	puddle_mat.specular = 0.9
	var tex := GradientTexture2D.new()   # weicher, runder Rand
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)])
	tex.gradient = g
	tex.width = 64
	tex.height = 64
	puddle_mat.albedo_texture = tex
	puddles.material_override = puddle_mat
	puddles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(puddles)


## Pfützen auf ebenen, freien Flächen rund um die Kamera; ihre Stärke folgt der Nässe.
func _update_puddles(cam: Camera3D, delta: float) -> void:
	if puddles == null:
		_make_puddles()
	var wk: float = float(world.get("weather_k") if world.get("weather_k") != null else 0.0)
	wet = move_toward(wet, wk, delta * (0.05 if wk > wet else 0.006))   # trocknet in ~3 Minuten
	var at := cam.global_position
	puddles.visible = SHOW_PUDDLES and wet > 0.02 and _outside(at)
	if not puddles.visible:
		return
	if Vector2(at.x - _puddle_at.x, at.z - _puddle_at.z).length() > 14.0:
		_puddle_at = at
		_place_puddles(at)
	puddle_mat.albedo_color = Color(0.22, 0.27, 0.32, 0.75 * smoothstep(0.0, 0.6, wet))


func _place_puddles(at: Vector3) -> void:
	if not world.has_method("h_at"):
		return
	var mm := puddles.multimesh
	var structs = world.get("structures")
	var cx := floori(at.x)
	var cz := floori(at.z)
	var n := 0
	# feste Stellen je Feld (Hash), damit Pfützen beim Zurückkommen wieder am selben Ort liegen
	var cells := []
	for dx in range(-28, 29):
		for dz in range(-28, 29):
			var hsh := absi(hash(Vector2i(cx + dx, cz + dz))) % 1000
			if hsh < 30:
				cells.append(Vector3i(cx + dx, hsh, cz + dz))
	cells.sort_custom(func(a, b): return Vector2(a.x - cx, a.z - cz).length_squared() < Vector2(b.x - cx, b.z - cz).length_squared())
	for c in cells:
		if n >= PUDDLE_MAX:
			break
		var x: int = c.x
		var z: int = c.z
		var hsh: int = c.y
		var h: int = world.h_at(x, z)
		var flat := true
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
			if world.h_at(x + o.x, z + o.y) != h:
				flat = false
				break
		if not flat or world.water_level(x + 0.5, z + 0.5) > -1000.0:
			continue
		if structs is Dictionary and (structs.has(Vector3i(x, h, z)) or structs.has(Vector3i(x, h - 1, z))):
			continue
		if world.has_method("in_dungeon") and not world.in_dungeon(Vector3(x + 0.5, h, z + 0.5)).is_empty():
			continue
		var sz := 0.8 + (hsh % 7) * 0.22
		var rot := float(hsh) * 0.37
		var b := Basis(Vector3.UP, rot).scaled(Vector3(sz, 1.0, sz * 0.7))
		mm.set_instance_transform(n, Transform3D(b, Vector3(x + 0.5, h + 0.015, z + 0.5)))
		n += 1
	mm.visible_instance_count = n
