extends StaticBody3D
## Sklavenhändler (verkauft Arbeiter) mit Marktstand, an Seiten und Rückseite verschalt. Erscheint, wenn der alte Mann alles
## gelehrt hat. Verkauft Arbeiter und Baupläne gegen Gold.

const AnimUtil := preload("res://scripts/anim_util.gd")
const NAMES := ["Hagen", "Berthold", "Gunda", "Ida", "Otto", "Wigand", "Hilde", "Ruprecht", "Adela", "Konrad",
	"Mechthild", "Eberhard", "Liutgard", "Gisbert", "Walburga", "Ansgar", "Frieda", "Bruno", "Irmgard", "Lambert",
	"Adalbert", "Agnes", "Albrecht", "Alheid", "Arnulf", "Bertha", "Burkhard", "Clothilde", "Dietrich", "Dietlinde",
	"Egbert", "Elsbeth", "Engelbert", "Erna", "Folkmar", "Gerlinde", "Gernot", "Gertrud", "Giselher", "Hadwig",
	"Hartmut", "Hedwig", "Heribert", "Hiltrud", "Hubert", "Imma", "Isegrim", "Jutta", "Kunigunde", "Kuno",
	"Leopold", "Luitpold", "Mathilde", "Meinhard", "Notburga", "Oda", "Ortwin", "Radegund", "Reinhold", "Richardis",
	"Rotraut", "Sieghard", "Sigrun", "Swanhild", "Tankred", "Theoderich", "Udo", "Ulrike", "Volker", "Waltraud",
	"Wendelin", "Wilburg", "Wolfram", "Yrsa", "Zeno", "Kriemhild", "Gunther", "Ute", "Rüdiger", "Hildegard"]
const STAT_KEYS := ["accuracy", "speed", "wood", "stone", "farm", "fish", "cook", "fight", "craft"]
const STAT_NAMES := {"accuracy": "Accuracy", "speed": "Speed", "wood": "Wood", "stone": "Stone", "farm": "Farming", "fish": "Fishing", "cook": "Cooking", "fight": "Combat", "craft": "Crafting"}
const WOOD := Color(0.45, 0.3, 0.15)
const OFFER_COUNT := 6
const RESTOCK_TIME := 180.0   # alle 3 Minuten neue Arbeiter
const COUNTER_Y := 0.88   # Höhe der Tischplatte (im Stand)

## Kein Marktstand mehr: der Händler sitzt bei den anderen am Lagerfeuer, hat Leben wie sie,
## und fällt er, ist das Spiel verloren (Stand bleibt hinter USE_STALL erhalten).
const USE_STALL := false
signal died(npc: Node)
var npc_name := "Slave Trader"
var max_hp := 100.0
var hp := 100.0
var name_label: Label3D
var last_alert := -10000

var offers: Array = []
var lantern: OmniLight3D
var t := 0.0
var restock_t := RESTOCK_TIME
var hud: Node   # HUD des Spielers, der zuletzt den Laden geöffnet hat


## Vorne (+Z) ist die Kundenseite mit der Theke, der Händler steht dahinter.
func _ready() -> void:
	var dz := 0.0 if USE_STALL else 0.6   # ohne Stand: Hocker und Figur in die Mitte des Körpers
	if USE_STALL:
		# Stand: Modell mit Theke vorn, Regalen, Bretterwänden und gestreiftem Dach (Schild "Arbeiter zu verkaufen")
		add_child(load("res://assets/models/market_stall.glb").instantiate())
		# Laterne am Pfosten
		add_child(_box(Vector3(0.14, 0.2, 0.14), Color(1.0, 0.75, 0.35), Vector3(1.1, 1.75, 0.75)))
		lantern = OmniLight3D.new()
		lantern.light_color = Color(1.0, 0.75, 0.4)
		lantern.light_energy = 1.2
		lantern.omni_range = 5.0
		lantern.position = Vector3(1.1, 1.75, 0.75)
		add_child(lantern)
	else:
		add_to_group("inhabitants")   # wird wie die anderen Bewohner angegriffen und verteidigt
	# Der Händler: sitzt mit Hut, Umhang und Tasche auf einem hohen Hocker (am Feuer: Baumstumpf wie der alte Mann)
	if USE_STALL:
		add_child(_cyl(0.2, 0.22, 0.75, WOOD.darkened(0.15), Vector3(0, 0.375, -0.6 + dz)))   # Hocker
	else:
		add_child(_elder_stump())
	var figure := Node3D.new()
	figure.position = Vector3(0, 0.28, -0.42 + dz) if USE_STALL else Vector3(0, STUMP_SEAT - 0.47, -0.25)
	add_child(figure)
	var model: Node3D = load("res://assets/models/black_market.glb").instantiate()
	figure.add_child(model)
	if USE_STALL:
		_cut_below(model, COUNTER_Y)   # was im Tresen steckt (Schoß, Beine), wegschneiden
	AnimUtil.setup(model)
	var label := Label3D.new()
	label.text = "Slave Trader"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.pixel_size = 0.004
	label.outline_size = 10
	label.no_depth_test = true   # Namensschild wie bei den anderen am Feuer (weiß, immer sichtbar)
	label.position.y = 2.95 if USE_STALL else 2.25
	add_child(label)
	name_label = label
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 1.9, 1.65) if USE_STALL else Vector3(0.9, 1.7, 0.9)
	cs.shape = box
	cs.position = Vector3(0, 0.95, 0.1) if USE_STALL else Vector3(0, 0.85, 0)
	add_child(cs)
	for i in _offer_count():
		offers.append(make_offer(i == 0))   # immer ein günstiger Lehrling dabei


