extends Node3D
## Gefangenes Tier auf dem Arm: quer vor der Brust, die Hände halten die zusammengebundenen Läufe (Schaf) oder den Leib (Huhn).
## Gleich in der eigenen Ansicht (player.gd) und beim Mitspieler (remote_player.gd).

const Animal := preload("res://scripts/animal.gd")
const AnimUtil := preload("res://scripts/anim_util.gd")
const SLOW := {"sheep": 0.7, "chicken": 0.92}   # so viel langsamer geht man damit
const EYE := {"sheep": Vector3(0, -0.72, -0.62), "chicken": Vector3(0.02, -0.5, -0.5)}   # vor der Kamera
const CHEST := {"sheep": Vector3(0, 0.8, 0.36), "chicken": Vector3(0, 0.98, 0.32)}       # an der Figur
const HOLD := {"sheep": 0.27, "chicken": 0.075}   # Hände so weit von der Mitte

var kind := "sheep"
var _body: Node3D
var _t := randf() * 9.0
var _call := randf_range(4.0, 9.0)


func _init(k := "sheep") -> void:
	kind = k


func _ready() -> void:
	_body = load(Animal.MODELS[kind]).instantiate()
	add_child(_body)
	_body.rotation.y = PI / 2   # Kopf nach rechts
	_body.scale = Vector3.ONE * (0.72 if kind == "sheep" else 0.95)
	AnimUtil.loop(AnimUtil.setup(_body, "animal"), "idle")
	for side in [1.0, -1.0]:   # rechts, links
		var g := Node3D.new()
		g.name = "GripR" if side > 0.0 else "GripL"
		g.transform = Transform3D(Basis(Vector3.RIGHT * side, Vector3.UP, Vector3.BACK * side).orthonormalized().rotated(Vector3.UP, 0.0), Vector3(HOLD[kind] * side, 0.06, 0.0))
		g.set_meta("hand", ["wrap", 0.036, 0.9])
		add_child(g)
		if kind == "sheep":   # Läufe mit einem Strick zusammengebunden
			var rope := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.034
			tm.outer_radius = 0.052
			tm.rings = 14
			tm.ring_segments = 6
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.5, 0.41, 0.28)
			m.roughness = 1.0
			tm.material = m
			rope.mesh = tm
			rope.position = Vector3(HOLD[kind] * side, 0.12, 0.0)
			add_child(rope)


func _process(delta: float) -> void:
	_t += delta
	_body.rotation.z = sin(_t * 2.3) * 0.02 + (sin(_t * 17.0) * 0.05 if fposmod(_t, 5.0) < 0.5 else 0.0)   # atmet, zappelt ab und zu
	_call -= delta
	if _call <= 0.0:
		_call = randf_range(7.0, 16.0)
		Sfx.play("baa" if kind == "sheep" else "cluck", global_position, -9.0, 0.12, 0.0)
