extends Node3D
## Zwei fremde Lager weit draußen mit eigener KI (rot und blau). Sie machen dasselbe wie der Spieler: Holz fällen, Stein
## holen, Hütten, Palisade und Werkstätten bauen, Krieger ausbilden. Später spähen sie das Lager des Spielers aus und
## schicken Krieger. Am Feuer sitzt nur der alte Mann mit einer Krone; fällt er, sterben alle seine Leute.
## Gerechnet wird nur beim Host; Figuren stehen erst da, wenn ein Spieler in der Nähe ist (die Wirtschaft läuft immer).
## Der Platz ist ein Eintrag in world.landmarks (kind "rival"): Gelände, Bäume, Bäche und Karte kennen ihn dadurch schon.

const AnimUtil := preload("res://scripts/anim_util.gd")
const R := 14                 # Halbmesser der Palisade
const SITE_R := 18.0          # eingeebneter Platz (landmark.r)
const NAMES := ["Crimson King", "Azure King"]
const CLOTH := [Color(0.72, 0.05, 0.04), Color(0.05, 0.17, 0.72)]     # Banner
const HOUSE := [Color(1.45, 0.62, 0.55), Color(0.6, 0.8, 1.55)]       # Färbung der Gebäude
const NEAR := 125.0           # so nah an einem Spieler stehen die Leute wirklich da
const FAR := 155.0
## Bauplan: [Bauwerk, vor (+ = zum Tor), seitlich, halbe Größe, Höhe, Holz, Stein]; "pal" = ein Viertel der Palisade.
const PLAN := [
	["storage", 1.0, -5.5, 1.0, 1.4, 0, 0], ["hut", -5.5, -5.0, 1.0, 2.4, 0, 0],
	["hut", -5.5, 5.0, 1.0, 2.4, 30, 0], ["pal", 0, 0, 0, 0, 35, 0], ["sawmill", 4.0, -9.0, 2.5, 3.6, 45, 5],
	["pal", 1, 0, 0, 0, 35, 0], ["hut", -9.0, -7.0, 1.0, 2.4, 35, 0], ["well", 5.0, 4.5, 0.7, 1.8, 10, 15],
	["pal", 2, 0, 0, 0, 40, 0], ["forge", 0.5, 6.0, 0.5, 1.8, 20, 25], ["pal", 3, 0, 0, 0, 40, 0],
	["tent", 9.0, -4.5, 1.4, 2.4, 40, 0], ["watchtower", 11.5, 4.0, 0.6, 3.0, 40, 10], ["stonemason", 4.5, 9.0, 2.0, 3.4, 50, 25],
	["hut", -9.0, 7.0, 1.0, 2.4, 40, 5], ["watchtower", 11.5, -4.0, 0.6, 3.0, 45, 10], ["farmhouse", -10.5, 0.0, 2.0, 3.4, 60, 15],
	["tent", 9.0, 7.0, 1.4, 2.4, 50, 0],
]
const START := 2              # so viel steht von Anfang an
const FORGE_AT := 10          # ab hier (Schmiede steht) gibt es Krieger und Kundschafter
const ATTACK_EVERY := 3       # Tage zwischen zwei Angriffen

var w: Node                   # Welt
var camps: Array = []         # je Lager der Zustand (wird gespeichert und an Mitspieler geschickt)
var _shown := []              # je Lager: so viele Bauwerke stehen schon da
var _folk := []               # je Lager: Figuren am Platz
var _party := []              # je Lager: Krieger und Kundschafter unterwegs
var _roots := []
var _t := 0.0
var _hour := -1.0
var cells := {}               # belegte Felder für die Wegsuche (world._nav_obstacles)


