extends Node3D
## Vier fremde Lager weit draußen mit eigener KI (rot und blau in den Wiesen, eines in der Wüste, eines im Schnee). Sie machen dasselbe wie der Spieler: Holz fällen, Stein
## holen, Hütten, Palisade und Werkstätten bauen, Krieger ausbilden. Später spähen sie das Lager des Spielers aus und
## schicken Krieger. Am Feuer sitzt nur der alte Mann mit einer Krone; fällt er, sterben alle seine Leute.
## Gebaut wird mit den Bauwerken des Spielers (rival_plan.gd sagt, was wann wo). Gerechnet wird nur beim Host; Figuren stehen erst da, wenn ein Spieler in der Nähe ist (die Wirtschaft läuft immer).
## Der Platz ist ein Eintrag in world.landmarks (kind "rival"): Gelände, Bäume, Bäche und Karte kennen ihn dadurch schon.

const Plan := preload("res://scripts/rival_plan.gd")
const Gun := preload("res://scripts/castle_gun.gd")
const AnimUtil := preload("res://scripts/anim_util.gd")
const R := 14                 # Halbmesser der Palisade
const SITE_R := 18.0          # eingeebneter Platz (landmark.r)
const NAMES := ["Crimson King", "Azure King", "Amber Prince", "White Jarl"]   # die letzten beiden leben in der Wüste und im Schnee
const CLOTH := [Color(0.72, 0.05, 0.04), Color(0.05, 0.17, 0.72), Color(0.82, 0.45, 0.05), Color(0.68, 0.8, 0.9)]     # Kleidung der Leute, Kartensymbol
const NEAR := 125.0           # so nah an einem Spieler stehen die Leute wirklich da
const FAR := 155.0
const BUILD := 200.0          # so nah werden die Bauwerke wirklich hingestellt (dann bleiben sie stehen)
const WAR_AT := 3.2           # ab diesem Bautag gibt es Kundschafter und Angriffe
const WAR_DAY := 4            # und frühestens an diesem Spieltag (neue Lager beginnen schon auf mittlerem Stand)
const START_AGE := 3.3        # neue Welt: so weit ist das Lager am ersten Tag (Ring, Tor, erste Steinmauer, zwei Bogentürme)
const GARRISON := 7           # so viele Krieger hat ein Lager, sobald die Schmiede steht (Fortgeschritten; Regler "rv_size")
const ARMY_AT := 2.6          # ab hier (Schmiede steht) werden Krieger ausgebildet
const ATTACK_EVERY := 3       # Tage zwischen zwei Angriffen (Fortgeschritten; Regler "rv_often")
const MARCH_MAX := 24         # (Fortgeschritten; Regler "rv_size") so viele Krieger kommen höchstens (vorher 8)
const GUARDS_MAX := 10        # so viele Krieger stehen höchstens zugleich im Lager; Gefallene rücken aus dem Heer nach
const LETTER_AFTER := 0.6     # Stunden vom Mord an einem Arbeiter bis zum Drohbrief (0,6 = 45 s)
const REVENGE_AFTER := 2.0    # Stunden vom Brief bis zur Rachewelle (frühestens, nur tagsüber)
const MARCH_LAST := 15.0      # danach zieht keiner mehr los
const MARCH_HOME := 18.0      # dann kehren alle um: nachts gehört das Feld den Wellen

var w: Node                   # Welt
var camps: Array = []         # je Lager der Zustand (wird gespeichert und an Mitspieler geschickt)
var plans := []               # je Lager der Bauplan (rival_plan.gd)
var origin := Vector3.ZERO    # Mitte des Lagers, das gerade baut (Feld)
var building := false         # gerade setzt ein Lager selbst etwas hin (world.place_structure)
var _made := []               # je Lager: Nummer im Bauplan -> Bauwerk
var _queue := []              # je Lager: was noch hingestellt werden muss
var _dirty := []              # je Lager: Warteschlange neu berechnen
var _ready_once := []         # je Lager: steht alles, was stehen soll (erst dann kommen Leute)
var _upto := []               # je Lager: so viele Stücke sind laut Bautag fertig (Änderung geht an die Mitspieler)
var slow := {}                # Bauwerke, deren Aufstellen lange dauerte (ms, für Tests)
var failed := []              # [Lager, Nummer] der Stücke, die nicht passten
var _folk := []               # je Lager: Figuren am Platz
var _party := []              # je Lager: Krieger und Kundschafter unterwegs
var _roots := []
var _t := 0.0
var _hour := -1.0
var cells := {}               # belegte Felder für die Wegsuche (world._nav_obstacles)


## Plätze suchen: weit weg vom Lager, weit auseinander, möglichst eben (eigener Zufall, der Rest der Welt bleibt gleich).
static func plan(world: Node, save: Dictionary) -> void:
	var have: Array = save.get("rivals", [])
	for c in have:
		_site(world, c.at)
	var r := RandomNumberGenerator.new()
	r.seed = world.world_seed + 9191
	var built := []   # älterer Spielstand: nicht auf Bauten des Spielers
	for s in save.get("structures", []):
		built.append(Vector2(s.cell.x, s.cell.z))
	var got: Array[Vector2i] = []
	for c in have:
		got.append(c.at)
	for i in range(have.size(), 2):
		for attempt in 1200:   # eins ganz im Westen, eins ganz im Osten
			var lax := mini(attempt / 300, 2)   # erst streng, dann großzügiger
			var c := Vector2i(roundi(r.randf_range([240.0, 225.0, 190.0][lax], 300.0)), roundi(r.randf_range(-1.0, 1.0) * [90.0, 150.0, 220.0][lax]))
			if i == 0:
				c.x = -c.x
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
	for i in range(maxi(2, have.size()), NAMES.size()):   # Wüste und Schnee; auch für Spielstände, die erst zwei Lager kennen
		_wild_site(world, i, got, built)
	for i in range(have.size(), got.size()):
		_site(world, got[i])
	if got.size() > 2:
		world.spread_biome(got[2], SITE_R + 12.0, world.BIOME_DESERT)
	if got.size() > 3:
		world.spread_biome(got[3], SITE_R + 12.0, world.BIOME_SNOW)


## Platz im eigenen Landstrich: tief in der Wüste oder im Schnee, eben, fern von allem anderen.
static func _wild_site(world: Node, i: int, got: Array[Vector2i], built: Array) -> void:
	var land: int = world.BIOME_DESERT if i == 2 else world.BIOME_SNOW
	var r := RandomNumberGenerator.new()
	r.seed = hash([world.world_seed, "volk", i])
	for attempt in 6000:
		var lax := mini(attempt / 1500, 3)
		var c := Vector2i(r.randi_range(-300, 300), r.randi_range(-300, 300))
		if c.length() < 130.0 or world.biome_amount(c.x, c.y, land) < [0.95, 0.85, 0.7, 0.55][lax] or [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)].any(func(o): return world.biome_amount(c.x + o.x * 24, c.y + o.y * 24, land) < [0.8, 0.6, 0.4, 0.0][lax]) or not world._wild_free(c, [22.0, 17.0, 14.0, 9.0][lax]):
			continue
		if got.any(func(o): return Vector2(o).distance_to(Vector2(c)) < [130.0, 100.0, 80.0, 70.0][lax]):
			continue
		if world.lakes.any(func(l): return Vector2(l.center).distance_to(Vector2(c)) < l.r * 1.3 + SITE_R + 4.0):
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
		if hi - lo <= [5, 8, 11, 14][lax]:
			got.append(c)
			return
	print("rival: kein Platz für Volk ", i)


