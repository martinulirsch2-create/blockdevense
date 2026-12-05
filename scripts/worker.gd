extends CharacterBody3D
## Gekaufter Arbeiter. Werte 1-10: Genauigkeit (Geschütz), Geschwindigkeit
## (Laufen), Holz, Stein, Anbau (Arbeitstempo im jeweiligen Beruf).
## E: Beruf wechseln (oder G: Arbeiterübersicht). Holzfäller und Steinhauer tragen
## ihren Ertrag zum nächsten Lager (ohne Lager: zum Lagerfeuer); Steinhauer arbeiten
## am liebsten in der Mine, deren Steinadern nie leer werden.
## Holzfäller pflanzen für jeden gefällten Baum einen Setzling nach (falls im Lager).
## Bauern ernten, säen auf freie Äcker und legen neue an – dafür braucht das
## Lager eine Hacke und Saatgut; ohne Hacke ernten sie nur.

const AnimUtil := preload("res://scripts/anim_util.gd")
const FxLib := preload("res://scripts/fx.gd")
const JOBS := ["wood", "stone", "farm", "ballista"]
const JOB_NAMES := {"wood": "Holzfäller", "stone": "Steinhauer", "farm": "Bauer", "ballista": "Schütze"}
const WORK_RADIUS := {"wood": 60.0, "stone": 70.0, "farm": 200.0, "ballista": 120.0}
const GROUPS := {"wood": "harvest_wood", "stone": "harvest_stone", "farm": "crops", "ballista": "ballistas"}
const CARRY_MAX := 6     # so viel trägt ein Arbeiter, dann geht er zum Lager
const WorkPose := preload("res://scripts/work_pose.gd")

var worker_name := "Arbeiter"
var stats := {"accuracy": 5, "speed": 5, "wood": 5, "stone": 5, "farm": 5}
var job := "wood"
var target: Node3D = null
var manning: Node = null
## Ausrüstung: je ein Gegenstand aus Game.GEAR (leer = "")
var gear := {"tool": "", "weapon": "", "armor": ""}
var fight_cd := 0.0
var gear_vis: Node3D
var bow_node: Node3D
var bow_string: Node3D
var bow_arrow: Node3D
var work_t := 0.0
var stuck_t := 0.0
var ignore := {}        # Ziele, an die er nicht herankam: id -> Zeit bis wieder erlaubt
var gravity := 25.0
var model: Node3D
var anim: AnimationPlayer
var label: Label3D
var clock := 0.0
const MAX_HP := 60.0
var hp := MAX_HP
var last_alert := -10000   # ms, Drosselung der Angriffswarnung
var carry := {}            # getragener Ertrag: Gegenstand -> Anzahl
var delivering := false
var pose: Node             # Arbeitsbewegung (SkeletonModifier3D)
var tool_holder: Node3D    # Werkzeug in der rechten Hand
var tools := {}            # Beruf -> Werkzeugmodell
var bundle: Node3D         # Bündel auf dem Rücken beim Tragen
## Einsatzgebiet (Karte, M): {} = frei um das Lager, {"circle": Vector2, "r": float}
## = nur in diesem Kreis, {"mine": Index} = Steinquelle dieser Höhle.
var area := {}