## Zwei Plätze suchen: weit weg vom Lager, weit auseinander, möglichst eben (eigener Zufall, der Rest der Welt bleibt gleich).
static func plan(world: Node, save: Dictionary) -> void:
	var have: Array = save.get("rivals", [])
	if not have.is_empty():
		for c in have:
			_site(world, c.at)
		return
	var r := RandomNumberGenerator.new()
	r.seed = world.world_seed + 9191
	var built := []   # älterer Spielstand: nicht auf Bauten des Spielers
	for s in save.get("structures", []):
		built.append(Vector2(s.cell.x, s.cell.z))
	var got: Array[Vector2i] = []
	for i in 2:
		for attempt in 900:
			var a := r.randf() * TAU
			var d := r.randf_range(175.0, 290.0)
			var c := Vector2i(roundi(cos(a) * d), roundi(sin(a) * d))
			var lax := attempt / 300   # erst streng, dann großzügiger
			if not world._wild_free(c, [24.0, 18.0, 15.0][lax]) or world.biome_amount(c.x, c.y, world.BIOME_DESERT) > 0.6:
				continue
			if got.any(func(o): return Vector2(o).distance_to(Vector2(c)) < [230.0, 170.0, 120.0][lax]):
				continue
			if world.lakes.any(func(l): return Vector2(l.center).distance_to(Vector2(c)) < l.r * 1.3 + SITE_R + 8.0):
				continue
			if built.any(func(b): return b.distance_to(Vector2(c)) < SITE_R + 14.0):
				continue
			var lo := 999
			var hi := -999
			for dx in range(-20, 21, 4):
				for dz in range(-20, 21, 4):
					var h: int = world.h_at(c.x + dx, c.y + dz)
					lo = mini(lo, h)
					hi = maxi(hi, h)
			if hi - lo > [5, 8, 12][lax]:
				continue
			got.append(c)
			break
	for c in got:
		_site(world, c)


static func _site(world: Node, c: Vector2i) -> void:
	world.landmarks.append({"kind": "rival", "center": c, "h": world.h_at(c.x, c.y), "looted": false, "r": SITE_R, "blend": 9.0})


func setup(world: Node) -> void:
	w = world
	for lm in w.landmarks:
		if lm.kind == "rival":
			camps.append({"at": lm.center, "step": START, "wood": 20.0, "stone": 5.0, "men": 2, "army": 0, "left": 0.0, "grow": 0.0, "drill": 0.0,
				"scout": 0, "scout_day": 0, "next": 0, "waves": 0, "king": -1.0, "dead": false})
	for i in camps.size():
		_shown.append(0)
		_folk.append([])
		_party.append([])
		var root := Node3D.new()
		root.name = "Rival%d" % i
		root.position = Vector3(camps[i].at.x + 0.5, _lm(i).h, camps[i].at.y + 0.5)
		add_child(root)
		_roots.append(root)
		_fire(root)
		_show(i, true)


func _lm(i: int) -> Dictionary:
	for lm in w.landmarks:
		if lm.kind == "rival" and lm.center == camps[i].at:
			return lm
	return {}


func number(c: Vector2i) -> int:
	for i in camps.size():
		if camps[i].at == c:
			return i % 2
	return 0


func title(c: Vector2i) -> String:
	return "Camp of the " + NAMES[number(c)]


func color(c: Vector2i) -> Color:
	return CLOTH[number(c)]


func save() -> Array:
	var out := camps.duplicate(true)
	for i in out.size():   # wer unterwegs ist, zählt beim Laden wieder zur Truppe
		for e in _party[i]:
			if is_instance_valid(e) and e.hp > 0:
				if e.base_kind == "rival_scout":
					out[i].scout = 0
				else:
					out[i].army += 1
		for e in _folk[i]:
			if is_instance_valid(e) and e.base_kind == "rival_king" and e.hp > 0:
				out[i].king = e.hp
	return out


func load_state(list: Array) -> void:
	for i in mini(list.size(), camps.size()):
		apply(i, list[i], true)
	_hour = -1.0


## Zustand übernehmen (Spielstand oder Nachricht vom Host).
func apply(i: int, s: Dictionary, quiet := false) -> void:
	if i >= camps.size():
		return
	var was: bool = camps[i].dead
	camps[i].merge(s.duplicate(true), true)
	_show(i, quiet)
	if camps[i].dead and not was:
		_ruin(i)


func _share(i: int) -> void:
	w.net_send("rival", [i, camps[i].duplicate(true)])


# ---------------------------------------------------------------- Aufbau
func _fwd(i: int) -> Vector2i:   # Tor zeigt zum Spielerlager
	var c: Vector2i = camps[i].at
	return Vector2i(signi(-c.x), 0) if absi(c.x) >= absi(c.y) else Vector2i(0, signi(-c.y))


