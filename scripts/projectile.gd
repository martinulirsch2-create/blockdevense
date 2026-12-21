extends Area3D
## Lila Zauberkugel der Kultisten (oder ein anderes Geschoss).
## Fliegt geradeaus, trifft Spieler, Bewohner und Bauwerke, zerplatzt an Gelände.

const FxLib := preload("res://scripts/fx.gd")

var velocity := Vector3.ZERO
var damage := 9.0
var life := 4.0
var color := Color(0.7, 0.2, 1.0)
var hit_enemies := false   # true für Pfeile des Spielers
var xp_skill := ""   # gesetzt bei Pfeilen des Spielers: Treffer geben Erfahrung
var source: Node = null    # Schütze/Geschütz: wird nicht getroffen
var fall := 0.0            # > 0: Flugbahn im Bogen (Katapult, Kanone)
var splash := 0.0          # > 0: Flächenschaden in diesem Radius
var siege := 0.0          # > 0: Katapult der Orks, so viel Schaden am getroffenen Bauwerk (Nachbarn weniger)
var spin: Node3D = null
const BALL_MODEL := "res://assets/models/cannonball.glb"
const BALL_SIZE := 1.9   # Durchmesser des Modells
var burn := 0.0            # > 0: Brandpfeil, setzt das Ziel in Brand (Schaden pro Sekunde)
var silver := false        # Silberpfeil: mehr Schaden an Untoten
var visual := false        # Mehrspieler: nur zum Ansehen (der Schütze rechnet den Schaden)
var start := Vector3.ZERO
var drop_bonus := 0.0      # geworfener Stein: Schaden je Meter Fallhöhe dazu (Hurde, Mauer, Turm)
var glowing := false       # Leuchtkugel (Zauber der Kultisten usw.)
var clear_dist := 0.0      # Geschosse der Gegner fliegen auf den ersten Metern durch Zinnen und eigene Blöcke


const ARROW_GLB := preload("res://assets/models/arrow.glb")
const FB := preload("res://scripts/fireball.gd")


## Pfeilmodell (assets/models/arrow.glb, 0,6 m) auf Länge len, Spitze nach tip (Standard -Z wie look_at).
static func arrow_model(len := 0.55, tip_forward := false) -> Node3D:
	var holder := Node3D.new()
	var m: Node3D = ARROW_GLB.instantiate()
	m.rotation.y = PI / 2 if tip_forward else -PI / 2   # Modell: Spitze bei -X
	m.position.y = -0.025 * len / 0.6
	m.scale = Vector3.ONE * (len / 0.6)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(m)
	return holder


## glow = false: Pfeil (länglich, ohne Licht), sonst leuchtende Kugel.
## heavy = true: Stein-/Eisenkugel (nicht leuchtend, rund).
func setup(from: Vector3, to: Vector3, speed: float, dmg: float, col: Color, radius := 0.16, glow := true, heavy := false) -> void:
	if not visual and Net.active:   # die anderen Spieler sehen das Geschoss auch
		_announce.call_deferred(from, col, radius, glow, heavy)
	position = from
	start = from
	if not hit_enemies and source != null and source.is_in_group("foe_guns"):   # Bogenschützen nicht mehr: die schossen durch Zinnen und Wände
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
		var shown: Node3D = ball
		var by_player: bool = source != null and is_instance_valid(source) and source.is_in_group("player")
		if radius >= 0.12 and not by_player and ResourceLoader.exists(BALL_MODEL):   # Kanone/Katapult: dein Kanonenkugel-Modell (nicht die AK47)
			shown = load(BALL_MODEL).instantiate()
			shown.scale = Vector3.ONE * radius * 2.0 / BALL_SIZE
		add_child(shown)
		spin = shown
		if radius >= 0.12:   # Kanonen-/Katapultkugel zieht eine Rauchspur
			var smoke := FB._particles(26, 0.8, radius * 3.0, [Color(0.55, 0.52, 0.48, 0.0), Color(0.5, 0.48, 0.45, 0.45), Color(0.3, 0.29, 0.28, 0.0)], false)
			smoke.gravity = Vector3(0, 0.6, 0)
			smoke.initial_velocity_max = 0.3
			add_child(smoke)
		body_entered.connect(_on_body)
		return
	if not glow:
		add_child(arrow_model(0.55 * maxf(1.0, radius / 0.06)))   # dein Pfeilmodell, Spitze nach -Z
		var streak := FB._particles(14, 0.22, 0.05, [Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.0)])   # feiner Luftstreif hinter dem Pfeil
		streak.initial_velocity_max = 0.0
		streak.emission_sphere_radius = 0.01
		streak.position = Vector3(0, 0, 0.25)
		add_child(streak)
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
	m.albedo_color = col.lerp(Color.WHITE, 0.55)   # heller Kern, Farbe kommt vom Schein
	sm.radius = radius * 0.6
	sm.height = radius * 1.2
	sm.material = m
	mi.mesh = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	glowing = true
	var halo := MeshInstance3D.new()   # weicher Schein, immer zur Kamera gedreht
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE * radius * 6.0
	var hm := FB._glow_mat(col)
	hm.albedo_texture = FB._blob()
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.albedo_color = Color(col, 0.7)
	qm.material = hm
	halo.mesh = qm
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	var tr := FB._particles(40, 0.4, radius * 1.6, [Color(col.lerp(Color.WHITE, 0.5), 0.9), col, Color(col.darkened(0.6), 0.0)])
	tr.initial_velocity_max = 0.3
	add_child(tr)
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


