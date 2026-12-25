extends Node3D
## Hand mit Fingergelenken (tools/make_hands.py -> hand_rig.glb), rechte Hand; links gespiegelt.
## Handraum: Handgelenk im Ursprung, +Y zu den Fingern, +Z Handrücken, Daumen bei -X.
## Griff (Node3D "GripR"/"GripL"): +Y = Stiel zur Daumenseite, +Z = vom Unterarm weg. Meta "hand" = [Haltung, Radius, Drehspiel].

## Griffe um Stiele: [Radius, Stielmitte y, z im Handraum, [Finger 1-4: Grund, Mitte, Ende; Daumen: beugen, spreizen, drehen, Mitte, Ende]] (tools/solve_grips.py)
const WRAP := [
	[
		[0.004, 0.0790, -0.0212, [[1.37, 1.83, 1.04], [1.37, 1.82, 1.01], [1.36, 1.80, 1.00], [0.90, 1.76, 0.97], [-0.15, 0.43, -0.87, 1.05, 0.70]]],
		[0.008, 0.0790, -0.0256, [[1.11, 1.69, 0.92], [1.27, 1.69, 0.98], [1.24, 1.62, 1.03], [0.85, 1.50, 0.84], [-0.05, 0.51, -0.87, 1.05, 0.69]]],
		[0.012, 0.0779, -0.0296, [[0.99, 1.43, 0.78], [1.19, 1.45, 0.84], [1.09, 1.41, 0.80], [0.85, 1.27, 0.70], [0.06, 0.60, -0.87, 1.05, 0.68]]],
		[0.016, 0.0768, -0.0336, [[0.93, 1.24, 0.67], [0.99, 1.31, 0.72], [0.96, 1.26, 0.71], [0.81, 1.08, 0.59], [0.13, 0.68, -0.82, 1.05, 0.71]]],
		[0.020, 0.0756, -0.0376, [[0.85, 1.10, 0.61], [0.92, 1.20, 0.66], [0.88, 1.15, 0.63], [0.73, 0.96, 0.54], [0.43, 0.60, -0.76, 0.91, 0.76]]],
		[0.025, 0.0742, -0.0426, [[0.76, 0.99, 0.56], [0.84, 1.10, 0.64], [0.80, 1.05, 0.60], [0.65, 0.87, 0.47], [0.57, 0.75, -0.75, 0.86, 0.58]]],
		[0.028, 0.0734, -0.0456, [[0.72, 0.94, 0.54], [0.80, 1.06, 0.59], [0.76, 1.01, 0.56], [0.63, 0.82, 0.45], [0.58, 0.79, -0.64, 0.79, 0.59]]],
		[0.031, 0.0726, -0.0490, [[0.68, 0.91, 0.51], [0.77, 1.01, 0.56], [0.73, 0.96, 0.55], [0.59, 0.79, 0.46], [0.53, 0.79, -0.49, 0.58, 0.69]]],
		[0.034, 0.0717, -0.0524, [[0.65, 0.87, 0.47], [0.73, 0.98, 0.57], [0.71, 0.93, 0.51], [0.58, 0.75, 0.42], [0.63, 0.78, -0.79, 0.10, 0.68]]],
		[0.038, 0.0706, -0.0568, [[0.63, 0.82, 0.46], [0.71, 0.93, 0.55], [0.67, 0.89, 0.51], [0.55, 0.72, 0.41], [-0.10, 0.79, 0.09, 0.79, 0.68]]],
	],
	[
		[0.004, 0.0790, -0.0212, [[1.37, 1.83, 1.04], [1.37, 1.82, 1.01], [1.36, 1.80, 1.00], [1.11, 1.76, 0.96], [-0.19, 0.41, -0.87, 1.04, 0.66]]],
		[0.008, 0.0790, -0.0252, [[0.99, 1.69, 0.93], [1.28, 1.69, 1.02], [1.28, 1.62, 0.98], [1.01, 1.50, 0.83], [-0.01, 0.42, -0.87, 0.93, 0.62]]],
		[0.012, 0.0779, -0.0296, [[0.88, 1.43, 0.80], [1.18, 1.45, 0.84], [1.07, 1.41, 0.77], [0.97, 1.26, 0.69], [0.09, 0.51, -0.87, 0.96, 0.63]]],
		[0.016, 0.0768, -0.0336, [[0.82, 1.26, 0.68], [0.98, 1.31, 0.73], [0.96, 1.27, 0.69], [0.84, 1.10, 0.63], [0.21, 0.57, -0.86, 0.91, 0.59]]],
		[0.020, 0.0756, -0.0376, [[0.79, 1.10, 0.61], [0.90, 1.20, 0.67], [0.88, 1.17, 0.64], [0.76, 0.99, 0.59], [0.39, 0.57, -0.77, 0.90, 0.59]]],
		[0.025, 0.0742, -0.0430, [[0.72, 0.96, 0.53], [0.82, 1.10, 0.60], [0.80, 1.06, 0.61], [0.68, 0.91, 0.54], [0.47, 0.74, -0.75, 0.86, 0.58]]],
		[0.028, 0.0734, -0.0468, [[0.68, 0.89, 0.50], [0.79, 1.03, 0.60], [0.76, 1.01, 0.59], [0.65, 0.86, 0.51], [0.50, 0.79, -0.67, 0.79, 0.57]]],
		[0.031, 0.0726, -0.0498, [[0.64, 0.86, 0.48], [0.75, 0.99, 0.60], [0.73, 0.98, 0.54], [0.63, 0.82, 0.49], [0.49, 0.79, -0.49, 0.74, 0.57]]],
		[0.034, 0.0717, -0.0532, [[0.62, 0.82, 0.44], [0.72, 0.96, 0.56], [0.71, 0.93, 0.55], [0.60, 0.80, 0.45], [0.49, 0.79, -0.28, 0.72, 0.62]]],
		[0.038, 0.0706, -0.0576, [[0.59, 0.77, 0.43], [0.69, 0.91, 0.53], [0.68, 0.89, 0.49], [0.58, 0.77, 0.43], [0.18, 0.79, -0.05, 0.70, 0.62]]],
	],
	[
		[0.004, 0.0790, -0.0216, [[1.37, 1.83, 1.04], [1.37, 1.82, 1.01], [1.36, 1.80, 1.00], [1.48, 1.68, 0.94], [-0.19, 0.36, -0.86, 1.00, 0.61]]],
		[0.008, 0.0790, -0.0256, [[0.77, 1.66, 0.90], [1.24, 1.69, 0.96], [1.35, 1.57, 1.03], [1.09, 1.45, 0.79], [-0.02, 0.38, -0.87, 0.91, 0.61]]],
		[0.012, 0.0779, -0.0296, [[0.71, 1.43, 0.81], [1.14, 1.47, 0.81], [1.07, 1.40, 0.78], [0.97, 1.27, 0.70], [0.08, 0.46, -0.87, 0.93, 0.59]]],
		[0.016, 0.0768, -0.0344, [[0.68, 1.24, 0.69], [0.98, 1.29, 0.71], [0.97, 1.26, 0.70], [0.86, 1.13, 0.65], [0.21, 0.49, -0.81, 0.93, 0.56]]],
		[0.020, 0.0756, -0.0392, [[0.68, 1.01, 0.67], [0.89, 1.17, 0.65], [0.88, 1.15, 0.67], [0.79, 1.05, 0.60], [0.40, 0.54, -0.77, 0.88, 0.59]]],
		[0.025, 0.0742, -0.0446, [[0.64, 0.86, 0.57], [0.80, 1.06, 0.60], [0.80, 1.06, 0.60], [0.72, 0.96, 0.54], [0.50, 0.62, -0.72, 0.71, 0.61]]],
		[0.028, 0.0734, -0.0476, [[0.62, 0.80, 0.50], [0.76, 1.01, 0.58], [0.77, 1.01, 0.57], [0.69, 0.91, 0.52], [0.51, 0.73, -0.65, 0.78, 0.57]]],
		[0.031, 0.0726, -0.0510, [[0.58, 0.77, 0.46], [0.73, 0.96, 0.54], [0.73, 0.98, 0.55], [0.67, 0.87, 0.49], [0.49, 0.74, -0.49, 0.74, 0.58]]],
		[0.034, 0.0717, -0.0540, [[0.55, 0.73, 0.43], [0.69, 0.93, 0.56], [0.71, 0.94, 0.52], [0.64, 0.84, 0.49], [0.49, 0.76, -0.33, 0.72, 0.62]]],
		[0.038, 0.0706, -0.0584, [[0.52, 0.70, 0.38], [0.67, 0.87, 0.53], [0.68, 0.89, 0.51], [0.62, 0.80, 0.47], [0.42, 0.79, -0.18, 0.67, 0.63]]],
	],
	[
		[0.004, 0.0790, -0.0232, [[0.65, 1.83, 1.03], [1.37, 1.82, 1.01], [1.48, 1.68, 1.11], [1.19, 1.57, 0.86], [-0.16, 0.29, -0.85, 0.93, 0.67]]],
		[0.008, 0.0790, -0.0276, [[0.59, 1.59, 0.86], [1.15, 1.62, 0.90], [1.15, 1.50, 0.84], [1.06, 1.41, 0.78], [-0.04, 0.36, -0.87, 0.92, 0.63]]],
		[0.012, 0.0779, -0.0316, [[0.56, 1.31, 0.86], [1.07, 1.41, 0.82], [1.03, 1.38, 0.76], [0.97, 1.29, 0.70], [0.02, 0.36, -0.74, 0.93, 0.67]]],
		[0.016, 0.0768, -0.0360, [[0.56, 1.03, 0.87], [0.96, 1.26, 0.71], [0.94, 1.26, 0.72], [0.89, 1.17, 0.68], [0.16, 0.35, -0.65, 0.90, 0.61]]],
		[0.020, 0.0756, -0.0404, [[0.58, 0.79, 0.87], [0.86, 1.13, 0.65], [0.88, 1.15, 0.66], [0.82, 1.08, 0.63], [0.20, 0.40, -0.53, 0.89, 0.62]]],
		[0.025, 0.0742, -0.0454, [[0.52, 0.68, 0.70], [0.77, 1.03, 0.56], [0.80, 1.06, 0.60], [0.76, 1.01, 0.56], [0.25, 0.47, -0.41, 0.86, 0.63]]],
		[0.028, 0.0734, -0.0488, [[0.50, 0.65, 0.60], [0.73, 0.96, 0.55], [0.76, 1.01, 0.60], [0.73, 0.96, 0.54], [0.31, 0.54, -0.38, 0.82, 0.65]]],
		[0.031, 0.0726, -0.0518, [[0.47, 0.65, 0.45], [0.69, 0.93, 0.50], [0.73, 0.98, 0.53], [0.69, 0.94, 0.51], [0.43, 0.63, -0.35, 0.80, 0.64]]],
		[0.034, 0.0717, -0.0548, [[0.46, 0.61, 0.39], [0.67, 0.87, 0.49], [0.71, 0.93, 0.55], [0.68, 0.89, 0.49], [0.48, 0.70, -0.33, 0.70, 0.62]]],
		[0.038, 0.0706, -0.0588, [[0.43, 0.59, 0.32], [0.63, 0.84, 0.45], [0.67, 0.89, 0.52], [0.64, 0.86, 0.51], [0.45, 0.75, -0.23, 0.65, 0.62]]],
	],
]
const TILTS := [0.1396, 0.2443, 0.384, 0.5411]   # so schräg liegt der Stiel dabei in der Hand (8, 14, 22, 31 Grad)
## Andere Haltungen: [Ursprung im Handraum, Richtung +Y, Richtung +Z, Finger]
const POSES := {
	"rest": [Vector3(0, 0.08, -0.03), Vector3(-1, 0, 0), Vector3(0, 1, 0), [[0.24, 0.42, 0.21], [0.31, 0.52, 0.26], [0.38, 0.6, 0.28], [0.45, 0.63, 0.31], [0.17, 0.09, -0.17, 0.21, 0.26]]],
	# drei Finger ziehen die Sehne, der Pfeil liegt zwischen Zeige- und Mittelfinger
	"hook": [Vector3(-0.0187, 0.1157, -0.0313), Vector3(-1, 0, 0), Vector3(0, 1, 0), [[0.38, 1.54, 0.66], [0.38, 1.54, 0.66], [0.38, 1.54, 0.66], [0.9, 1.5, 0.7], [0.5, -0.1, -0.5, 0.5, 0.5]]],
	# flache Hand trägt etwas
	"tray": [Vector3(0.0, 0.062, -0.0235), Vector3(0, 0, -1), Vector3(0, 1, 0), [[0.1, 0.2, 0.12], [0.08, 0.2, 0.12], [0.1, 0.22, 0.14], [0.16, 0.26, 0.16], [-0.1, 0.45, 0.0, 0.1, 0.15]]],
	# Daumen und Zeigefinger halten einen Bolzen, er zeigt entlang der Finger nach vorn
	"pinch": [Vector3(-0.0431, 0.1150, -0.0602), Vector3(-0.0682, 0.9947, -0.0766), Vector3(-0.0052, 0.0764, 0.9971), [[1.12, 1.32, 0.34], [1.26, 1.43, 0.40], [1.36, 1.53, 0.47], [1.43, 1.57, 0.50], [-0.09, -0.03, 0.34, 0.82, 0.53]]],
}
const CUFF_Y := -0.062   # Stoffwickel am Unterarm, die Armschiene hat ihre Lage im Modell
var left := false
var sk: Skeleton3D
const ELBOW := 0.25     # so weit hinter dem Handgelenk sitzt der Ellbogen im Modell
var _cuff := Node3D.new()   # folgt dem Unterarm
var _sleeve: Node3D         # Ärmel am Oberarm, nur beim späteren Aussehen
var _cur: Array = []
var _from: Array = []   # Fingerstellung beim letzten Griffwechsel
var _mix := 1.0
var _last := ""
var _grip: Node
var _bones := PackedInt32Array()
var _rest: Array[Quaternion] = []
var skin: ShaderMaterial
var firm := 0.0        # 1 = packt fest zu (Schlag, Bogen spannen), 0 = hält locker
var _life := 0.0
var _shift := -4.0     # Nachfassen: < 0 wartet, 0 bis 1 laufen die Finger durch