func _local(i: int, a: float, b: float) -> Vector3:
	var f := _fwd(i)
	return Vector3(f.x * a - f.y * b, 0, f.y * a + f.x * b)


func _show(i: int, quiet := false) -> void:
	while _shown[i] < camps[i].step:
		_build(i, _shown[i], quiet)
		_shown[i] += 1
	w.nav_obst_t = -99.0


func _fire(root: Node3D) -> void:
	root.add_child(load("res://assets/models/campfire.glb").instantiate())
	w._campfire_fx(root)
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.55, 0.2)
	l.light_energy = 1.8
	l.omni_range = 10.0
	l.position.y = 1.0
	root.add_child(l)
	Sfx.loop(root, "fire_loop", -10.0, 4.0)
	_block(root, Vector3.ZERO, 1.0)


func _block(root: Node3D, at: Vector3, half: float) -> void:
	var c := root.position + at
	for x in range(floori(c.x - half + 0.05), ceili(c.x + half - 0.05)):
		for z in range(floori(c.z - half + 0.05), ceili(c.z + half - 0.05)):
			cells[Vector2i(x, z)] = true


func _build(i: int, k: int, quiet: bool) -> void:
	var p: Array = PLAN[k]
	var body := StaticBody3D.new()
	body.add_to_group("rival_built")
	_roots[i].add_child(body)
	if p[0] == "pal":
		_palisade(i, body, int(p[1]))
	else:
		var at := _local(i, p[1], p[2])
		body.position = at
		body.rotation.y = roundf(atan2(-at.x, -at.z) / (PI / 2)) * PI / 2
		if p[0] == "tent":
			w._fit_model(body, "res://assets/models/tent.glb", Vector3(3.0, 2.6, 3.0))
		elif p[0] == "storage":
			w._model_parts(body, "res://assets/models/storage2.glb")
		else:
			body.add_child(w.make_visual(p[0]))
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(p[3] * 2.0, p[4], p[3] * 2.0)
		cs.shape = box
		cs.position.y = p[4] / 2.0
		body.add_child(cs)
		_block(_roots[i], at, p[3])
		tint(body, HOUSE[i % 2])
		body.add_child(_flag(i, Vector3(p[3] * 0.8, 0, p[3] * 0.8), p[4] + 1.3))
		if not quiet:
			w.upgrade_fx(_roots[i].position + at, p[3] * 1.6, false)
	w.far_cull(body, 190.0)


## Runde Palisade in vier Teilen, vom Tor nach hinten; gefärbt wie die Häuser, am Tor zwei hohe Banner.
func _palisade(i: int, body: Node3D, part: int) -> void:
	var f := _fwd(i)
	var ring := {}
	var lim := (R + 0.45) * (R + 0.45)
	for x in range(-R, R + 1):
		for z in range(-R, R + 1):
			if x * x + z * z > lim:
				continue
			var edge := false
			for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				edge = edge or Vector2i(x + n.x, z + n.y).length_squared() > lim
			var along := -x * f.y + z * f.x
			if edge and not (x * f.x + z * f.y > 0 and absi(along) <= 1):
				ring[Vector2i(x, z)] = true
	for q: Vector2i in ring:
		var a := absf(Vector2(f).angle_to(Vector2(q)))
		if mini(3, int(a / PI * 4.0)) != part:
			continue
		var arms := []
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if ring.has(q + d):
				arms.append(d)
		for d in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			if ring.has(q + d) and not ring.has(q + Vector2i(d.x, 0)) and not ring.has(q + Vector2i(0, d.y)):
				arms.append(d)
		var cell := Node3D.new()
		cell.position = Vector3(q.x, 0, q.y)
		body.add_child(cell)
		var inner := Vector3(-q.x, 0, -q.y).normalized()
		if arms.size() == 2 and arms[0] == -arms[1] and absi(arms[0].x) + absi(arms[0].y) == 1:
			w._pal_piece(cell, "palisade", Vector3(arms[0].x, 0, arms[0].y), inner)
		else:
			for d in arms:
				w._pal_piece(cell, "palisade_half", Vector3(d.x, 0, d.y), inner)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1, 2, 1)
		cs.shape = box
		cs.position = Vector3(q.x, 1, q.y)
		body.add_child(cs)
		_block(_roots[i], Vector3(q.x, 0, q.y), 0.5)
	w.merge_parts(body)
	tint(body, HOUSE[i % 2])
	if part == 0:
		for s in [-2.6, 2.6]:
			body.add_child(_flag(i, _local(i, R + 0.6, s), 4.6, 1.5))