## Je größer das Lager, desto mehr Arbeiter bietet er an.
func _offer_count() -> int:
	return OFFER_COUNT + (Game.camp_level - 1) * 2


func _process(delta: float) -> void:
	t += delta
	if lantern:
		lantern.light_energy = 1.1 + sin(t * 7.0) * 0.08 + sin(t * 2.3) * 0.06   # flackert
	if is_alive() and hp < max_hp:   # 1 Leben pro Minute wie die anderen Bewohner
		var before := ceili(hp)
		hp = minf(max_hp, hp + delta / 60.0)
		if ceili(hp) != before:
			_update_label()
	restock_t -= delta
	if restock_t <= 0.0:
		restock()


## Alle Angebote durch neue Arbeiter ersetzen; ein offenes Fenster zeigt sie gleich.
func restock() -> void:
	restock_t = RESTOCK_TIME
	offers.clear()
	for i in _offer_count():
		offers.append(make_offer(i == 0))   # immer ein günstiger Lehrling dabei
	if is_instance_valid(hud) and hud.shop_panel and hud.shop_panel.visible and hud.shop_merchant == self:
		hud._refresh_shop()


## Ein Arbeiter-Angebot mit zufälligen Werten (1-10), einer Stärke und Preis.
## cheap: ein Lehrling mit schwachen Werten (günstig, damit der erste Arbeiter früh drin ist).
func make_offer(cheap := false) -> Dictionary:
	var stats := {}
	for k in STAT_KEYS:
		stats[k] = randi_range(1, 3) if cheap else randi_range(1, 6)
	var best: String = STAT_KEYS[randi() % STAT_KEYS.size()]
	stats[best] = mini(10, stats[best] + (randi_range(2, 3) if cheap else randi_range(3, 5)))
	for i in (Game.camp_level - 1) * 2:   # größeres Lager: bessere Leute
		var k: String = STAT_KEYS[randi() % STAT_KEYS.size()]
		stats[k] = mini(10, stats[k] + 1)
	var total := 0
	for k in stats:
		total += stats[k]
	# ca. 45-55 Gold für Lehrlinge, 65-100 für gewöhnliche, gute Spezialisten mehr
	return {"name": _free_name(), "stats": stats, "price": roundi((20 + total + stats[best] * 3) * 1.5)}


## Ein Name, den kein Arbeiter und kein anderes Angebot trägt.
func _free_name() -> String:
	var used := {}
	for w in get_tree().get_nodes_in_group("workers"):
		used[w.worker_name] = true
	for o in offers:
		used[o.name] = true
	var free := NAMES.filter(func(n): return not used.has(n))
	if free.is_empty():
		return "%s %d" % [NAMES[randi() % NAMES.size()], used.size() + 1]
	return free[randi() % free.size()]


func get_prompt() -> String:
	return "[E] Buy workers from the slave trader"


func is_alive() -> bool:
	return hp > 0


func _update_label() -> void:
	name_label.text = npc_name + ("\n♥ %d" % maxi(0, ceili(hp)) if hp < max_hp else "")
	name_label.modulate = Color(1, 0.4, 0.4) if hp < max_hp * 0.35 else Color.WHITE


## Wie die Bewohner (npc.gd): fällt er, ist das Spiel verloren (world._on_inhabitant_died).
func take_damage(amount: float, _from := Vector3.INF) -> void:
	if not is_alive() or USE_STALL:
		return
	hp -= amount
	_update_label()
	var now := Time.get_ticks_msec()
	if hp > 0 and now - last_alert > 5000:
		last_alert = now
		Game.alert_all("⚠ %s is under attack!" % npc_name)
	if hp <= 0:
		Game.say("%s has fallen!" % npc_name)
		var tw := create_tween()
		tw.tween_property(self, "rotation:x", -PI / 2, 0.6)
		collision_layer = 0
		died.emit(self)


