extends StaticBody3D
## Orte in der Wildnis: Altarstein im Steinkreis und verlassener Brunnen (gebaut in world.gd _make_landmarks).
## Steinkreis: um 0 Uhr schlägt der Blitz ein und ruft neue Wächter (world._circle_strike). Wer sie besiegt, darf den
## Altar einmal berühren: meist eine Belohnung, manchmal ein Fluch (Schaden, Opfer der Waffe in der Hand, Goldverlust ...).
## Brunnen: man kann daraus trinken; beim ersten Mal hängt noch ein alter Eimer mit etwas darin.

var kind := "circle"
var index := 0          # Platz in world.landmarks
const RINGS := ["ring_life", "ring_stamina", "ring_swift", "ring_strength", "ring_guard", "ring_archer", "ring_gold"]
var rune_mats: Array = []   # Kreis auf dem Altar, Runenbänder der Steine
var _glow := 0.15
var rune_light: OmniLight3D
var _t := 0.0


func _world() -> Node:
	return get_parent()


func get_prompt() -> String:
	var w := _world()
	if kind == "well":
		return "[E] Drink from the old well" + ("" if w.landmarks[index].looted else "  (a bucket still hangs at the bottom)")
	var left: int = w.circle_foes_left(index)
	if left > 0:
		return "Stone circle – %d guardians guard the altar" % left
	if _claimed():
		return "Stone circle – the stones are silent until midnight"
	return "[E] Touch the altar stone (blessing – or curse)"


func _claimed() -> bool:
	var w := _world()
	return w.landmarks[index].get("claim_day", -1) == w.day_count


func interact(p: Node) -> void:
	var w := _world()
	if kind == "well":
		if not w.landmarks[index].looted:
			w.landmark_looted(index)
			Game.add_item("bucket", 1)
			Game.add_item("seed_wheat", 3)
			Game.add_money(25)
			Game.say("You pull up an old bucket – inside are a few coins and wheat seeds.")
			Sfx.ui("coin", -4.0)
			return
		if p.has_method("_drink"):
			p._drink()
		return
	if w.circle_foes_left(index) > 0:
		Game.notify("First the guardians of the circle must fall.")
		return
	if _claimed():
		Game.notify("The stones are silent until midnight.")
		return
	w.landmarks[index].claim_day = w.day_count
	w.net_send("lmday", [index, w.day_count])
	if not w.landmarks[index].looted:
		w.landmark_looted(index)
	var top := global_position + Vector3.UP * 1.2
	var r := randf()
	if r < 0.62:
		_bless(p, w, top)
	else:
		_curse(p, w, top)


## Gute Gaben des Altars.
func _bless(p: Node, w: Node, top: Vector3) -> void:
	var r := randf()
	var text := ""
	if r < 0.3:
		var g := randi_range(40, 90 + w.day_count * 4)
		Game.add_money(g)
		text = "Old offering coins lie between the stones (+%d gold)." % g
	elif r < 0.5:
		p.hp = Game.hp_max()
		Game.set_player_hp(p.hp)
		Game.player_stamina = Game.STAMINA_MAX
		Game.hunger = 100.0
		Game.thirst = 100.0
		text = "Warmth flows through you – you are healed, fed and refreshed."
	elif r < 0.88:
		var gifts := [{"iron": 6}, {"silver_ore": 4}, {"pitch": 4}, {"feather_arrow": 15}, {"copper_bar": 4}]
		var gift: Dictionary = gifts.pick_random()
		_give(p, w, gift)
		text = "The altar opens: %d %s." % [gift.values()[0], Game.item_name(gift.keys()[0])]
	else:
		var ring: String = RINGS.pick_random()
		_give(p, w, {ring: 1})
		text = "A ring lies on the altar: %s!" % Game.item_name(ring)
	Game.say("The runes glow blue. " + text)
	preload("res://scripts/fx.gd").burst(w, top, Color(0.5, 0.75, 1.0), 40, 3.0, 0.07)
	Sfx.ui("levelup", -6.0)


## Gabe gleich in den Rucksack; was nicht hineinpasst, liegt vor den Füßen. (Vorher sprang sie über den Altar
## und konnte in den Steinen liegen bleiben.)
func _give(p: Node, w: Node, items: Dictionary) -> void:
	for id in items:
		if Game.has_room(id):
			Game.add_item(id, items[id])
			Game.notify("+%d %s" % [items[id], Game.item_name(id)])
		else:
			w.drop_items(p.global_position + Vector3.UP, {id: items[id]})


## Fluch: der Kreis nimmt statt zu geben.
func _curse(p: Node, w: Node, top: Vector3) -> void:
	var r := randf()
	var held := Game.selected_item()
	var text := ""
	if r < 0.3 and held in Game.TOOLS and Game.count(held) > 0:
		Game.remove_items({held: 1})
		text = "The altar demands a sacrifice – your %s crumbles to ash in your hand!" % Game.item_name(held)
	elif r < 0.55:
		w.lightning_bolt(p.global_position)
		text = "The sky answers with lightning!"
	elif r < 0.72 and Game.money > 0:
		var lost := maxi(1, Game.money / 4)
		Game.add_money(-lost)
		text = "Your purse gets lighter – the circle takes %d gold." % lost
	elif r < 0.86:
		Game.hunger = minf(Game.hunger, 15.0)
		Game.thirst = minf(Game.thirst, 15.0)
		text = "A cold breath drains you – you are suddenly hungry and thirsty."
	else:
		w.circle_summon(index, 3)
		text = "The dead rise again!"
	Game.say("The runes glow red. " + text)
	preload("res://scripts/fx.gd").burst(w, top, Color(1.0, 0.25, 0.2), 40, 3.0, 0.07)
	Sfx.play("growl", top, 0.0)


func _process(delta: float) -> void:
	if rune_mats.is_empty():
		return
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	var w := _world()
	var night: bool = w.get("is_night") == true
	var k := 1.0 if night else 0.15
	if _claimed():
		k *= 0.3
	_glow = lerpf(_glow, k, 0.5)
	for m: ShaderMaterial in rune_mats:
		m.set_shader_parameter("power", _glow)
		m.set_shader_parameter("runes", _glow)
	rune_light.light_energy = lerpf(rune_light.light_energy, 1.6 * k if night else 0.0, 0.5)
	rune_light.visible = rune_light.light_energy > 0.05
