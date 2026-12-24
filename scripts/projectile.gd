extends Area3D
## Fluch der Kultisten, Gift der Hexen, Pfeile, Bolzen, Kugeln und Steine (Aussehen der Zauber: shot_look.gd).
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
var glowing := ""          # Zauber: Art in shot_look.gd
var stick_len := 0.0       # Pfeil/Bolzen: Länge
var is_bolt := false
var clear_dist := 0.0      # Geschosse der Gegner fliegen auf den ersten Metern durch Zinnen und eigene Blöcke


const ARROW_GLB := preload("res://assets/models/arrow.glb")
const FB := preload("res://scripts/fireball.gd")
const Look := preload("res://scripts/shot_look.gd")
const Ribbon := preload("res://scripts/shot_ribbon.gd")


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
	collision_mask = 1 if visual else ((1 | 512) if hit_enemies else 1)   # 512 = Körperteile (hit_body.gd)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = radius
	cs.shape = sh
	add_child(cs)
	if heavy:
		var shown: Node3D = Look.rock(radius)
		var by_player: bool = source != null and is_instance_valid(source) and source.is_in_group("player")
		if radius >= 0.12 and radius < 0.4 and not by_player and ResourceLoader.exists(BALL_MODEL):   # Kanone/Katapult: dein Kanonenkugel-Modell (nicht die AK47; ab 0,4 der Felsbrocken des Trolls)
			shown = load(BALL_MODEL).instantiate()
			shown.scale = Vector3.ONE * radius * 2.0 / BALL_SIZE
		add_child(shown)
		spin = shown
		if radius >= 0.12 and not by_player:
			if col.get_luminance() < 0.2:   # Kanone: heiße Kugel mit Pulverdampf
				Ribbon.add(self, Color(1.0, 0.35, 0.05, 0.4), radius * 0.6, 0.09)
				Ribbon.add(self, Color(0.62, 0.6, 0.58, 0.55), radius * 0.9, 0.3, false, 2.5)
			else:   # Katapultstein: Staub und Brösel
				Ribbon.add(self, Color(0.6, 0.55, 0.47, 0.35), radius * 0.9, 0.3, false, 1.2)
				var crumbs := CPUParticles3D.new()
				crumbs.amount = 16
				crumbs.lifetime = 0.8
				crumbs.local_coords = false
				crumbs.mesh = Fx._bit("lump")
				crumbs.material_override = Look._rock_mat()
				crumbs.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
				crumbs.emission_sphere_radius = radius
				crumbs.scale_amount_min = 0.03
				crumbs.scale_amount_max = 0.09
				crumbs.initial_velocity_max = 0.8
				crumbs.spread = 180.0
				add_child(crumbs)
			var smoke := FB._particles(26, 0.9, radius * 3.0, [Color(0.55, 0.52, 0.48, 0.0), Color(0.5, 0.48, 0.45, 0.4), Color(0.4, 0.39, 0.38, 0.0)], false, true)
			smoke.gravity = Vector3(0, 0.5, 0)
			smoke.initial_velocity_max = 0.3
			add_child(smoke)
		elif by_player:
			Ribbon.add(self, Color(0.85, 0.85, 0.8, 0.22), radius * 0.6, 0.12, false)
		body_entered.connect(_on_body)
		return
	if not glow:
		is_bolt = radius > 0.065 or (col.r < 0.4 and col.b > col.g * 0.95)   # Geschütze und Armbrüste
		stick_len = (0.5 if is_bolt else 0.62) * maxf(1.0, radius / 0.06)
		add_child(shaft_model())
		Ribbon.add(self, Color(0.95, 0.97, 1.0, 0.3), 0.022 * maxf(1.0, radius / 0.06), 0.09, false)   # Luftstreif
		_silver_look.call_deferred()
		body_entered.connect(_on_body)
		look_at_from_position(from, to, Vector3.UP)
		return
	glowing = "witch" if col.g > col.r and col.g > col.b else ("volley" if col.r > 0.8 else "curse")
	look_at_from_position(from, to, Vector3.UP if absf(velocity.normalized().y) < 0.98 else Vector3.RIGHT)
	Look.add(self, glowing, radius * 1.15)
	body_entered.connect(_on_body)


