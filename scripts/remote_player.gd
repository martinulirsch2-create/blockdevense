extends Node3D
## Mehrspieler: so sieht man einen Mitspieler. Bekommt ~15x pro Sekunde Platz, Blickrichtung,
## Werkzeug und Schläge geschickt und gleitet weich dorthin (Gehen/Stehen, Ausholen).

const AnimUtil := preload("res://scripts/anim_util.gd")
const WorkPose := preload("res://scripts/work_pose.gd")
## Werkzeug -> [Modell, Griffpunkt, Neigung, Größe, Einfärbung]
const TOOLS := {
	"hoe": ["hoe", Vector3(0, 0.24, 0), -0.15, 1.1, Color.WHITE],
	"shovel": ["shovel", Vector3(0, 0.42, 0), 0.0, 1.0, Color.WHITE],
	"axe": ["axe", Vector3(0.06, 0.12, 0), 0.0, 0.62, Color(0.84, 0.66, 0.5)],
	"iron_axe": ["axe", Vector3(0.06, 0.12, 0), 0.0, 0.62, Color.WHITE],
	"hand_axe": ["axe", Vector3(0.06, 0.12, 0), 0.0, 0.62, Color(0.75, 0.73, 0.68)],
	"wood_axe": ["axe", Vector3(0.06, 0.12, 0), 0.0, 0.62, Color(0.9, 0.7, 0.5)],
	"wood_pickaxe": ["pickaxe", Vector3(-0.38, 0.07, 0), 0.76, 0.6, Color(0.9, 0.7, 0.5)],
	"pickaxe": ["pickaxe", Vector3(-0.38, 0.07, 0), 0.76, 0.6, Color(0.8, 0.7, 0.6)],
	"iron_pickaxe": ["pickaxe", Vector3(-0.38, 0.07, 0), 0.76, 0.6, Color.WHITE],
	"sword": ["sword", Vector3(-0.44, 0.08, 0), PI / 4, 0.6, Color(0.84, 0.62, 0.35)],
	"iron_sword": ["sword", Vector3(-0.44, 0.08, 0), PI / 4, 0.6, Color.WHITE],
	"silver_sword": ["sword", Vector3(-0.44, 0.08, 0), PI / 4, 0.6, Color(1.15, 1.2, 1.3)],
}

var peer_id := 0
var model: Node3D
var anim: AnimationPlayer
var pose: WorkPose
var _tw: Tween   # laufender Schlag oder Schuss
var label: Label3D
var badge: Sprite3D   # Klassenabzeichen über dem Namen
var player_class := ""
var hand: Node3D       # rechte Hand: Werkzeug
var bow_hand: Node3D   # linke Hand: Bogen
var target_pos := Vector3.ZERO
var target_rot := 0.0
var item := ""
var hp := 100.0
var swing_n := -1
var speed := 0.0
var _seen := false
var hitbox: StaticBody3D   # nur beim Host: hier treffen ihn Gegner, Pfeile und Feuerbälle
var revive_spot: StaticBody3D   # liegt er am Boden, hilft man ihm hier auf
var down := false


