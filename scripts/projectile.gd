extends Area3D
## Lila Zauberkugel der Kultisten (oder ein anderes Geschoss).
## Fliegt geradeaus, trifft Spieler, Bewohner und Bauwerke, zerplatzt an Gelände.

const FxLib := preload("res://scripts/fx.gd")

var velocity := Vector3.ZERO
var damage := 9.0
var life := 4.0
var color := Color(0.7, 0.2, 1.0)
var hit_enemies := false   # true für Pfeile des Spielers
var source: Node = null    # Schütze/Geschütz: wird nicht getroffen
var fall := 0.0            # > 0: Flugbahn im Bogen (Katapult, Kanone)
var splash := 0.0          # > 0: Flächenschaden in diesem Radius
var spin: Node3D = null
var burn := 0.0            # > 0: Brandpfeil, setzt das Ziel in Brand (Schaden pro Sekunde)
var visual := false        # Mehrspieler: nur zum Ansehen (der Schütze rechnet den Schaden)
var start := Vector3.ZERO
var clear_dist := 0.0      # Geschosse der Gegner fliegen auf den ersten Metern durch Zinnen und eigene Blöcke


## glow = false: Pfeil (länglich, ohne Licht), sonst leuchtende Kugel.
## heavy = true: Stein-/Eisenkugel (nicht leuchtend, rund).
func setup(from: Vector3, to: Vector3, speed: float, dmg: float, col: Color, radius := 0.16, glow := true, heavy := false) -> void:
	if not visual and Net.active:   # die anderen Spieler sehen das Geschoss auch
		_announce.call_deferred(from, col, radius, glow, heavy)
	position = from
	start = from
	if not hit_enemies and source != null and (source.is_in_group("foe_guns") or source.is_in_group("enemies")):
		clear_dist = 3.0
	velocity = (to - from).normalized() * speed
	damage = dmg
	color = col
	collision_layer = 0
	collision_mask = 1 if visual else ((1 | 4) if hit_enemies else 1)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = radius
	cs.shape = sh
	add_child(cs)
	if heavy:
		var ball := MeshInstance3D.new()
		var bs := SphereMesh.new()
		bs.radius = radius
		bs.height = radius * 2
		bs.radial_segments = 8
		bs.rings = 5
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = col
		bmat.roughness = 0.9
		bs.material = bmat
		ball.mesh = bs
		add_child(ball)
		spin = ball
		body_entered.connect(_on_body)
		return
	if not glow:
		var arrow := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.03, 0.03, 0.55) * maxf(1.0, radius / 0.06)
		var am := StandardMaterial3D.new()
		am.albedo_color = col
		bm.material = am
		arrow.mesh = bm
		add_child(arrow)
		body_entered.connect(_on_body)
		look_at_from_position(from, to, Vector3.UP)
		return
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 3.0
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = m
	mi.mesh = sm
	add_child(mi)
	var light := OmniLight3D.new()
	light.light_color = col
	light.omni_range = 3.0
	light.light_energy = 1.5
	add_child(light)
	body_entered.connect(_on_body)


func _physics_process(delta: float) -> void:
	velocity.y -= fall * delta
	position += velocity * delta
	if spin:
		spin.rotation.x += delta * 8.0
	elif fall > 0.0 and velocity.length() > 0.1:
		look_at(global_position + velocity, Vector3.UP)
	life -= delta
	if life <= 0:
		queue_free()


## Brandpfeil: Flämmchen und Licht an der Spitze, das Ziel fängt Feuer.
func make_burning() -> void:
	burn = 6.0
	var fl := preload("res://scripts/fireball.gd")._particles(30, 0.35, 0.22, [Color(1, 0.8, 0.3, 0.95), Color(1, 0.4, 0.05, 0.8), Color(0.2, 0.05, 0.02, 0.0)], false)
	fl.gravity = Vector3(0, 2.0, 0)
	add_child(fl)
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.55, 0.15)
	l.omni_range = 3.5
	l.light_energy = 1.5
	add_child(l)


