extends Area3D
## Zauber des Spielers aus einem Zauberstab: "arcane" (violett, sucht sich sein Ziel),
## "fire" (Feuerkugel, explodiert und setzt in Brand), "frost" (Eissplitter, friert ein).
## Aussehen im Flug und beim Einschlag: shot_look.gd.

const FB := preload("res://scripts/fireball.gd")
const Look := preload("res://scripts/shot_look.gd")

var kind := "arcane"
var velocity := Vector3.ZERO
var damage := 10.0
var rank := 0              # Talentrang: stärkere Wirkung
var life := 3.0
var visual := false        # Mehrspieler: nur zum Ansehen
var done := false
var t := 0.0
var look: Node3D


func setup(from: Vector3, vel: Vector3, k: String, dmg := 0.0, r := 0) -> void:
	if not visual and Net.active:
		Net.send("spell", [from, vel, k])
	kind = k
	damage = dmg
	rank = r
	if kind == "primitive":   # Talentbaum: Reichweite
		life *= 1.0 + Game.ts("prim_range")
	position = from
	velocity = vel
	collision_layer = 0
	collision_mask = 1 if visual else (1 | 512)   # 512 = Körperteile (hit_body.gd)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.18
	cs.shape = sh
	add_child(cs)
	look = Look.add(self, kind, 0.2 if kind == "fire" else (0.13 if kind != "poison" else 0.17))
	look_at_from_position(from, from + vel, Vector3.UP if absf(vel.normalized().y) < 0.98 else Vector3.RIGHT)
	body_entered.connect(_on_body)
	Sfx.play("fire_whoosh" if kind == "fire" else "magic", from, -6.0, 0.15, 0.1)


func _physics_process(delta: float) -> void:
	if done:
		return
	t += delta
	if kind == "arcane" and not visual:
		_home(delta)
	position += velocity * delta
	if velocity.length() > 0.1:
		look_at(global_position + velocity, Vector3.UP if absf(velocity.normalized().y) < 0.98 else Vector3.RIGHT)
	life -= delta
	if life <= 0.0:
		_impact(null)


## Arkangeschoss: dreht sanft auf den nächsten Gegner vor sich (mit dem Talent stärker).
func _home(delta: float) -> void:
	var dir := velocity.normalized()
	var best: Node3D = null
	var best_d := 14.0 * (1.0 + Game.ts("seek_range"))   # Talentbaum: Suchweite
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e is Node3D) or e.get("hp") == null or e.hp <= 0:
			continue
		var to: Vector3 = e.global_position + Vector3.UP * 0.9 - global_position
		var d := to.length()
		if d < best_d and dir.dot(to / maxf(d, 0.01)) > 0.6:
			best = e
			best_d = d
	if best:
		var want := (best.global_position + Vector3.UP * 0.9 - global_position).normalized() * velocity.length()
		velocity = velocity.lerp(want, clampf(delta * (2.5 + 0.4 * rank), 0.0, 1.0))


func _on_body(b: Node) -> void:
	if b.is_in_group("player") or done:
		return
	_impact(b)


func _impact(b: Node) -> void:
	done = true
	set_deferred("monitoring", false)
	var at := global_position
	if not visual:
		_apply(b, at)
	_fx(at)
	look.stop()
	get_tree().create_timer(1.0, false).timeout.connect(queue_free)


func _target(b: Node) -> Node:
	var n := b
	while n and not n.has_method("take_damage"):
		n = n.get_parent()
	if n and (n.is_in_group("enemies") or n.is_in_group("animals") or n.is_in_group("foe_guns")):
		return n
	return null


func _hit(n: Node, dmg: float) -> void:
	var hp0: float = float(n.get("hp")) if n.get("hp") != null else 0.0
	n.take_damage(dmg)
	Game.hit_xp(n, hp0, "combat")