func setup(is_left: bool, tint: Color, band: String) -> void:
	left = is_left
	var m: Node3D = load("res://assets/models/items/hand_rig.glb").instantiate()
	add_child(m)
	sk = m.find_children("*", "Skeleton3D", true, false)[0]
	for f in ["f1", "f2", "f3", "f4", "th"]:
		for c in ["a", "b", "c"]:
			_bones.append(sk.find_bone(f + c))
			_rest.append(sk.get_bone_rest(_bones[-1]).basis.get_rotation_quaternion())
	# Handgelenkknochen = Handraum
	var t := Transform3D.IDENTITY
	var n: Node = sk
	while n != self:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	m.transform = (t * sk.get_bone_global_rest(sk.find_bone("wrist"))).affine_inverse() * m.transform
	if left:
		m.transform = Transform3D(Basis.from_scale(Vector3(-1, 1, 1))) * m.transform
	var cuff: Node3D = load("res://assets/models/items/%s.glb" % band).instantiate()   # Stoffwickel oder Armschiene
	_cuff.add_child(cuff)
	add_child(_cuff)
	if band == "wrist_rag":
		cuff.position.y = CUFF_Y
		cuff.scale = Vector3(1.12, 1.0, 0.9)
	else:
		_sleeve = load("res://assets/models/items/arm_sleeve.glb").instantiate()
		_sleeve.position.y = -ELBOW
		_cuff.add_child(_sleeve)
		_sleeve.find_children("*", "MeshInstance3D", true, false)[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cuff.find_children("*", "MeshInstance3D", true, false)[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mi: MeshInstance3D = m.find_children("*", "MeshInstance3D", true, false)[0]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: BaseMaterial3D = mi.get_active_material(0)
	skin = ShaderMaterial.new()
	skin.shader = preload("res://shaders/hand_skin.gdshader")
	skin.set_shader_parameter("skin_color_map", mat.albedo_texture)
	skin.set_shader_parameter("skin_normal_map", mat.normal_texture)
	skin.set_shader_parameter("skin_rough_map", mat.roughness_texture)
	skin.set_shader_parameter("skin_pore_map", _pores())
	var c := tint * Color(0.87, 0.83, 0.75)   # wettergegerbt statt blass
	skin.set_shader_parameter("skin_tint", Vector3(c.r, c.g, c.b))
	mi.material_override = skin


static var _pore: NoiseTexture2D


static func _pores() -> NoiseTexture2D:
	if _pore == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.frequency = 0.09
		_pore = NoiseTexture2D.new()
		_pore.noise = n
		_pore.seamless = true
		_pore.generate_mipmaps = true
		_pore.as_normal_map = true
		_pore.bump_strength = 4.0
	return _pore


## Biegt Handgelenk und Ellbogen: der Unterarm zeigt zum Ellbogen, der Oberarm zur Schulter (Stellen in der Welt). Gleich nach dem Setzen der Hand aufrufen.
func bend(elbow: Vector3, shoulder: Vector3) -> void:
	var inv := global_transform.affine_inverse()
	var e := (inv * elbow).normalized()
	var s := (inv * shoulder - e * ELBOW).normalized()
	var q := Quaternion(Vector3.DOWN, e)
	_cuff.quaternion = q
	if _sleeve:
		_sleeve.quaternion = Quaternion(Vector3.DOWN, q.inverse() * s)
	if left:
		e.x = -e.x
		s.x = -s.x
		q = Quaternion(Vector3.DOWN, e)
	sk.set_bone_pose_rotation(sk.find_bone("fore"), q)
	sk.set_bone_pose_rotation(sk.find_bone("upper"), Quaternion(Vector3.DOWN, q.inverse() * s))


## Lage eines Stiels mit Radius r in der Hand, um tilt schräg (TILTS).
func wrap_frame(r: float, tilt: float) -> Transform3D:
	var o := Vector3.ZERO
	for c in _corners(r, tilt):
		o += Vector3(0, c[0][1], c[0][2]) * c[1]
	return _side(o, Vector3(-cos(tilt), sin(tilt), 0), Vector3(sin(tilt), cos(tilt), 0))


func _side(o: Vector3, y: Vector3, z: Vector3) -> Transform3D:
	if left:
		o.x = -o.x
		y.x = -y.x
		z.x = -z.x
	return Transform3D(Basis(y.cross(z), y, z), o)


## Die vier Tabellenzeilen um (r, tilt) mit ihren Anteilen.
func _corners(r: float, tilt: float) -> Array:
	var a := 0
	while a < TILTS.size() - 2 and tilt > TILTS[a + 1]:
		a += 1
	var u := clampf((tilt - TILTS[a]) / (TILTS[a + 1] - TILTS[a]), 0.0, 1.0)
	var i := 0
	while i < WRAP[0].size() - 2 and r > WRAP[0][i + 1][0]:
		i += 1
	var t := clampf((r - WRAP[0][i][0]) / (WRAP[0][i + 1][0] - WRAP[0][i][0]), 0.0, 1.0)
	return [[WRAP[a][i], (1.0 - u) * (1.0 - t)], [WRAP[a][i + 1], (1.0 - u) * t], [WRAP[a + 1][i], u * (1.0 - t)], [WRAP[a + 1][i + 1], u * t]]


func pose_frame(what: String) -> Transform3D:
	return _side(POSES[what][0], POSES[what][1], POSES[what][2])


## Stellt die Finger ein; beim Wechsel der Haltung gehen sie nacheinander in einer Viertelsekunde über.
func take(what: String, r: float, tilt: float, delta: float, grip: Node) -> void:
	var goal: Array = []
	if what == "wrap":
		var cs := _corners(r, tilt)
		for f in 5:
			var w := []
			for j in cs[0][0][3][f].size():
				w.append(cs.reduce(func(sum, c): return sum + c[0][3][f][j] * c[1], 0.0))
			goal.append(w)
	else:
		goal = POSES[what][3]
	var id := what + str(r)
	if id != _last:
		_mix = 0.0 if grip == _grip and _last != "" else 1.0   # anderer Gegenstand: gleich richtig greifen, sonst stecken die Finger kurz darin
		_last = id
		_from = _cur
	_grip = grip
	_mix = minf(1.0, _mix + delta * 4.5)
	_cur = goal.duplicate(true)
	if _mix < 1.0:
		for f in 5:
			var k := smoothstep(0.0, 1.0, clampf(_mix * 1.6 - [0.45, 0.3, 0.15, 0.0, 0.6][f], 0.0, 1.0))   # vom kleinen Finger zum Daumen
			for j in goal[f].size():
				_cur[f][j] = lerpf(_from[f][j], goal[f][j], k)
	var loose := _loose(what, delta)
	for f in 4:
		for j in 3:
			sk.set_bone_pose_rotation(_bones[f * 3 + j], _rest[f * 3 + j] * Quaternion(Vector3.RIGHT, -_cur[f][j] + loose[f] * [1.0, 0.7, 0.4][j]))
	var d: Array = _cur[4].duplicate()
	d[3] -= loose[4]
	d[4] -= loose[4] * 0.6
	sk.set_bone_pose_rotation(_bones[12], _rest[12] * Quaternion(Vector3.BACK, d[1]) * Quaternion(Vector3.RIGHT, -d[0]) * Quaternion(Vector3.UP, d[2]))
	sk.set_bone_pose_rotation(_bones[13], _rest[13] * Quaternion(Vector3.RIGHT, -d[3]))
	sk.set_bone_pose_rotation(_bones[14], _rest[14] * Quaternion(Vector3.RIGHT, -d[4]))


## Um wie viel jeder Finger gerade offener steht als der feste Griff (nie enger, sonst steckt er im Stiel): lockeres Spiel und ab und zu Nachfassen.
func _loose(what: String, delta: float) -> Array:
	var amount: float = {"wrap": 1.0, "rest": 1.0, "tray": 0.35}.get(what, 0.0) * (1.0 - firm)
	_life += delta
	if firm > 0.3 or what != "wrap":
		_shift = minf(_shift, -2.0)
	_shift += delta * (1.0 if _shift < 0.0 else 0.85)
	if _shift > 1.0:
		_shift = -randf_range(6.0, 15.0)
	var out := []
	for f in 5:
		var a := 0.035 + 0.03 * sin(_life * 0.9 + f * 1.1 + (2.0 if left else 0.0)) + 0.015 * sin(_life * 2.3 + f * 2.0)
		if _shift > 0.0:   # vom Zeigefinger zum kleinen, der Daumen zuletzt
			a += 0.34 * sin(PI * clampf((_shift - f * 0.13) / 0.45, 0.0, 1.0))
		out.append(maxf(a, 0.0) * amount)
	out[4] *= 0.6
	return out
