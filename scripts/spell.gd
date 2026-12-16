extends Area3D
## Zauber des Spielers aus einem Zauberstab: "arcane" (violett, sucht sich sein Ziel),
## "fire" (Feuerkugel, explodiert und setzt in Brand), "frost" (Eissplitter, friert ein).
## Leuchtender Kern mit weichem Halo, Partikelschweif, Licht; beim Einschlag Blitz, Druckwelle und Funken.

const FB := preload("res://scripts/fireball.gd")
const LOOK := {
	"arcane": {"core": Color(0.95, 0.85, 1.0), "glow": Color(0.62, 0.28, 1.0), "dark": Color(0.25, 0.05, 0.55)},
	"fire": {"core": Color(1.0, 0.95, 0.6), "glow": Color(1.0, 0.45, 0.08), "dark": Color(0.5, 0.08, 0.02)},
	"frost": {"core": Color(0.92, 0.98, 1.0), "glow": Color(0.35, 0.8, 1.0), "dark": Color(0.1, 0.3, 0.6)},
	"poison": {"core": Color(0.85, 1.0, 0.6), "glow": Color(0.4, 0.85, 0.15), "dark": Color(0.12, 0.3, 0.05)},
	"primitive": {"core": Color(1.0, 0.97, 0.9), "glow": Color(0.85, 0.75, 0.55), "dark": Color(0.35, 0.28, 0.2)},
	"lightning": {"core": Color(1.0, 1.0, 1.0), "glow": Color(0.55, 0.75, 1.0), "dark": Color(0.15, 0.2, 0.6)},
}

var kind := "arcane"
var velocity := Vector3.ZERO
var damage := 10.0
var rank := 0              # Talentrang: stärkere Wirkung
var life := 3.0
var visual := false        # Mehrspieler: nur zum Ansehen
var done := false
var t := 0.0
var halo: MeshInstance3D
var light: OmniLight3D
var orbit: Array[Node3D] = []
var trails: Array[CPUParticles3D] = []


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
	collision_mask = 1 if visual else (1 | 4)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.18
	cs.shape = sh
	add_child(cs)
	var look: Dictionary = LOOK[kind]
	# Kern: fester heller Punkt (Frost: länglicher Splitter)
	var core := MeshInstance3D.new()
	if kind == "frost":
		var pm := PrismMesh.new()
		pm.size = Vector3(0.12, 0.42, 0.12)
		core.mesh = pm
		core.rotation.x = -PI / 2   # Spitze nach vorn (-Z)
	else:
		var sm := SphereMesh.new()
		sm.radius = 0.09 if kind in ["arcane", "primitive", "lightning"] else 0.14
		sm.height = sm.radius * 2.0
		core.mesh = sm
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = look.core
	core.material_override = cm
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)
	# Halo: weicher, additiver Schein, immer zur Kamera gedreht
	halo = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE * (0.75 if kind == "arcane" else 1.0)
	var hm := FB._glow_mat(look.glow)
	hm.albedo_texture = FB._blob()
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.albedo_color = Color(look.glow, 0.6)
	qm.material = hm
	halo.mesh = qm
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	# Schweif
	var tr: CPUParticles3D
	match kind:
		"arcane":
			tr = FB._particles(60, 0.45, 0.16, [Color(1, 0.9, 1, 1), look.glow, Color(look.dark, 0.0)])
			tr.initial_velocity_max = 0.4
			for i in 2:   # zwei kleine Funken kreisen um den Kern
				var m := MeshInstance3D.new()
				var q := QuadMesh.new()
				q.size = Vector2.ONE * 0.22
				q.material = hm
				m.mesh = q
				add_child(m)
				orbit.append(m)
		"fire":
			tr = FB._particles(70, 0.45, 0.3, [Color(1, 0.85, 0.35, 0.95), Color(1, 0.4, 0.05, 0.8), Color(0.5, 0.08, 0.02, 0.4), Color(0.1, 0.05, 0.03, 0.0)], false)
			tr.gravity = Vector3(0, 1.6, 0)
			tr.initial_velocity_max = 0.6
			tr.spread = 180.0
			var sparks := FB._particles(24, 0.7, 0.07, [Color(1, 0.9, 0.5, 1), Color(1, 0.4, 0.05, 0.0)])
			sparks.gravity = Vector3(0, -4.0, 0)
			sparks.initial_velocity_min = 1.0
			sparks.initial_velocity_max = 2.5
			sparks.spread = 180.0
			add_child(sparks)
			trails.append(sparks)
		_:
			tr = FB._particles(50, 0.55, 0.12, [Color(1, 1, 1, 1), look.glow, Color(look.dark, 0.0)])
			tr.gravity = Vector3(0, -1.5, 0)   # fallender Reif
			tr.initial_velocity_max = 0.3
	add_child(tr)
	trails.append(tr)
	light = OmniLight3D.new()
	light.light_color = look.glow
	light.omni_range = 4.5 if kind == "fire" else 3.2
	light.light_energy = 2.0
	light.shadow_enabled = false
	add_child(light)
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
	var pulse := 1.0 + 0.15 * sin(t * 30.0)
	halo.scale = Vector3.ONE * pulse
	light.light_energy = 1.8 + 0.4 * sin(t * 23.0)
	for i in orbit.size():
		var a := t * 14.0 + PI * i
		orbit[i].position = Vector3(cos(a), sin(a), 0.0) * 0.22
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
	for p in trails:
		p.emitting = false
	halo.hide()
	for o in orbit:
		o.hide()
	for c in get_children():
		if c is MeshInstance3D and c != halo:
			c.hide()
	var tw := create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.35)
	get_tree().create_timer(1.0).timeout.connect(queue_free)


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
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for k in 9:
		var f := k / 8.0
		var p := a.lerp(b, f)
		if k > 0 and k < 8:
			p += Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), randf_range(-0.3, 0.3))
		im.surface_add_vertex(p)
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.85, 0.92, 1.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(mi)
	_soft_burst(b, [Color(1, 1, 1, 1), Color(0.55, 0.75, 1.0, 0.0)], 12, 3.0, 0.1, true)
	get_tree().create_timer(0.18).timeout.connect(mi.queue_free)