func interact(p: Node) -> void:
	if not is_alive():
		return
	Game.say("Slave trader: Greetings! Strong farmhands and diligent maids, freshly recruited – and a few fine blueprints. All for good gold.")
	hud = p.hud
	p.hud.open_shop(self)


## Baupläne für Geschütze, die man noch nicht hat.
const PLANS := {}   # Baupläne gibt es nur beim alten Mann, beim Jungen und in Truhen


func plan_offers() -> Array:
	var out := []
	for id in PLANS:
		if id not in Game.blueprints:
			out.append({"id": id, "price": PLANS[id]})
	return out


func buy_plan(id: String) -> bool:
	if Game.money < PLANS[id] or id in Game.blueprints:
		return false
	Game.add_money(-PLANS[id])
	Game.unlock_blueprint(id)
	Game.announce("New blueprint: %s" % Game.BLUEPRINTS[id].name)
	return true


## Kaufen: gibt true zurück, wenn genug Gold da war.
func buy(i: int) -> bool:
	var o: Dictionary = offers[i]
	if Game.money < o.price:
		return false
	if get_parent().free_huts() <= 0:
		Game.notify("No free house")
		return false
	if Net.is_client():   # der Host stellt ihn ein und zahlt aus der gemeinsamen Kasse
		Net.send("buyw", [o.name, o.stats, o.price])
		offers[i] = make_offer()
		return true
	Game.add_money(-o.price)
	get_parent().hire_worker(o.name, o.stats)
	offers[i] = make_offer()
	return true


func _apply(mi: MeshInstance3D, c: Color, pos: Vector3) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	mi.material_override = m
	mi.position = pos
	return mi


func _box(size: Vector3, c: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	return _apply(mi, c, pos)


func _cyl(top: float, bottom: float, h: float, c: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = 10
	mi.mesh = cm
	return _apply(mi, c, pos)


func _sphere(r: float, c: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2
	sm.radial_segments = 10
	sm.rings = 5
	mi.mesh = sm
	return _apply(mi, c, pos)


const STUMP_SEAT := 0.42   # Sitzhöhe des Baumstumpfs


## Der Baumstumpf aus dem Modell des alten Mannes (nur die Dreiecke im Kasten um den Stumpf).
func _elder_stump() -> Node3D:
	var src: Node3D = load("res://assets/models/elder.glb").instantiate()
	add_child(src)
	for mi in src.find_children("*", "MeshInstance3D", true, false):
		var am := mi.mesh as ArrayMesh
		var xf: Transform3D = src.global_transform.affine_inverse() * mi.global_transform
		var out := ArrayMesh.new()
		for si in am.get_surface_count():
			var arr := am.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vs.size()))
			var keep := PackedInt32Array()
			for t in range(0, idx.size(), 3):
				var inside := true
				for k in 3:
					var v: Vector3 = xf * vs[idx[t + k]]
					if v.y > STUMP_SEAT or absf(v.x) > 0.45 or v.z < -0.6 or v.z > STUMP_FRONT:
						inside = false
				if inside:
					keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
			arr[Mesh.ARRAY_INDEX] = keep
			for bk in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:   # als starres Netz, ohne Skelett
				arr[bk] = null
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out.surface_set_material(si, am.surface_get_material(si))
		var stump := MeshInstance3D.new()
		stump.mesh = out
		stump.transform = xf
		src.queue_free()
		return stump
	src.queue_free()
	return Node3D.new()
const STUMP_FRONT := 0.1   # vorne liegen die Füße des alten Mannes


## Entfernt alle Dreiecke eines Modells, die ganz unter der Höhe y (im Stand) liegen.
## Die Netze werden in Ruhehaltung gemessen; die Haut (Skin) bleibt, der Rest bewegt sich weiter.
func _cut_below(model: Node3D, y: float) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var am := mi.mesh as ArrayMesh
		if am == null:
			continue
		var xf: Transform3D = global_transform.affine_inverse() * mi.global_transform
		var out := ArrayMesh.new()
		for si in am.get_surface_count():
			var arr := am.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vs.size()))
			var keep := PackedInt32Array()
			for t in range(0, idx.size(), 3):
				var top := -INF
				for k in 3:
					top = maxf(top, (xf * vs[idx[t + k]]).y)
				if top >= y:
					keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
			arr[Mesh.ARRAY_INDEX] = keep
			var flags := am.surface_get_format(si) & ~Mesh.ARRAY_FORMAT_INDEX & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
			out.surface_set_material(si, am.surface_get_material(si))
		mi.mesh = out
