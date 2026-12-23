extends Node
## Genaue Trefferflächen: ein Kasten je Körperteil, der dem Skelett folgt (Maße: hit_data.gd, erzeugt von tests/make_hit_data.gd).
## Blick, Pfeile und Zauber prüfen diese Ebene; die Kapsel des Körpers (Ebene 4) ist nur noch fürs Gehen da.
## Die Kästen melden den Gegner bzw. das Tier selbst als Getroffenen, deshalb merkt der übrige Code nichts davon.

const LAYER := 512
const Data := preload("res://scripts/hit_data.gd")
const NEAR := 45.0
const PAD := 0.03   # so viel größer als das Modell, je Seite

var sk: Skeleton3D
var who: CollisionObject3D
var parts := []   # [Knochen, Mitte im Knochen, RID, halbe Größe, "head"/"legs"/"body", letzte Lage]
var _shapes: Array[RID] = []
var _d2 := INF
var _n := randi() % 20


## Anlegen, wenn es Maße für dieses Modell gibt; sonst zählt die Kapsel auch für Treffer.
static func add(owner_: CollisionObject3D, model: Node, scene: String) -> void:
	var list: Array = Data.D.get(scene.get_file().get_basename(), [])
	var skel: Array = model.find_children("*", "Skeleton3D", true, false) if model else []
	if list.is_empty() or skel.is_empty() or skel[0].find_bone(list[0][0]) < 0:
		owner_.collision_layer |= LAYER
		return
	var h: Node = load("res://scripts/hit_body.gd").new()
	h.name = "HitBody"
	h.who = owner_
	h.sk = skel[0]
	h.set_meta("list", list)
	owner_.add_child(h)


static func zone(bone: String) -> String:
	var b := bone.to_lower()
	for k in ["head", "jaw", "neck", "snout", "ear"]:
		if k in b and not "forearm" in b:
			return "head"
	for k in ["leg", "foot", "thigh", "shin", "toe", "knee", "hoof", "calf", "hl_", "fl_", "fl.", "bone_020"]:   # Bone_020: rechter Fuß des Orks
		if k in b:
			return "legs"
	return "body"


func _ready() -> void:
	who.collision_layer |= LAYER   # bis die Kästen da sind (und weit weg) zählt die Kapsel


func _build() -> void:
	var space := who.get_world_3d().space
	for e in get_meta("list"):
		var i := sk.find_bone(e[0])
		if i < 0:
			continue
		var xf := sk.global_transform * sk.get_bone_global_pose(i)
		var half: Vector3 = e[2] * xf.basis.get_scale() * 0.5 + Vector3.ONE * PAD
		var sh := PhysicsServer3D.box_shape_create()
		PhysicsServer3D.shape_set_data(sh, half)
		_shapes.append(sh)
		var b := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(b, PhysicsServer3D.BODY_MODE_KINEMATIC)
		PhysicsServer3D.body_add_shape(b, sh)
		PhysicsServer3D.body_set_collision_mask(b, 0)
		PhysicsServer3D.body_set_collision_layer(b, LAYER)
		PhysicsServer3D.body_attach_object_instance_id(b, who.get_instance_id())
		parts.append([i, e[1], b, half, zone(e[0]), Transform3D()])
		_place(parts[-1])
		PhysicsServer3D.body_set_space(b, space)


func _clear() -> void:
	for p in parts:
		PhysicsServer3D.free_rid(p[2])
	for s in _shapes:
		PhysicsServer3D.free_rid(s)
	parts.clear()
	_shapes.clear()


func _place(p: Array) -> void:
	var xf := sk.global_transform * sk.get_bone_global_pose(p[0])
	p[5] = Transform3D(xf.basis.orthonormalized(), xf * (p[1] as Vector3))
	PhysicsServer3D.body_set_state(p[2], PhysicsServer3D.BODY_STATE_TRANSFORM, p[5])


func _physics_process(_delta: float) -> void:
	_n += 1
	var alive := who.collision_layer & 4 != 0
	if not alive or _n % 20 == 0:   # Kästen nur in Spielernähe: 360 Gegner x 14 Teile sprengen sonst die Obergrenze der Physik (10240 Körper)
		var cam := get_viewport().get_camera_3d()
		_d2 = cam.global_position.distance_squared_to(who.global_position) if cam else INF
		var want := alive and _d2 < (NEAR * NEAR if parts.is_empty() else NEAR * NEAR * 1.3)
		if want == parts.is_empty():
			if want:
				_build()
			else:
				_clear()
			if alive:
				who.collision_layer = who.collision_layer & ~LAYER if want else who.collision_layer | LAYER
	if parts.is_empty():
		return
	if _n % (2 if _d2 < 625.0 else 6) == 0:   # nah dran flüssig, weiter weg seltener
		for p in parts:
			_place(p)


## Körperteil am Treffpunkt.
func zone_at(at: Vector3) -> String:
	if parts.is_empty() or not parts.any(func(p): return p[4] == "head"):   # Kapsel oder Ork (sein Kopf hängt am Oberkörper): nach Höhe
		var r: float = (at.y - who.global_position.y) / maxf(who.STATS[who.kind].height, 0.3)
		if r > 0.78:
			return "head"
		if parts.is_empty():
			return "legs" if r < 0.33 else "body"
	var best := "body"
	var bd := INF
	for p in parts:
		var q: Vector3 = (p[5] as Transform3D).affine_inverse() * at
		var h: Vector3 = p[3]
		var d := (q - q.clamp(-h, h)).length()
		if d < bd:
			bd = d
			best = p[4]
	return best


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_clear()