func _ready() -> void:
	add_to_group("workers")
	collision_layer = 2   # Spieler läuft durch, kann ihn aber ansprechen
	collision_mask = 1
	model = load("res://assets/models/boy.glb").instantiate()
	model.scale = Vector3.ONE * 1.1
	add_child(model)
	anim = AnimUtil.setup(model)
	_make_tools()
	# Mütze in zufälliger Farbe, damit man die Arbeiter unterscheiden kann
	var hat_col := Color.from_hsv(randf(), 0.6, 0.7)
	var hm := StandardMaterial3D.new()
	hm.albedo_color = hat_col
	for part in [[Vector3(0.34, 0.08, 0.34), 1.72], [Vector3(0.22, 0.12, 0.22), 1.8]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		bm.material = hm
		mi.mesh = bm
		mi.position.y = part[1]
		add_child(mi)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.6
	cs.shape = cap
	cs.position.y = 0.8
	add_child(cs)
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 44
	label.pixel_size = 0.004
	label.outline_size = 10
	label.position.y = 2.1
	add_child(label)
	# Startberuf: wofür er am besten taugt
	var best := "wood"
	for k in ["wood", "stone", "farm"]:
		if stats[k] > stats[best]:
			best = k
	job = "ballista" if stats.accuracy > stats[best] else best
	_update_label()


func _update_label() -> void:
	label.text = "%s · %s" % [worker_name, JOB_NAMES[job]]
	if tool_holder:
		for k in tools:
			tools[k].visible = k == job
	if hp < MAX_HP:
		label.text += "
♥ %d" % maxi(0, ceili(hp))


func is_alive() -> bool:
	return hp > 0


## Gegner greifen Arbeiter an (Schützen auf Geschützen besonders oft).
func take_damage(amount: float) -> void:
	if hp <= 0:
		return
	amount *= {"": 1.0, "copper_armor": 0.75, "armor": 0.6}.get(gear.armor, 1.0)   # Rüstung schützt
	hp -= amount
	_update_label()
	FxLib.burst(self, global_position + Vector3.UP * 1.1, Color(0.8, 0.1, 0.1), 5, 1.5, 0.05)
	if hp > 0:
		var now := Time.get_ticks_msec()
		if now - last_alert > 5000:
			last_alert = now
			Game.alert("⚠ %s (%s) wird angegriffen!" % [worker_name, JOB_NAMES[job]])
		return
	# tot
	_release()
	_drop_target()
	target = null
	remove_from_group("workers")
	collision_layer = 0
	set_physics_process(false)
	Game.announce("%s ist gefallen!" % worker_name)
	if anim:
		anim.stop()
	var tw := create_tween()
	tw.tween_property(self, "rotation:x", -PI / 2, 0.6)
	tw.tween_interval(20.0)
	tw.tween_callback(queue_free)


func get_prompt() -> String:
	return "[E] %s: Beruf wechseln (jetzt %s)" % [worker_name, JOB_NAMES[job]]


func interact(_p: Node) -> void:
	set_job(JOBS[(JOBS.find(job) + 1) % JOBS.size()])


## Was der Arbeiter gerade tut (für die Arbeiterübersicht).
func activity() -> String:
	if hp <= 0:
		return "gefallen"
	if manning and is_instance_valid(manning):
		return "bedient %s" % manning.w.name
	if delivering:
		return "bringt %s zum %s" % [_carry_text(), "Lager" if _storage() else "Lagerfeuer (kein Lager gebaut!)"]
	if target == null:
		if job == "farm" and gear.tool != "hoe":
			return "sucht Arbeit (ohne Hacke keine neuen Felder)"
		if job == "farm" and farm_lake() < 0:
			return "sucht Arbeit (noch kein Teich erkundet)"
		return "sucht Arbeit" if job != "ballista" else "wartet auf ein freies Geschütz"
	if job == "farm" and target.is_in_group("till_marks"):
		return "legt ein Feld am %s an" % get_parent().lakes[farm_lake()].name if farm_lake() >= 0 else "legt ein Feld an"
	var t := {"wood": "fällt Bäume", "stone": "haut Stein" + ((" in " + get_parent().mines[target.get_meta("mine")].name) if target.is_in_group("mine_veins") else ""), "farm": "bestellt die Felder", "ballista": "geht zum Geschütz"}
	var s: String = t[job]
	if not carry.is_empty():
		s += " (trägt %s)" % _carry_text()
	return s


func _carry_text() -> String:
	var parts := []
	for k in carry:
		parts.append("%d %s" % [carry[k], Game.item_name(k)])
	return ", ".join(PackedStringArray(parts))


## Einsatzgebiet setzen (Karte). Eine Höhle macht ihn zum Steinhauer.
func set_area(a: Dictionary) -> void:
	area = a
	if a.has("mine") and job != "stone":
		set_job("stone", true)
	elif a.has("lake") and job != "farm":
		set_job("farm", true)
	_drop_target()
	target = null


## Beruf setzen (E am Arbeiter oder Arbeiterübersicht). quiet: ohne Sprechblase.
func set_job(j: String, quiet := false) -> void:
	_release()
	_drop_target()
	if (area.has("mine") and j != "stone") or (area.has("lake") and j != "farm"):
		area = {}
	job = j
	target = null
	_update_label()
	if quiet:
		return
	var s := stats
	var extra := ""
	if job == "farm" and gear.tool != "hoe":
		extra = " Gib mir eine Hacke (Arbeiterübersicht G), dann lege ich Felder an einem Teich an."
	elif job == "wood":
		extra = " Für jeden Baum pflanze ich einen Setzling nach, wenn wir welche haben."
	Game.say("%s: Jawohl, ich bin jetzt %s.%s (Genauigkeit %d · Tempo %d · Holz %d · Stein %d · Anbau %d)" % [worker_name, JOB_NAMES[job], extra, s.accuracy, s.speed, s.wood, s.stone, s.farm])


func _release() -> void:
	if manning and is_instance_valid(manning) and manning.operator == self:
		manning.operator = null
	manning = null


func _physics_process(delta: float) -> void:
	clock += delta
	if hp < MAX_HP:   # heilt langsam (1 Leben alle 4 s)
		var before := ceili(hp)
		hp = minf(MAX_HP, hp + delta / 4.0)
		if ceili(hp) != before:
			_update_label()
	if not is_on_floor():
		velocity.y -= gravity * delta
	_fight(delta)
	if manning:
		if not is_instance_valid(manning) or manning.operator != self:
			manning = null
		else:
			global_position = manning.seat()
			velocity = Vector3.ZERO
			AnimUtil.loop(anim, "idle")
			_shoot_pose(delta)
			return
	if bow_node.visible:
		bow_node.visible = false
		pose.aim = 0.0
	var world := get_parent()
	var work_pos := Vector3.INF
	if delivering:
		var store := _storage()
		work_pos = store.global_position if store else Vector3(0, world.CAMP_H, 0)
	else:
		if not _target_ok():
			_drop_target()
			target = _find_target()
			work_t = 0.0
			stuck_t = 0.0
			if target == null and not carry.is_empty():
				delivering = true   # nichts mehr zu tun: Rest abliefern
		if target:
			work_pos = target.global_position
	var goal: Vector3 = Vector3(randf_range(-3, 3), 0, 5) if work_pos == Vector3.INF else world.route(global_position, work_pos)
	var flat_to_work: float = Vector2(work_pos.x - global_position.x, work_pos.z - global_position.z).length() if work_pos != Vector3.INF else INF
	var to := goal - global_position
	to.y = 0
	var dist := to.length()
	var reach := 1.5 if job != "ballista" else 1.2
	if delivering:
		reach = 1.9
	var moving := false
	var dy := absf(work_pos.y - global_position.y) if work_pos != Vector3.INF else 0.0
	if job == "ballista" and not delivering and dy > 1.5:
		reach = 2.2   # Geschütz oben auf der Mauer: steigt von unten hinauf
	if work_pos != Vector3.INF and flat_to_work <= reach and dy < (4.5 if job == "ballista" else 2.5):
		velocity.x = 0
		velocity.z = 0
		if delivering:
			_deliver()
		else:
			rotation.y = lerp_angle(rotation.y, atan2(work_pos.x - global_position.x, work_pos.z - global_position.z), 8 * delta)
			_work(delta)
	elif dist > 0.6:
		var dir := to / dist
		var spd: float = 2.2 + stats.speed * 0.25
		velocity.x = dir.x * spd
		velocity.z = dir.z * spd
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 8 * delta)
		moving = true
	else:
		velocity.x = 0
		velocity.z = 0
	move_and_slide()
	if global_position.y < -60:   # aus der Welt gefallen: zurück ans Lager
		global_position = Vector3(0.5, get_parent().CAMP_H + 1.0, 4.5)
		velocity = Vector3.ZERO
	if moving and is_on_wall() and is_on_floor():
		velocity.y = 8.0
	# festgefahren? Ziel für eine Weile meiden
	if moving and Vector2(get_real_velocity().x, get_real_velocity().z).length() < 0.4:
		stuck_t += delta
		if stuck_t > 4.0 and target and not delivering:
			ignore[target.get_instance_id()] = clock + 60.0
			_drop_target()
	else:
		stuck_t = maxf(0.0, stuck_t - delta)
	AnimUtil.loop(anim, "walk" if moving else "idle", 1.0 + stats.speed * 0.05)
	_update_pose(delta, moving)


