extends "res://scripts/structure.gd"
## Bemannbare Geschütze: Armbrustgeschütz, Armbrustturm, Katapult und Kanone.
## Sie schießen nur, wenn jemand sie bedient – und nur mit Munition aus dem Lager:
## Armbrüste verschießen Pfeile, Katapult und Kanone Steinkugeln.
## Die Kanone dreht sich als Ganzes, ihr Rohr kippt nur nach oben/unten.
## Spieler: E zum Bemannen, Linksklick schießt in Blickrichtung, E zum Verlassen.
## Arbeiter: zielen selbst auf den nächsten Gegner; Genauigkeit bestimmt die Streuung.

## range: Reichweite (Geschosse fliegen kaum weiter) · spread: Grundstreuung in Grad
## (bei Arbeitern kommt ihre Ungenauigkeit dazu) · cd: Nachladezeit · speed/gravity: Flugbahn
## splash: Flächenschaden-Radius · seat_h: Höhe des Schützenplatzes · yaw_only: Kopf kippt nicht
const WEAPONS := {
	"ballista": {"range": 26.0, "spread": 2.5, "cd": 1.4, "damage": 45.0, "speed": 48.0, "gravity": 0.0, "splash": 0.0,
		"radius": 0.1, "color": Color(0.35, 0.25, 0.15), "seat_h": 0.0, "seat_back": 1.1, "yaw_only": false, "name": "Crossbow Turret"},
	"crossbow_tower": {"range": 32.0, "spread": 3.0, "cd": 0.75, "damage": 28.0, "speed": 55.0, "gravity": 0.0, "splash": 0.0,
		"radius": 0.07, "color": Color(0.35, 0.25, 0.15), "seat_h": 2.28, "seat_back": 0.55, "yaw_only": false, "name": "Crossbow Tower"},
	"wall_crossbow": {"range": 30.0, "spread": 3.0, "cd": 0.85, "damage": 30.0, "speed": 55.0, "gravity": 0.0, "splash": 0.0,
		"radius": 0.07, "color": Color(0.35, 0.25, 0.15), "seat_h": 0.02, "seat_back": 0.45, "yaw_only": false, "name": "Crossbow Station"},
	"archer_tower": {"range": 28.0, "spread": 3.5, "cd": 1.2, "damage": 22.0, "speed": 45.0, "gravity": 0.0, "splash": 0.0,
		"radius": 0.06, "color": Color(0.35, 0.25, 0.15), "seat_h": 2.28, "seat_back": 0.25, "yaw_only": false, "name": "Bow Tower"},
	"catapult": {"range": 38.0, "spread": 4.0, "cd": 4.5, "damage": 70.0, "speed": 28.0, "gravity": 20.0, "splash": 3.5,
		"radius": 0.32, "color": Color(0.5, 0.48, 0.45), "seat_h": 0.0, "seat_back": 1.6, "yaw_only": true, "name": "Catapult"},
	"cannon": {"range": 32.0, "spread": 3.0, "cd": 3.0, "damage": 90.0, "speed": 62.0, "gravity": 6.0, "splash": 2.2,
		"radius": 0.18, "color": Color(0.12, 0.12, 0.13), "seat_h": 0.0, "seat_back": 1.3, "yaw_only": false, "name": "Cannon"},
}

const AMMO := {"ballista": "arrow", "crossbow_tower": "arrow", "wall_crossbow": "arrow", "archer_tower": "arrow", "catapult": "stone_ball", "cannon": "stone_ball"}

var operator: Node = null
var ammo_warned := -100000   # ms, Drosselung der "keine Munition"-Meldung
var cd := 0.0
var head: Node3D
var bolt: Node3D          # eingelegter Bolzen (Armbrüste): verschwindet beim Schuss, kommt beim Nachladen wieder
var aim_dir := Vector3.FORWARD
var idle_t := 0.0
var seat_yaw := NAN     # Richtung (von der Mitte aus), in der der Schütze steht: folgt dem Zielen
var seen: Node3D = null # zuletzt gefundener, sichtbarer Gegner
var scan_at := 0        # ms: dann wird wieder gesucht
var w: Dictionary


