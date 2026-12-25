extends Node
## Raubtiere mit eigenem Leben: Wolfsrudel im Wald und Bären in Felshöhlen. Rechnet nur der Host (die Tiere sind enemy.gd-Wächter
## mit gesetztem "wild"); die Höhlen stehen bei allen ("wild"-Meldung, Spielstand).
## Wölfe: streifen hinter dem Leitwolf her, jagen Rehe und Hasen, umkreisen Menschen erst und greifen nachts oder aus der Nähe an,
## immer nur zwei zugleich; Feuer meiden sie, und ist das halbe Rudel tot, fliehen sie.
## Bären: schlafen nachts und im Winter in der Höhle, warnen aufgerichtet und greifen erst dann an.

const AnimUtil := preload("res://scripts/anim_util.gd")
const PACKS := 4
const DENS := 3
const NEAR := 95.0       # so nah muss jemand sein, damit das Rudel wirklich da ist
const BACK := {"wild_wolf": 4, "bear": 6}   # Tage, bis ein ausgerottetes Revier neu besetzt ist
var world: Node
var _tries := 0
var homes := []          # {kind, home, rot, n, back, live: [Tiere], mood, t, goal, foe, prey}
var dens := []           # [Ort, Drehung] – auch beim Mitspieler
var _t := 0.6   # wie big_cave.gd: noch hinter dem Ladebildschirm


func _process(delta: float) -> void:
	_t -= minf(delta, 0.1)
	if _t > 0.0 or Net.is_client() or world.player == null or world.game_over:
		return
	_t = 0.5
	if homes.is_empty() and _tries < 3:   # kein Platz in dieser Welt: nicht ewig weitersuchen
		_tries += 1
		_settle()
	for h in homes:
		h.live = h.live.filter(func(e): return is_instance_valid(e) and e.hp > 0)
		var who: Node3D = _nearest(h.home if h.live.is_empty() else h.live[0].global_position)
		var d: float = who.global_position.distance_to(h.home) if who else INF
		if h.live.is_empty():
			if h.out:   # alle tot
				h.out = false
				h.back = world.day_count + BACK[h.kind]
			elif d < NEAR and d > 55.0 and world.day_count >= h.back:
				_spawn(h)
			continue
		if d > NEAR + 60.0 and h.mood != "attack":
			for e in h.live:
				e.queue_free()
			h.live = []
			h.out = false
			continue
		h.t -= 0.5
		if h.kind == "bear":
			_bear(h, who)
		else:
			_wolves(h, who)


func _nearest(p: Vector3) -> Node3D:
	var best: Node3D = null
	for q in world.players():
		if is_instance_valid(q) and (best == null or q.global_position.distance_to(p) < best.global_position.distance_to(p)):
			best = q
	return best


## Reviere festlegen (einmal je Welt, danach im Spielstand).
func _settle() -> void:
	for i in 60:
		if homes.size() >= PACKS:
			break
		var at: Vector3 = world.road.find_place(Vector3.ZERO, 100.0, world.HALF - 30.0)
		if at != Vector3.INF and world.veg_noise.get_noise_2d(at.x, at.z) > world.FOREST - 0.05 and _free(at, 75.0):
			homes.append(_home("wild_wolf", at, 0.0, randi_range(4, 6)))
	for i in 60:
		if dens.size() >= DENS:
			break
		var at: Vector3 = world.road.find_place(Vector3.ZERO, 95.0, world.HALF - 30.0, Vector3(10.0, 2.0, 11.0))
		if at != Vector3.INF and _free(at, 45.0) and world.terrain_locked(floori(at.x), floori(at.z)) == "":
			var rot := randf() * TAU
			add_den([at, rot])
			Net.world_event("wild", [dens[-1]])
			homes.append(_home("bear", at, rot, 1))


func _free(at: Vector3, r: float) -> bool:
	return homes.all(func(h): return h.home.distance_to(at) > r)


func _home(kind: String, at: Vector3, rot: float, n: int, back := 0) -> Dictionary:
	return {"kind": kind, "home": at, "rot": rot, "n": n, "back": back, "live": [], "out": false, "mood": "roam", "t": 0.0, "goal": at, "foe": null, "prey": null, "biters": [], "warned": false, "turn": false, "bite": 0.0, "shy": false}


func add_den(d: Array) -> void:
	dens.append(d)
	var n := den_node(d[0], d[1], 1.0)
	world.add_child(n)
	preload("res://scripts/den_look.gd").dress(world, n, 1.0, false)
	var c := Vector2i(floori(d[0].x), floori(d[0].z))
	for dz in range(-5, 6):
		for dx in range(-5, 6):
			if Vector2(dx, dz).length() < 5.2:
				world._remove_grass(c + Vector2i(dx, dz))