## Nächstes Lager (gebautes Bauwerk), oder null.
func _storage() -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for s in get_tree().get_nodes_in_group("storages"):
		var d := global_position.distance_to(s.global_position)
		if d < best_d:
			best_d = d
			best = s
	return best


func _deliver() -> void:
	for k in carry:
		Game.add_item(k, carry[k])
	if not carry.is_empty():
		Game.notify("%s bringt %s" % [worker_name, _carry_text()])
	carry.clear()
	delivering = false
	bundle.visible = false


func _carried() -> int:
	var n := 0
	for k in carry:
		n += carry[k]
	return n


# ---------------------------------------------------------------- Aussehen
## Werkzeuge an der rechten Hand und ein Bündel für den Rücken.
func _make_tools() -> void:
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	pose = WorkPose.new()
	sk.add_child(pose)
	var att := BoneAttachment3D.new()
	att.bone_name = "wrist.R"
	sk.add_child(att)
	tool_holder = Node3D.new()
	tool_holder.position = Vector3(0, 0.08, 0.02)
	att.add_child(tool_holder)
	var wood := Color(0.42, 0.28, 0.14)
	var stone := Color(0.5, 0.5, 0.52)
	tools["wood"] = _tool([[Vector3(0.04, 0.6, 0.04), wood, Vector3(0, 0.2, 0)], [Vector3(0.05, 0.12, 0.18), stone, Vector3(0, 0.45, 0.07)]])
	tools["stone"] = _tool([[Vector3(0.04, 0.6, 0.04), wood, Vector3(0, 0.2, 0)], [Vector3(0.05, 0.06, 0.38), stone, Vector3(0, 0.47, 0)]])
	tools["farm"] = _tool([[Vector3(0.035, 0.7, 0.035), wood, Vector3(0, 0.25, 0)], [Vector3(0.14, 0.1, 0.025), stone, Vector3(0, 0.57, 0.06)]])
	tools["ballista"] = Node3D.new()
	tool_holder.add_child(tools["ballista"])
	# Bogen in der linken Hand (nur am Bogenturm sichtbar)
	var att_l := BoneAttachment3D.new()
	att_l.bone_name = "wrist.L"
	sk.add_child(att_l)
	bow_node = Node3D.new()
	bow_node.position = Vector3(0, 0.08, 0.02)
	bow_node.rotation.x = PI / 2   # Bogen steht senkrecht vor der Faust
	bow_node.visible = false
	att_l.add_child(bow_node)
	var bow_parts := Node3D.new()
	bow_node.add_child(bow_parts)
	for i in 5:
		var a := (i - 2) * 0.32
		var seg := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.035, 0.2, 0.035)
		var m := StandardMaterial3D.new()
		m.albedo_color = wood.darkened(0.1)
		sm.material = m
		seg.mesh = sm
		seg.position = Vector3(0, sin(a) * 0.32, cos(a) * 0.12 - 0.12)
		seg.rotation.x = -a
		bow_parts.add_child(seg)
	bow_string = _part(Vector3(0.008, 0.62, 0.008), Color(0.9, 0.88, 0.8), Vector3(0, 0, -0.03))
	bow_node.add_child(bow_string)
	bow_arrow = _part(Vector3(0.015, 0.015, 0.5), Color(0.6, 0.45, 0.25), Vector3(0, 0, 0.1))
	bow_node.add_child(bow_arrow)
	bundle = Node3D.new()
	bundle.position = Vector3(0, 1.15, -0.22)
	bundle.visible = false
	add_child(bundle)