## Gift: jede Sekunde Schaden, secs Mal (grüne Bläschen am Ziel). Erneutes Vergiften verlängert nicht doppelt.
static func poison(n: Node, dps: float, secs: int) -> void:
	if n.get_meta("spell_poison", false):
		return
	n.set_meta("spell_poison", true)
	var tree := n.get_tree()
	for i in secs:
		await tree.create_timer(1.0).timeout
		if not is_instance_valid(n) or n.get("hp") == null or n.hp <= 0:
			return
		n.take_damage(dps)
		if n is Node3D:
			preload("res://scripts/fx.gd").puff(n, (n as Node3D).global_position + Vector3.UP * 1.2, Color(0.4, 0.9, 0.15), 8, 0.9, 0.09)
	if is_instance_valid(n):
		n.set_meta("spell_poison", false)


## Einschlag: heller Blitz, sich ausdehnende Druckwelle, Funken (Frost: Eissplitter).
func _fx(at: Vector3) -> void:
	var look: Dictionary = LOOK[kind]
	var big := 2.6 if kind == "fire" else 1.0
	var flash := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE
	var fm := FB._glow_mat(look.glow)
	fm.albedo_texture = FB._blob()
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.material = fm
	flash.mesh = qm
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flash)
	flash.global_position = at
	flash.scale = Vector3.ONE * 0.4 * big
	var ring := MeshInstance3D.new()   # flache Druckwelle
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.5
	tm.rings = 24
	tm.ring_segments = 6
	var rm := FB._glow_mat(look.glow)
	rm.albedo_color = Color(look.glow, 0.8)
	rm.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	rm.albedo_texture = null
	tm.material = rm
	ring.mesh = tm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = at
	ring.global_rotation = Vector3.ZERO
	ring.scale = Vector3.ONE * 0.3
	var tw := create_tween().set_parallel()
	tw.tween_property(flash, "scale", Vector3.ONE * 2.2 * big, 0.25)
	tw.tween_property(fm, "albedo_color:a", 0.0, 0.35)
	tw.tween_property(ring, "scale", Vector3.ONE * 2.4 * big, 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(rm, "albedo_color:a", 0.0, 0.45)
	_soft_burst(at, [Color(look.core, 1.0), look.glow, Color(look.dark, 0.0)], 40 if kind == "fire" else 24, 4.5 * sqrt(big), 0.18, true)
	if kind == "fire":   # Rauchwolke
		_soft_burst(at + Vector3.UP * 0.3, [Color(0.3, 0.25, 0.22, 0.0), Color(0.25, 0.22, 0.2, 0.55), Color(0.12, 0.11, 0.1, 0.0)], 16, 1.2, 0.9, false)
	elif kind == "frost":   # Reif rieselt
		_soft_burst(at, [Color(1, 1, 1, 0.9), Color(look.glow, 0.0)], 20, 1.5, 0.1, true)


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
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)