## Der Schaft zum Fliegen und Steckenbleiben.
func shaft_model() -> Node3D:
	return Look.bolt(stick_len) if is_bolt else arrow_model(stick_len)


## Schnelle Geschosse springen je Schritt fast einen Meter: ohne diese Prüfung flogen sie durch Boden und Felsen.
## Bauwerke und Kreaturen meldet weiterhin die Area (dort gelten eigene Ausnahmen).
func _sweep(from: Vector3) -> void:
	var q := PhysicsRayQueryParameters3D.create(from, global_position, 1)
	if is_instance_valid(source) and source is CollisionObject3D:
		q.exclude = [source.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not hit.collider is StaticBody3D or hit.collider.is_in_group("structures") or hit.collider.has_method("take_damage"):
		return
	var n: Node = hit.collider.get_parent()
	while n:
		if n.is_in_group("structures") or n.has_method("take_damage"):
			return
		n = n.get_parent()
	global_position = hit.position
	_on_body(hit.collider)


## Arme und Köpfe sind schmal: auf der Strecke dieses Schritts nachsehen (Wände davor halten den Pfeil auf).
func _sweep_foe(from: Vector3) -> void:
	var q := PhysicsRayQueryParameters3D.create(from, global_position, 1 | 512)
	if is_instance_valid(source) and source is CollisionObject3D:
		q.exclude = [source.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit.collider == null or not (hit.collider.is_in_group("enemies") or hit.collider.is_in_group("animals")):
		return
	var to := global_position
	global_position = hit.position
	_on_body(hit.collider)
	global_position = to


## Silberpfeil: glänzt und zieht einen feinen hellen Faden.
func _silver_look() -> void:
	if silver:
		Ribbon.add(self, Color(0.75, 0.88, 1.0, 0.8), 0.018, 0.16)


func _physics_process(delta: float) -> void:
	velocity.y -= fall * delta
	var from := global_position
	position += velocity * delta
	if fall > 0.0 and velocity.y < 0.0:   # ins Wasser: Spritzer, dann sinkt es müde ab
		var w := get_parent()
		var wl: float = w.water_level(global_position.x, global_position.z) if w and w.get("water_fx") else -INF
		if from.y >= wl and global_position.y < wl:
			w.water_fx.splash(Vector3(global_position.x, wl, global_position.z), 0.3)
			velocity *= 0.25
	if velocity.length_squared() > 200.0:
		if hit_enemies and not visual:
			_sweep_foe(from)
			if is_queued_for_deletion():
				return
		_sweep(from)
		if is_queued_for_deletion():
			return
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


## Brennender Lappen um die Spitze: Flammen, Glut und dünner Rauch.
func _flame() -> Node3D:
	var n := Node3D.new()
	var fl := FB._particles(40, 0.3, 0.22, [Color(1, 0.75, 0.25, 0.95), Color(1, 0.36, 0.04, 0.85), Color(0.4, 0.05, 0.01, 0.0)], false)
	fl.gravity = Vector3(0, 2.4, 0)
	fl.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX   # so lang wie der Weg in einem Bild, sonst einzelne Bälle
	fl.emission_box_extents = Vector3(0.03, 0.03, 0.4)
	var em := FB._particles(12, 0.6, 0.035, [Color(1, 0.85, 0.4), Color(1, 0.35, 0.05, 0.0)])
	em.spread = 180.0
	em.initial_velocity_max = 1.2
	em.gravity = Vector3(0, -2.0, 0)
	var sm := FB._particles(12, 0.9, 0.3, [Color(0.15, 0.13, 0.12, 0.0), Color(0.15, 0.13, 0.12, 0.35), Color(0.2, 0.19, 0.18, 0.0)], false, true)
	sm.gravity = Vector3(0, 1.6, 0)
	for p in [fl, em, sm]:
		n.add_child(p)
	return n


## Brandpfeil: Flämmchen und Licht an der Spitze, das Ziel fängt Feuer.
func make_burning() -> void:
	burn = 6.0
	var fl := _flame()
	fl.position = Vector3(0, 0, -0.2)
	add_child(fl)
	Ribbon.add(self, Color(1.0, 0.36, 0.04, 0.4), 0.06, 0.1)
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.55, 0.15)
	l.omni_range = 3.5
	l.light_energy = 1.5
	add_child(l)


func _announce(from: Vector3, col: Color, radius: float, glow: bool, heavy: bool) -> void:
	if is_instance_valid(self):
		Net.send("proj", [from, from + velocity, velocity.length(), col, radius, glow, heavy, fall, burn > 0.0])


func _on_body(b: Node) -> void:
	if b == source or is_queued_for_deletion():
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
	if burn > 0.0 and Net.world() and not visual:   # Brandpfeil ins Pech
		Net.world().film.light(global_position)
	if visual:
		_impact_fx(b)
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
	if n and n.is_in_group("enemies") and n.get("kind") == "wraith" and glowing == "" and not silver:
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
				pass   # keine Meldung mehr (Wunsch)
			elif n.is_in_group("player"):   # Talentbaum: Schutz vor Geschossen
				n.take_damage(damage * maxf(0.1, 1.0 - Game.ts("proj_prot")), global_position - velocity)
			elif n.is_in_group("enemies") and xp_skill != "":   # Pfeil des Spielers: Trefferzonen (Kopf, Körper, Beine)
				var head := Game.hit_zone(n, global_position) == "head"
				n.take_damage(Game.zone_damage(n, global_position, damage, false))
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
	_impact_fx(b)
	queue_free()


## Einschlag: Zauber reißen auf und hinterlassen einen Fleck, Pfeile bleiben stecken, Kugeln wirbeln Staub auf.
func _impact_fx(b: Node) -> void:
	var hit := Look.surface(self, velocity)
	var at: Vector3 = hit[0]
	if glowing != "":
		Look.impact(self, glowing, at, hit[1], 0.75)
		return
	var alive: bool = b.is_in_group("enemies") or b.is_in_group("animals") or b.is_in_group("player") or b.is_in_group("workers") or b.is_in_group("inhabitants")
	if stick_len > 0.0 and not b.is_in_group("player") and not (alive and float(b.get("hp") if b.get("hp") != null else 0.0) <= 0.0):
		var m := shaft_model()
		if burn > 0.0:
			m.add_child(_flame())
		Look.stick(m, b, at, velocity, 2.5 if alive else 14.0)
	if alive:
		return
	FxLib.soft_burst(self, at, [Color(0.6, 0.55, 0.48, 0.0), Color(0.55, 0.5, 0.42, 0.5), Color(0.4, 0.36, 0.3, 0.0)], 8, 1.2, 0.3, false)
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
	var hit := Look.surface(self, velocity)
	Look.impact(self, "fire" if siege <= 0.0 and color.get_luminance() < 0.2 else "primitive", hit[0], hit[1], minf(splash, 3.0) * 0.55)
	Fx.mine_hit(self, hit[0], "dirt")
	FxLib.soft_burst(self, global_position + Vector3.UP * 0.5, [Color(0.4, 0.37, 0.33, 0.0), Color(0.38, 0.35, 0.32, 0.6), Color(0.2, 0.19, 0.18, 0.0)], 14, 1.5, 1.1, false)
	var pl := get_tree().get_first_node_in_group("player")
	if pl and pl.global_position.distance_to(global_position) < 14.0:
		pl.shake = maxf(pl.shake, 0.2)
	queue_free()
