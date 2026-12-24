extends Node3D
## Mehrspieler: so sieht man einen Mitspieler. Bekommt ~15x pro Sekunde Platz, Blickrichtung,
## Werkzeug und Schläge geschickt und gleitet weich dorthin (Gehen/Stehen, Ausholen).

const AnimUtil := preload("res://scripts/anim_util.gd")
const WorkPose := preload("res://scripts/work_pose.gd")
## Werkzeug -> [Modell, Griffpunkt, Neigung, Größe, Einfärbung]
const TOOLS := {
	"hoe": ["hoe", Vector3(0, 0.24, 0), -0.15, 1.1, Color.WHITE],
	"shovel": ["shovel", Vector3(0, 0.42, 0), 0.0, 1.0, Color.WHITE],
	"axe": ["axe", Vector3(0, 0.14, 0), 0.0, 0.8, Color(0.84, 0.66, 0.5)],
	"iron_axe": ["axe", Vector3(0, 0.14, 0), 0.0, 0.8, Color.WHITE],
	"wood_axe": ["axe", Vector3(0, 0.14, 0), 0.0, 0.8, Color(0.9, 0.7, 0.5)],
	"wood_pickaxe": ["pickaxe", Vector3(0, 0.14, 0), 0.0, 0.8, Color(0.9, 0.7, 0.5)],
	"pickaxe": ["pickaxe", Vector3(0, 0.14, 0), 0.0, 0.8, Color(0.8, 0.7, 0.6)],
	"iron_pickaxe": ["pickaxe", Vector3(0, 0.14, 0), 0.0, 0.8, Color.WHITE],
	"sword": ["sword_wood", Vector3.ZERO, 0.0, 1.0, Color.WHITE],
	"iron_sword": ["sword_iron", Vector3.ZERO, 0.0, 1.0, Color.WHITE],
	"silver_sword": ["sword_silver", Vector3.ZERO, 0.0, 1.0, Color.WHITE],
}

## Handgriff -> [Bewegung aus work_pose.gd ("" = einfacher Armhieb), Startphase, Endphase, Anteil bis zum Treffer (Phase 1)].
## Die Anteile passen zu player.gd STRIKES: Mitspieler sehen den Treffer im selben Augenblick wie der, der zuschlägt.
const SWINGS := {
	"chop": ["chop", 0.6, 1.2, 0.42], "mine": ["mine", 0.6, 1.2, 0.42], "stone": ["stone", 0.6, 1.3, 0.42],
	"hoe": ["hoe", 0.62, 1.35, 0.42], "shovel": ["shovel", 0.72, 1.66, 0.3], "punch": ["punch", 0.6, 1.4, 0.3],
	"cast": ["cast", 0.6, 1.4, 0.42], "throw": ["throw", 0.6, 1.4, 0.42], "place": ["place", 0.6, 1.4, 0.35],
	"eat": ["eat", 0.6, 1.4, 0.4], "sip": ["eat", 0.6, 1.3, 0.3], "drink": ["drink", 0.8, 1.75, 0.3], "dip": ["dip", 0.5, 1.5, 0.45], "pour": ["pour", 0.5, 1.5, 0.45],
	"sow": ["sow", 0.65, 1.4, 0.4], "pick": ["pick", 0.72, 1.5, 0.35], "": ["", 0.0, 0.0, 0.42],
}
## Dauerhaltung -> [Bewegung, Phase von, Phase bis, Sekunden je Durchgang]
const STANCES := {"guard": ["guard", 0.0, 0.0, 1.0], "fish": ["angle", 0.12, 0.88, 4.0], "carry": ["hold", 0.0, 0.0, 1.0], "man": ["crank", 0.0, 1.0, 2.0], "work": ["hammer", 0.0, 1.0, 0.6]}
const BUCKETS := ["bucket", "water_bucket", "pitch_bucket_full"]

var stance := ""         # was er gerade dauerhaft tut (player.gd stance())
var _st_t := 0.0
var _bob: Node3D         # Schwimmer seiner Angel
var _load: Node3D        # Tier auf dem Arm
var _bucket: Node3D      # hängt immer senkrecht in der Faust
var _tilt := 0.0         # Eimer gekippt (schöpfen, ausgießen)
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
	Game.look_changed.connect(_new_look)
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


var riding := false:   # sitzt auf einem Pferd (horse.gd)
	set(v):
		riding = v
		pose.ride = v
		model.position.y = preload("res://scripts/horse.gd").SEAT if v else 0.0
var shield: Node3D


## Andere Kleidung: die Figur verschwindet, mit dem nächsten Zustand kommt sie neu (net.gd player_state).
func _new_look() -> void:
	Net.remotes.erase(peer_id)
	queue_free()


