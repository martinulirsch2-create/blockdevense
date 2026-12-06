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

var offers: Array = []
var lantern: OmniLight3D
var t := 0.0
var restock_t := RESTOCK_TIME
var hud: Node   # HUD des Spielers, der zuletzt den Laden geöffnet hat


## Vorne (+Z) ist die Kundenseite mit der Theke, der Händler steht dahinter.
func _ready() -> void:
	# Stand: vier Pfosten, Theke, Rückwand-Regal, gestreiftes Stoffdach
	for px in [-1.1, 1.1]:
		for pz in [-0.6, 0.6]:
			add_child(_box(Vector3(0.12, 2.3 if pz < 0 else 2.0, 0.12), WOOD.darkened(0.2), Vector3(px, 1.15 if pz < 0 else 1.0, pz)))
	add_child(_box(Vector3(2.4, 0.12, 0.6), WOOD, Vector3(0, 0.95, 0.55)))            # Thekenplatte
	add_child(_box(Vector3(2.3, 0.85, 0.08), WOOD.darkened(0.3), Vector3(0, 0.45, 0.82)))   # Thekenfront
	add_child(_box(Vector3(2.3, 0.08, 0.35), WOOD, Vector3(0, 1.45, -0.55)))           # Regalbrett hinten
	for i in 8:   # Stoffdach in Rot und Beige, leicht geneigt
		var stripe := _box(Vector3(0.3, 0.05, 1.6), Color(0.7, 0.12, 0.1) if i % 2 == 0 else Color(0.92, 0.85, 0.68), Vector3(-1.05 + i * 0.3, 2.2, 0.05))
		stripe.rotation.x = -0.18
		add_child(stripe)
	for i in 8:   # Zackensaum vorne
		var flap := _box(Vector3(0.28, 0.18, 0.03), Color(0.7, 0.12, 0.1) if i % 2 == 0 else Color(0.92, 0.85, 0.68), Vector3(-1.05 + i * 0.3, 1.97, 0.86))
		add_child(flap)
	# Bretterwände links, rechts und hinten: von dort sieht man den Händler nicht
	for i in 9:   # Rückwand aus senkrechten Brettern
		add_child(_box(Vector3(0.25, 2.25, 0.06), WOOD.darkened(0.1 + 0.08 * (i % 3)), Vector3(-1.0 + i * 0.25, 1.12, -0.7)))
	for sx in [-1.17, 1.17]:
		for i in 7:   # Seitenwände bis zur Theke
			add_child(_box(Vector3(0.06, 2.05, 0.23), WOOD.darkened(0.05 + 0.08 * (i % 3)), Vector3(sx, 1.03, -0.57 + i * 0.23)))
		add_child(_box(Vector3(0.08, 0.1, 1.6), WOOD.darkened(0.35), Vector3(sx, 1.6, 0.1)))   # Querlatte
	# Schild über der Theke: was hier verkauft wird
	var sign_board := _box(Vector3(1.7, 0.36, 0.05), Color(0.78, 0.66, 0.45), Vector3(0, 2.32, 0.88))
	add_child(sign_board)
	var sign_text := Label3D.new()
	sign_text.text = "ARBEITER ZU VERKAUFEN"
	sign_text.font_size = 40
	sign_text.pixel_size = 0.0035
	sign_text.modulate = Color(0.25, 0.12, 0.05)
	sign_text.outline_size = 0
	sign_text.position = Vector3(0, 2.32, 0.91)
	add_child(sign_text)
	# Waren auf der Theke und im Regal
	add_child(_box(Vector3(0.3, 0.22, 0.25), Color(0.75, 0.6, 0.3), Vector3(-0.75, 1.12, 0.5)))   # Kiste
	for i in 3:   # Äpfel
		add_child(_sphere(0.06, Color(0.75, 0.15, 0.1), Vector3(-0.85 + i * 0.1, 1.26, 0.5)))
	add_child(_cyl(0.07, 0.09, 0.26, Color(0.3, 0.45, 0.6), Vector3(0.3, 1.14, 0.55)))    # Krug
	add_child(_cyl(0.05, 0.06, 0.18, Color(0.5, 0.2, 0.45), Vector3(0.5, 1.1, 0.48)))     # Fläschchen
	add_child(_box(Vector3(0.28, 0.04, 0.2), Color(0.85, 0.8, 0.65), Vector3(0.85, 1.03, 0.55)))   # Pergament
	add_child(_box(Vector3(0.04, 0.06, 0.2), Color(0.55, 0.15, 0.12), Vector3(0.85, 1.07, 0.55)))  # Siegelband
	for i in 4:
		add_child(_box(Vector3(0.2, 0.22, 0.2), [Color(0.6, 0.4, 0.2), Color(0.4, 0.4, 0.45), Color(0.3, 0.5, 0.3), Color(0.7, 0.6, 0.4)][i], Vector3(-0.8 + i * 0.5, 1.6, -0.55)))
	# Säcke und Fass neben dem Stand
	add_child(_sphere(0.28, Color(0.72, 0.62, 0.42), Vector3(1.45, 0.28, 0.4)))
	add_child(_sphere(0.22, Color(0.68, 0.58, 0.38), Vector3(1.5, 0.22, -0.2)))
	var barrel := _cyl(0.28, 0.28, 0.7, WOOD, Vector3(-1.5, 0.35, 0.3))
	add_child(barrel)
	for y in [0.12, 0.58]:
		add_child(_cyl(0.29, 0.29, 0.05, Color(0.3, 0.3, 0.32), Vector3(-1.5, y, 0.3)))
	# Laterne am Pfosten
	add_child(_box(Vector3(0.14, 0.2, 0.14), Color(1.0, 0.75, 0.35), Vector3(1.1, 1.75, 0.75)))
	lantern = OmniLight3D.new()
	lantern.light_color = Color(1.0, 0.75, 0.4)
	lantern.light_energy = 1.2
	lantern.omni_range = 5.0
	lantern.position = Vector3(1.1, 1.75, 0.75)
	add_child(lantern)
	# Der Händler: Figur mit breitkrempigem Hut, Umhang und Geldbeutel
	var figure := Node3D.new()
	figure.position = Vector3(0, 0, -0.1)
	add_child(figure)
	var model: Node3D = load("res://assets/models/old_man.glb").instantiate()
	model.scale = Vector3.ONE * 1.05
	figure.add_child(model)
	AnimUtil.setup(model)
	# Hut am Kopfknochen, damit er der Animation folgt
	var hat := Color(0.25, 0.12, 0.3)
	var hat_root: Node3D = figure
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0] if not model.find_children("*", "Skeleton3D", true, false).is_empty() else null
	var hat_off := Vector3(0, 1.8, 0)
	if skel and skel.find_bone("head") >= 0:
		var ba := BoneAttachment3D.new()
		ba.bone_name = "head"
		skel.add_child(ba)
		hat_root = ba
		hat_off = Vector3(0, 0.2, 0.01)
	var brim := _cyl(0.42, 0.42, 0.04, hat, hat_off)
	hat_root.add_child(brim)
	hat_root.add_child(_cyl(0.17, 0.2, 0.22, hat, hat_off + Vector3(0, 0.12, 0)))
	hat_root.add_child(_cyl(0.205, 0.205, 0.05, Color(0.8, 0.65, 0.2), hat_off + Vector3(0, 0.04, 0)))
	var feather := _box(Vector3(0.03, 0.32, 0.06), Color(0.2, 0.55, 0.35), hat_off + Vector3(0.17, 0.2, 0.05))
	feather.rotation.z = -0.5
	hat_root.add_child(feather)
	figure.add_child(_box(Vector3(0.5, 0.8, 0.05), Color(0.5, 0.1, 0.12), Vector3(0, 0.95, -0.22)))   # Umhang
	figure.add_child(_sphere(0.08, Color(0.8, 0.65, 0.2), Vector3(0.22, 0.9, 0.12)))                 # Geldbeutel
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