static var _mesh: Mesh
static var _mat: StandardMaterial3D


## Felsen mit Gang (tools/make_den.py), Eingang nach +Z; auch der Zugang zur großen Höhle.
static func den_node(at: Vector3, rot: float, k: float) -> StaticBody3D:
	if _mesh == null:
		var s: Node = load("res://assets/models/den.glb").instantiate()
		_mesh = s.find_children("*", "MeshInstance3D", true, false)[0].mesh
		s.free()
		_mat = StandardMaterial3D.new()
		_mat.albedo_texture = load("res://assets/ground/rock_c.webp")
		_mat.normal_enabled = true
		_mat.normal_texture = load("res://assets/ground/rock_n.webp")
		_mat.normal_scale = 1.3
		_mat.uv1_triplanar = true
		_mat.uv1_world_triplanar = true
		_mat.uv1_scale = Vector3.ONE * 0.4
		_mat.vertex_color_use_as_albedo = true
		_mat.albedo_color = Color(0.92, 0.9, 0.86)
		_mat.roughness = 0.95
	var b := StaticBody3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = _mat
	mi.scale = Vector3.ONE * k
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := _mesh.create_trimesh_shape()
	var f := sh.get_faces()
	for i in f.size():
		f[i] *= k
	sh.set_faces(f)
	sh.backface_collision = true
	cs.shape = sh
	b.add_child(cs)
	b.position = at - Vector3.UP * 0.12
	b.rotation.y = rot
	return b


func _spawn(h: Dictionary) -> void:
	h.out = true
	h.mood = "roam"
	h.t = 0.0
	h.foe = null
	for i in h.n:
		var a: float = TAU * i / h.n
		var p: Vector3 = h.home + (Vector3(cos(a), 0, sin(a)) * 2.0 if h.kind == "wild_wolf" else Vector3.ZERO)
		p.y = world.ground_y(p.x, p.z) + 0.3
		var e = world._guard_at(h.kind, p)
		e.wild = h
		e.rotation.y = h.rot
		e.set_meta("drops", {"meat": 1, "hide": 1} if h.kind == "wild_wolf" else {"meat": 4, "hide": 3})
		h.live.append(e)


# ------------------------------------------------------------ Fragen aus enemy.gd
## Wen greift dieses Tier gerade an?
func target(e: Node3D) -> Node3D:
	var h: Dictionary = e.wild
	if h.mood != "attack":
		return null
	if e.provoked > 0.0 and e.provoker and is_instance_valid(e.provoker):
		return e.provoker
	return h.foe if e in h.biters and is_instance_valid(h.foe) else null


## Wohin läuft es sonst? [Ort, Anteil seines Tempos]
func goal(e: Node3D) -> Array:
	var h: Dictionary = e.wild
	var me: Vector3 = e.global_position
	var i: int = h.live.find(e)
	var foe: Node3D = h.foe if h.foe != null and is_instance_valid(h.foe) else null
	match h.mood:
		"stalk", "attack":
			if foe:   # im Kreis um den Menschen, weiter oder enger
				var r := 13.0 if h.mood == "stalk" else 6.0
				var o := me - foe.global_position
				var a := atan2(o.z, o.x) + (0.5 if h.turn else -0.5)
				return [foe.global_position + Vector3(cos(a), 0, sin(a)) * (r + 1.5 * (i % 3)), 0.5 if h.mood == "stalk" else 0.8]
		"flee":
			if foe:
				var away := me - foe.global_position
				away.y = 0.0
				return [me + away.normalized() * 8.0, 1.0]
		"hunt":
			if h.prey != null and is_instance_valid(h.prey):
				var side: Vector3 = Vector3(-(h.prey.global_position - me).z, 0, (h.prey.global_position - me).x).normalized() * [0.0, 4.0, -4.0, 7.0, -7.0, 2.0][i % 6]
				var near: bool = me.distance_to(h.prey.global_position) < 7.0
				return [h.prey.global_position + (Vector3.ZERO if near else side), 1.0]
		"eat":
			if h.prey != null and is_instance_valid(h.prey):
				var a := TAU * i / maxf(1.0, h.live.size())
				return [h.prey.global_position + Vector3(cos(a), 0, sin(a)) * 1.1, 0.4]
		"warn":
			if foe:   # stehen bleiben und ihn ansehen
				return [me + (foe.global_position - me).normalized() * 0.3, 0.0]
	if h.kind == "bear" or i <= 0:
		return [h.goal, 0.32 if h.kind == "bear" else 0.35]
	var lead: Node3D = h.live[0]   # in Reihe hinter dem Leitwolf, leicht versetzt
	var spot: Vector3 = lead.global_position - lead.global_transform.basis.z * (1.7 * i) + lead.global_transform.basis.x * (0.8 if i % 2 == 0 else -0.8)
	return [spot, 0.75 if me.distance_to(spot) > 5.0 else 0.36]