func _ready() -> void:
	super._ready()
	add_to_group("ballistas")   # Arbeiter mit dem Beruf "Schütze" bedienen alle Geschütze
	w = WEAPONS.get(id, WEAPONS.ballista)
	head = get_node_or_null("Head")
	if head:
		bolt = head.get_node_or_null("Bolt")
	_aim.call_deferred(-global_basis.z)   # schaut, wie es gebaut wurde (nach außen nur, wenn ein Arbeiter es bedient)


## Ruhestellung: vom Lagerfeuer weg nach außen zielen.
func _aim_away() -> void:
	var out := Vector3(global_position.x, 0, global_position.z)
	if out.length() < 0.1:
		out = Vector3.FORWARD
	_aim(out.normalized())


func ammo_id() -> String:
	var base: String = AMMO.get(id, "arrow")
	if base != "arrow":
		return base
	# Pfeilgeschütze: Federpfeile zuerst; ist die Kiste leer, das holen, was im Munitionslager liegt
	var b := _box()
	if b:
		if b.inv.count("feather_arrow") > 0:
			return "feather_arrow"
		if b.inv.count("arrow") > 0:
			return "arrow"
	for d in get_tree().get_nodes_in_group("ammo_depots"):
		if d.spare("feather_arrow") > 0:
			return "feather_arrow"
	return "arrow"


var _fletched := false   # letzter Schuss war ein Federpfeil (mehr Schaden)


func _box() -> Node:
	return ammo_box if ammo_box != null and is_instance_valid(ammo_box) and ammo_box.inv != null else null


## Munition in der angedockten Kiste.
func box_count() -> int:
	var b := _box()
	return b.inv.count(ammo_id()) if b else 0


## Geschossen wird nur aus der Munitionskiste – leer heißt: Nachschub holen.
func ammo_count() -> int:
	return box_count()


func get_prompt() -> String:
	var ammo := ("Crate: %d %s" % [box_count(), Game.item_name(ammo_id())]) if _box() else "no ammo crate"
	if id == "archer_tower":   # Spieler schießen hier mit dem eigenen Bogen, Arbeiter mit den Turmpfeilen
		if operator == null:
			return "Bow Tower  ·  %s" % ammo
		if operator.is_in_group("player"):
			return "[E] Leave  (your arrows: %d)" % (Game.count("arrow") + Game.count("feather_arrow"))
	if operator == null:
		return "[E] Man the %s  (%s)" % [w.name, ammo]
	if operator.is_in_group("player"):
		return "[E] Leave  (%s)" % ammo
	return "Manned by %s  (%s)" % [operator.worker_name, ammo]


func interact(p: Node) -> void:
	if operator == null:
		if id == "archer_tower" and p.is_in_group("player"):
			return   # Bogenturm: Spieler klettern die Leiter hoch, statt per [E] zum Schützen zu werden
		p.man(self)
	elif operator == p:
		p.unman()


## Platz hinter dem Geschütz, an dem der Schütze steht. Ein Arbeiter wandert mit,
## wenn das Geschütz sich dreht (bleibt immer hinter der Waffe); der Spieler steht fest.
## Am Boden steht er auf dem, was wirklich unter ihm ist (nie in der Luft).
func seat() -> Vector3:
	var back := global_transform.basis.z
	if id != "cannon" and operator and is_instance_valid(operator) and not operator.is_in_group("player") and not is_nan(seat_yaw):
		back = Vector3(sin(seat_yaw), 0, cos(seat_yaw))
	back.y = 0
	var p: Vector3 = global_position + back.normalized() * w.seat_back + Vector3.UP * w.seat_h
	if w.seat_h <= 0.0:
		p.y = _ground_y(p)
	return p