## Schild am linken Arm, nur mit einem Schwert in der Hand.
func _show_shield(on: bool) -> void:
	if on and shield == null:
		shield = load("res://assets/models/shield.glb").instantiate()
		bow_hand.get_parent().add_child(shield)
	if shield:
		shield.visible = on


## Am Griff in der linken Hand: beim Decken zeigt er nach vorn, sonst nach links außen.
func _place_shield() -> void:
	if shield == null or not shield.visible:
		return
	# Der Unterarm steckt in der Schlaufe: Griff und Schlaufe liegen auf der Linie Handgelenk-Ellbogen
	var sk := bow_hand.get_parent().get_parent() as Skeleton3D
	var wr := sk.find_bone("wrist.L")
	var elbow := sk.global_transform * sk.get_bone_global_pose(sk.get_bone_parent(wr)).origin
	var wrist := sk.global_transform * sk.get_bone_global_pose(wr).origin
	var x := (elbow - wrist).normalized()
	var front := global_basis.orthonormalized() * Basis(Vector3.UP, 0.15 if stance == "guard" else 1.25) * Vector3.BACK
	var z := (front - x * front.dot(x)).normalized()
	var b := Basis(x, z.cross(x), z)
	shield.global_transform = Transform3D(b, bow_hand.global_position - b * Vector3(-0.118, 0, -0.1035))


## Figur mit Händen, ohne Schilder (auch für den eigenen Schatten: player_shadow.gd).
func _make_figure() -> void:
	model = load(Game.look_model()).instantiate()
	add_child(model)
	anim = AnimUtil.setup(model, "worker")
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	pose = WorkPose.new()
	pose.fade = 9.0   # kurze Schläge: die Haltung muss bis zum Treffer stehen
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
func apply(pos: Vector3, rot: float, held: String, swings: int, life: float, act := "", act_len := 0.45, st := ["", 0.0], look := 0.0) -> void:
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
		_swing(act, act_len)
	_set_stance(str(st[0]), float(st[1]))
	_show_shield(held.ends_with("sword") and float(st[1]) >= 1.0 and st[0] in ["", "guard"])
	pose.look = clampf(look, -1.2, 1.2)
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
	if is_instance_valid(_load):
		_load.queue_free()
	if item.begins_with("carry_"):   # gefangenes Tier auf dem Arm
		_load = preload("res://scripts/carry_animal.gd").new(item.trim_prefix("carry_"))
		_load.position = _load.CHEST[_load.kind]
		_load.rotation.y = PI
		add_child(_load)
	for c in hand.get_children() + bow_hand.get_children():
		c.queue_free()
	if TOOLS.has(item):
		var t: Array = TOOLS[item]
		hand.add_child(AnimUtil.item_model(t[0], t[1], t[2], (0.0 if t[0] == "shovel" or "sword" in t[0] else PI / 2), t[3], t[4]))   # Schneide nach vorn
	elif item == "bow":
		bow_hand.add_child(AnimUtil.bow_model())
	elif item == "crossbow":
		bow_hand.add_child(AnimUtil.crossbow_model())
	else:
		_same_tool()


## Alles andere (Faustkeil, Eimer, Angel, Stäbe, Stein, AK): dasselbe Modell wie in der Ich-Ansicht, am selben Griff.
func _same_tool() -> void:
	_bucket = null
	var p: Node = _view_player()
	if p == null:
		return
	var src: Node3D = p.ak if item == "ak47" else p.tools.get(item)
	if src == null:
		return
	var t: Node3D = src.duplicate()
	t.visible = true
	for mi in t.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if item == "ak47":   # Modell zeigt nach -Z, die Figur nach +Z
		t.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -(t.get_node("GripL") as Node3D).position)
		bow_hand.add_child(t)
		return
	t.transform = (t.get_node("GripR") as Node3D).transform.affine_inverse()
	hand.add_child(t)
	if item in BUCKETS:
		_bucket = t


## Spieler, von dem die Werkzeugmodelle kommen (der eigene hat alle, auch wenn er sie nicht besitzt).
func _view_player() -> Node:
	var w := Net._world()
	return w.player if w else null