func _part(size: Vector3, col: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	bm.material = m
	mi.mesh = bm
	mi.position = pos
	return mi


func _tool(parts: Array) -> Node3D:
	var n := Node3D.new()
	for p in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = p[1]
		bm.material = m
		mi.mesh = bm
		mi.position = p[2]
		n.add_child(mi)
	tool_holder.add_child(n)
	return n


## Bündel auf dem Rücken zeigt, was er trägt (Holzscheite oder Steine).
func _refresh_bundle() -> void:
	for c in bundle.get_children():
		c.queue_free()
	var n := mini(_carried(), CARRY_MAX)
	var stone := carry.has("stone")
	for i in n:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.12, 0.12) if stone else Vector3(0.36, 0.08, 0.08)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.5, 0.5, 0.52) if stone else Color(0.45, 0.3, 0.15)
		bm.material = m
		mi.mesh = bm
		mi.position = Vector3((i % 2) * 0.13 - 0.06, (i / 2) * 0.1, 0) if stone else Vector3(0, i * 0.085 - 0.2, 0)
		bundle.add_child(mi)
	bundle.visible = n > 0


## Passendes Werkzeug aus der Ausrüstung (Axt fürs Holz, Spitzhacke für Stein), sonst "".
func _job_tool() -> String:
	if job == "wood" and gear.tool in ["axe", "iron_axe"]:
		return gear.tool
	if job == "stone" and gear.tool in ["pickaxe", "iron_pickaxe"]:
		return gear.tool
	return ""


