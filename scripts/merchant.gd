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
const STAT_KEYS := ["accuracy", "speed", "wood", "stone", "farm", "fish", "cook", "fight"]
const STAT_NAMES := {"accuracy": "Genauigkeit", "speed": "Geschwindigkeit", "wood": "Holz", "stone": "Stein", "farm": "Anbau", "fish": "Angeln", "cook": "Kochen", "fight": "Kampf"}
const WOOD := Color(0.45, 0.3, 0.15)
const OFFER_COUNT := 6
const RESTOCK_TIME := 180.0   # alle 3 Minuten neue Arbeiter
const COUNTER_Y := 0.88   # Höhe der Tischplatte (im Stand)

var offers: Array = []
var lantern: OmniLight3D
var t := 0.0
var restock_t := RESTOCK_TIME
var hud: Node   # HUD des Spielers, der zuletzt den Laden geöffnet hat


## Vorne (+Z) ist die Kundenseite mit der Theke, der Händler steht dahinter.
func _ready() -> void:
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
	# Der Händler: sitzt mit Hut, Umhang und Tasche auf einem hohen Hocker hinter der Theke
	add_child(_cyl(0.2, 0.22, 0.75, WOOD.darkened(0.15), Vector3(0, 0.375, -0.6)))   # Hocker
	var figure := Node3D.new()
	figure.position = Vector3(0, 0.28, -0.42)   # hinter der Tischplatte, nicht darin
	add_child(figure)
	var model: Node3D = load("res://assets/models/black_market.glb").instantiate()
	figure.add_child(model)
	_cut_below(model, COUNTER_Y)   # was im Tresen steckt (Schoß, Beine), wegschneiden
	AnimUtil.setup(model)
	var label := Label3D.new()
	label.text = "Sklavenhändler
Knechte · Mägde · Baupläne"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.pixel_size = 0.004
	label.outline_size = 10
	label.modulate = Color(1.0, 0.85, 0.5)
	label.position.y = 2.95
	add_child(label)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 1.9, 1.65)
	cs.shape = box
	cs.position = Vector3(0, 0.95, 0.1)
	add_child(cs)
	for i in _offer_count():
		offers.append(make_offer(i == 0))   # immer ein günstiger Lehrling dabei


## Je größer das Lager, desto mehr Arbeiter bietet er an.
func _offer_count() -> int:
	return OFFER_COUNT + (Game.camp_level - 1) * 2


func _process(delta: float) -> void:
	t += delta
	lantern.light_energy = 1.1 + sin(t * 7.0) * 0.08 + sin(t * 2.3) * 0.06   # flackert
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
	Game.notify("Der Sklavenhändler hat neue Arbeiter im Angebot")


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
	return "[E] Arbeiter beim Sklavenhändler kaufen"


func interact(p: Node) -> void:
	Game.say("Sklavenhändler: Seid gegrüßt! Kräftige Knechte und fleißige Mägde, frisch angeworben – und ein paar feine Baupläne. Alles für gutes Gold.")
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
	Game.announce("Neuer Bauplan: %s" % Game.BLUEPRINTS[id].name)
	return true


## Kaufen: gibt true zurück, wenn genug Gold da war.
func buy(i: int) -> bool:
	var o: Dictionary = offers[i]
	if Game.money < o.price:
		return false
	if get_parent().free_huts() <= 0:
		Game.notify("Kein freies Haus: baue erst eine Hütte für den neuen Arbeiter.")
		return false
	if Net.is_client():   # der Host stellt ihn ein und zahlt aus der gemeinsamen Kasse
		Net.send("buyw", [o.name, o.stats, o.price])
		Game.notify("%s kommt gleich ans Lagerfeuer" % o.name)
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