static func _site(world: Node, c: Vector2i) -> void:
	world.landmarks.append({"kind": "rival", "center": c, "h": world.h_at(c.x, c.y), "looted": false, "r": SITE_R, "blend": 9.0})


func setup(world: Node) -> void:
	w = world
	for lm in w.landmarks:
		if lm.kind == "rival":
			camps.append({"at": lm.center, "age": -1.0, "gone": [], "wood": 20.0, "stone": 5.0, "men": 1, "army": 0, "grow": 0.0, "drill": 0.0,
				"scout": 0, "scout_day": 0, "next": 0, "waves": 0, "king": -1.0, "dead": false,
				"slain": 0, "grudge": -1.0, "revenge": -1.0})
	for i in camps.size():
		plans.append(Plan.make(w, camps[i].at, _fwd(i)))
		_made.append({})
		_queue.append([])
		_dirty.append(true)
		_ready_once.append(false)
		_upto.append(-1)
		_folk.append([])
		_party.append([])
		var root := Node3D.new()
		root.name = "Rival%d" % i
		root.position = Vector3(camps[i].at.x + 0.5, _lm(i).h, camps[i].at.y + 0.5)
		add_child(root)
		_roots.append(root)
		_fire(root)
		if i >= 2:
			_outside(i, root)


## Vor dem Tor zeigt sich, wer hier wohnt: Banner und Zelte, in der Wüste auch Palmen.
func _outside(i: int, root: Node3D) -> void:
	var desert := i == 2
	for q in [[23, 8, 0], [24, -9, 0], [-20, 8, 0], [21, 13, 1], [27, 5, 1], [27, -5, 1], [22, -14, 1], [-21, 2, 1], [-20, -9, 1], [3, 21, 1], [-4, -21, 1], [21, 4, 2], [21, -4, 2]]:
		if q[2] == 1 and not desert:   # im Norden steht schon Wald um das Lager
			continue
		var p := _local(i, q[0], q[1])
		p.y = w.ground_y(root.position.x + p.x, root.position.z + p.z) - root.position.y
		if q[2] == 2:   # Banner in der Farbe des Volkes
			w._banner_pole(root.position + p)
			root.add_child(w._flag(Vector2(2.4, 1.3), CLOTH[i], p + Vector3(0, 3.2, 0)))
			continue
		var n := Node3D.new()
		n.position = p
		n.rotation.y = q[0] * 1.7 + q[1]
		root.add_child(n)
		if q[2] == 1:
			var palm := MeshInstance3D.new()
			palm.mesh = w.palm_mesh()
			palm.scale = Vector3.ONE * (0.8 + 0.4 * fposmod(q[0] * 0.37, 1.0))
			n.add_child(palm)
		else:
			w._fit_model(n, "res://assets/models/tent.glb", Vector3(3.6, 3.0, 3.6))
			dress(n, CLOTH[i])
		var body := StaticBody3D.new()
		body.name = "StaticBody3D"
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 1.3 if q[2] == 0 else 0.3
		sh.height = 4.0
		cs.shape = sh
		cs.position.y = 2.0
		body.add_child(cs)
		n.add_child(body)
		_block(root, p, sh.radius)
		w.far_cull(n, 190.0)


const STONE := [Color.WHITE, Color.WHITE, Color(2.0, 1.6, 1.15), Color(1.05, 1.25, 1.5)]   # Mauerwerk: Sandstein in der Wüste, blaugrauer Fels im Norden
var _stone := {}               # Material -> eingefärbte Fassung (Lager 2 und 3)


func _tint_stone(i: int) -> void:
	for s in _made[i].values():
		if not is_instance_valid(s):
			continue
		for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
			var m := mi.get_active_material(0) if mi.mesh != null and mi.mesh.get_surface_count() > 0 else null
			if m == null or m in _stone.values() or not (m == w.WallMesh.material() or m is BaseMaterial3D and m.albedo_texture != null and ["stone_wall", "rampart_merlon", "well_model"].any(func(t): return m.albedo_texture.resource_path.get_file().begins_with(t))):
				continue
			var key := [m, i]
			if not _stone.has(key):
				_stone[key] = m.duplicate()
				if m is ShaderMaterial:
					_stone[key].set_shader_parameter("tint", Vector3(STONE[i].r, STONE[i].g, STONE[i].b) * (1.6 if i == 2 else 1.25))   # dieses Mauerbild ist dunkler
				else:
					_stone[key].albedo_color = m.albedo_color * STONE[i]
			if mi.material_override == m:
				mi.material_override = _stone[key]
			else:
				mi.set_surface_override_material(0, _stone[key])


func _lm(i: int) -> Dictionary:
	for lm in w.landmarks:
		if lm.kind == "rival" and lm.center == camps[i].at:
			return lm
	return {}


func number(c: Vector2i) -> int:
	for i in camps.size():
		if camps[i].at == c:
			return i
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
func apply(i: int, s: Dictionary, _quiet := false) -> void:
	if i >= camps.size():
		return
	var was: bool = camps[i].dead
	camps[i].merge(s.duplicate(true), true)
	_dirty[i] = true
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


## Steht dieses Stück laut Bautag? (nicht zerschlagen, nicht durch etwas Besseres ersetzt)
func _due(i: int, k: int) -> bool:
	var p: Dictionary = plans[i][k]
	var age: float = maxf(0.0, camps[i].age)
	return p.d <= age and age < p.until and not camps[i].gone.any(func(g): return g[0] == k)


## Hinstellen, was fehlt: nur wenn jemand in der Nähe ist, wenige Millisekunden je Bild.
func _raise(i: int) -> void:
	if _dirty[i]:
		if not _close(_roots[i].position, BUILD + 60.0):
			return
		if not _warm():   # die großen Modelle erst im Hintergrund laden: sonst ruckelt es beim Näherkommen
			return
		if not _close(_roots[i].position, BUILD):
			return
		_dirty[i] = false
		_queue[i] = range(plans[i].size()).filter(func(k): return not _made[i].has(k) and not [i, k] in failed and _due(i, k))
	if _queue[i].is_empty():
		_ready_once[i] = true
		return
	var t0 := Time.get_ticks_msec()
	while not _queue[i].is_empty() and Time.get_ticks_msec() - t0 < 6:
		var t1 := Time.get_ticks_usec()
		var k: int = _queue[i].pop_front()
		_make(i, k)
		if Time.get_ticks_usec() - t1 > 25000:
			slow[plans[i][k].id] = maxi(slow.get(plans[i][k].id, 0), (Time.get_ticks_usec() - t1) / 1000)
	if _queue[i].is_empty():
		if i >= 2:
			get_tree().create_timer(1.5, false).timeout.connect(_tint_stone.bind(i))   # erst müssen sich die Mauern verbunden haben
		_recell()