func _flag(i: int, at: Vector3, h: float, k := 1.0) -> Node3D:
	var n := Node3D.new()
	n.position = at
	n.add_child(w._part_cyl(0.04 * k, 0.05 * k, h, Color(0.3, 0.2, 0.1), Vector3(0, h / 2.0, 0)))
	n.add_child(w._part_box(Vector3(0.03, 0.95 * k, 0.6 * k), CLOTH[i % 2], Vector3(0, h - 0.55 * k, 0.34 * k)))
	n.add_child(w._part_box(Vector3(0.04, 0.12 * k, 0.6 * k), Color(0.95, 0.75, 0.2), Vector3(0, h - 0.95 * k, 0.34 * k)))
	return n


## Kleidung der Leute in der Farbe des Lagers; Kopf und Hände bleiben (shaders/cloth_tint.gdshader). Je Figurart nur einmal.
static var _cloth := {}      # [Textur, Farbe] -> Material
static var _masked := {}     # Netz -> Netz mit Maske in den Eckpunktfarben


static func dress(model: Node, c: Color) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m = mi.get_active_material(0)
		if not m is BaseMaterial3D or m.albedo_texture == null or mi.mesh.get_surface_count() != 1:
			continue
		var key := [m.albedo_texture.get_rid(), c]
		if not _cloth.has(key):
			var sm := ShaderMaterial.new()
			sm.shader = preload("res://shaders/cloth_tint.gdshader")
			sm.set_shader_parameter("tex", m.albedo_texture)
			sm.set_shader_parameter("normal_tex", m.normal_texture)
			sm.set_shader_parameter("cloth", c)
			_cloth[key] = sm
		if not _masked.has(mi.mesh):
			_masked[mi.mesh] = _mask(mi)
		mi.mesh = _masked[mi.mesh]
		mi.set_surface_override_material(0, _cloth[key])


static func _mask(mi: MeshInstance3D) -> ArrayMesh:
	var arr: Array = mi.mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var col := PackedColorArray()
	col.resize(pos.size())
	var skin := {}   # Knochen von Kopf und Händen
	var sk: Skeleton3D = mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if sk and mi.skin and arr[Mesh.ARRAY_BONES] != null:
		for k in mi.skin.get_bind_count():
			var b := mi.skin.get_bind_bone(k)
			var n := (sk.get_bone_name(b) if b >= 0 else String(mi.skin.get_bind_name(k))).to_lower()
			if ["head", "neck", "wrist", "hand", "finger", "thumb"].any(func(x): return x in n):
				skin[k] = true
	if skin.is_empty():   # ohne Skelett (alter Mann auf dem Baumstumpf): nach der Höhe; unten Stumpf und Füße
		var box := mi.get_aabb()
		for v in pos.size():
			var h := (pos[v].y - box.position.y) / box.size.y
			col[v] = Color.WHITE if h > 0.8 or h < 0.3 else Color.BLACK
	else:
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var wt: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / pos.size()
		for v in pos.size():
			var sum := 0.0
			for k in per:
				if skin.has(bones[v * per + k]):
					sum += wt[v * per + k]
			col[v] = Color(sum, sum, sum)
	arr[Mesh.ARRAY_COLOR] = col
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mi.mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	out.surface_set_material(0, mi.mesh.surface_get_material(0))
	return out


static func tint(root: Node, c: Color) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override is BaseMaterial3D:
			var m: BaseMaterial3D = mi.material_override.duplicate()
			m.albedo_color = Color(m.albedo_color.r * c.r, m.albedo_color.g * c.g, m.albedo_color.b * c.b, m.albedo_color.a)
			mi.material_override = m


## Gegenstand in die rechte Hand einer Arbeiterfigur (Ausrichtung wie beim Jungen, siehe worker._hand_fix).
static var _boy := Basis.IDENTITY
static var _boy_ok := false