## Getroffen worden: das ganze Rudel weiß Bescheid.
func hurt(e: Node3D) -> void:
	var h: Dictionary = e.wild
	if h.mood == "flee":
		return
	h.foe = e.provoker if e.provoker and is_instance_valid(e.provoker) else _nearest(e.global_position)
	_attack(h)


func _attack(h: Dictionary) -> void:
	if h.mood != "attack":
		if h.mood == "sleep":
			h.live[0].act("")
		h.mood = "attack"
		h.t = 0.0
		h.bite = 0.0
		h.biters = h.live.slice(0, 2)
		for e in h.live:
			e.alerted = true
	h.warned = true


func _calm(h: Dictionary, mood: String, secs: float) -> void:
	h.mood = mood
	h.t = secs
	h.biters = []
	for e in h.live:
		e.alerted = false
		e.provoked = 0.0


## Brennt nahe dieser Stelle ein Feuer oder ist es das Lager?
func _fire(p: Vector3) -> bool:
	if Vector2(p.x, p.z).length() < 34.0:
		return true
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id in ["torch", "campfire", "brazier"] and s.hp > 0 and s.global_position.distance_to(p) < 7.0:
			return true
	return false


func _wolves(h: Dictionary, who: Node3D) -> void:
	var lead: Node3D = h.live[0]
	var d := INF
	for e in h.live:
		if who:
			d = minf(d, e.global_position.distance_to(who.global_position))
	var night: bool = world.hour > 20.5 or world.hour < 5.0
	var few: bool = h.live.size() * 2 <= h.n
	match h.mood:
		"flee":
			if h.t <= 0.0:
				_calm(h, "roam", 0.0)
				h.goal = h.home
			return
		"attack":
			var foe: Node3D = h.foe if h.foe != null and is_instance_valid(h.foe) else null
			var fd: float = foe.global_position.distance_to(lead.global_position) if foe else INF
			if few or foe == null or fd > 42.0 or foe.get("hp") != null and foe.hp <= 0 or _fire(foe.global_position):
				_calm(h, "flee", 14.0)
				h.foe = foe if foe else who
				return
			h.bite -= 0.5
			if h.bite <= 0.0:   # zwei beißen, die anderen kreisen; dann wechseln sie sich ab
				h.bite = randf_range(3.0, 5.0)
				h.turn = randf() < 0.5
				h.live.append(h.live.pop_front())
				h.biters = h.live.slice(0, 2)
			return
		"eat":
			if h.t <= 0.0:
				if h.prey != null and is_instance_valid(h.prey) and h.prey.hp <= 0:
					h.prey.collect()
				h.prey = null
				h.mood = "roam"
			elif d > 9.0:
				return
	if who and d < 26.0 and not few and not _fire(who.global_position) and absf(who.global_position.y - lead.global_position.y) < 8.0:
		if h.mood != "stalk":
			if h.mood == "roam" and h.t > 0.0 and h.shy:   # haben gerade erst von ihm abgelassen
				return
			_calm(h, "stalk", 7.0 if night else 24.0)
			h.foe = who
			h.turn = randf() < 0.5
			Sfx.play("growl", lead.global_position + Vector3.UP, -4.0, 0.1, 0.5)
		elif h.t <= 0.0 and night or d < 5.5:
			_attack(h)
		elif h.t <= 0.0:   # am Tag verlieren sie die Lust
			var o := lead.global_position - who.global_position
			_calm(h, "roam", 40.0)
			h.shy = true
			h.goal = _spot(lead.global_position + o.normalized() * 30.0, 4.0)
		return
	if h.mood == "stalk":
		_calm(h, "roam", 0.0)
	if h.mood == "hunt":
		var a = h.prey
		if a == null or not is_instance_valid(a) or h.t <= 0.0 or a.global_position.distance_to(lead.global_position) > 45.0:
			h.prey = null
			_calm(h, "roam", 30.0)
			return
		for e in h.live:
			if a.hp > 0 and e.global_position.distance_to(a.global_position) < 2.0:
				AnimUtil.once(e.anim, "attack")
				e.act_n += 1
				e.act_anim = "attack"
				a.take_damage(12.0, e.global_position, true)
		a.flee_from = lead.global_position
		a.flee_t = 3.0
		if a.hp <= 0:
			h.mood = "eat"
			h.t = 25.0
		return
	if h.mood == "roam" and (h.t <= 0.0 or lead.global_position.distance_to(h.goal) < 2.5):
		h.shy = false
		h.t = 14.0
		if night and randf() < 0.12:
			Sfx.play("howl", lead.global_position + Vector3.UP, 0.0, 0.1, 2.0)
		if randf() < 0.35:
			for an in get_tree().get_nodes_in_group("animals"):
				if an.kind in ["deer", "rabbit", "sheep"] and an.hp > 0 and not an.has_meta("owner") and an.global_position.distance_to(lead.global_position) < 34.0 and Vector2(an.global_position.x, an.global_position.z).length() > 50.0:
					h.prey = an
					h.mood = "hunt"
					h.t = 22.0
					return
		h.goal = _spot(h.home, 38.0)


