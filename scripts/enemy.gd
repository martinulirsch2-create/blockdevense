extends CharacterBody3D
## Gegner: Ork, Zwerg, Kultist (schießt lila Kugeln), Skelettkrieger
## (zerfällt in Einzelteile), Riesenratte, Höhlentroll (zäh, schlägt hart),
## Schattenwolf (schnell, im Rudel), Riesenspinne (Gift) und Schattengeist
## (raubt Ausdauer).
## Angreifer laufen zum nächsten Bewohner. Wächter wandern in ihrer Ruine
## umher; kommt der Spieler zu nahe oder greift sie an, verfolgen sie ihn
## auch weit weg von der Ruine. Bauwerke im Weg werden zerschlagen.

signal killed(enemy: Node)

const AnimUtil := preload("res://scripts/anim_util.gd")
const FxLib := preload("res://scripts/fx.gd")
const STATS := {
	"orc": {"hp": 60.0, "speed": 3.2, "damage": 8.0, "height": 2.3, "radius": 0.5, "scale": 1.15, "scene": "res://assets/models/orc.glb", "name": "Ork"},
	"dwarf": {"hp": 100.0, "speed": 2.4, "damage": 12.0, "height": 1.65, "radius": 0.45, "scale": 1.1, "scene": "res://assets/models/dwarf.glb", "name": "Zwerg"},
	"cultist": {"hp": 45.0, "speed": 2.6, "damage": 9.0, "height": 1.9, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/cultist.glb", "name": "Kultist", "ranged": true, "blood": Color(0.4, 0.02, 0.05)},
	"orc_archer": {"hp": 50.0, "speed": 3.0, "damage": 10.0, "height": 1.7, "radius": 0.45, "scale": 1.0, "scene": "res://assets/models/orc_archer.glb", "name": "Ork-Bogenschütze", "ranged": true, "range": 18.0},
	"skeleton": {"hp": 75.0, "speed": 2.9, "damage": 11.0, "height": 1.85, "radius": 0.4, "scale": 1.05, "scene": "res://assets/models/skeleton.glb", "name": "Skelettkrieger", "blood": Color(0.8, 0.77, 0.65)},
	"troll": {"hp": 260.0, "speed": 2.1, "damage": 24.0, "height": 2.8, "radius": 0.7, "scale": 1.0, "scene": "res://assets/models/troll.glb", "name": "Höhlentroll", "reach": 2.3, "heavy": true, "blood": Color(0.25, 0.3, 0.15)},
	"wolf": {"hp": 35.0, "speed": 6.2, "damage": 7.0, "height": 1.1, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/wolf.glb", "name": "Schattenwolf", "reach": 1.6},
	"spider": {"hp": 55.0, "speed": 4.2, "damage": 8.0, "height": 1.0, "radius": 0.5, "scale": 1.0, "scene": "res://assets/models/spider.glb", "name": "Riesenspinne", "reach": 1.8, "blood": Color(0.35, 0.5, 0.1)},
	"wraith": {"hp": 70.0, "speed": 3.4, "damage": 10.0, "height": 2.2, "radius": 0.4, "scale": 1.0, "scene": "res://assets/models/wraith.glb", "name": "Schattengeist", "reach": 1.9, "blood": Color(0.5, 0.95, 0.85)},
	"chief": {"hp": 1500.0, "speed": 1.8, "damage": 32.0, "height": 4.2, "radius": 1.0, "scale": 1.5, "scene": "res://assets/models/troll.glb", "name": "Trollhäuptling", "reach": 3.0, "heavy": true, "boss": true, "blood": Color(0.25, 0.3, 0.15)},
	"ram": {"hp": 140.0, "speed": 2.4, "damage": 6.0, "height": 2.3, "radius": 0.6, "scale": 1.15, "scene": "res://assets/models/orc.glb", "name": "Rammbock-Ork", "ram": true},
	"rat": {"hp": 22.0, "speed": 5.2, "damage": 5.0, "height": 0.75, "radius": 0.33, "scale": 1.0, "scene": "res://assets/models/rat.glb", "name": "Riesenratte", "reach": 1.3},
}
const CAST_RANGE := 12.0       # Kultisten zaubern aus dieser Entfernung
const GIVE_UP := 45.0          # so weit weg verlieren ausgelöste Wächter den Spieler
const SKELETON_PARTS := [      # Knochen, in die ein Skelett zerfällt: [Knochen, Endknochen, Dicke]
	["head", "", 0.1], ["spine01", "neck01", 0.11], ["spine04", "spine02", 0.03], ["spine05", "", 0.08],
	["upperarm01.L", "lowerarm01.L", 0.025], ["upperarm01.R", "lowerarm01.R", 0.025],
	["lowerarm01.L", "wrist.L", 0.02], ["lowerarm01.R", "wrist.R", 0.02],
	["upperleg01.L", "lowerleg01.L", 0.03], ["upperleg01.R", "lowerleg01.R", 0.03],
	["lowerleg01.L", "foot.L", 0.025], ["lowerleg01.R", "foot.R", 0.025],
]

var kind := "orc"
var hp := 60.0
var speed := 3.0
var slowed := 0.0   # >0: steckt in einer Fallgrube fest (langsamer)
var damage := 8.0
var gravity := 25.0
var attack_cd := 0.0
var model: Node3D
var anim: AnimationPlayer
var label: Label3D
var player: Node3D
## Wächter: bleiben bei home, bis der Spieler näher als aggro_range kommt.
var guard := false
var home := Vector3.ZERO
var aggro_range := 14.0
const WANDER_RADIUS := 6.5   # Ruine ist 9x9: Wächter bleiben drin oder knapp davor
var alerted := false         # Wächter wurde ausgelöst und jagt den Spieler
var wander_goal := Vector3.ZERO
var wander_wait := 0.0
var wander_time := 0.0
var blocker: Node = null   # Bauwerk, das im Weg steht
var provoked := 0.0        # Sekunden, die der Gegner nach einem Treffer den Spieler jagt
var knock := Vector3.ZERO  # Rückstoß, klingt ab
var rage_checked := false   # Ork: Wut-Wurf bei halbem Leben schon gemacht
var enraged := false
## Schattengeist: macht sich ab und zu für kurze Zeit fast unsichtbar.
const CLOAK_TIME := 3.5
const CLOAK_ALPHA := 0.07
var cloak_cd := 0.0
var cloak_t := 0.0
var cloak_alpha := 1.0
var cloak_mats: Array[BaseMaterial3D] = []
var cloak_meshes: Array[GeometryInstance3D] = []


func setup(k: String, the_player: Node3D) -> void:
	kind = k
	player = the_player
	var s: Dictionary = STATS[k]
	hp = s.hp
	speed = s.speed * randf_range(0.9, 1.1)
	damage = s.damage
	model = load(s.scene).instantiate()
	model.scale = Vector3.ONE * s.scale
	add_child(model)
	anim = AnimUtil.setup(model)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = s.radius
	cap.height = s.height
	cs.shape = cap
	cs.position.y = s.height / 2
	add_child(cs)
	collision_layer = 4
	collision_mask = 1 | 4 | 8   # 8 = Tore (nur für Gegner zu)
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 40
	label.pixel_size = 0.004
	label.outline_size = 8
	label.modulate = Color(1, 0.5, 0.4)
	label.position.y = s.height + 0.25
	add_child(label)
	_update_label()
	add_to_group("enemies")
	set_meta("max_hp", hp)
	if kind == "wraith":
		_prepare_cloak()
	if s.get("boss", false):
		add_to_group("bosses")
	if s.get("ram", false):   # schwerer Baumstamm mit Eisenkappe vor dem Bauch
		var ram_log := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.2
		cm.bottom_radius = 0.22
		cm.height = 2.0
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color(0.4, 0.27, 0.13)
		cm.material = lm
		ram_log.mesh = cm
		ram_log.rotation.x = PI / 2
		ram_log.position = Vector3(0, 1.1, 0.7)
		add_child(ram_log)
		var ram_cap := MeshInstance3D.new()
		var cpm := CylinderMesh.new()
		cpm.top_radius = 0.25
		cpm.bottom_radius = 0.25
		cpm.height = 0.25
		var im := StandardMaterial3D.new()
		im.albedo_color = Color(0.35, 0.35, 0.38)
		im.metallic = 0.6
		cpm.material = im
		ram_cap.mesh = cpm
		ram_cap.rotation.x = PI / 2
		ram_cap.position = Vector3(0, 1.1, 1.75)
		add_child(ram_cap)


func _damage_number(amount: float, pos: Vector3, text := "") -> void:
	var l := Label3D.new()
	l.text = text if text != "" else str(int(round(amount)))
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 64
	l.pixel_size = 0.004
	l.outline_size = 10
	l.modulate = Color(1, 0.25, 0.15) if text != "" else Color(1, 0.85, 0.3)
	get_tree().current_scene.add_child(l)
	l.global_position = pos + Vector3(randf_range(-0.3, 0.3), 0.3, 0)
	var tw := l.create_tween()
	tw.set_parallel()
	tw.tween_property(l, "global_position:y", l.global_position.y + 1.0, 0.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.2)
	tw.chain().tween_callback(l.queue_free)


## Eigene Materialkopien, damit nur dieser Geist durchsichtig wird.
func _prepare_cloak() -> void:
	cloak_cd = randf_range(3.0, 7.0)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		cloak_meshes.append(mi)
		for i in mi.mesh.get_surface_count():
			var m = mi.get_active_material(i)
			if m is BaseMaterial3D:
				m = m.duplicate()
				mi.set_surface_override_material(i, m)
				cloak_mats.append(m)


## Hat er ein Ziel in der Nähe, wird er alle 9-14 s für CLOAK_TIME fast unsichtbar.
func _update_cloak(delta: float, target: Node3D) -> void:
	cloak_cd -= delta
	if cloak_t > 0.0:
		cloak_t -= delta
	elif cloak_cd <= 0.0 and target and global_position.distance_to(target.global_position) < 22.0:
		cloak_t = CLOAK_TIME
		cloak_cd = randf_range(9.0, 14.0)
		preload("res://scripts/fx.gd").burst(get_parent(), global_position + Vector3.UP * 1.2, Color(0.5, 0.95, 0.85), 14, 2.0, 0.05)
	var want := CLOAK_ALPHA if cloak_t > 0.0 else 1.0
	if is_equal_approx(cloak_alpha, want):
		return
	cloak_alpha = move_toward(cloak_alpha, want, delta * 3.0)
	_apply_cloak()


func _apply_cloak() -> void:
	var see_through := cloak_alpha < 0.999
	for m in cloak_mats:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if see_through else BaseMaterial3D.TRANSPARENCY_DISABLED
		m.albedo_color.a = cloak_alpha
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED if see_through else BaseMaterial3D.SPECULAR_SCHLICK_GGX   # kein Glanz, sonst schimmert er hell
	for mi in cloak_meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if cloak_alpha < 0.5 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	label.visible = cloak_alpha > 0.5


func _update_label() -> void:
	label.text = "%s%s ♥ %d" % [STATS[kind].name, " (Wut!)" if enraged else "", maxi(0, ceili(hp))]
	if enraged:
		label.modulate = Color(1, 0.35, 0.25)


## Ork bei halbem Leben: 30 % Chance auf Wut (+30 % Schaden und Tempo).
func _check_rage() -> void:
	if kind != "orc" or rage_checked or hp <= 0 or hp > STATS[kind].hp * 0.5:
		return
	rage_checked = true
	if randf() >= 0.3:
		return
	enraged = true
	damage *= 1.3
	speed *= 1.3
	if anim:
		anim.speed_scale = 1.3
	FxLib.burst(self, global_position + Vector3.UP * 1.6, Color(1, 0.2, 0.1), 30, 4.0, 0.08)
	_damage_number(0, global_position + Vector3.UP * 2.2, "WUT!")
	# rot glühende Augen / Aura
	var glow := OmniLight3D.new()
	glow.light_color = Color(1, 0.15, 0.05)
	glow.light_energy = 1.6
	glow.omni_range = 2.5
	glow.position.y = 1.6
	add_child(glow)
	_update_label()


func _pick_target() -> Node3D:
	var pd := player.global_position.distance_to(global_position) if player else INF
	if guard:
		if not alerted and pd < aggro_range:
			alerted = true
		elif alerted and pd > GIVE_UP:
			alerted = false   # Spieler entkommen: zurück zur Ruine
		return player if alerted else null
	# Rammbock: geht gezielt auf Tore und Mauern los
	if STATS[kind].get("ram", false):
		var wall: Node3D = null
		var wd := 70.0
		for s in get_tree().get_nodes_in_group("structures"):
			if s.id in ["gate", "palisade", "stone_wall", "rampart"] and s.hp > 0:
				var d := global_position.distance_to(s.global_position) * (0.6 if s.id == "gate" else 1.0)
				if d < wd:
					wd = d
					wall = s
		if wall:
			return wall
	# Bewohner zuerst. Den Spieler nur, wenn er angreift oder direkt im Weg steht.
	if provoked > 0.0 or pd < 2.0:
		return player
	var best: Node3D = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group("inhabitants") + get_tree().get_nodes_in_group("workers"):
		if n.is_alive():
			var d := global_position.distance_to(n.global_position)
			if d < best_d:
				best_d = d
				best = n
	return best if best else player


func _physics_process(delta: float) -> void:
	attack_cd -= delta
	provoked -= delta
	slowed -= delta
	if not is_on_floor():
		velocity.y -= gravity * delta
	var target := _pick_target()
	var goal := target.global_position if target else home
	var walk_speed := speed * (0.3 if slowed > 0.0 else 1.0)
	if kind == "wraith":
		_update_cloak(delta, target)
		if cloak_t > 0.0:
			walk_speed *= 1.3   # unsichtbar schleicht er sich schneller heran
	var reach: float = STATS[kind].get("reach", 1.6) if target else 1.0
	var ranged: bool = STATS[kind].get("ranged", false)
	if ranged and target:
		reach = STATS[kind].get("range", CAST_RANGE) - 2.0   # Abstand halten und zaubern/schießen
	if guard and target == null:
		# Herumwandern: zu zufälligen Punkten in/an der Ruine, dort kurz verweilen
		goal = _wander(delta)
		walk_speed = speed * 0.45
		reach = 0.6
	var to := goal - global_position
	to.y = 0
	var dist := to.length()
	var moving := false
	if dist > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 8 * delta)
	if is_instance_valid(blocker) and attack_cd <= 0:
		# Bauwerk im Weg: draufhauen
		attack_cd = 1.2
		_attack(blocker)
		velocity.x = 0
		velocity.z = 0
	elif dist > reach:
		var dir := to / dist
		velocity.x = dir.x * walk_speed
		velocity.z = dir.z * walk_speed
		moving = true
	else:
		velocity.x = 0
		velocity.z = 0
		if target and attack_cd <= 0:
			if ranged:
				attack_cd = 2.8 if kind == "orc_archer" else 2.2
				_cast(target)
			else:
				attack_cd = 1.2
				_attack(target)
	if knock.length() > 2.0:   # weggestoßen: eigene Bewegung aussetzen
		velocity.x = knock.x
		velocity.z = knock.z
		moving = false
	else:
		velocity.x += knock.x
		velocity.z += knock.z
	knock = knock.move_toward(Vector3.ZERO, 18.0 * delta)
	move_and_slide()
	# Blockiert? Bauwerk merken, sonst über Geländestufen springen.
	blocker = null
	for i in get_slide_collision_count():
		var c := get_slide_collision(i).get_collider()
		if c and c.is_in_group("structures"):
			blocker = c
	if moving and blocker == null and is_on_wall() and is_on_floor() and _can_jump_over():
		velocity.y = 8.0
	if moving:
		AnimUtil.loop(anim, "walk", walk_speed / 2.6)
	else:
		AnimUtil.loop(anim, "idle")
	if global_position.y < -20:
		queue_free()


## Springen lohnt nur, wenn es 1,25 m höher (Sprunghöhe) nach vorne frei ist.
func _can_jump_over() -> bool:
	var fwd := global_transform.basis.z   # Blickrichtung (Geschwindigkeit ist nach dem Abgleiten verfälscht)
	fwd.y = 0
	var from := global_transform.translated(Vector3.UP * 1.25)
	return not test_move(from, fwd.normalized() * 0.6)


func _wander(delta: float) -> Vector3:
	var flat := Vector3(global_position.x - wander_goal.x, 0, global_position.z - wander_goal.z)
	wander_time += delta
	if wander_goal == Vector3.ZERO or wander_time > 8.0:
		_new_wander_goal()
	elif flat.length() < 0.8:
		if wander_wait <= 0:
			wander_wait = randf_range(1.5, 4.5)
		wander_wait -= delta
		if wander_wait <= 0:
			_new_wander_goal()
		return global_position   # stehen bleiben und umschauen
	return wander_goal


func _new_wander_goal() -> void:
	var a := randf() * TAU
	var r := sqrt(randf()) * WANDER_RADIUS
	wander_goal = home + Vector3(cos(a) * r, 0, sin(a) * r)
	wander_wait = 0.0
	wander_time = 0.0


## Kultist: lila Kugel auf das Ziel schießen.
func _cast(target: Node3D) -> void:
	AnimUtil.once(anim, "attack")
	if kind == "orc_archer":
		_shoot_arrow(target)
		return
	await get_tree().create_timer(0.35).timeout
	if hp <= 0 or not is_instance_valid(target):
		return
	if randi() % 7 == 0:
		_special_volley(target)
		return
	var from := global_position + Vector3.UP * 1.4 + global_transform.basis.z * 0.6
	var to := target.global_position + Vector3.UP * 1.1
	_orb(from, to, Color(0.65, 0.15, 1.0))


## Ork-Bogenschütze: Bogen heben, Sehne ziehen, Pfeil loslassen (passend zur Animation).
func _shoot_arrow(target: Node3D) -> void:
	await get_tree().create_timer(0.72).timeout
	if hp <= 0 or not is_instance_valid(target):
		return
	var fwd := global_transform.basis.z
	var from := global_position + Vector3.UP * 1.0 + fwd * 0.7
	var to := target.global_position + Vector3.UP * 1.1
	to += Vector3(randf_range(-0.4, 0.4), randf_range(-0.2, 0.3), randf_range(-0.4, 0.4))   # nicht jeder Pfeil sitzt
	var p := Area3D.new()
	p.set_script(preload("res://scripts/projectile.gd"))
	p.source = self
	get_tree().current_scene.add_child(p)
	p.setup(from, to, 26.0, damage, Color(0.45, 0.3, 0.15), 0.06, false)


func _orb(from: Vector3, to: Vector3, col: Color) -> void:
	var p := Area3D.new()
	p.set_script(preload("res://scripts/projectile.gd"))
	get_tree().current_scene.add_child(p)
	p.setup(from, to, 11.0, damage, col)


## Spezialangriff (1:7): 5 Kugeln kurz nacheinander im Fächer, 5° Abstand.
## Die erste landet 10° rechts neben dem Ziel (aus Sicht des Ziels), die
## letzte 10° links davon.
func _special_volley(target: Node3D) -> void:
	FxLib.burst(self, global_position + Vector3.UP * 1.6, Color(0.8, 0.3, 1.0), 24, 3.0, 0.07)
	var aim := target.global_position + Vector3.UP * 1.1
	for i in 5:
		if hp <= 0:
			return
		if is_instance_valid(target):
			aim = target.global_position + Vector3.UP * 1.1
		var from := global_position + Vector3.UP * 1.4 + global_transform.basis.z * 0.6
		var dir := aim - from
		var flat := Vector3(dir.x, 0, dir.z).normalized()
		var target_right := (-flat).cross(Vector3.UP)   # rechts aus Sicht des Ziels
		var ang := deg_to_rad(10.0 - i * 5.0)
		var shot := dir + target_right * tan(ang) * Vector3(dir.x, 0, dir.z).length()
		_orb(from, from + shot, Color(0.95, 0.35, 1.0))
		await get_tree().create_timer(0.14).timeout


## Skelett: in Einzelteile zerfallen, die liegen bleiben.
func _shatter() -> void:
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0] if model else null
	if skel == null:
		return
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.72, 0.68, 0.56)
	for part in SKELETON_PARTS:
		var bi := skel.find_bone(part[0])
		if bi < 0:
			continue
		var a: Vector3 = skel.global_transform * skel.get_bone_global_pose(bi).origin
		var b := a + Vector3.UP * 0.15
		if part[1] != "":
			var ei := skel.find_bone(part[1])
			if ei >= 0:
				b = skel.global_transform * skel.get_bone_global_pose(ei).origin
		var r: float = part[2]
		var piece := RigidBody3D.new()
		piece.collision_layer = 0
		piece.collision_mask = 1
		var mi := MeshInstance3D.new()
		var cs := CollisionShape3D.new()
		if part[0] == "head":
			var sm := SphereMesh.new()
			sm.radius = r
			sm.height = r * 2.1
			mi.mesh = sm
			var sh := SphereShape3D.new()
			sh.radius = r
			cs.shape = sh
			b = a + Vector3.UP * 0.12
		else:
			var length := maxf(a.distance_to(b), r * 2.5)
			var cm := CapsuleMesh.new()
			cm.radius = r
			cm.height = length
			mi.mesh = cm
			var csh := CapsuleShape3D.new()
			csh.radius = r
			csh.height = length
			cs.shape = csh
		mi.material_override = m
		piece.add_child(mi)
		piece.add_child(cs)
		get_tree().current_scene.add_child(piece)
		var dir := (b - a).normalized()
		if dir.length() < 0.5:
			dir = Vector3.UP
		piece.global_position = (a + b) / 2
		piece.global_basis = Basis(Quaternion(Vector3.UP, dir))
		piece.apply_central_impulse(Vector3(randf_range(-1, 1), randf_range(0.5, 2.0), randf_range(-1, 1)) * 0.6)
		piece.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.05)
		get_tree().create_timer(40.0).timeout.connect(piece.queue_free)