static func arm(model: Node3D, item: String) -> void:
	var sks := model.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty() or sks[0].find_bone("wrist.R") < 0:
		return
	if not _boy_ok:
		var b: Node3D = load("res://assets/models/boy.glb").instantiate()
		_boy = _rest(b.find_children("*", "Skeleton3D", true, false)[0], b)
		b.free()
		_boy_ok = true
	var att := BoneAttachment3D.new()
	att.bone_name = "wrist.R"
	sks[0].add_child(att)
	var hold := Node3D.new()
	hold.position = Vector3(0, 0.08, 0.02)
	hold.basis = _rest(sks[0], model).inverse() * _boy
	att.add_child(hold)
	match item:
		"axe": hold.add_child(AnimUtil.item_model("axe", Vector3(0.06, 0.12, 0), 0.0, -PI / 2, 0.74))
		"pickaxe": hold.add_child(AnimUtil.item_model("pickaxe", Vector3(-0.38, 0.07, 0), 0.76, PI / 2, 0.6))
		"sword": hold.add_child(AnimUtil.item_model("sword", Vector3(-0.44, 0.08, 0), 0.76, PI / 2, 0.6))


static func _rest(sk: Skeleton3D, root: Node) -> Basis:
	var t := sk.get_bone_global_rest(sk.find_bone("wrist.R"))
	var n: Node = sk
	while n != root and n is Node3D:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t.basis.orthonormalized()


# ---------------------------------------------------------------- Wirtschaft (nur Host)
func _process(delta: float) -> void:
	if Net.is_client() or w == null or w.player == null or w.game_over or camps.is_empty():
		return
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	if _hour < 0.0:
		_hour = w.hour
	var dh := fposmod(w.hour - _hour, 24.0)
	_hour = w.hour
	if dh > 3.0:   # Uhr verstellt (Laden): nicht nachrechnen
		dh = 0.0
	for i in camps.size():
		if camps[i].dead:
			continue
		if Game.has_axe:
			_economy(i, dh)
			_war(i)
		_people(i)


func men_cap(i: int) -> int:
	var n := 0
	for k in camps[i].step:
		n += 2 if PLAN[k][0] == "hut" else 0
	return n


func army_cap(i: int) -> int:
	if camps[i].step < FORGE_AT:
		return 0
	var n := 2
	for k in camps[i].step:
		n += 3 if PLAN[k][0] == "tent" else 0
	return n


func _economy(i: int, dh: float) -> void:
	var c: Dictionary = camps[i]
	var rate := 1.0 if i == 0 else 0.75   # das zweite Lager ist langsamer: nicht beide greifen gleichzeitig an
	if w.hour >= 6.0 and w.hour < 20.0:
		var miners: int = c.men / 3
		c.wood = minf(400.0, c.wood + (c.men - miners) * 2.4 * rate * dh)
		c.stone = minf(200.0, c.stone + (miners * 2.0 + 0.3) * rate * dh)
	if c.men < men_cap(i):   # neue Leute ziehen zu
		c.grow += dh * rate
		if c.grow >= 7.0:
			c.grow = 0.0
			c.men += 1
	if c.army < army_cap(i) and c.wood >= 15.0 and _party[i].is_empty():
		c.drill += dh * rate
		if c.drill >= 7.0:
			c.drill = 0.0
			c.wood -= 15.0
			c.army += 1
	if c.left > 0.0:   # Bau läuft
		c.left -= dh
		if c.left <= 0.0:
			c.left = 0.0
			c.step += 1
			_show(i)
			_share(i)
	elif c.step < PLAN.size() and w.hour >= 6.0 and w.hour < 20.0 and c.wood >= PLAN[c.step][5] and c.stone >= PLAN[c.step][6]:
		c.wood -= PLAN[c.step][5]
		c.stone -= PLAN[c.step][6]
		c.left = 1.0


