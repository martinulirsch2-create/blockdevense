extends StaticBody3D
## Rohstoffhändler: erscheint in einer Burg, wenn ihr Burgherr besiegt ist. Kauft Rohstoffe für Gold.
## Je mehr man ihm von einer Ware verkauft, desto weniger zahlt er dafür (Inflation).

const AnimUtil := preload("res://scripts/anim_util.gd")
## Grundpreis in Gold pro Stück
const PRICES := {"wood": 0.6, "stone": 0.6, "dirt": 0.3, "stick": 0.15, "pebble": 0.15, "iron": 6.0, "iron_ore": 2.5, "copper_ore": 3.0,
	"copper_bar": 8.0, "wheat": 1.0, "potato": 1.0, "carrot": 1.0, "fish": 1.5, "meat": 1.5, "hide": 3.0, "egg": 1.2, "wool": 4.0,
	"pitch": 5.0, "sapling": 0.5, "arrow": 0.3, "stone_ball": 0.8, "nail": 1.8,
	"silver_ore": 7.0, "silver_bar": 20.0, "crystal": 6.0}
var BASE: Dictionary = PRICES   # das HUD liest dieses Feld (Waffenhändler und Karawane: eigene Ware)
const DROP := 0.99      # jedes verkaufte Stück senkt den Preis dieser Ware um 1 %
const FLOOR := 0.15     # tiefer als 15 % des Grundpreises geht es nicht

var title := "Resource Trader"
var model := "res://assets/models/trader.glb"
var color := Color(0.7, 1.0, 0.6)
var hud: Node
var _rest := 0.0
var stall := false   # steht in einem Marktstand (Bauwerk): ohne eigenen Tresen und Hitbox


func _ready() -> void:
	var wood := Color(0.45, 0.3, 0.15)
	if not stall:
		add_child(_box(Vector3(1.8, 0.9, 0.6), wood, Vector3(0, 0.45, 0.5)))   # Tresen
	for i in 0 if stall else 3:   # Kisten mit Waren
		add_child(_box(Vector3(0.45, 0.4, 0.45), wood.darkened(0.1 * i), Vector3(-1.4 + i * 0.05, 0.2 + i * 0.4, -0.3)))
	var figure: Node3D = load(model).instantiate()
	figure.position = Vector3(0, 0, -0.2)
	if stall:   # zwischen Tresen (z > 0) und Regal (z < -0,54); etwas kleiner, sonst hängt das Vordach vor dem Gesicht
		figure.position = Vector3(0, 0.03, -0.28)
		figure.scale = Vector3.ONE * 0.9
	add_child(figure)
	AnimUtil.setup(figure, "worker")
	if stall:   # Laterne unterm Dach: sonst steht er im Dunkeln
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.75, 0.4)
		lamp.light_energy = 1.6
		lamp.omni_range = 4.5
		lamp.position = Vector3(0.7, 1.9, 0.75)
		add_child(lamp)
	var label := Label3D.new()
	label.text = title
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.pixel_size = 0.004
	label.outline_size = 10
	label.add_to_group("name_tags")   # nur beim Hinschauen (world._name_tags)
	label.modulate = color
	label.position.y = 2.95 if stall else 2.4
	add_child(label)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 1.8, 1.4)
	cs.shape = box
	cs.position = Vector3(0, 0.9, 0.2)
	cs.disabled = stall
	add_child(cs)


## Aktueller Preis pro Stück (sinkt mit jedem Verkauf dieser Ware).
func price(id: String) -> float:
	var sold: int = get_parent().trade_sold.get(id, 0)
	return BASE.get(id, 0.0) * maxf(FLOOR, pow(DROP, sold))


## n Stück verkaufen; gibt das erhaltene Gold zurück.
func sell(id: String, n: int) -> int:
	n = mini(n, Game.count(id))
	if n <= 0 or not BASE.has(id):
		return 0
	var sum := 0.0
	var sold: Dictionary = get_parent().trade_sold
	for i in n:
		sum += price(id)
		sold[id] = sold.get(id, 0) + 1
	Game.remove_items({id: n})
	_rest += sum   # Bruchteile stehen bis zum nächsten Verkauf an: einzeln verkauft bringt nicht mehr als alles auf einmal
	var gold := floori(_rest + 0.0001)
	_rest -= gold
	Game.add_money(gold)
	Sfx.ui("coin" if gold > 0 else "ui_click", -4.0)
	return gold


func get_prompt() -> String:
	return "[E] Sell resources"


func interact(p: Node) -> void:
	hud = p.hud
	p.hud.open_trade(self)


func _box(size: Vector3, c: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	bm.material = m
	mi.mesh = bm
	mi.position = pos
	return mi
