extends StaticBody3D
## Der Steuereintreiber des Königs mit zwei Wachen. Sein Platz hängt nur von der Uhrzeit und dem Weg ab, den der Host gefunden hat
## (tax.gd): im Mehrspieler steht er überall an derselben Stelle, ohne dass etwas übertragen wird.

const AnimUtil := preload("res://scripts/anim_util.gd")
const SPEED := 1.75        # Meter je Sekunde
const GAP := 1.9           # so weit gehen die Wachen hinter ihm

var tax: Node
var w: Node
var guards := []
var anims := []
var _len := 0.0
var _yaw := 0.0


func _ready() -> void:
	w = tax.w
	var me: Node3D = load("res://assets/models/worker_tax.glb").instantiate()
	add_child(me)
	anims.append(AnimUtil.setup(me, "worker"))
	for i in 2:
		var g: Node3D = load("res://assets/models/worker_knight.glb").instantiate()
		preload("res://scripts/rival.gd").dress(g, tax.CLOTH)
		g.top_level = true
		add_child(g)
		preload("res://scripts/rival.gd").arm(g, "sword")
		guards.append(g)
		anims.append(AnimUtil.setup(g, "worker"))
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	collision_layer = 2   # man läuft hindurch, kann ihn aber ansprechen
	var l := Label3D.new()
	l.text = "Tax Collector"
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 48
	l.pixel_size = 0.004
	l.outline_size = 10
	l.modulate = Color(0.86, 0.66, 0.95)
	l.position.y = 2.15
	l.add_to_group("name_tags")
	add_child(l)
	var p: PackedVector2Array = tax.d.path
	for i in p.size() - 1:
		_len += p[i].distance_to(p[i + 1])
	_place(true)


## Zurückgelegter Weg zur jetzigen Stunde und ob er gerade geht (1 hin, -1 zurück, 0 steht).
func walked() -> Array:
	var per_h: float = SPEED * w.DAY_LENGTH / 24.0 / Game.rule("tempo")
	var h: float = w.hour
	var out: float = (h - tax.ARRIVE) * per_h
	if h >= tax.d.leave:
		var at_leave: float = minf(_len, (tax.d.leave - tax.ARRIVE) * per_h)
		return [maxf(0.0, at_leave - (h - tax.d.leave) * per_h), -1]
	return [minf(out, _len), 1 if out < _len else 0]


func arrived() -> bool:
	return walked()[1] == 0


## Wieder am Rand angekommen.
func gone() -> bool:
	var s := walked()
	return s[1] < 0 and s[0] <= 0.0


func _at(dist: float) -> Array:
	var p: PackedVector2Array = tax.d.path
	for i in p.size() - 1:
		var ln := p[i].distance_to(p[i + 1])
		if dist <= ln or i == p.size() - 2:
			return [p[i].lerp(p[i + 1], clampf(dist / maxf(ln, 0.001), 0.0, 1.0)), (p[i + 1] - p[i]).normalized()]
		dist -= ln
	return [p[-1], Vector2.DOWN]


func _spot(p: Vector2) -> Vector3:
	return Vector3(p.x, maxf(w.ground_y(p.x, p.y), w.bridge_y(p.x, p.y)), p.y)


func _place(snap: bool) -> void:
	var s := walked()
	var a := _at(s[0])
	var dir: Vector2 = a[1] * (-1.0 if s[1] < 0 else 1.0)
	var want := _spot(a[0])
	global_position = want if snap else Vector3(want.x, lerpf(global_position.y, want.y, 0.3), want.z)
	var pl: Node3D = w.player
	var look := atan2(dir.x, dir.y)
	if s[1] == 0 and pl and pl.global_position.distance_to(global_position) < 7.0:   # wer vor ihm steht, den sieht er an
		look = atan2(pl.global_position.x - global_position.x, pl.global_position.z - global_position.z)
	_yaw = look if snap else lerp_angle(_yaw, look, 0.08)
	rotation.y = _yaw
	for i in 2:
		var g: Node3D = guards[i]
		var side := -1.0 if i == 0 else 1.0
		var b := _at(clampf(s[0] - GAP * (1.0 if s[1] >= 0 else -1.0), 0.0, _len))
		var bd: Vector2 = b[1] * (-1.0 if s[1] < 0 else 1.0)
		var gp := _spot(b[0] + bd.orthogonal() * side * 0.95)
		g.global_position = gp if snap else g.global_position.lerp(gp, 0.25)
		g.rotation.y = lerp_angle(g.rotation.y, atan2(bd.x, bd.y), 1.0 if snap else 0.1)
	for an in anims:
		AnimUtil.loop(an, "idle" if s[1] == 0 else "walk", 1.0 if s[1] == 0 else 1.15)


func _process(_delta: float) -> void:
	visible = not gone()
	collision_layer = 2 if visible else 0
	for g in guards:
		g.visible = visible
	if visible:
		_place(false)


func get_prompt() -> String:
	if tax.d.offer >= 0 and tax.d.state == "paid":
		return "[E] Hear the king's offer"
	if tax.waiting():
		return "[E] Speak with the tax collector"
	return ""


func interact(p: Node) -> void:
	if get_prompt() != "":
		p.hud.open_tax(tax)