## Ausrüstungsplatz durchschalten: nächster passender Gegenstand aus dem Lager (oder leer).
## Der alte Gegenstand kommt zurück ins Lager. Gibt den neuen zurück.
func cycle_gear(slot: String) -> String:
	var options: Array = [""] + Game.GEAR[slot]
	var cur: String = gear[slot]
	var i := options.find(cur)
	for k in range(1, options.size() + 1):
		var cand: String = options[(i + k) % options.size()]
		if cand == "" or Game.count(cand) > 0:
			if cur != "":
				Game.add_item(cur, 1)
			if cand != "":
				Game.remove_items({cand: 1})
			gear[slot] = cand
			break
	_refresh_gear()
	_drop_target()
	target = null
	return gear[slot]


## Mit Waffe wehrt sich der Arbeiter gegen Gegner in Reichweite.
func _fight(delta: float) -> void:
	fight_cd -= delta
	if gear.weapon == "" or fight_cd > 0.0:
		return
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp > 0 and e.global_position.distance_to(global_position) < 2.0:
			fight_cd = 0.9
			e.take_damage(20.0 if gear.weapon == "iron_sword" else 11.0)
			FxLib.burst(e, e.global_position + Vector3.UP * 1.0, Color(0.9, 0.9, 0.85), 5, 1.5, 0.04)
			if gear_vis and gear_vis.get_node_or_null("Sword"):
				var sw: Node3D = gear_vis.get_node("Sword")
				var tw := create_tween()
				tw.tween_property(sw, "rotation:x", -1.2, 0.1)
				tw.tween_property(sw, "rotation:x", 0.3, 0.3)
			return


## Sichtbare Ausrüstung: Brustpanzer und Schwert am Gürtel.
func _refresh_gear() -> void:
	if gear_vis == null:
		gear_vis = Node3D.new()
		add_child(gear_vis)
	for c in gear_vis.get_children():
		c.queue_free()
	if gear.armor != "":
		var col := Color(0.8, 0.48, 0.25) if gear.armor == "copper_armor" else Color(0.7, 0.72, 0.76)
		gear_vis.add_child(_part(Vector3(0.38, 0.42, 0.3), col, Vector3(0, 1.12, 0.05)))
		for sx in [-1, 1]:   # Schulterstücke
			gear_vis.add_child(_part(Vector3(0.14, 0.08, 0.2), col.darkened(0.15), Vector3(sx * 0.2, 1.34, 0.0)))
	if gear.weapon != "":
		var sw := Node3D.new()
		sw.name = "Sword"
		sw.position = Vector3(-0.22, 0.85, 0.05)
		sw.rotation.x = 0.3
		var blade := Color(0.8, 0.82, 0.88) if gear.weapon == "iron_sword" else Color(0.6, 0.45, 0.25)
		sw.add_child(_part(Vector3(0.04, 0.55, 0.08), blade, Vector3(0, -0.2, 0)))
		sw.add_child(_part(Vector3(0.05, 0.05, 0.2), Color(0.35, 0.25, 0.12), Vector3(0, 0.08, 0)))
		gear_vis.add_child(sw)