func _spot(at: Vector3, r: float) -> Vector3:
	for i in 8:
		var a := randf() * TAU
		var k := sqrt(randf()) * r
		var p := at + Vector3(cos(a) * k, 0, sin(a) * k)
		if maxf(absf(p.x), absf(p.z)) < world.HALF - 8.0 and world.water_level(p.x, p.z) == -INF:
			p.y = world.ground_y(p.x, p.z)
			return p
	return at


func _bear(h: Dictionary, who: Node3D) -> void:
	var b: Node3D = h.live[0]
	var out := Vector3.BACK.rotated(Vector3.UP, h.rot)
	var bed: Vector3 = h.home + out * 0.2
	var d := who.global_position.distance_to(b.global_position) if who else INF
	var sleepy: bool = world.hour > 20.5 or world.hour < 6.0 or world.winter_k > 0.5
	if h.mood == "attack":
		var foe: Node3D = h.foe if h.foe != null and is_instance_valid(h.foe) else null
		if foe == null or foe.get("hp") != null and foe.hp <= 0 or foe.global_position.distance_to(b.global_position) > 24.0 or b.global_position.distance_to(h.home) > 60.0:
			_calm(h, "roam", 0.0)
			h.goal = h.home + out * 6.0
			h.warned = false
		else:
			h.biters = [b]
		return
	if h.mood == "warn":
		if d < 5.0 or h.t <= 0.0 and d < 10.0:
			_attack(h)
		elif h.t <= 0.0:
			_calm(h, "roam", 0.0)
			h.warned = false
		return
	var asleep: bool = h.mood == "sleep"
	if d < (4.5 if asleep else 11.0) and absf(who.global_position.y - b.global_position.y) < 5.0:
		h.mood = "warn"   # aufrichten und brüllen: wer jetzt geht, kommt davon
		h.t = 3.5
		h.foe = who
		b.act("rear")
		Sfx.play("bear", b.global_position + Vector3.UP, 2.0, 0.08, 0.5)
		return
	if sleepy:
		if b.global_position.distance_to(bed) < 1.6:
			if not asleep:
				h.mood = "sleep"
				b.act("sleep")
			h.goal = b.global_position
		else:   # erst vor den Eingang, dann hinein
			var o: Vector3 = b.global_position - h.home
			h.goal = bed if absf(o.dot(out.cross(Vector3.UP))) < 1.0 and o.dot(out) > -1.0 else h.home + out * 7.0
			h.mood = "roam"
		return
	if asleep:
		h.mood = "roam"
		b.act("")
		h.t = 0.0
	if h.t <= 0.0 or b.global_position.distance_to(h.goal) < 1.8:
		h.t = randf_range(8.0, 18.0)
		var o: Vector3 = b.global_position - h.home
		h.goal = h.home + out * 7.0 if o.length() < 5.0 else _spot(h.home + out * 16.0, 20.0)


# ------------------------------------------------------------ Netz und Spielstand
func net(a: Array) -> void:
	add_den(a[0])


func save() -> Dictionary:
	return {"dens": dens, "homes": homes.map(func(h): return [h.kind, h.home, h.rot, h.n, h.back if h.live.size() > 0 or not h.out else world.day_count + BACK[h.kind]])}


func load_state(d: Dictionary) -> void:
	for x in d.get("dens", []):
		add_den(x)
	if not Net.is_client():
		for h in d.get("homes", []):
			homes.append(_home(h[0], h[1], h[2], h[3], h[4]))