var _models := {}   # Pfad -> Modell (bleibt geladen) oder null, solange es noch lädt


func _warm() -> bool:
	if _models.is_empty():
		for p in w.PROD_MODELS.values() + [w.FARM_MODEL, "res://assets/models/Magietisch.glb", "res://assets/models/catapult.glb", "res://assets/models/cannon.glb"]:
			if ResourceLoader.exists(p):
				_models[p] = null
				ResourceLoader.load_threaded_request(p)
	var done := true
	for p in _models:
		if _models[p] == null:
			if ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				done = false
			else:
				_models[p] = ResourceLoader.load_threaded_get(p)
	return done


func _make(i: int, k: int) -> void:
	var p: Dictionary = plans[i][k]
	for o in p.over:
		_unmake(i, o)
	var c := Vector3i(p.c.x, w.h_at(p.c.x, p.c.y) + p.up, p.c.y)
	var rot: int = p.rot
	building = true
	origin = Vector3(camps[i].at.x, 0, camps[i].at.y)
	if p.has("to"):   # Balken und Hängebrücke: Lage aus beiden Enden
		var b := Vector3i(p.to.x, w.h_at(p.to.x, p.to.y) + p.up, p.to.y)
		var r: Dictionary = w.span_plan(p.id, c, b, Vector3(0, 900, 0))
		if r.why != "":
			_fail(i, k, p, r.why)
			return
		c = r.cell
		rot = r.rot
	elif p.id == "stairs":
		var e: Dictionary = w.high._stairs(c, rot)
		if e.is_empty():
			_fail(i, k, p, "no wall")
			return
		c = e.cell
		rot = e.rot
	elif p.id == "platform":
		c += w.high.DECK
	if w.structures.has(c):
		_fail(i, k, p, "taken by " + str(w.structures[c].id))
		return
	var s: Node3D
	if p.id in Plan.GUNS:
		s = _gun(i, p, c)
	else:
		var q: bool = w.net_quiet
		var paths: bool = w._paths_dirty
		w.net_quiet = true   # jeder Spieler stellt sie selbst hin
		w.place_structure(p.id, c, rot, 0, "rival")
		w.net_quiet = q
		w._paths_dirty = paths
		s = w.structures.get(c)
		for g in s.get_groups():   # gehört nicht dem Spieler: in keiner seiner Listen
			if g != "span" and not String(g).begins_with("_"):
				s.remove_from_group(g)
		s.add_to_group("rival_built")
		if s.get("inv") != null:   # Lager des Königs: nicht wie ein Spielerlager an alle senden
			for con in s.inv.changed.get_connections():
				if con.callable.get_method() == "_store_dirty":
					s.inv.changed.disconnect(con.callable)
		if p.id == "gate":
			s.collision_layer = 1   # hält hier auch den Spieler auf
		s.set_physics_process(p.id in ["gate", "spikes"])
	building = false
	s.set_meta("rival", i)
	s.set_meta("piece", k)
	w.far_cull(s, 190.0)
	_made[i][k] = s
	if p.id in LOOT:
		_stock_h.erase(i)
	if _ready_once[i]:
		w.upgrade_fx(s.global_position, clampf(sqrt(p.cells.size()), 0.6, 4.0), false)


func _fail(i: int, k: int, p: Dictionary, why: String) -> void:
	building = false
	failed.append([i, k])
	print("rival: %s does not fit at %s: %s" % [p.id, p.c, why])


## Geschütz: schießt selbst auf Spieler (castle_gun.gd), solange der König lebt.
func _gun(i: int, p: Dictionary, c: Vector3i) -> Node3D:
	var g := StaticBody3D.new()
	g.set_script(Gun)
	g.kind = p.id
	g.set_meta("rival", i)
	g.display_name = Game.BLUEPRINTS[p.id].name.get_slice(" (", 0)
	g.position = Vector3(c) + Vector3(0.5, w.top_lift(c + Vector3i.DOWN), 0.5)
	g.rotation.y = p.rot * PI / 2
	w.add_child(g)
	g.setup(w.make_visual(p.id))
	g.manned = not camps[i].dead
	return g


## Altes Stück weg, weil etwas Besseres an seine Stelle kommt.
func _unmake(i: int, k: int) -> void:
	var s = _made[i].get(k)
	_made[i].erase(k)
	if s == null or not is_instance_valid(s) or s.is_queued_for_deletion():
		return
	if s.get("id") != null:
		var q: bool = w.net_quiet
		w.net_quiet = true
		w._on_structure_destroyed(s)
		w.net_quiet = q
	s.queue_free()


## Felder am Boden, um die alle herumlaufen (Tore nicht).
func _recell() -> void:
	cells.clear()
	for i in camps.size():
		_block(_roots[i], Vector3.ZERO, 1.0)
		for n in _roots[i].get_children():
			if n.has_node("StaticBody3D"):
				_block(_roots[i], n.position, 1.0)
		for k in _made[i]:
			if plans[i][k].id != "gate":
				for c in plans[i][k].cells:
					cells[c] = true
	w.nav_obst_t = -99.0
	w.nav_cache.clear()
	w.enemy_nav.clear()


## Gehört dieses Feld zu einem fremden Lager? Dort baut der Spieler nichts, solange der König lebt.
func holds(c: Vector3i) -> bool:
	if building:
		return false
	for q in camps:
		if not q.dead and Vector2(c.x - q.at.x, c.z - q.at.y).length() < SITE_R + 2.0:
			return true
	return false


## Ein Spieler schlägt auf ein Bauwerk ein: Mitspieler sagen, Wachen kommen.
func hit(s: Node, amount: float) -> void:
	var i: int = s.get_meta("rival")
	w.net_send("rhit", [i, s.get_meta("piece", -1), amount])
	_guards(i)


func net_hit(i: int, k: int, amount: float) -> void:
	var s = _made[i].get(k) if i < _made.size() else null
	if s and is_instance_valid(s) and s.hp > 0:
		if s.get("id") != null:
			s.take_damage(amount)
		else:
			s.hp -= amount
			if s.hp <= 0:
				s.destroyed(false)
	_guards(i)


func _guards(i: int) -> void:
	if Net.is_client():
		return
	for e in _folk[i]:
		if is_instance_valid(e) and e.hp > 0 and e.base_kind == "rival_warrior":
			e.alerted = true