func setup(id: int) -> void:
	peer_id = id
	name = "Mitspieler_%d" % id
	_make_figure()
	# Mütze in einer festen Farbe je Spieler, am Kopf befestigt (mit Feder)
	var sk: Skeleton3D = hand.get_parent().get_parent()
	var head := BoneAttachment3D.new()
	head.bone_name = "head"
	sk.add_child(head)
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color.from_hsv(fposmod(id * 0.618, 1.0), 0.75, 0.85)
	for part in [[Vector3(0.3, 0.08, 0.3), Vector3(0, 0.17, 0)], [Vector3(0.2, 0.12, 0.2), Vector3(0, 0.25, 0)], [Vector3(0.035, 0.26, 0.035), Vector3(0.1, 0.32, 0)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		bm.material = hm
		mi.mesh = bm
		mi.position = part[1]
		if part[1].x > 0.0:
			mi.rotation.z = -0.4   # Feder
		mi.visible = false   # Spieler tragen keine Mütze mehr (Teile bleiben, nur ausgeblendet)
		head.add_child(mi)
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.pixel_size = 0.004
	label.outline_size = 10
	label.modulate = Color(0.7, 1, 0.75)
	label.no_depth_test = true   # Mitspieler auch hinter Bäumen finden
	label.position.y = 2.35
	add_child(label)
	badge = Sprite3D.new()
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.pixel_size = 0.0028
	badge.no_depth_test = true
	badge.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	badge.position.y = 2.72
	badge.visible = false
	add_child(badge)
	_update_label()
	revive_spot = StaticBody3D.new()
	revive_spot.set_script(preload("res://scripts/revive_spot.gd"))
	revive_spot.rp = self
	add_child(revive_spot)
	if Net.hosting:
		hitbox = StaticBody3D.new()
		hitbox.set_script(preload("res://scripts/remote_hitbox.gd"))
		hitbox.peer_id = id
		add_child(hitbox)


## Figur mit Händen, ohne Schilder (auch für den eigenen Schatten: player_shadow.gd).
func _make_figure() -> void:
	model = load("res://assets/models/player.glb").instantiate()
	add_child(model)
	anim = AnimUtil.setup(model, "worker")
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	pose = WorkPose.new()
	sk.add_child(pose)
	var att := BoneAttachment3D.new()
	att.bone_name = "wrist.R"
	sk.add_child(att)
	hand = Node3D.new()
	hand.position = Vector3(0, 0.08, 0.02)
	hand.basis = AnimUtil.grip(sk, "wrist.R", 30.0)
	att.add_child(hand)
	var att_l := BoneAttachment3D.new()
	att_l.bone_name = "wrist.L"
	sk.add_child(att_l)
	bow_hand = Node3D.new()
	bow_hand.position = Vector3(0, 0.08, 0.02)
	bow_hand.basis = AnimUtil.grip(sk, "wrist.L")
	att_l.add_child(bow_hand)
	pose.tool = hand
	pose.bow = bow_hand


func _update_label() -> void:
	var n: String = Net.names.get(peer_id, "Teammate")
	if hp <= 0:
		label.text = "%s\nknocked down – [E] help up" % n
		if badge:
			badge.position.y = 2.82
		return
	if Game.CLASSES.has(player_class):
		n = "%s · %s" % [n, Game.CLASSES[player_class].name]
	label.text = n if hp >= 99.5 else "%s\n♥ %d" % [n, maxi(0, ceili(hp))]
	if badge:
		badge.position.y = 2.72 + (0.1 if "\n" in label.text else 0.0)   # zweizeilig: Abzeichen etwas höher


## Klasse des Mitspielers: Abzeichen über dem Namen.
func set_class(c: String) -> void:
	if c == player_class:
		return
	player_class = c
	badge.visible = Game.CLASS_BADGES.has(c)
	if badge.visible:
		badge.texture = Game.CLASS_BADGES[c]
	_update_label()


## Neuer Zustand vom Mitspieler.
func apply(pos: Vector3, rot: float, held: String, swings: int, life: float) -> void:
	if not _seen:
		_seen = true
		global_position = pos
		rotation.y = rot
		swing_n = swings
	target_pos = pos
	target_rot = rot
	if held != item:
		item = held
		_show_item()
	if swings != swing_n:
		swing_n = swings
		_swing()
	if not is_equal_approx(life, hp):
		hp = life
	if hitbox:
		hitbox.hp = hp
	if down != (hp <= 0):
		down = hp <= 0
		_fall()
		revive_spot.set_down(down)
		if hitbox:
			hitbox.collision_layer = 0 if down else 1
		if down:
			Game.notify("%s is knocked down – help them up (E)!" % Net.names.get(peer_id, "Teammate"))
	_update_label()


## Niedergeschlagen: bricht zusammen; wiederbelebt: steht wieder.
func _fall() -> void:
	anim.stop()
	AnimUtil.once(anim, "dead" if down else "idle")


func _show_item() -> void:
	for c in hand.get_children() + bow_hand.get_children():
		c.queue_free()
	if TOOLS.has(item):
		var t: Array = TOOLS[item]
		hand.add_child(AnimUtil.item_model(t[0], t[1], t[2], -PI / 2 if t[0] == "axe" else (0.0 if t[0] == "shovel" else PI / 2), t[3], t[4]))   # Axt: Schneide nach vorn
	elif item == "bow":
		bow_hand.add_child(AnimUtil.bow_model())
	elif item == "crossbow":
		bow_hand.add_child(AnimUtil.crossbow_model(0.45))


## Schlag oder Schuss mit dem, was die Figur gerade hält.
func _swing() -> void:
	if _tw:
		_tw.kill()
	_tw = create_tween()
	var tw := _tw
	pose.swing = 0.0
	pose.act = ""
	pose.aim = 0.0
	if item in ["bow", "crossbow"]:   # anlegen, spannen, loslassen, kurz so stehen bleiben
		pose.aim = 1.0
		tw.tween_property(pose, "draw", 1.0 if item == "bow" else 0.3, 0.3).from(0.0)
		tw.tween_property(pose, "draw", 0.0, 0.06)
		tw.tween_interval(0.9)
		tw.tween_callback(func(): pose.aim = 0.0)
		return
	if "axe" in item:   # Axt und Spitzhacke: beidhändig ausholen und zuschlagen (Phase 1 = Treffer)
		pose.act = "mine" if "pickaxe" in item else "chop"
		tw.tween_property(pose, "phase", 1.0, 0.26).from(0.6)
		tw.tween_property(pose, "phase", 1.2, 0.3)
		tw.tween_callback(func(): pose.act = "")
		return
	tw.tween_property(pose, "swing", 1.0, 0.12)
	tw.tween_property(pose, "swing", -0.4, 0.14)
	tw.tween_property(pose, "swing", 0.0, 0.2)


func _process(delta: float) -> void:
	if not _seen:
		return
	var before := global_position
	global_position = global_position.lerp(target_pos, minf(1.0, delta * 12.0))
	if global_position.distance_to(target_pos) > 8.0:
		global_position = target_pos   # weit gesprungen (z. B. neu belebt): sofort hin
	rotation.y = lerp_angle(rotation.y, target_rot, minf(1.0, delta * 12.0))
	var flat := Vector2(global_position.x - before.x, global_position.z - before.z).length() / maxf(delta, 0.001)
	speed = lerpf(speed, flat, minf(1.0, delta * 8.0))
	if not down and speed > 0.5:
		var w := Net._world()
		if w:
			w.track(self, 1.0, 0.7)   # Fußspuren im Schnee
	_walk_anim()


func _walk_anim() -> void:
	if not down:
		if speed > 5.5:   # sprintet
			AnimUtil.loop(anim, "run", clampf(speed / 7.0, 0.8, 1.6))
		else:
			AnimUtil.loop(anim, "walk" if speed > 0.4 else "idle", clampf(speed / 3.2, 0.6, 2.0) if speed > 0.4 else 1.0)