# ---------------------------------------------------------------- Kundschafter und Angriffe
func _war(i: int) -> void:
	var c: Dictionary = camps[i]
	_party[i] = _party[i].filter(func(e): return is_instance_valid(e) and e.hp > 0 and not e.is_queued_for_deletion())
	if w.hour >= 5.0 and w.hour < 6.0:   # übrig gebliebene Krieger ziehen ab
		for e in _party[i]:
			if not _close(e.global_position, 60.0):
				if e.base_kind == "rival_warrior":
					c.army += 1
				else:
					c.scout = 0
				e.queue_free()
	if c.step < FORGE_AT or _seen(i, 95.0):   # solange ein Spieler am Lager ist, bleibt die Truppe zur Verteidigung da
		return
	if w.hour < 9.0 or w.hour > 16.0 or not _party[i].is_empty():
		return
	if c.scout < 2 and w.day_count >= c.scout_day:
		c.scout = 1
		var s = _march(i, "scout", 0)
		s.killed.connect(func(_e):
			c.scout = 0   # er kommt nicht zurück: das Lager wartet und schickt später den nächsten
			c.scout_day = w.day_count + 2
			if not c.dead:
				Game.announce_all("The scout of the %s is dead – he will not report home." % NAMES[i]))
		_party[i].append(s)
		Game.announce_all("A scout of the %s is spying on your camp!" % NAMES[i])
		Game.notify_all("Stop him before he gets away – then the attack comes later.")
	elif c.scout == 2 and w.day_count >= c.next and c.army >= mini(2 + c.waves, army_cap(i)):
		var n := mini(c.army, mini(2 + c.waves, 8))
		for k in n:
			_party[i].append(_march(i, "warrior", k))
		c.army -= n
		c.waves += 1
		c.next = w.day_count + ATTACK_EVERY
		Game.announce_all("Warriors of the %s attack!" % NAMES[i])
		Game.notify_all("%d warriors are coming from the %s." % [n, _side(Vector2(c.at))])


func _side(d: Vector2) -> String:
	return ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"][posmod(roundi(d.angle() / (PI / 4)), 8)]


## Einen Mann auf den Weg schicken: er taucht wie die Wellen gut 100 m vor dem Lager auf, aus Richtung seiner Heimat.
func _march(i: int, what: String, k: int) -> Node:
	var d := Vector2(camps[i].at).normalized()
	var p := d * 104.0 + d.orthogonal() * (k - 1.5) * 1.6
	var e = w._spawn_enemy("r%d_%s" % [i % 2, what], Vector3(p.x, w.ground_y(p.x, p.y) + 0.5, p.y))
	e.set_level(1 + camps[i].waves / 3)
	e.set_meta("rival", i)
	e.set_meta("job", what)
	return e


func _close(p: Vector3, d: float) -> bool:
	return w.players().any(func(q): return is_instance_valid(q) and Vector2(q.global_position.x - p.x, q.global_position.z - p.z).length() < d)


func _seen(i: int, d: float) -> bool:
	return _close(_roots[i].position, d)


# ---------------------------------------------------------------- Figuren am Platz (nur wenn jemand in der Nähe ist)
func _people(i: int) -> void:
	var c: Dictionary = camps[i]
	_folk[i] = _folk[i].filter(func(e): return is_instance_valid(e) and e.hp > 0)
	if not _folk[i].is_empty() and not _seen(i, FAR):
		for e in _folk[i]:
			if e.base_kind == "rival_king":
				c.king = e.hp
			e.queue_free()
		_folk[i] = []
		return
	if not _seen(i, NEAR):
		return
	var n := {"king": 0, "worker": 0, "miner": 0, "warrior": 0}
	for e in _folk[i]:
		n[e.get_meta("job")] += 1
	if n.king == 0:
		var k = _folk_add(i, "king", _roots[i].position + _local(i, -2.0, 0.0))
		k.sentry = true
		k.rotation.y = atan2(_fwd(i).x, _fwd(i).y)
		if c.king > 0.0:
			k.hp = c.king
		k.killed.connect(func(_e): fall(i))
	var miners: int = c.men / 3
	if n.miner < miners:
		_folk_add(i, "miner")
	elif n.worker < c.men - miners:
		_folk_add(i, "worker")
	if n.warrior < c.army:
		_folk_add(i, "warrior")