## Zerschlagenes merken; am nächsten Tag bauen sie es wieder auf, wenn niemand mehr da ist.
func _losses(i: int) -> void:
	var c: Dictionary = camps[i]
	var n: int = c.gone.size()
	for k in _made[i].keys():
		var s = _made[i][k]
		if not is_instance_valid(s) or s.is_queued_for_deletion() or s.hp <= 0:
			_made[i].erase(k)
			if plans[i][k].until > c.age:
				c.gone.append([k, w.day_count])
			_recell()
	if n == c.gone.size() and not c.dead and n > 0 and w.hour > 7.0 and not _seen(i, 60.0):
		c.gone = c.gone.filter(func(g): return g[1] >= w.day_count)
	if n != c.gone.size():
		_dirty[i] = true
		if not Net.is_client():
			_share(i)


## Nachts Licht in den Fenstern, tagsüber Rauch aus dem Schornstein.
func _lights(i: int) -> void:
	var night: bool = not camps[i].dead and (w.hour > 18.0 or w.hour < 6.5)
	for k in _made[i]:
		if plans[i][k].id in Game.HOUSE_BEDS and is_instance_valid(_made[i][k]):
			_made[i][k].get_node("WinLight").visible = night
			_made[i][k].get_node("Smoke").emitting = not camps[i].dead and _seen(i, 60.0)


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


## Kleidung der Leute in der Farbe des Lagers; Kopf und Hände bleiben (shaders/cloth_tint.gdshader). Je Figurart nur einmal.
static var _cloth := {}      # [Textur, Farbe] -> Material
static var _masked := {}     # Netz -> Netz mit Maske in den Eckpunktfarben


static func dress(model: Node, c: Color, white_only := false) -> void:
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
			sm.set_shader_parameter("white_only", white_only)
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


## Gegenstand in die rechte Hand einer Arbeiterfigur (Ausrichtung wie beim Jungen, siehe worker._hand_fix).
static var _boy := Basis.IDENTITY
static var _boy_ok := false


static func arm(model: Node3D, item: String) -> void:
	var sks := model.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty() or sks[0].find_bone("wrist.R") < 0:
		return
	if item in ["bow", "crossbow"]:
		return   # Schützen: enemy._make_shooter
	_boy_hands()
	var att := BoneAttachment3D.new()
	att.bone_name = "wrist.R"
	sks[0].add_child(att)
	var hold := Node3D.new()
	hold.position = Vector3(0, 0.08, 0.02)
	hold.basis = _rest(sks[0], model).inverse() * _boy
	att.add_child(hold)
	match item:
		"axe": hold.add_child(AnimUtil.item_model("axe", Vector3(0, 0.14, 0), 0.0, PI / 2, 0.8))
		"pickaxe": hold.add_child(AnimUtil.item_model("pickaxe", Vector3(0, 0.14, 0), 0.0, PI / 2, 0.8))
		"sword": hold.add_child(AnimUtil.hand_model("sword_iron"))


static var _boy_l := Basis.IDENTITY


static func _boy_hands() -> void:
	if not _boy_ok:
		var b: Node3D = load("res://assets/models/boy.glb").instantiate()
		var bs: Skeleton3D = b.find_children("*", "Skeleton3D", true, false)[0]
		_boy = _rest(bs, b)
		_boy_l = _rest(bs, b, "wrist.L")
		b.free()
		_boy_ok = true


## Drehung, mit der ein Gegenstand in dieser Hand liegt wie beim Jungen (wrist.R oder wrist.L).
static func hand_fix(sk: Skeleton3D, model: Node, bone: String) -> Basis:
	_boy_hands()
	return _rest(sk, model, bone).inverse() * (_boy if bone == "wrist.R" else _boy_l)


static func _rest(sk: Skeleton3D, root: Node, bone := "wrist.R") -> Basis:
	var t := sk.get_bone_global_rest(sk.find_bone(bone))
	var n: Node = sk
	while n != root and n is Node3D:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t.basis.orthonormalized()


# ---------------------------------------------------------------- Wirtschaft (nur Host)
func _process(delta: float) -> void:
	if w == null or w.player == null or camps.is_empty():
		return
	for i in camps.size():
		_raise(i)
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	for i in camps.size():
		_losses(i)
		_lights(i)
	if Net.is_client() or w.game_over:
		return
	if _hour < 0.0:
		_hour = w.hour
	var dh := fposmod(w.hour - _hour, 24.0)
	_hour = w.hour
	if dh > 3.0:   # Uhr verstellt (Laden): nicht nachrechnen
		dh = 0.0
	for i in camps.size():
		if camps[i].dead:
			continue
		_begin(i)
		_stock(i)
		if Game.has_axe:
			_economy(i, dh)
			_war(i)
		_people(i)


## Betten in allen Häusern, die schon stehen.
func beds(i: int) -> int:
	var n := 0
	for k in plans[i].size():
		if plans[i][k].id in Game.HOUSE_BEDS and _due(i, k):
			n += Game.HOUSE_BEDS[plans[i][k].id]
	return n


## Arbeiter: am ersten Tag einer, am zweiten zwei und so weiter.
func men_cap(i: int) -> int:
	return mini(mini(beds(i), 9), 1 + int(maxf(0.0, camps[i].age)))


func army_cap(i: int) -> int:
	return 0 if camps[i].age < ARMY_AT else maxi(band(), maxi(3, roundi(GARRISON * Game.rule("rv_size"))))


## So viele Krieger kommen je Angriff: an Tag 5 dreizehn, danach jeden Tag einer mehr, mal Regler.
func band() -> int:
	var d: int = w.day_count
	return maxi(1, roundi((minf(8.0 + d, MARCH_MAX) if d >= 5 else d * 2.6) * Game.rule("rv_size")))


## Stunden seit Spielbeginn (für Fristen über Mitternacht hinweg).
func _now() -> float:
	return w.clock() + 30.0   # tags gleich day_count * 24 + hour (so stehen die Fristen im Spielstand)


## Ein Arbeiter wurde erschlagen: kurz darauf kommt ein Drohbrief, dann die Rachewelle.
func _slain(i: int) -> void:
	var c: Dictionary = camps[i]
	c.men = maxi(0, c.men - 1)
	if c.dead or Game.rule("rv_often") <= 0.0:   # Angriffe ganz abgeschaltet: auch keine Rache
		return
	c.slain += 1
	if c.grudge < 0.0 and c.revenge < 0.0:
		c.grudge = _now() + LETTER_AFTER


func revenge_size(i: int) -> int:
	return maxi(1, roundi((band() * 1.5) + mini(camps[i].slain, 6) * Game.rule("rv_size")))