## AK-47: das Geschoss ist ein brauner Kackhaufen (drei Wülste und ein Zipfel).
func make_poop() -> void:
	if spin:
		spin.queue_free()
	var pile := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.22, 0.1)
	mat.roughness = 0.55
	for k in 4:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var r: float = [0.11, 0.085, 0.06, 0.035][k]
		sm.radius = r
		sm.height = r * (1.3 if k < 3 else 2.4)
		sm.radial_segments = 10
		sm.rings = 6
		sm.material = mat
		mi.mesh = sm
		mi.position = Vector3(0, [0.0, 0.07, 0.125, 0.165][k], 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pile.add_child(mi)
	add_child(pile)
	spin = pile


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
	if b.is_in_group("structures") and b.id == "round_tower" and is_instance_valid(source) and source.has_method("own_tower") and source.own_tower() == b and global_position.distance_to(start) < 3.0:
		return   # Geschütz auf dem Turm schießt durch die Scharten
	if drop_bonus > 0.0:
		if b.is_in_group("structures") and b.id in ["beam", "bracket", "hoarding", "railing", "rope_bridge"] and global_position.distance_to(start) < 4.5:
			return   # durch den Spalt im Boden der Hurde und über das eigene Geländer
		damage += maxf(0.0, start.y - global_position.y) * drop_bonus
		drop_bonus = 0.0
	# kurz nach dem Abschuss nur Spieler und Bewohner treffen, nicht die Mauer, hinter der der Schütze steht
	if clear_dist > 0.0 and global_position.distance_to(start) < clear_dist 			and not (b.is_in_group("player") or b.is_in_group("inhabitants") or b.is_in_group("workers")):
		return
	if visual:
		_impact_fx()
		queue_free()
		return
	if (b.is_in_group("enemies") or b.is_in_group("foe_guns")) and not hit_enemies:
		return
	if hit_enemies and b.is_in_group("player"):
		return
	if splash > 0.0:
		if siege > 0.0:
			_batter(b)
		_explode()
		return
	var n := b
	while n and not n.has_method("take_damage"):
		n = n.get_parent()
	if n and n.is_in_group("enemies") and n.get("kind") == "wraith" and not glowing and not silver:
		if xp_skill == "" or Game.ts("ghost_hit") <= 0.0:
			return   # Pfeile, Bolzen und Kugeln fliegen durch Geister hindurch (Silber und Magie nicht)
		damage *= 0.3   # Talentbaum "Spirit Arrows": eigene Pfeile treffen Geister mit 30 % Schaden
	if n and n != self:
		if n.is_in_group("structures"):
			Sfx.play("hit_wood", global_position, -6.0, 0.1, 0.1)
		elif color.b > 0.6 and color.r > 0.5:
			Sfx.play("magic_hit", global_position, -4.0, 0.1, 0.1)
		else:
			Sfx.play("arrow_hit", global_position, -4.0, 0.1, 0.05)
		if not hit_enemies and not n.is_in_group("rival_built") or n.is_in_group("enemies") or n.is_in_group("animals") or n.is_in_group("foe_guns"):   # Pfeile verletzen nur Gegner (und Wild)
			var hp0: float = float(n.get("hp")) if n.get("hp") != null else 0.0
			if silver and Game.silver_mult(n) > 1.0:
				damage *= Game.silver_mult(n)
				FxLib.burst(self, global_position, Color(0.8, 0.92, 1.0), 10, 2.2, 0.05)
			if n.is_in_group("player") and randf() < Game.ts("dodge"):   # Talentbaum: ausweichen
				Game.notify("Dodged!")
			elif n.is_in_group("player"):   # Talentbaum: Schutz vor Geschossen
				n.take_damage(damage * maxf(0.1, 1.0 - Game.ts("proj_prot")), global_position - velocity)
			elif n.is_in_group("enemies") and xp_skill != "":   # Pfeil des Spielers: Trefferzonen (Kopf, Körper, Beine)
				var head := Game.hit_zone(n, global_position.y) == "head"
				n.take_damage(Game.zone_damage(n, global_position.y, damage, false))
				if head:
					FxLib.burst(self, global_position, Color(1, 0.9, 0.3), 12, 2.5, 0.05)
			elif n.is_in_group("enemies") and _is_headshot(n):
				n.take_damage(damage * 1.5)   # Kopftreffer (Türme, Mitspieler-Geschütze): anderthalbfacher Schaden
				FxLib.burst(self, global_position, Color(1, 0.9, 0.3), 12, 2.5, 0.05)
			else:
				n.take_damage(damage)
			if xp_skill != "":
				Game.hit_xp(n, hp0, xp_skill)
			if burn > 0.0 and is_instance_valid(n) and n.is_in_group("enemies") and n.hp > 0:
				preload("res://scripts/pitch.gd").ignite(n, burn, 5.0)
	_impact_fx()
	queue_free()


## Einschlag: Leuchtkugeln versprühen weiche Funken, Pfeile und Kugeln wirbeln etwas Staub auf.
func _impact_fx() -> void:
	var at := global_position
	if glowing:
		FxLib.soft_burst(self, at, [Color(color.lerp(Color.WHITE, 0.6), 1.0), color, Color(color.darkened(0.6), 0.0)], 20, 3.5, 0.16)
	else:
		FxLib.soft_burst(self, at, [Color(0.6, 0.55, 0.48, 0.0), Color(0.55, 0.5, 0.42, 0.5), Color(0.4, 0.36, 0.3, 0.0)], 8, 1.2, 0.25, false)
		FxLib.burst(self, at, color, 6, 2.5, 0.04)   # ein paar Splitter


## Trifft das Geschoss das obere Fünftel des Gegners (den Kopf)?
func _is_headshot(e: Node) -> bool:
	var h: float = e.STATS[e.kind].height if e.get("kind") else 1.8
	return global_position.y - e.global_position.y > h * 0.78


## Katapultstein: das getroffene Bauwerk voll, was direkt daneben steht zu einem Drittel.
func _batter(b: Node) -> void:
	var n := b
	while n and not n.is_in_group("structures"):
		n = n.get_parent()
	for s in get_tree().get_nodes_in_group("structures"):
		if s.hp <= 0:
			continue
		if s == n:
			s.take_damage(siege)
		elif s.global_position.distance_to(global_position) < 1.9:
			s.take_damage(siege / 3.0)
	for e in get_tree().get_nodes_in_group("workers"):
		var d: float = e.global_position.distance_to(global_position)
		if d < splash:
			e.take_damage(damage * clampf(1.2 - d / splash, 0.35, 1.0))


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
	FxLib.burst(self, global_position, Color(0.55, 0.45, 0.3), 14, 5.0, 0.1)   # Erdbrocken
	FxLib.soft_burst(self, global_position + Vector3.UP * 0.3, [Color(1, 0.9, 0.5, 1.0), Color(1, 0.5, 0.1, 0.8), Color(0.3, 0.1, 0.03, 0.0)], 26, 4.5, 0.35)
	FxLib.soft_burst(self, global_position + Vector3.UP * 0.5, [Color(0.4, 0.37, 0.33, 0.0), Color(0.38, 0.35, 0.32, 0.6), Color(0.2, 0.19, 0.18, 0.0)], 14, 1.5, 1.1, false)
	var pl := get_tree().get_first_node_in_group("player")
	if pl and pl.global_position.distance_to(global_position) < 14.0:
		pl.shake = maxf(pl.shake, 0.2)
	queue_free()