## Schütze am Geschütz: zum Ziel drehen; am Bogenturm Bogen spannen und loslassen,
## an Armbrüsten und Kanonen die Hände am Geschütz und beim Nachladen kurbeln.
func _shoot_pose(delta: float) -> void:
	var d: Vector3 = manning.aim_dir
	if Vector2(d.x, d.z).length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(d.x, d.z), 10 * delta)
	var reload := clampf(manning.cd / manning.w.cd, 0.0, 1.0)
	var archer: bool = manning.id == "archer_tower"
	bow_node.visible = archer
	pose.aim = move_toward(pose.aim, 1.0, delta * 4.0)
	if archer:
		# direkt nach dem Schuss Hand vorn (losgelassen), dann langsam wieder voll gespannt
		pose.draw = 1.0 - reload
		bow_arrow.visible = reload < 0.85
		bow_string.position.z = -0.03 - pose.draw * 0.16
	else:
		pose.draw = (0.35 + 0.35 * sin(clock * 14.0)) if reload > 0.1 else 0.2


## Wo der Pfeil den Bogen verlässt (für den Bogenturm).
func bow_tip() -> Vector3:
	return bow_node.global_position + Vector3(sin(rotation.y), 0, cos(rotation.y)) * 0.35 + Vector3.UP * 0.05


## Ausholen und Zuschlagen im Takt der Arbeit.
func _update_pose(delta: float, moving: bool) -> void:
	var working := target != null and not moving and not delivering and manning == null and job != "ballista" and velocity.length() < 0.1
	var want := 0.0
	var bend := 0.0
	if working:
		var t := work_t
		want = lerpf(0.0, 1.0, t / 0.75) if t < 0.75 else lerpf(1.0, -0.35, (t - 0.75) / 0.25)
		bend = 1.0 if job == "farm" else 0.3
	pose.swing = want if working else move_toward(pose.swing, 0.0, delta * 3.0)
	pose.bend = move_toward(pose.bend, bend, delta * 3.0)


## Ziel aufgeben; ein geplanter Acker wird dabei wieder freigegeben.
func _drop_target() -> void:
	if target and is_instance_valid(target) and target.is_in_group("till_marks"):
		get_parent().till_marks.erase(target.get_meta("cell"))
		target.queue_free()
	target = null


func _best_seed() -> String:
	var best := ""
	for sid in ["seed_wheat", "seed_potato", "seed_carrot"]:
		if Game.count(sid) > 0 and (best == "" or Game.count(sid) > Game.count(best)):
			best = sid
	return best


func _can_sow() -> bool:
	return _best_seed() != ""


## Neue Felder anlegen geht nur mit Hacke – und nur am Teich.
func _can_till() -> bool:
	return gear.tool == "hoe" and _can_sow()


## Teich, an dem dieser Bauer Felder anlegt: zugewiesen oder der nächste erkundete.
func farm_lake() -> int:
	if area.has("lake"):
		return area.lake
	return get_parent().nearest_explored_lake(Vector3.ZERO)


func _target_ok() -> bool:
	if target == null or not is_instance_valid(target):
		return false
	match job:
		"farm":
			if target.is_in_group("crops"):
				return target.ripe
			if target.is_in_group("farmland"):
				return _can_sow() and not get_parent().planted.has(target.get_meta("cell"))
			return target.is_in_group("till_marks") and _can_till()
		"ballista":
			return target.is_in_group("ballistas") and (target.operator == null or target.operator == self)
		_:
			return target.is_in_group(GROUPS[job]) and target.hp > 0