func _revenge(i: int) -> void:
	var c: Dictionary = camps[i]
	if c.grudge >= 0.0 and _now() >= c.grudge:
		c.grudge = -1.0
		c.revenge = _now() + REVENGE_AFTER
		var today: bool = w.hour < MARCH_LAST - REVENGE_AFTER
		if not today:
			c.revenge = maxf(c.revenge, (w.day_count + 1) * 24.0 + 9.0)
		Game.letter_all("This will have consequences", "You have spilled the blood of my people. %s\n\nThey carried axes and baskets, not swords. For this you will pay.\n\nI am calling every man who can hold a weapon. %s they march on your camp from the %s. Count your arrows." % [
				"A man who only did his work is dead." if c.slain == 1 else "%d of my workers are dead." % c.slain, "Today" if today else "Tomorrow", _side(Vector2(c.at))],
			"The " + NAMES[i], CLOTH[i])
	elif c.revenge >= 0.0 and _now() >= c.revenge and w.tax.d.army != w.day_count and w.hour >= 9.0 and w.hour <= MARCH_LAST and not w.wave_near \
			and not _party[i].any(func(e): return e.base_kind == "rival_warrior"):
		var n := revenge_size(i)
		c.revenge = -1.0
		c.slain = 0
		_send(i, n, 1)
		Game.announce_all("The %s takes revenge!" % NAMES[i])
		Game.notify_all("%d warriors are coming from the %s." % [n, _side(Vector2.from_angle(c.sides[0]))])
		Game.notify_all(STYLE[i].say)


## Wie jeder König Krieg führt: want = worauf seine Leute aus sind (raid.gd), from = von wo ("home" geradewegs, "weak" schwächste Seite,
## "both" von zwei Seiten), flee = bei diesem Anteil Gefallener dreht der Rest um (0 = nie)
const STYLE := [
	{"want": "homes", "from": "home", "flee": 0.0, "say": "They want to burn down your houses"},
	{"want": "guns", "from": "weak", "flee": 0.6, "say": "They are after your towers and guns, where your walls are weakest"},
	{"want": "stores", "from": "both", "flee": 0.5, "say": "They come from two sides to empty your storages"},
	{"want": "food", "from": "weak", "flee": 0.7, "say": "They want your food – and they carry it home"},
]


## Truppe losschicken; fehlen Leute im Heer (Rache), kommen Verbündete dazu.
func _send(i: int, n: int, stronger := 0) -> void:
	var c: Dictionary = camps[i]
	var st: Dictionary = STYLE[i]
	var home := Vector2(c.at).angle()
	var weak: float = w.raid.weakest() if st.from == "weak" else -1.0
	c.sent = n
	c.sides = [home if weak < 0.0 else weak]
	if st.from == "both" and n >= 4:
		c.sides.append(home + PI * 0.75)
	for k in n:
		var a: float = c.sides[k % c.sides.size()]
		var e := _march(i, role(i, k), k)
		if absf(angle_difference(a, home)) > 0.2:   # im Bogen ums Dorf gezogen
			e.global_position = w._edge_pos(a + randf_range(-0.12, 0.12))
		if k % 5 == 2 and c.waves > 0:   # ab dem zweiten Angriff haben sie Reiter dabei
			e.set_mount([0, 1, 4, 2][i % 4])
		w.raid.send(e, st.want, 0)   # alle Nahkämpfer; die Schützen halten ihnen den Rücken frei
		if stronger > 0:
			e.set_level(1 + c.waves / 3 + stronger)
		e.killed.connect(func(_e): w.diplo.slew(i))
		_party[i].append(e)
	c.army = maxi(0, c.army - n)
	c.waves += 1
	c.last = w.day_count
	c.next = w.day_count + maxi(1, roundi(ATTACK_EVERY / Game.rule("rv_often"))) + (1 if w.tax.protects() else 0)


## Vertrag unterschrieben: wer unterwegs ist, kehrt um; Groll ist vergessen, der nächste Kundschafter kommt erst nach einem Bruch.
func stand_down(i: int) -> void:
	var c: Dictionary = camps[i]
	c.merge({"scout": 0, "scout_day": w.day_count + 1, "grudge": -1.0, "revenge": -1.0, "slain": 0}, true)
	for e in _party[i]:
		if is_instance_valid(e):
			e.set_meta("back", true)
			e.set_meta("spy", 99.0)
	_share(i)


func ready_to_attack(i: int) -> bool:
	var c: Dictionary = camps[i]
	return not c.dead and w.diplo.hostile(i) and c.scout == 2 and w.day_count >= c.next and c.army >= band()


## Wert eines Bauwerks nach seinen Kosten: zehn Stachelspieße sind so viel wie eine Steinmauer, nicht wie zehn.
const WORTH := {"wood": 1.0, "stick": 0.3, "pebble": 0.2, "stone": 1.3, "stone_brick": 3.0, "beam": 4.0, "nail": 0.5, "iron": 5.0}
static var _worth := {}


static func worth(id: String) -> float:
	if not _worth.has(id):
		var cost: Dictionary = Game.BLUEPRINTS.get(id, {}).get("cost", {})
		var s := 0.0
		for k in cost:
			s += cost[k] * WORTH.get(k, 2.0)
		_worth[id] = s
	return _worth[id]


## Wie weit wäre der Spieler im Bauplan? Bautag, an dem das Lager gleich viel Wert verbaut hat.
var _ladder := []   # Wert des Lagers an Bautag 0, 1, 2 …


func player_age() -> float:
	if _ladder.is_empty():
		for d in 10:
			var v := 0.0
			for p in plans[0]:
				if p.d <= d and p.until > d:
					v += worth(p.id)
			_ladder.append(v)
	var own := 0.0
	for s in get_tree().get_nodes_in_group("structures"):
		own += worth(s.id)
	for d in range(1, _ladder.size()):
		if own < _ladder[d]:
			return d - 1.0 + clampf((own - _ladder[d - 1]) / maxf(1.0, _ladder[d] - _ladder[d - 1]), 0.0, 1.0)
	return _ladder.size() - 1.0


## Bautage je Spieltag. Die ersten drei Tage (Palisaden, Ring, erste Steinmauer) nach Plan, danach im Tempo des Spielers:
## liegt er vorn, zieht das Lager nach, liegt er zurück, geht es nur langsam weiter.
func pace(i: int) -> float:
	var f := Game.rule("rv_grow")   # Regler: so weit wie der Spieler, mal f
	var ahead: float = player_age() * f - camps[i].age
	return clampf(0.7 + ahead * 0.8, 0.9 * f if camps[i].age < 3.0 else 0.2, 1.4 * f) * (1.0 if i == 0 else 0.92)


## Neues Lager: steht gleich auf mittlerem Stand, mit Arbeitern und Wachen; der Spieler kann es am Anfang nicht einfach überrennen.
## Spielstand von früher ohne Lager: holt auf.
func _begin(i: int) -> void:
	var c: Dictionary = camps[i]
	if c.age >= 0.0:
		return
	if w.day_count <= 1:
		c.age = START_AGE * clampf(Game.rule("rv_grow"), 0.85, 1.2) - (0.12 if i == 1 else 0.0)
		c.men = men_cap(i)
		c.army = army_cap(i)
		c.wood = 60.0
		c.stone = 30.0
	else:
		c.age = minf(w.day_count - 1.0, maxf(3.0, player_age()))
	_dirty[i] = true
	_share(i)