func _folk_add(i: int, what: String, at := Vector3.INF) -> Node:
	if at == Vector3.INF:
		var a: float = _folk[i].size() * 2.4   # verteilt ums Feuer, nicht aufeinander
		at = _roots[i].position + Vector3(cos(a), 0, sin(a)) * 3.4
	var e = w._spawn_enemy("r%d_%s" % [i % 2, what], at + Vector3.UP * (0.0 if what == "king" else 0.4))
	e.guard = true
	e.home = at if what == "king" else _roots[i].position
	e.aggro_range = 17.0 if what == "warrior" else 0.0   # Arbeiter und König wehren sich erst, wenn man sie angreift
	e.set_level(1 + (camps[i].waves / 3 if what == "warrior" else 0))
	e.set_meta("rival", i)
	e.set_meta("job", what)
	if what == "worker" or what == "miner":
		e.killed.connect(func(_e): camps[i].men = maxi(0, camps[i].men - 1))
	elif what == "warrior":
		e.killed.connect(func(_e): camps[i].army = maxi(0, camps[i].army - 1))
	for o in _folk[i]:   # am engen Tor schieben sie sich sonst aufeinander
		if is_instance_valid(o):
			e.add_collision_exception_with(o)
			o.add_collision_exception_with(e)
	_folk[i].append(e)
	return e


## Der König wird angegriffen: alle eilen ihm zu Hilfe.
func alarm(i: int, by: Node3D) -> void:
	for e in _folk[i]:
		if is_instance_valid(e) and e.hp > 0 and not e.alerted:
			e.alerted = true
			e.provoked = 12.0
			e.provoker = by


## Wohin die Figur als Nächstes geht (enemy.gd fragt jedes Bild). Arbeit wird hier erledigt.
func goal(e: Node, delta: float) -> Vector3:
	var i: int = e.get_meta("rival", 0)
	if e.base_kind == "rival_scout":
		return _scout(e, i, delta)
	var root: Vector3 = _roots[i].position
	if not e.has_meta("slot"):
		e.set_meta("slot", _folk[i].find(e) % 12)
	var slot: int = e.get_meta("slot")
	var ring := Vector3(cos(slot * TAU / 12.0), 0, sin(slot * TAU / 12.0))
	if e.base_kind == "rival_warrior":   # Wache: links und rechts vor dem Tor und um das Feuer
		return root + (_local(i, R + 2.0 + slot % 3, (3.4 + slot / 4 * 1.5) * (1.0 if slot % 4 == 0 else -1.0)) if slot % 2 == 0 else ring * 4.4)
	var rest := root + ring * 3.5
	if w.hour < 6.0 or w.hour >= 20.0:
		return rest
	var at: Vector3 = e.get_meta("spot", Vector3.INF)
	if at == Vector3.INF:
		at = _work_spot(e, i, rest)
		e.set_meta("spot", at)
	if Vector2(at.x - e.global_position.x, at.z - e.global_position.z).length() > 1.3:
		e.set_meta("late", e.get_meta("late", 0.0) + delta)
		if e.get_meta("late") > 50.0:   # kommt nicht hin: etwas anderes
			e.set_meta("late", 0.0)
			e.set_meta("spot", Vector3.INF)
		return at
	e.set_meta("late", 0.0)
	var wait: float = e.get_meta("swing", 0.8) - delta
	if wait <= 0.0:   # angekommen: hacken, hämmern oder abladen
		wait = 1.3
		var left: int = e.get_meta("hits", 0) - 1
		var tree = e.get_meta("tree") if e.has_meta("tree") else null
		if left > 0:
			AnimUtil.once(e.anim, "attack")
			e.act_n += 1
			e.act_anim = "attack"
			Sfx.play("mine" if e.get_meta("job") == "miner" else "chop", at + Vector3.UP, -10.0, 0.1, 0.1)
			if left == 1 and is_instance_valid(tree) and tree.hp > 0:   # letzter Hieb: der Baum fällt wirklich (auch bei Mitspielern)
				Net.send("hit", [tree.item, tree.global_position, tree.hp])
				tree.remote_hit(tree.hp)
		else:
			e.set_meta("tree", null)
			e.set_meta("spot", Vector3.INF)
		e.set_meta("hits", left)
	e.set_meta("swing", wait)
	return e.global_position