## Höhe des Bodens (Gelände oder Block) unter p, ohne das Geschütz selbst.
func _ground_y(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.2, p + Vector3.DOWN * 3.0, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if not hit.is_empty() else p.y


## Rundturm, auf dem das Geschütz steht (sonst null).
func own_tower() -> Node:
	var c := Vector3i((global_position + Vector3.DOWN * 0.5).floor())
	var n = get_parent().structures.get(c) if "structures" in get_parent() else null
	return n if n != null and is_instance_valid(n) and n.id == "round_tower" else null


## Sieht das Geschütz diesen Gegner (kein Block, keine Mauer dazwischen)?
func can_see(e: Node3D) -> bool:
	var to: Vector3 = e.global_position + Vector3.UP * 1.0
	var from := _muzzle()
	var dir := (to - from).normalized()
	var ex := [get_rid()]
	if _box():
		ex.append(ammo_box.get_rid())
	var tower := own_tower()
	if tower and from.y + dir.y / maxf(0.01, Vector2(dir.x, dir.z).length()) * 1.7 > global_position.y - 0.4:
		ex.append(tower.get_rid())   # zwischen den eigenen Zinnen hindurch, aber nicht durch den Turm selbst
	var q := PhysicsRayQueryParameters3D.create(from + dir * 0.6, to, 1, ex)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Wo man nach dem Verlassen steht (beim Turm: unten neben dem Turm).
func exit_pos() -> Vector3:
	var back := global_transform.basis.z
	back.y = 0
	return global_position + back.normalized() * (w.seat_back + 0.9) + Vector3.UP * 0.2


func _process(delta: float) -> void:
	cd -= delta
	# Schützenplatz dreht sich langsam mit der Waffe mit
	var behind := atan2(-aim_dir.x, -aim_dir.z)
	seat_yaw = behind if is_nan(seat_yaw) else lerp_angle(seat_yaw, behind, minf(1.0, 5.0 * delta))
	if bolt:
		bolt.visible = cd < w.cd * 0.25
	if operator == null or not is_instance_valid(operator):
		operator = null
		return
	if operator.is_in_group("player"):
		_aim(-operator.cam.global_transform.basis.z)
		return
	# Arbeiter: Ziel suchen und schießen
	var target := _nearest_enemy()
	if target == null:
		idle_t += delta
		if idle_t > 3.0:   # kein Gegner mehr: wieder nach außen schauen
			idle_t = 0.0
			_aim_away()
		return
	idle_t = 0.0
	var aim_at := target.global_position + Vector3.UP * 0.9
	var dir := _launch_dir(aim_at)
	var v: Vector3 = target.velocity if target is CharacterBody3D else Vector3.ZERO
	v.y = 0.0
	for i in 2:   # vorhalten: dorthin zielen, wo er ist, wenn das Geschoss ankommt
		var way := aim_at + v * _t_fly - _muzzle()
		_t_fly = Vector2(way.x, way.z).length() / maxf(5.0, w.speed * Vector2(dir.x, dir.z).length()) + (0.1 if id == "catapult" else 0.0)
		dir = _launch_dir(aim_at + v * _t_fly)
	_aim(dir)
	if cd <= 0:
		var acc: float = operator.stats.accuracy
		var spread := deg_to_rad((11.0 - acc) * (1.3 if w.splash == 0.0 else 0.8))
		dir = dir.rotated(Vector3.UP, randf_range(-spread, spread))
		var side := dir.cross(Vector3.UP).normalized()
		if side.length() > 0.1:
			dir = dir.rotated(side, randf_range(-spread, spread) * 0.5)
		if fire(dir) and operator.has_method("_train"):
			operator._train("accuracy", 1.0)


var _t_fly := 0.0   # Flugzeit bis zum Ziel


## Abschussrichtung, die bei der Flugbahn das Ziel trifft (flacher Bogen).
func _launch_dir(target: Vector3) -> Vector3:
	var from := _muzzle()
	var to := target - from
	var g: float = w.gravity
	if g <= 0.01:
		return to.normalized()
	var flat := Vector3(to.x, 0, to.z)
	var x := flat.length()
	var y := to.y
	var s: float = w.speed
	var disc := s * s * s * s - g * (g * x * x + 2.0 * y * s * s)
	var ang := PI / 4.0   # außer Reichweite: so weit wie möglich
	if disc >= 0.0 and x > 0.01:
		ang = atan2(s * s - sqrt(disc), g * x)
	return (flat.normalized() * cos(ang) + Vector3.UP * sin(ang)).normalized()


## Nächster Gegner in Reichweite, den das Geschütz auch sieht (nicht durch Blöcke).
## Wird nur alle 0,25 s neu gesucht.
func _nearest_enemy() -> Node3D:
	var now := Time.get_ticks_msec()
	if not is_instance_valid(seen) or seen.hp <= 0:
		seen = null   # Ziel ist weg (spätestens nach 0,25 s wird neu gesucht)
	if now < scan_at:
		return seen
	scan_at = now + 250
	var cands: Array = []
	for e in preload("res://scripts/foes.gd").awake(get_tree()) + get_tree().get_nodes_in_group("foe_guns"):
		if e.hp <= 0:
			continue
		var d := global_position.distance_to(e.global_position)
		var dv: Vector3 = e.global_position - global_position
		var flat := Vector2(dv.x, dv.z).length()
		if flat < 2.0 or -dv.y > flat * 1.7:   # direkt darunter (steiler als ~60° nach unten): trifft eh nicht
			continue
		if d < w.range:
			cands.append([d, e])
	if w.splash > 0.0:   # Steine und Kugeln lohnen sich dort, wo mehrere beieinander stehen
		for a in cands:
			a.append(cands.filter(func(b): return b[1].global_position.distance_squared_to(a[1].global_position) < w.splash * w.splash).size())
		for a in cands:
			a[0] -= 6.0 * mini(a[2] - 1, 4)
	cands.sort_custom(func(a, b): return a[0] < b[0])
	seen = null
	for i in mini(cands.size(), 8):
		if can_see(cands[i][1]):
			seen = cands[i][1]
			break
	return seen


## Katapult: wo die Schale am Wurfarm steht, wenn sie den Stein loslässt (Arm fast oben).
## Der Arm liegt nach hinten (+z), die Schale sitzt am Ende; beim Schuss klappt er um -1,6 nach vorn hoch.
static func catapult_release(head: Node3D) -> Vector3:
	var arm: Node3D = head.get_node_or_null("Arm") if head else null
	if arm == null:
		return Vector3.INF
	var t := Transform3D(Basis(Vector3.RIGHT, -1.45).scaled(arm.basis.get_scale()), arm.position)
	return (arm.get_parent() as Node3D).global_transform * t * Vector3(0, 0.15, 1.5)


func _muzzle() -> Vector3:
	if id == "catapult":
		var r := catapult_release(head)
		if r != Vector3.INF:
			return r
	# Bogenturm: der Pfeil fliegt vom Bogen des Schützen los
	if id == "archer_tower" and operator and is_instance_valid(operator) and operator.has_method("bow_tip"):
		return operator.bow_tip()
	# Armbrüste: an der Spitze des eingelegten Bolzens
	if bolt:
		return bolt.global_position - head.global_transform.basis.z * 0.35
	if head == null:
		return global_position + Vector3.UP * (1.0 + w.seat_h)
	var fwd := -head.global_transform.basis.z
	if w.yaw_only:
		return head.global_position + Vector3.UP * 0.9 + fwd * 0.3
	return head.global_position + fwd * 0.9


func _aim(dir: Vector3) -> void:
	if head == null or dir.length() < 0.01:
		return
	aim_dir = dir.normalized()
	if id == "cannon":
		# ganze Lafette dreht sich, das Rohr kippt nur
		var flat := Vector2(dir.x, dir.z)
		if flat.length() < 0.01:
			return
		rotation.y = atan2(-dir.x, -dir.z)
		head.rotation = Vector3(atan2(dir.y, flat.length()), 0, 0)
		return
	if w.yaw_only:
		dir.y = 0
		if dir.length() < 0.01:
			return
	head.global_basis = Basis.looking_at(dir.normalized(), Vector3.UP)


## Nachladen 0..1 (1 = gerade abgefeuert), für den Kreis ums Fadenkreuz.
func reload_frac() -> float:
	return clampf(cd / w.cd, 0.0, 1.0) if cd > 0.0 else 0.0


## Abfeuern (Spieler oder Arbeiter). Gibt false zurück, wenn noch nachgeladen wird.
func fire(dir: Vector3) -> bool:
	if cd > 0:
		return false
	if ammo_count() <= 0:
		cd = 1.0
		var now := Time.get_ticks_msec()
		if now - ammo_warned > 6000:
			ammo_warned = now
			if operator is CharacterBody3D and operator.is_in_group("workers"):
				Game.notify_all("%s: crate empty" % w.name)
			else:
				Game.notify("%s: crate empty" % w.name)
		return false
	var shot := ammo_id()
	_box().inv.take(shot, 1)
	_fletched = shot == "feather_arrow"
	cd = w.cd
	# Streuung: kein Schuss geht ganz genau dorthin, wohin gezielt wurde
	var sp := deg_to_rad(w.spread)
	dir = dir.rotated(Vector3.UP, randf_range(-sp, sp))
	var side := dir.cross(Vector3.UP).normalized()
	if side.length() > 0.1:
		dir = dir.rotated(side, randf_range(-sp, sp) * 0.6)
	_aim(dir)
	_recoil()
	if id == "catapult":   # der Stein fliegt erst los, wenn der Arm oben ist
		get_tree().create_timer(0.1, false).timeout.connect(func():
			if is_instance_valid(self):
				_launch(dir))
	else:
		_launch(dir)
	return true


func _launch(dir: Vector3) -> void:
	var from := _muzzle()
	var p := Area3D.new()
	p.set_script(preload("res://scripts/projectile.gd"))
	p.hit_enemies = true
	p.source = self
	p.fall = w.gravity
	p.splash = w.splash
	if w.gravity > 10.0:
		p.life = 8.0   # Wurfbahn: die Reichweite ergibt sich aus Tempo und Schwerkraft
	else:
		p.life = w.range * 1.25 / w.speed   # Bolzen und Kugeln fallen hinter der Reichweite ab
	get_tree().current_scene.add_child(p)
	var heavy: bool = w.splash > 0.0
	p.setup(from, from + dir * 60.0, w.speed, w.damage * (1.1 if int(get_meta("rp", Game.my_perks())) & Game.PERK_BITS.sharp_bolts else 1.0) * (1.3 if _fletched else 1.0) * (1.1 if not has_meta("rival") and get_parent().get("pact") == "iron" else 1.0), w.color, w.radius, false, heavy)


func _recoil() -> void:
	Sfx.play(id if id in ["catapult", "cannon"] else ("bow" if id == "archer_tower" else "ballista"), global_position + Vector3.UP, 0.0 if id != "cannon" else 3.0, 0.06, 0.0)
	if head == null or id == "archer_tower":
		return
	var fx := preload("res://scripts/fx.gd")
	match id:
		"catapult":
			var arm := head.get_node_or_null("Arm")
			if arm:
				var tw := create_tween()
				tw.tween_property(arm, "rotation:x", -1.6, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				tw.tween_callback(func(): Sfx.play("catapult_creak", global_position + Vector3.UP, -5.0, 0.06, 0.0))
				tw.tween_property(arm, "rotation:x", 0.0, 1.8)
		"cannon":
			var muzzle := head.global_position - head.global_transform.basis.z * 1.0
			fx.muzzle_smoke(self, muzzle, -head.global_transform.basis.z)
			var tw := create_tween()
			tw.tween_property(head, "position:z", head.position.z + 0.25, 0.05)
			tw.tween_property(head, "position:z", head.position.z, 0.5)
			if operator and operator.is_in_group("player"):
				operator.shake = maxf(operator.shake, 0.35)
			get_tree().create_timer(0.7, false).timeout.connect(func():
				if is_instance_valid(self):
					Sfx.play("crank", global_position + Vector3.UP, -4.0, 0.06, 0.0))
		_:
			var tw := create_tween()
			tw.tween_property(head, "position:y", head.position.y - 0.06, 0.05)
			tw.tween_property(head, "position:y", head.position.y, 0.25)