func _apply(b: Node, at: Vector3) -> void:
	if kind == "fire":   # Explosion: alle Gegner im Umkreis, nach außen schwächer
		var r := 2.2 * (1.0 + Game.ts("fire_radius"))   # Talentbaum: größere Explosion
		Sfx.play("explosion", at, -2.0, 0.1, 0.05)
		Net.world().film.light(at, r)
		for g in ["enemies", "animals", "foe_guns"]:
			for e in get_tree().get_nodes_in_group(g):
				if not (e is Node3D) or e.get("hp") == null or e.hp <= 0:
					continue
				var d: float = (e.global_position + Vector3.UP * 0.8).distance_to(at)
				if d < r + 0.6:
					_hit(e, damage * clampf(1.2 - d / (r + 0.6), 0.4, 1.0))
					if is_instance_valid(e) and e.is_in_group("enemies") and e.hp > 0:
						preload("res://scripts/pitch.gd").ignite(e, 3.0 + 0.4 * rank, 3.0)
		var pl := get_tree().get_first_node_in_group("player")
		if pl and pl.global_position.distance_to(at) < 10.0:
			pl.shake = maxf(pl.shake, 0.15)
		return
	if kind == "poison":   # Giftbombe: Giftwolke um den Einschlag vergiftet alle darin
		var pr := 2.0 * (1.0 + Game.ts("poison_range"))
		var secs := roundi(5.0 * (1.0 + Game.ts("poison_dur")))
		Sfx.play("magic_hit", at, -3.0, 0.1, 0.1)
		_soft_burst(at, [Color(0.6, 1.0, 0.3, 0.0), Color(0.4, 0.85, 0.15, 0.5), Color(0.2, 0.4, 0.05, 0.0)], 30, pr * 1.2, 0.6, false)
		var direct: Node = _target(b) if b else null
		if direct:
			_hit(direct, damage)
		for g in ["enemies", "animals"]:
			for e in get_tree().get_nodes_in_group(g):
				if e is Node3D and e.get("hp") != null and e.hp > 0 and (e.global_position + Vector3.UP * 0.8).distance_to(at) < pr + 0.5:
					if is_instance_valid(e):
						poison(e, 3.0, secs)
		return
	var n := _target(b) if b else null
	if n == null:
		return
	Sfx.play("magic_hit", at, -3.0, 0.1, 0.1)
	_hit(n, damage)
	if kind == "frost" and is_instance_valid(n) and "slowed" in n:
		n.slowed = maxf(n.slowed, 2.0 * (1.0 + Game.ts("frost_dur")))   # eingefroren: kriecht nur noch
	if kind == "lightning":
		_chain(n, at)


## Blitzschuss: springt mit etwas Glück (Talentbaum) auf bis zu drei weitere Gegner in der Nähe.
func _chain(first: Node, at: Vector3) -> void:
	var hit := [first]
	var from := at
	for i in 3:
		if randf() >= Game.ts("chain_chance"):
			return
		var best: Node3D = null
		var bd := 7.0
		for e in get_tree().get_nodes_in_group("enemies"):
			if e in hit or not (e is Node3D) or e.get("hp") == null or e.hp <= 0:
				continue
			var d: float = (e.global_position + Vector3.UP * 0.9).distance_to(from)
			if d < bd:
				best = e
				bd = d
		if best == null:
			return
		var to := best.global_position + Vector3.UP * 0.9
		_bolt(from, to)
		_hit(best, damage * 0.7)
		hit.append(best)
		from = to


## Zackige Blitzlinie zwischen zwei Punkten (kurz sichtbar).
func _bolt(a: Vector3, b: Vector3) -> void:
	var im := ImmediateMesh.new()
	for k in 3:   # ein Hauptblitz, zwei feine daneben
		Look.arc(im, a, b, 0.035 if k == 0 else 0.012, get_viewport())
	var mi := MeshInstance3D.new()
	mi.mesh = im
	mi.material_override = Look.arc_mat(Color(0.35, 0.6, 1.0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(mi)
	_soft_burst(b, [Color(1, 1, 1, 1), Color(0.55, 0.75, 1.0, 0.0)], 12, 3.0, 0.1, true)
	get_tree().create_timer(0.18, false).timeout.connect(mi.queue_free)


## Gift: jede Sekunde Schaden, secs Mal (grüne Bläschen am Ziel). Erneutes Vergiften verlängert nicht doppelt.
static func poison(n: Node, dps: float, secs: int) -> void:
	if n.get_meta("spell_poison", false):
		return
	n.set_meta("spell_poison", true)
	var tree := n.get_tree()
	for i in secs:
		await tree.create_timer(1.0, false).timeout
		if not is_instance_valid(n) or n.get("hp") == null or n.hp <= 0:
			return
		n.take_damage(dps)
		if n is Node3D:
			preload("res://scripts/fx.gd").puff(n, (n as Node3D).global_position + Vector3.UP * 1.2, Color(0.4, 0.9, 0.15), 8, 0.9, 0.09)
	if is_instance_valid(n):
		n.set_meta("spell_poison", false)


func _fx(at: Vector3) -> void:
	var hit := Look.surface(self, velocity)
	Look.impact(self, kind, hit[0] if life > 0.0 else at, hit[1], {"fire": 1.9, "poison": 1.3, "lightning": 0.7}.get(kind, 0.85))


## Weiche, leuchtende Funken (keine Pixelwürfel), einmalig.
func _soft_burst(at: Vector3, cols: Array, n: int, speed: float, size: float, add: bool) -> void:
	var p := FB._particles(n, 0.7, size, cols, add)
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -3.0 if add else 1.0, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	get_tree().current_scene.add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(1.5, false).timeout.connect(p.queue_free)