## Nächster Arbeitsplatz: abwechselnd draußen arbeiten und im Lager abladen; einer baut mit, wenn etwas entsteht.
func _work_spot(e: Node, i: int, rest: Vector3) -> Vector3:
	var c: Dictionary = camps[i]
	var root: Vector3 = _roots[i].position
	e.set_meta("tree", null)
	if c.left > 0.0 and c.step < PLAN.size() and e == _folk[i].filter(func(o): return is_instance_valid(o) and o.get_meta("job") == "worker").front():
		e.set_meta("hits", 5)
		var p: Array = PLAN[c.step]
		if p[0] == "pal":
			var a: float = (p[1] + 0.5) * PI / 4.0
			return root + _local(i, cos(a) * (R - 1.6), sin(a) * (R - 1.6))
		var v := _local(i, p[1], p[2])
		return root + v - v.normalized() * (p[3] * 1.3 + 0.9)
	if e.get_meta("loaded", false):
		e.set_meta("loaded", false)
		e.set_meta("hits", 1)
		return root + _local(i, 1.0, -3.4)   # vor dem Lager abladen
	e.set_meta("loaded", true)
	e.set_meta("hits", 7)
	var miner: bool = e.get_meta("job") == "miner"
	var taken := {}
	for o in _folk[i]:
		if is_instance_valid(o) and o.has_meta("tree"):
			taken[o.get_meta("tree")] = true
	var best: Node3D = null
	var bd := 75.0 * 75.0
	for t in get_tree().get_nodes_in_group("harvest_stone" if miner else "harvest_wood"):
		var d: float = t.global_position.distance_squared_to(root)
		if d < bd and t.hp > 0 and d > (R + 2.0) * (R + 2.0) and not taken.has(t):
			bd = d
			best = t
	if best == null:
		return rest
	if not miner:
		e.set_meta("tree", best)
	var out: Vector3 = root - best.global_position
	out.y = 0
	return best.global_position + out.normalized() * 1.2


## Kundschafter: schleicht heran, umrundet das Lager und läuft zurück. Kommt ihm jemand nah, flieht er.
func _scout(e: Node, i: int, delta: float) -> Vector3:
	var home := Vector2(camps[i].at).normalized() * 112.0
	var me := Vector2(e.global_position.x, e.global_position.z)
	var spy: float = e.get_meta("spy", 0.0)
	if e.provoked > 0.0 or _close(e.global_position, 9.0):
		spy = 99.0
	var q := home
	if spy < 45.0:
		if me.length() > 42.0:
			q = me.normalized() * 38.0
		else:
			spy += delta
			q = me.rotated(0.28).normalized() * 34.0
	elif me.length() > 106.0:
		camps[i].scout = 2
		camps[i].next = w.day_count + 1
		Game.notify_all("The scout of the %s got away. Expect an attack." % NAMES[i])
		e.set_physics_process(false)
		e.queue_free()
		q = me
	e.set_meta("spy", spy)
	return Vector3(q.x, w.ground_y(q.x, q.y), q.y)


# ---------------------------------------------------------------- Ende eines Lagers
func fall(i: int) -> void:
	if camps[i].dead:
		return
	camps[i].dead = true
	camps[i].left = 0.0
	for e in _folk[i] + _party[i]:
		if is_instance_valid(e) and e.hp > 0 and e.base_kind != "rival_king":
			e.process_mode = Node.PROCESS_MODE_INHERIT
			e.take_damage(1.0e6, true)
	camps[i].men = 0
	camps[i].army = 0
	_party[i] = []
	w.drop_items(_roots[i].position + _local(i, 2.0, 0.0) + Vector3.UP, {"gold": 150, "coal": 20, "iron": 8, "silver_bar": 3})
	Game.announce_all("The %s has fallen!\nAll his workers and warriors die with him." % NAMES[i])
	Sfx.ui("levelup", 0.0)
	_ruin(i)
	_share(i)


## Erloschenes Feuer, auf der Karte grau.
func _ruin(i: int) -> void:
	_lm(i).cleared = true
	for n in _roots[i].get_children():
		if n is OmniLight3D or n is CPUParticles3D or n.has_meta("far_view") or n is AudioStreamPlayer3D:
			n.queue_free()