func _nearest(nodes: Array) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for n in nodes:
		if ignore.get(n.get_instance_id(), 0.0) > clock:
			continue
		var flat := Vector2(n.global_position.x, n.global_position.z)
		if area.has("circle") and job in ["wood", "stone"]:
			if flat.distance_to(area.circle) > area.r:
				continue   # nur im zugewiesenen Kreis
		elif area.has("mine") and job == "stone":
			if n.get_meta("mine", -1) != area.mine:
				continue   # nur die zugewiesene Höhle
		elif flat.length() > WORK_RADIUS[job]:
			continue   # nicht zu weit vom Lager weg
		var d := global_position.distance_to(n.global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


func _find_target() -> Node3D:
	var world := get_parent()
	match job:
		"farm":
			# 1. reife Pflanzen auf den Äckern, 2. freie Äcker besäen,
			# 3. neuen Acker anlegen, 4. wildes Gemüse ernten
			var ripe_plots: Array = world.planted.values().filter(func(c): return is_instance_valid(c) and c.ripe)
			var t := _nearest(ripe_plots)
			if t:
				return t
			if _can_sow():
				t = _nearest(world.empty_plots())
				if t:
					return t
			if _can_till():
				var cell: Vector2i = world.next_plot_cell(farm_lake())
				if cell.x != 99999:
					var mark := Node3D.new()
					mark.add_to_group("till_marks")
					mark.set_meta("cell", cell)
					mark.position = Vector3(cell.x + 0.5, world.h_at(cell.x, cell.y), cell.y + 0.5)
					world.add_child(mark)
					world.till_marks[cell] = mark
					return mark
			return _nearest(get_tree().get_nodes_in_group("crops").filter(func(c): return c.ripe))
		"ballista":
			return _nearest(get_tree().get_nodes_in_group("ballistas").filter(func(b): return b.operator == null))
		"stone":
			# Steinquellen bekannter Höhlen zuerst: die werden nie leer
			var known := get_tree().get_nodes_in_group("mine_veins").filter(func(n): return area.has("mine") or world.mines[n.get_meta("mine")].discovered)
			var vein := _nearest(known)
			if vein or area.has("mine"):
				return vein
			return _nearest(get_tree().get_nodes_in_group(GROUPS[job]).filter(func(n): return n.hp > 0))
		_:
			return _nearest(get_tree().get_nodes_in_group(GROUPS[job]).filter(func(n): return n.hp > 0))


func _work(delta: float) -> void:
	match job:
		"ballista":
			target.operator = self
			manning = target
			return
		"farm":
			work_t += delta * (0.25 + stats.farm * 0.08)
			if work_t >= 1.0:
				work_t = 0.0
				var world := get_parent()
				if target.is_in_group("crops"):
					target.harvest(true, 1 + (1 if stats.farm >= 7 else 0))
				elif target.is_in_group("farmland"):
					var sid := _best_seed()
					if sid != "" and world.plant_crop(sid.trim_prefix("seed_"), target.global_position):
						Game.remove_items({sid: 1})
				elif target.is_in_group("till_marks"):
					world.till_marks.erase(target.get_meta("cell"))
					world.till(target.global_position)
					target.queue_free()
				target = null
		_:
			var skill: int = stats[job]
			var tool := _job_tool()
			work_t += delta * (0.25 + skill * 0.08) * (1.0 if tool == "" else (1.8 if tool.begins_with("iron") else 1.4))
			if work_t >= 1.0:
				work_t = 0.0
				target.chop(tool if tool != "" else ("axe" if job == "wood" else "pickaxe"), true, carry)
				# Setzlinge gibt es gleich, die braucht er zum Nachpflanzen
				if carry.has("sapling"):
					Game.add_item("sapling", carry["sapling"])
					carry.erase("sapling")
				# gefällter Baum: Setzling nachpflanzen
				if job == "wood" and target.hp <= 0 and Game.count("sapling") > 0:
					if get_parent().plant_sapling(target.global_position):
						Game.remove_items({"sapling": 1})
				_refresh_bundle()
				if _carried() >= CARRY_MAX:
					delivering = true
					target = null