func _attack(target: Node) -> void:
	AnimUtil.once(anim, "attack")
	await get_tree().create_timer(0.3).timeout   # Treffer, wenn die Waffe unten ist
	if hp > 0 and is_instance_valid(target) and target.has_method("take_damage"):
		if target.global_position.distance_to(global_position) < 3.6:   # auch Schützen auf Geschützen
			if target.is_in_group("player"):
				target.take_damage(damage, global_position)
				if kind == "troll":   # Keulenschlag schleudert weit weg
					target.knock *= 1.8
					target.shake = maxf(target.shake, 0.6)
				elif kind == "wraith":   # eisige Berührung raubt Ausdauer
					target._use_stamina(60.0)
					target.regen_wait = 4.0   # Kälte: Ausdauer erholt sich erst später
					Game.notify("Eisige Kälte – deine Ausdauer schwindet!")
			elif target.is_in_group("structures") and STATS[kind].get("ram", false):
				target.take_damage(damage * 10.0)   # Rammbock: Mauern und Tore zerbrechen schnell
				FxLib.burst(target, global_position + Vector3.UP * 1.1 + global_transform.basis.z * 1.6, Color(0.55, 0.45, 0.3), 14, 3.0, 0.07)
			else:
				target.take_damage(damage)
			if kind == "spider":
				_poison(target)