func _economy(i: int, dh: float) -> void:
	var c: Dictionary = camps[i]
	var rate := 1.0 if i == 0 else 0.75   # das zweite Lager ist langsamer: nicht beide greifen gleichzeitig an
	if w.hour >= 6.0 and w.hour < 20.0:
		var miners: int = c.men / 3
		c.wood = minf(400.0, c.wood + (c.men - miners) * 2.4 * rate * dh)
		c.stone = minf(200.0, c.stone + (miners * 2.0 + 0.3) * rate * dh)
		c.age += dh / 14.0 * pace(i) * clampf((c.men + 1) / float(maxi(1, men_cap(i))), 0.4, 1.0)   # ohne Arbeiter geht wenig voran
	var n := 0
	while n < plans[i].size() and plans[i][n].d <= c.age:
		n += 1
	if n != _upto[i]:
		_upto[i] = n
		_dirty[i] = true
		_share(i)
	if c.men < men_cap(i):   # neue Leute ziehen zu
		c.grow += dh * rate
		if c.grow >= 5.0:
			c.grow = 0.0
			c.men += 1
	if c.army < army_cap(i) and c.wood >= 4.0 and _party[i].is_empty():
		c.drill += dh * rate * army_cap(i) / 24.0   # in einem Tag ist das ganze Heer wieder da
		if c.drill >= 1.0:
			c.drill = 0.0
			c.wood -= 4.0
			c.army += 1


# ---------------------------------------------------------------- Kundschafter und Angriffe
func _war(i: int) -> void:
	var c: Dictionary = camps[i]
	_party[i] = _party[i].filter(func(e): return is_instance_valid(e) and e.hp > 0 and not e.is_queued_for_deletion())
	if w.hour >= MARCH_HOME or w.hour < 6.0:   # Abend: umkehren, vor der Mitternachtswelle ist jeder weg
		for e in _party[i]:
			if e.base_kind == "rival_warrior" and not e.has_meta("back"):
				e.set_meta("back", true)
				if e == _party[i][0]:
					Game.notify_all("The warriors of the %s are marching home." % NAMES[i])
			if Vector2(e.global_position.x, e.global_position.z).length() > 100.0 or w.hour < 6.0 or w.hour >= 23.0 \
					or (w.hour >= 20.0 and not _close(e.global_position, 30.0)):
				if e.base_kind == "rival_warrior":
					c.army = mini(c.army + 1, maxi(c.army, army_cap(i)))   # Verbündete der Rachewelle bleiben nicht
				else:
					c.scout = 0
				e.queue_free()
		_revenge(i)   # Drohbrief auch nachts
		return
	_withdraw(i)
	_revenge(i)
	if not w.diplo.hostile(i):   # Vertrag, zufrieden, oder Osric hält seinen Liebling zurück
		return
	if Game.rule("rv_often") <= 0.0 or c.age < WAR_AT or w.day_count < WAR_DAY or _seen(i, 95.0):   # solange ein Spieler am Lager ist, bleibt die Truppe zur Verteidigung da
		return
	if w.hour < 9.0 or w.hour > MARCH_LAST or not _party[i].is_empty() or w.wave_near:   # Reste der Nachtwelle am Lager: warten
		return
	if c.scout < 2 and w.day_count >= c.scout_day:
		for k in camps.size():   # nie zwei Kundschafter zugleich, auch nicht am selben Tag
			if k != i and (camps[k].get("spied", -1) == w.day_count or _party[k].any(func(e): return is_instance_valid(e) and e.base_kind == "rival_scout")):
				return
		c.scout = 1
		c.spied = w.day_count
		var s = _march(i, "scout", 0)
		s.killed.connect(func(_e):
			c.scout = 0   # er kommt nicht zurück: das Lager wartet und schickt später den nächsten
			c.scout_day = w.day_count + 2
			if not c.dead:
				Game.announce_all("The scout of the %s is dead – he will not report home." % NAMES[i]))
		_party[i].append(s)
		Game.announce_all("A scout of the %s is spying on your camp!" % NAMES[i])
		Game.notify_all("Stop him before he gets away – then the attack comes later.")
		Game.letter_all("A spy at our camp", "Keep your voice down when you read this!\n\nI saw a scout of the %s in the %s. He circles our camp and counts our walls.\n\nCatch him before he runs home. If he gets away, an attack will follow." % [NAMES[i], _side(Vector2(camps[i].at))],
			"The Boy, on lookout", Color(0.5, 0.36, 0.16))
	elif ready_to_attack(i) and not _busy(i) and not _calm_day():
		var n := mini(c.army, band())
		_send(i, n)
		Game.announce_all("Warriors of the %s attack!" % NAMES[i])
		Game.notify_all("%s coming from the %s." % ["A warrior is" if n == 1 else "%d warriors are" % n, _side(Vector2.from_angle(c.sides[0]))])
		Game.notify_all(STYLE[i].say)


## Tagsüber: Zu viele gefallen? Dann bläst der König zum Rückzug. Wer weit genug weg ist, ist entkommen, samt Beute.
func _withdraw(i: int) -> void:
	var c: Dictionary = camps[i]
	var men: Array = _party[i].filter(func(e): return is_instance_valid(e) and e.hp > 0 and e.base_kind == "rival_warrior")
	if men.is_empty():
		return
	var beaten: bool = STYLE[i].flee > 0.0 and men.size() <= c.get("sent", 0) * (1.0 - STYLE[i].flee)
	var done: bool = c.get("looted", -1) == w.day_count and men.all(func(e): return e.raid == "")   # Beute ist unterwegs: die Schützen gehen mit
	if (beaten or done) and men.any(func(e): return not e.has_meta("back")):
		for e in men:
			e.set_meta("back", true)
			e.provoked = 0.0
		if beaten:
			Game.announce_all("The warriors of the %s are fleeing!" % NAMES[i])
	var stolen := 0
	for e in men:
		if e.has_meta("back") and Vector2(e.global_position.x, e.global_position.z).length() > 100.0:
			for n in e.get_meta("bag", {}).values():
				stolen += n
				c.looted = w.day_count
			c.army += 1
			_party[i].erase(e)
			e.queue_free()
	if stolen > 0:
		c.wood = minf(400.0, c.wood + stolen)
		Game.notify_all("Raiders of the %s got away with %d of your goods" % [NAMES[i], stolen])


## Ruhetag? Überfälle am Tag fallen nie auf den Besuch oder die Strafe des Königs (tax.gd), nie auf den Tag vor einer Bossnacht oder der
## letzten Nacht, und zwischen zwei Überfällen liegt Zeit zum Bauen und Erkunden: ein Tag (Fortgeschritten), sonst zwei; auf Schwer ist jeder dritte Tag frei.
func _calm_day() -> bool:
	if w.tax.busy() or w.story.finale != "" or w.boss_wave(w.wave + 1):
		return true
	var often := Game.rule("rv_often")
	if often > 1.0:
		return w.day_count % 3 == 0
	return w.day_count - last_raid() < (2 if often == 1.0 else 3)


