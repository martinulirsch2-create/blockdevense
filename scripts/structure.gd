extends StaticBody3D
## Gebautes Bauwerk (Block, Mauer, Palisade, Tor, Fallen, Fackel).
## Gegner können es zerschlagen, der Spieler kann es mit Rechtsklick abreißen
## und beschädigte Bauwerke mit E reparieren.

signal destroyed(s: Node)

var id := ""
var hp := 50.0
var max_hp := 50.0
var cells: Array[Vector3i] = []
var spike_area: Area3D
var door: Node3D   # Torflügel (nur beim Tor)
var door_open := 0.0
var inv = null        # Lager: Inventar mit Plätzen (inv.gd)
var level := 1        # Werkstofflager: Ausbaustufe 1-3
var ammo_box: Node = null   # Geschütz: angedockte Munitionskiste


func _ready() -> void:
	add_to_group("structures")
	door = get_node_or_null("Door")


func _physics_process(delta: float) -> void:
	if id == "oven":   # Feuer glimmt aus, wenn der Koch nicht nachlegt
		var fire := get_node_or_null("OvenFire")
		if fire and fire.light_energy > 0.0:
			fire.light_energy = maxf(0.0, fire.light_energy - delta * 0.8)
	if door:
		_update_door(delta)
	if spike_area == null:
		return
	for b in spike_area.get_overlapping_bodies():
		if b.is_in_group("enemies") and b.hp > 0:
			if id == "pit_trap":
				b.slowed = 0.4   # Fallgrube: kaum vorwärts, etwas Schaden
				b.take_damage(5.0 * delta)
				take_damage(1.5 * delta)
			else:
				b.take_damage(15.0 * delta)
				take_damage(2.0 * delta)


## Tor schwingt auf, wenn Spieler, Arbeiter oder Bewohner davorstehen.
func _update_door(delta: float) -> void:
	var want := 0.0
	for g in ["player", "workers", "inhabitants"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D and n.global_position.distance_to(global_position) < 2.2:
				want = 1.0
	door_open = move_toward(door_open, want, delta * 3.0)
	door.rotation.y = -door_open * 1.7


## Reparieren mit E: kostet ein Viertel der Baukosten, macht das Bauwerk wieder heil.
func repair_cost() -> Dictionary:
	var cost: Dictionary = Game.BLUEPRINTS[id].cost
	var out := {}
	for k in cost:
		out[k] = maxi(1, int(ceil(cost[k] / 4.0)))
	return out


func get_prompt() -> String:
	if inv != null:
		return "[E] %s öffnen  (%d %% voll)" % [Game.BLUEPRINTS[id].name.get_slice(" (", 0), int(inv.fill() * 100.0)]
	if id == "oven":
		return "[E] Am Ofen kochen / schmelzen"
	if id == "well":
		return "[E] Wasser trinken"
	if id == "water_barrel":
		return "[E] Trinken (Fass: %d/%d)" % [get_meta("water", 0), BARREL_MAX]
	if id == "workbench":
		return "[E] Werkbank benutzen" + ("  (beschädigt %d %%)" % int(hp / max_hp * 100.0) if hp < max_hp - 0.5 else "")
	if hp >= max_hp - 0.5:
		return ""
	return "[E] Reparieren (%d %%) – %s" % [int(hp / max_hp * 100.0), Game.cost_text(repair_cost())]


func interact(p: Node) -> void:
	if inv != null:
		if p.get("hud"):
			p.hud.open_store(self)
		return
	if id == "workbench":
		if p.get("hud"):
			p.hud.open_workbench()
		return
	if id == "oven":
		if p.get("hud"):
			p.hud.open_oven()
		return
	if id == "well":
		p._drink()
		return
	if id == "water_barrel":
		if get_meta("water", 0) <= 0:
			Game.notify("Das Fass ist leer – Regen füllt es wieder.")
		elif p._drink():
			set_barrel(get_meta("water", 0) - 1)
		return
	if hp >= max_hp - 0.5:
		return
	var cost := repair_cost()
	if not Game.has_items(cost):
		Game.notify("Zum Reparieren fehlt: " + Game.cost_text(cost))
		return
	Game.remove_items(cost)
	hp = max_hp
	_shade()
	Game.notify("%s repariert" % Game.BLUEPRINTS[id].name)


const BARREL_MAX := 10


## Wasserfass: Füllstand setzen (Wasseroberfläche wandert mit).
func set_barrel(n: int) -> void:
	set_meta("water", clampi(n, 0, BARREL_MAX))
	var w := get_node_or_null("Water")
	if w:
		w.visible = n > 0
		w.position.y = 0.1 + 0.74 * get_meta("water") / float(BARREL_MAX)


func take_damage(amount: float) -> void:
	if hp <= 0:
		return
	hp -= amount
	_shade()
	if amount >= 1.0:
		Sfx.play("hit_wood", global_position + Vector3.UP * 0.8, -6.0, 0.12, 0.2)
	if hp <= 0:
		Sfx.play("break", global_position + Vector3.UP * 0.8, 0.0)
		if inv != null:   # Inhalt fällt nicht weg: kommt zum Spieler zurück
			for k in inv.contents():
				Game.add_item(k, inv.contents()[k])
		destroyed.emit(self)
		queue_free()


## Beschädigt: dunkler werden (Material gehört nur diesem Bauwerk)
func _shade() -> void:
	var k := clampf(hp / max_hp, 0.35, 1.0)
	for c in find_children("*", "MeshInstance3D", true, false):
		if c.material_override is StandardMaterial3D:
			var m: StandardMaterial3D = c.material_override
			var base: Color = c.get_meta("base", Color.WHITE)
			m.albedo_color = Color(base.r * k, base.g * k, base.b * k)


func get_demolish_refund() -> Dictionary:
	var cost: Dictionary = Game.BLUEPRINTS[id].cost
	var refund := {}
	for k in cost:
		var n := int(cost[k] / 2)
		if n > 0:
			refund[k] = n
	return refund
