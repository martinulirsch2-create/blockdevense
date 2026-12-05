extends CharacterBody3D
## Gekaufter Arbeiter. Werte 1-10: Genauigkeit (Geschütz), Geschwindigkeit
## (Laufen), Holz, Stein, Anbau (Arbeitstempo im jeweiligen Beruf).
## E: Beruf wechseln. Ertrag landet direkt im Lager (Inventar).
## Holzfäller pflanzen für jeden gefällten Baum einen Setzling nach (falls im Lager).
## Bauern ernten, säen auf freie Äcker und legen neue an – dafür braucht das
## Lager eine Hacke und Saatgut; ohne Hacke ernten sie nur.

const AnimUtil := preload("res://scripts/anim_util.gd")
const FxLib := preload("res://scripts/fx.gd")
const JOBS := ["wood", "stone", "farm", "ballista"]
const JOB_NAMES := {"wood": "Holzfäller", "stone": "Steinhauer", "farm": "Bauer", "ballista": "Schütze"}
const WORK_RADIUS := {"wood": 60.0, "stone": 70.0, "farm": 200.0, "ballista": 120.0}
const GROUPS := {"wood": "harvest_wood", "stone": "harvest_stone", "farm": "crops", "ballista": "ballistas"}

var worker_name := "Arbeiter"
var stats := {"accuracy": 5, "speed": 5, "wood": 5, "stone": 5, "farm": 5}
var job := "wood"
var target: Node3D = null
var manning: Node = null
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


func _ready() -> void:
	add_to_group("workers")
	collision_layer = 2   # Spieler läuft durch, kann ihn aber ansprechen
	collision_mask = 1
	model = load("res://assets/models/boy.glb").instantiate()
	model.scale = Vector3.ONE * 1.1
	add_child(model)
	anim = AnimUtil.setup(model)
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
	if hp < MAX_HP:
		label.text += "
♥ %d" % maxi(0, ceili(hp))


func is_alive() -> bool:
	return hp > 0


## Gegner greifen Arbeiter an (Schützen auf Geschützen besonders oft).
func take_damage(amount: float) -> void:
	if hp <= 0:
		return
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
	_release()
	_drop_target()
	job = JOBS[(JOBS.find(job) + 1) % JOBS.size()]
	target = null
	_update_label()
	var s := stats
	var extra := ""
	if job == "farm" and Game.count("hoe") <= 0:
		extra = " Ohne Hacke im Lager kann ich nur ernten."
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
	if manning:
		if not is_instance_valid(manning) or manning.operator != self:
			manning = null
		else:
			global_position = manning.seat()
			velocity = Vector3.ZERO
			AnimUtil.loop(anim, "idle")
			return
	if not _target_ok():
		_drop_target()
		target = _find_target()
		work_t = 0.0
		stuck_t = 0.0
	var goal := target.global_position if target else Vector3(randf_range(-3, 3), 0, 5)
	var to := goal - global_position
	to.y = 0
	var dist := to.length()
	var reach := 1.5 if job != "ballista" else 1.2
	var moving := false
	if target and dist <= reach:
		velocity.x = 0
		velocity.z = 0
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
	if moving and is_on_wall() and is_on_floor():
		velocity.y = 8.0
	# festgefahren? Ziel für eine Weile meiden
	if moving and Vector2(get_real_velocity().x, get_real_velocity().z).length() < 0.4:
		stuck_t += delta
		if stuck_t > 4.0 and target:
			ignore[target.get_instance_id()] = clock + 60.0
			_drop_target()
	else:
		stuck_t = maxf(0.0, stuck_t - delta)
	AnimUtil.loop(anim, "walk" if moving else "idle", 1.0 + stats.speed * 0.05)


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
	return Game.count("hoe") > 0 and _best_seed() != ""


func _target_ok() -> bool:
	if target == null or not is_instance_valid(target):
		return false
	match job:
		"farm":
			if target.is_in_group("crops"):
				return target.ripe
			if target.is_in_group("farmland"):
				return _can_sow() and not get_parent().planted.has(target.get_meta("cell"))
			return target.is_in_group("till_marks") and _can_sow()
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
		if Vector2(n.global_position.x, n.global_position.z).length() > WORK_RADIUS[job]:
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
				var cell: Vector2i = world.next_plot_cell()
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
				AnimUtil.once(anim, "attack")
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
			work_t += delta * (0.25 + skill * 0.08)
			if work_t >= 1.0:
				work_t = 0.0
				AnimUtil.once(anim, "attack")
				target.chop("axe" if job == "wood" else "pickaxe", true)
				# gefällter Baum: Setzling nachpflanzen
				if job == "wood" and target.hp <= 0 and Game.count("sapling") > 0:
					if get_parent().plant_sapling(target.global_position):
						Game.remove_items({"sapling": 1})