## Tag des letzten Überfalls, egal von wem (auch der Straftrupp des Königs zählt).
func last_raid() -> int:
	var d: int = w.tax.d.raid
	for c in camps:
		d = maxi(d, c.get("last", -9))
	return d


## Sind gerade Krieger der fremden Könige unterwegs?
func marching() -> bool:
	return _party.any(func(p): return p.any(func(e): return is_instance_valid(e) and e.hp > 0 and e.base_kind == "rival_warrior"))


## Hat das andere Lager gerade Leute unterwegs oder heute schon angegriffen? Nie beide am selben Tag.
func _busy(i: int) -> bool:
	for k in camps.size():
		if k != i and not camps[k].dead and (_party[k].any(func(e): return is_instance_valid(e) and e.base_kind == "rival_warrior") or camps[k].get("last", -1) == w.day_count):
			return true
		if k != i and ready_to_attack(k) and camps[k].next < camps[i].next and not _seen(k, 95.0):   # der andere wartet schon länger
			return true
	return false


func _side(d: Vector2) -> String:
	return ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"][posmod(roundi(d.angle() / (PI / 4)), 8)]


## Einen Mann auf den Weg schicken: er taucht wie die Wellen gut 100 m vor dem Lager auf, aus Richtung seiner Heimat.
func _march(i: int, what: String, k: int) -> Node:
	var d := Vector2(camps[i].at).normalized()
	var p := d * (104.0 + k / 8 * 1.8) + d.orthogonal() * (k % 8 - 3.5) * 1.6   # Reihen zu acht
	var e = w._spawn_enemy("r%d_%s" % [i, what], Vector3(p.x, w.ground_y(p.x, p.y) + 0.5, p.y))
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
	if not _seen(i, NEAR) or not _ready_once[i]:
		return
	var n := {"king": 0, "worker": 0, "miner": 0, "warrior": 0, "archer": 0, "xbow": 0}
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
	var guards: int = n.warrior + n.archer + n.xbow
	if guards < mini(c.army, GUARDS_MAX):
		_folk_add(i, role(i, guards))


func _folk_add(i: int, what: String, at := Vector3.INF) -> Node:
	if at == Vector3.INF:
		var a: float = _folk[i].size() * 2.4   # verteilt ums Feuer, nicht aufeinander
		at = _roots[i].position + Vector3(cos(a), 0, sin(a)) * 3.4
	var e = w._spawn_enemy("r%d_%s" % [i, what], at + Vector3.UP * (0.0 if what == "king" else 0.4))
	e.guard = true
	e.home = at if what == "king" else _roots[i].position
	e.aggro_range = (17.0 if what == "warrior" else 24.0) if what in SOLDIERS else 0.0   # Arbeiter und König wehren sich erst, wenn man sie angreift
	e.set_level(1 + (camps[i].waves / 3 if what in SOLDIERS else 0))
	e.set_meta("rival", i)
	e.set_meta("job", what)
	if what == "worker" or what == "miner":
		e.killed.connect(func(_e): _slain(i))
	elif what in SOLDIERS:
		e.killed.connect(func(_e): camps[i].army = maxi(0, camps[i].army - 1))
	for o in _folk[i]:   # am engen Tor schieben sie sich sonst aufeinander
		if is_instance_valid(o):
			e.add_collision_exception_with(o)
			o.add_collision_exception_with(e)
	_folk[i].append(e)
	return e


const SOLDIERS := ["warrior", "archer", "xbow"]
## Reihe der Truppe: von fünf Mann zwei Bogenschützen und einer mit Armbrust (die erst, wenn die Armbrusttürme stehen).
const ROLES := ["warrior", "archer", "warrior", "xbow", "archer"]


func role(i: int, k: int) -> String:
	var r: String = ROLES[k % ROLES.size()]
	return "archer" if r == "xbow" and camps[i].age < 4.0 else r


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
	if e.has_meta("back"):   # Angriff vorbei: heim
		var h := Vector2(camps[i].at).normalized() * 112.0
		var me2 := Vector2(e.global_position.x, e.global_position.z)
		if me2.length() > 20.0 and absf(me2.angle_to(h)) > 1.2:   # auf der anderen Seite: nicht mitten durchs Dorf nach Hause
			h = me2.normalized() * 112.0
		return Vector3(h.x, w.ground_y(h.x, h.y), h.y)
	var root: Vector3 = _roots[i].position
	if not e.has_meta("slot"):
		e.set_meta("slot", _folk[i].find(e) % 12)
	var slot: int = e.get_meta("slot")
	var ring := Vector3(cos(slot * TAU / 12.0), 0, sin(slot * TAU / 12.0))
	if e.base_kind == "rival_warrior" and e.get_meta("job") != "warrior":   # Schützen: weiter draußen vor dem Tor, freie Sicht
		return root + _local(i, R + 5.5, (slot % 6 - 2.5) * 2.2)
	if e.base_kind == "rival_warrior":   # Wache: links und rechts vor dem Tor und um das Feuer
		return root + (_local(i, R + 3.0 + slot / 4 * 1.6, 2.0 if slot % 4 == 0 else -2.0) if slot % 2 == 0 else ring * 3.9)
	var rest := root + ring * 3.5
	if w.hour < 6.0 or w.hour >= 20.0:
		return rest
	var at: Vector3 = e.get_meta("spot", Vector3.INF)
	if at == Vector3.INF:
		at = _work_spot(e, i, rest)
		e.set_meta("spot", at)
	if Vector2(at.x - e.global_position.x, at.z - e.global_position.z).length() > 1.3:
		e.set_meta("late", e.get_meta("late", 0.0) + delta)
		if e.get_meta("late") > 100.0:   # kommt nicht hin: etwas anderes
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
	var crew: Array = _folk[i].filter(func(o): return is_instance_valid(o) and o.get_meta("job") == "worker")
	if not crew.is_empty() and e == crew[0]:
		for p in plans[i]:   # einer baut mit: am nächsten Stück, das gleich fertig wird
			if p.d > c.age:
				if p.d < c.age + 0.12 and p.up == 0:
					e.set_meta("hits", 5)
					var v := Vector3(p.c.x + 0.5 - root.x, 0, p.c.y + 0.5 - root.z)
					var far: float = 1.4 + (sqrt(p.cells.size()) * 0.9 if p.cells.size() > 1 else 0.0)
					return root + v - v.normalized() * far
				break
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
	elif me.length() > 106.0 and w.diplo.peace(i):   # Vertrag, während er unterwegs war
		e.queue_free()
		q = me
	elif me.length() > 106.0:
		camps[i].scout = 2
		camps[i].next = w.day_count + 1
		Game.notify_all("The scout of the %s got away. Expect an attack." % NAMES[i])
		var n := maxi(1, mini(band(), army_cap(i)))
		Game.letter_all("A great attack" if camps[i].waves >= 2 else "My warriors are coming", "So this is your camp. My scout has told me everything about your walls.\n\nFrom tomorrow on, expect my warriors: %s%s, marching from the %s.\n\nOpen your gate, or we will break it." % ["one man" if n == 1 else "%d men" % n, ", more than ever before" if camps[i].waves >= 2 else "", _side(Vector2(camps[i].at))],
			"The " + NAMES[i], CLOTH[i])
		e.set_physics_process(false)
		e.queue_free()
		q = me
	e.set_meta("spy", spy)
	return Vector3(q.x, w.ground_y(q.x, q.y), q.y)