func _set_stance(s: String, val: float) -> void:
	if s == "draw":   # Bogen: genau so weit gespannt wie bei ihm
		if _tw:
			_tw.kill()
		pose.act = ""
		pose.aim = 1.0
		pose.draw = val
	if s == stance:
		return
	if stance in ["draw", "aim"] and not (_tw and _tw.is_running()):
		pose.aim = 0.0
	if s == "aim":
		pose.aim = 1.0
		pose.draw = 0.3
	stance = s
	_st_t = 0.0
	if is_instance_valid(_bob):
		_bob.queue_free()
	var w := Net._world()
	if s == "fish" and w:
		var at := target_pos + Vector3(sin(target_rot), 0, cos(target_rot)) * val
		at.y = w.water_level(at.x, at.z)
		if at.y > -1000.0:
			_bob = w.player._bobber()
			w.add_child(_bob)
			_bob.global_position = at
			var tip := hand.find_child("Tip", true, false)
			if tip:
				w.player._add_line(_bob, tip.get_parent())
	if not (_tw and _tw.is_running()) and not STANCES.has(s):
		pose.act = ""


## Dauerhaltung zeigen, solange kein einzelner Handgriff läuft.
func _stance_tick(delta: float) -> void:
	pose.upper = speed > 0.8 or riding   # im Gehen arbeiten nur Arme und Rumpf, die Beine laufen
	if STANCES.has(stance) and not (_tw and _tw.is_running()):
		var d: Array = STANCES[stance]
		_st_t += delta
		pose.act = d[0]
		pose.phase = lerpf(d[1], d[2], pingpong(_st_t / d[3], 1.0) if stance == "fish" else fposmod(_st_t / d[3], 1.0))
	if is_instance_valid(_bucket):
		_bucket.global_basis = Basis(Vector3.UP, rotation.y + PI) * Basis(Vector3.RIGHT, _tilt)
		var g: Node3D = _bucket.get_node("GripR")
		_bucket.global_position = hand.global_position - _bucket.global_basis * g.position


func _exit_tree() -> void:
	if is_instance_valid(_bob):
		_bob.queue_free()


## Der Strahl aus dem gekippten Eimer (den eigenen zeigt player.gd).
func _pour() -> void:
	if _view_player() == get("player"):
		return
	preload("res://scripts/fx.gd").pour(get_parent(), _bucket.global_position + Vector3.UP * 0.05, Vector3(sin(rotation.y), -0.3, cos(rotation.y)), AnimUtil.PITCH if item == "pitch_bucket_full" else AnimUtil.WATER)


## Handgriff, Schlag oder Schuss: act wie bei player.gd _show_act, secs = Dauer beim Mitspieler.
func _swing(act := "", secs := 0.45) -> void:
	if _tw:
		_tw.kill()
	_tw = create_tween()
	var tw := _tw
	hand.visible = true
	pose.swing = 0.0
	pose.act = ""
	pose.aim = 0.0
	if item in ["bow", "crossbow"] and act in ["", "shot"]:   # anlegen, spannen, loslassen, kurz so stehen bleiben
		pose.aim = 1.0
		if item == "crossbow":
			pose.draw = 0.3
		tw.tween_property(pose, "draw", 0.0, 0.06)   # gespannt hat er schon (Haltung "draw")
		tw.tween_interval(0.5)
		tw.tween_callback(func(): pose.aim = 0.0)
		return
	if act == "" and "axe" in item:   # Axt und Spitzhacke: beidhändig, der Faustkeil in einer Faust
		act = "stone" if item == "hand_axe" else ("mine" if "pickaxe" in item else "chop")
	elif act == "" and item in ["hoe", "shovel"]:
		act = item
	var s: Array = SWINGS.get(act, SWINGS[""])
	var hit: float = secs * s[3]
	if s[0] != "":
		pose.act = s[0]
		tw.tween_property(pose, "phase", 1.0, hit).from(s[1])
		tw.tween_property(pose, "phase", s[2], secs - hit)
		hand.visible = act != "drink"   # zum Trinken braucht er beide Hände
		if act == "pour" and is_instance_valid(_bucket):
			tw.parallel().tween_callback(_pour)
		if act in ["dip", "pour"]:
			tw.parallel().tween_property(self, "_tilt", 0.0, secs - hit).from(-1.45 if act == "pour" else -0.9)
		tw.tween_callback(func():
			pose.act = ""
			hand.visible = true)
		return
	tw.tween_property(pose, "swing", 1.0, hit * 0.5)
	tw.tween_property(pose, "swing", -0.4, hit * 0.5)
	tw.tween_property(pose, "swing", 0.0, secs - hit)


func _process(delta: float) -> void:
	if not _seen:
		return
	var before := global_position
	_place_shield()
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
	_stance_tick(delta)


func _walk_anim() -> void:
	if riding and not down:
		AnimUtil.loop(anim, "idle")
		return
	if not down:
		if speed > 5.5:   # sprintet
			AnimUtil.loop(anim, "run", clampf(speed / 7.0, 0.8, 1.6))
		else:
			AnimUtil.loop(anim, "walk" if speed > 0.4 else "idle", clampf(speed / 3.2, 0.6, 2.0) if speed > 0.4 else 1.0)