func _announce(from: Vector3, col: Color, radius: float, glow: bool, heavy: bool) -> void:
	if is_instance_valid(self):
		Net.send("proj", [from, from + velocity, velocity.length(), col, radius, glow, heavy, fall, burn > 0.0])


func _on_body(b: Node) -> void:
	if b == source:
		return
	# kurz nach dem Abschuss nur Spieler und Bewohner treffen, nicht die Mauer, hinter der der Schütze steht
	if clear_dist > 0.0 and global_position.distance_to(start) < clear_dist 			and not (b.is_in_group("player") or b.is_in_group("inhabitants") or b.is_in_group("workers")):
		return
	if visual:
		FxLib.burst(self, global_position, color, 10, 3.0, 0.06)
		queue_free()
		return
	if (b.is_in_group("enemies") or b.is_in_group("foe_guns")) and not hit_enemies:
		return
	if hit_enemies and b.is_in_group("player"):
		return
	if splash > 0.0:
		_explode()
		return
	var n := b
	while n and not n.has_method("take_damage"):
		n = n.get_parent()
	if n and n != self:
		if n.is_in_group("structures"):
			Sfx.play("hit_wood", global_position, -6.0, 0.1, 0.1)
		elif color.b > 0.6 and color.r > 0.5:
			Sfx.play("magic_hit", global_position, -4.0, 0.1, 0.1)
		else:
			Sfx.play("arrow_hit", global_position, -4.0, 0.1, 0.05)
		if not hit_enemies or n.is_in_group("enemies") or n.is_in_group("animals") or n.is_in_group("foe_guns"):   # Pfeile verletzen nur Gegner (und Wild)
			if n.is_in_group("player"):
				n.take_damage(damage, global_position - velocity)
			elif n.is_in_group("enemies") and _is_headshot(n):
				n.take_damage(damage * 1.5)   # Kopftreffer: anderthalbfacher Schaden
				FxLib.burst(self, global_position, Color(1, 0.9, 0.3), 12, 2.5, 0.05)
				if source and (source.is_in_group("player") or (source.get("operator") and source.operator and source.operator.is_in_group("player"))):
					Game.notify("Kopftreffer! ×1,5")
			else:
				n.take_damage(damage)
			if burn > 0.0 and is_instance_valid(n) and n.is_in_group("enemies") and n.hp > 0:
				preload("res://scripts/pitch.gd").ignite(n, burn, 5.0)
	FxLib.burst(self, global_position, color, 14, 3.0, 0.06)
	queue_free()


## Trifft das Geschoss das obere Fünftel des Gegners (den Kopf)?
func _is_headshot(e: Node) -> bool:
	var h: float = e.STATS[e.kind].height if e.get("kind") else 1.8
	return global_position.y - e.global_position.y > h * 0.78


## Einschlag mit Flächenschaden: alle Gegner im Radius, nach außen schwächer.
func _explode() -> void:
	Sfx.play("explosion", global_position, 0.0, 0.1, 0.05)
	# eigene Geschütze treffen Gegner (und Burggeschütze), die der Burgen treffen Spieler
	var victims: Array = get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("foe_guns") if hit_enemies else get_tree().get_nodes_in_group("player")
	for e in victims:
		var d: float = e.global_position.distance_to(global_position)
		if d < splash + 0.8 and e.get("hp") != null and e.hp > 0:
			if e.is_in_group("player"):
				e.take_damage(damage * clampf(1.2 - d / (splash + 0.8), 0.35, 1.0), global_position)
			else:
				e.take_damage(damage * clampf(1.2 - d / (splash + 0.8), 0.35, 1.0))
	FxLib.burst(self, global_position, Color(0.55, 0.45, 0.3), 30, 5.0, 0.12)
	FxLib.burst(self, global_position + Vector3.UP * 0.3, Color(1, 0.7, 0.3), 16, 3.5, 0.08)
	var pl := get_tree().get_first_node_in_group("player")
	if pl and pl.global_position.distance_to(global_position) < 14.0:
		pl.shake = maxf(pl.shake, 0.2)
	queue_free()
