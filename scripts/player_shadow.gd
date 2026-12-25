extends "res://scripts/remote_player.gd"
## Körper des eigenen Spielers: dieselbe Figur, die die Mitspieler sehen. Ganz zu sehen ist nur ihr Schatten,
## vor der Kamera steht sie ohne Kopf (Arme am Werkzeug, Rumpf und Beine beim Blick nach unten).

const EYE_SIZE := 0.95     # Augen der Figur auf Kamerahöhe (1,6 m)
const NECK_BACK := 0.18    # Hals so weit hinter der Kamera, sonst ragt der Kragen ins Bild
var player: CharacterBody3D
var body: MeshInstance3D   # sichtbarer Körper ohne Kopf und Arme
var fingers: Array[Node3D] = []
const SKIN := {true: Color(0.83, 1.01, 1.11), false: Color(0.85, 0.98, 1.08)}   # Hautton wie am Unterarm der Figur (Anfang / später)
var _sk: Skeleton3D
var _neck := -1
var _neck_y := 1.4   # Halshöhe im Stehen
var _dip := 0.0
var _back := 0.0   # mit dem Eimer steht der Körper weiter hinten, sonst verdeckt ihn der eigene Kragen


func setup_shadow(p: CharacterBody3D) -> void:
	player = p
	name = "Schatten"
	rotation.y = PI   # Modell schaut nach +Z, der Spieler nach -Z
	_make_figure()
	model.scale = Vector3.ONE * EYE_SIZE
	_shadow_only(model)
	_sk = pose.get_parent()
	_neck = _sk.find_bone("neck")
	_make_body()
	var arms: Node = preload("res://scripts/fp_arms.gd").new()
	arms.pose = pose
	for s in ["R", "L"]:   # die Hände mit Fingern ersetzen die der Figur
		arms.hands[s] = preload("res://scripts/hand_pose.gd").new()
		add_child(arms.hands[s])
		arms.hands[s].setup(s == "L", SKIN[Game.camp_level < 2], "wrist_rag" if Game.camp_level < 2 else "wrist_wrap")
		fingers.append(arms.hands[s])
	arms.grips = player.view_grips
	_sk.add_child(arms)


func _make_body() -> void:
	var src: MeshInstance3D = _sk.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.skin != null)[0]
	var mesh := ArrayMesh.new()
	for s in src.mesh.get_surface_count():
		var arr: Array = src.mesh.surface_get_arrays(s)
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per: int = bones.size() / arr[Mesh.ARRAY_VERTEX].size()
		var head := {}
		for i in src.skin.get_bind_count():
			var n: String = src.skin.get_bind_name(i)
			if n == "":
				n = _sk.get_bone_name(src.skin.get_bind_bone(i))
			head[i] = 1.0 if n in ["head", "neck"] or n.begins_with("wrist") else (0.7 if n.begins_with("lowerarm") or n.begins_with("upperarm") else 0.0)   # die Arme kommen von hand_pose.gd
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var w := 0.0
			for k in per:
				w += weights[idx[t] * per + k] * head.get(bones[idx[t] * per + k], 0.0)
			if w < 0.35:
				keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
		arr[Mesh.ARRAY_INDEX] = keep
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
		mesh.surface_set_material(s, src.get_active_material(s))
	body = MeshInstance3D.new()
	body.mesh = mesh
	body.skin = src.skin
	body.transform = src.transform
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	src.get_parent().add_child(body)
	body.skeleton = body.get_path_to(_sk)


func _shadow_only(n: Node) -> void:
	for mi in n.find_children("*", "GeometryInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _view_player() -> Node:
	return player


func _process(delta: float) -> void:
	var held := Game.selected_item() if Game.count(Game.selected_item()) > 0 else ""
	if held != item:
		item = held
		_show_item()
		_shadow_only(hand)
		_shadow_only(bow_hand)
	var lies: bool = player.hp <= 0 or player.downed > 0.0
	if lies != down:
		down = lies
		_fall()
	body.visible = not down and player.cam.current   # am Boden liegt die Kamera im Körper
	for f in fingers:
		f.visible = body.visible
		f.firm = move_toward(f.firm, 1.0 if player.attack_cd > 0.0 or player.busy != "" or player.draw_t >= 0.0 else 0.0, delta * (12.0 if player.attack_cd > 0.0 else 3.0))
		f.skin.set_shader_parameter("skin_cold", clampf((36.0 - Game.body_temp) / 3.0, 0.0, 1.0))
	var flat := Vector2(player.velocity.x, player.velocity.z).length() if player.is_on_floor() else 0.0
	speed = lerpf(speed, flat, minf(1.0, delta * 8.0))
	_walk_anim()
	var n := _sk.get_bone_global_pose(_neck).origin * EYE_SIZE   # Hals bleibt hinter der Kamera, auch vorgebeugt beim Rennen
	var dn := move_toward(_dip, 1.0 if player.busy != "" else 0.0, delta * 5.0)   # bückt er sich, sinkt die Kamera mit dem Hals
	if dn > 0.0 or _dip > 0.0:
		player.cam.position.y = 1.6 + player.ride_h + minf(0.0, n.y - _neck_y) * smoothstep(0.0, 1.0, dn)
	else:
		_neck_y = n.y
	_dip = dn
	_back = move_toward(_back, 0.2 if player.busy in ["dip", "pour"] else 0.0, delta)
	riding = player.horse != null
	var new := shield == null
	_show_shield(player.shield_view.visible)
	if new and shield:
		_shadow_only(shield)
	_place_shield()
	var side: float = wrapf(player.horse.rotation.y - PI - player.rotation.y, -PI, PI) if riding and is_instance_valid(player.horse) else 0.0   # im Sattel sitzt der Körper wie das Pferd, auch beim Umsehen
	model.rotation.y = side
	model.position = Vector3.ZERO if down else Vector3(-n.x, player.ride_h + (player.horse.bob if riding and is_instance_valid(player.horse) else 0.0), -NECK_BACK - n.z - _back).rotated(Vector3.UP, side)