# ---------------------------------------------------------------- Lager plündern
const LOOT := ["storage", "food_storage", "ammo_depot"]
const REFILL := 48.0   # Stunden, bis ein geplündertes Lager wieder voll ist (solange der König lebt)
## Was in den Lagern liegt, je nach Tag: [ab Tag, {Lager: [[Gegenstand, von, bis], …]}]. Später voller und wertvoller.
const LOOT_DAYS := [
	[1, {"storage": [["wood", 10, 18], ["stone", 6, 12], ["stick", 6, 10], ["gold", 4, 10]],
		"food_storage": [["bread", 1, 3], ["cooked_meat", 1, 3], ["wheat", 3, 6]],
		"ammo_depot": [["arrow", 6, 12]]}],
	[4, {"storage": [["wood", 18, 30], ["stone", 12, 22], ["plank", 6, 12], ["nail", 6, 12], ["iron", 2, 4], ["gold", 10, 20]],
		"food_storage": [["bread", 3, 5], ["cooked_meat", 2, 4], ["carrot", 3, 6], ["wheat", 5, 9]],
		"ammo_depot": [["arrow", 12, 20], ["feather_arrow", 4, 8]]}],
	[7, {"storage": [["stone_brick", 8, 16], ["plank", 10, 18], ["iron", 4, 8], ["copper_bar", 2, 4], ["nail", 10, 18], ["gold", 20, 40]],
		"food_storage": [["bread", 4, 7], ["cooked_meat", 4, 6], ["baked_potato", 3, 5], ["wheat", 8, 12]],
		"ammo_depot": [["arrow", 16, 26], ["feather_arrow", 10, 16], ["stone_ball", 4, 8]]}],
	[10, {"storage": [["stone_brick", 14, 24], ["iron", 8, 12], ["silver_bar", 1, 3], ["beam", 2, 4], ["copper_bar", 4, 6], ["gold", 40, 80]],
		"food_storage": [["bread", 6, 9], ["cooked_meat", 5, 8], ["baked_potato", 4, 6], ["mushroom", 3, 6]],
		"ammo_depot": [["feather_arrow", 16, 24], ["silver_arrow", 2, 5], ["stone_ball", 8, 12]]}],
]


## Wie voll ein Lager gerade ist (0 = eben geplündert, 1 = voll).
func stock(i: int, k: int) -> float:
	var c: Dictionary = camps[i]
	var last: float = c.get("loot", {}).get(str(k), -1.0e9)
	var now := minf(_now(), c.get("fell", 1.0e9))   # gefallenes Lager füllt sich nicht mehr
	return clampf((now - last) / REFILL, 0.0, 1.0)


## Inhalt eines Lagers: Beutepool des Tages, mal wie voll es ist. Eigener Zufall: bei allen Mitspielern gleich.
func loot(i: int, k: int) -> Dictionary:
	var pool: Dictionary = {}
	for e in LOOT_DAYS:
		if w.day_count >= e[0]:
			pool = e[1]
	var r := RandomNumberGenerator.new()
	r.seed = hash([w.world_seed, i, k, camps[i].get("loot_n", 0)])
	var f := stock(i, k)
	var out := {}
	for e in pool.get(plans[i][k].id, []):
		var n := roundi(r.randi_range(e[1], e[2]) * f)
		if e[0] == "gold":
			n = roundi(n * Game.rule("gold"))
		if n > 0:
			out[e[0]] = n
	return out


func loot_prompt(s: Node) -> String:
	var i: int = s.get_meta("rival")
	var f := stock(i, s.get_meta("piece"))
	var nm: String = Game.BLUEPRINTS[s.id].name.get_slice(" (", 0)
	return "[E] Plunder %s  (%s)" % [nm, "empty" if f < 0.05 else ("almost empty" if f < 0.35 else ("half full" if f < 0.75 else "full"))]


## Spieler plündert ein Lager: Beute springt heraus, die Wachen kommen.
func plunder(s: Node) -> void:
	var i: int = s.get_meta("rival")
	var k: int = s.get_meta("piece")
	if w.diplo.peace(i):
		Game.notify("You have a treaty with the %s. Declare war first (J)" % NAMES[i])
		return
	var got := loot(i, k)
	if got.is_empty():
		Game.notify("Nothing left – it fills up again over the next days" if not camps[i].dead else "Nothing left")
		return
	w.drop_items(s.global_position + Vector3.UP * 1.2, got)
	Sfx.play("ui_open", s.global_position + Vector3.UP, -4.0)
	took(i, k, _now())
	w.net_send("rloot", [i, k, _now()])
	if not Net.is_client():
		_guards(i)


func took(i: int, k: int, at: float) -> void:
	var c: Dictionary = camps[i]
	if not c.has("loot"):
		c.loot = {}
	c.loot[str(k)] = at
	c.loot_n = c.get("loot_n", 0) + 1
	_stock(i, true)
	if not Net.is_client():
		_guards(i)
		_share(i)


## Stapel in den Lagern zeigen, wie voll sie sind (nur zum Ansehen; geplündert wird über loot()).
var _stock_h := {}


func _stock(i: int, now := false) -> void:
	if not now and _stock_h.get(i, -1) == int(_now()):
		return
	_stock_h[i] = int(_now())
	for k in _made[i]:
		var s = _made[i][k]
		if not is_instance_valid(s) or not plans[i][k].id in LOOT or s.get("inv") == null:
			continue
		var inv = s.inv
		for id in inv.contents():
			inv.take(id, inv.count(id))
		var got := loot(i, k)
		got.erase("gold")
		if got.is_empty():
			continue
		var per: int = roundi(stock(i, k) * 0.85 * inv.size() * inv.stack_max("wood") / got.size())
		for id in got:
			inv.add(id, per)


# ---------------------------------------------------------------- Ende eines Lagers
func fall(i: int) -> void:
	if camps[i].dead:
		return
	camps[i].dead = true
	camps[i].fell = _now()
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
	if i in [w.diplo.loved(), w.diplo.hated()]:
		w.tax.rival_fell(NAMES[i], i == w.diplo.loved())
	w.diplo.fell(i)


## Erloschenes Feuer, auf der Karte grau.
func _ruin(i: int) -> void:
	_lm(i).cleared = true
	for k in _made[i]:
		if is_instance_valid(_made[i][k]) and _made[i][k].is_in_group("foe_guns"):
			_made[i][k].manned = false
	for n in _roots[i].get_children():
		if n is OmniLight3D or n is CPUParticles3D or n.has_meta("far_view") or n is AudioStreamPlayer3D:
			n.queue_free()