## Spinnengift: 4 Sekunden lang 2 Schaden pro Sekunde (ohne Rückstoß).
func _poison(target: Node) -> void:
	if target.is_in_group("player"):
		Game.notify("Du bist vergiftet!")
	for i in 4:
		await get_tree().create_timer(1.0).timeout
		if not is_instance_valid(target):
			return
		if target.has_method("is_alive") and not target.is_alive():
			return
		target.take_damage(2.0)
		FxLib.burst(target, target.global_position + Vector3.UP * 1.2, Color(0.4, 0.8, 0.1), 6, 1.5, 0.05)


func take_damage(amount: float) -> void:
	if hp <= 0:
		return
	hp -= amount
	_check_rage()
	_update_label()
	if amount >= 1.0:   # Spitzpfähle ticken in kleinen Schritten: keine Effekte
		var chest: Vector3 = global_position + Vector3.UP * STATS[kind].height * 0.6
		FxLib.flash(model)
		FxLib.burst(self, chest, STATS[kind].get("blood", Color(0.45, 0.03, 0.02)), 16 if hp > 0 else 40, 3.5 if hp > 0 else 5.0)
		_damage_number(amount, chest)
	if guard:
		alerted = true   # angegriffen: verfolgt den Spieler
	if player and amount >= 1.0:
		provoked = 6.0
		var push := (global_position - player.global_position)
		push.y = 0
		var force := 3.0 + minf(amount, 30.0) * 0.15
		if kind == "rat" or kind == "wolf":
			force *= 1.6
		elif STATS[kind].get("heavy", false):
			force *= 0.25   # ein Troll lässt sich kaum wegstoßen
		knock = push.normalized() * force
		if is_on_floor():
			velocity.y = 3.0
	if hp <= 0:
		set_physics_process(false)
		collision_layer = 0
		if anim:
			anim.stop()
		killed.emit(self)
		if kind == "skeleton":
			_shatter()
			model.hide()
			label.hide()
			get_tree().create_timer(0.1).timeout.connect(queue_free)
			return
		var tw := create_tween()
		if kind == "rat":
			tw.tween_property(self, "rotation:z", PI / 2, 0.3)   # kippt auf die Seite
		else:
			tw.tween_property(self, "rotation:x", -PI / 2, 0.4)
		tw.tween_interval(1.5)
		tw.tween_callback(queue_free)
