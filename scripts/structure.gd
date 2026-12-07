extends StaticBody3D
## Gebautes Bauwerk (Block, Mauer, Palisade, Tor, Fallen, Fackel).
## Gegner können es zerschlagen, der Spieler kann es mit Rechtsklick abreißen
## und beschädigte Bauwerke mit E reparieren.

signal destroyed(s: Node)

const Spikes := preload("res://scripts/spikes.gd")

var id := ""
var hp := 50.0
var max_hp := 50.0
var cells: Array[Vector3i] = []
var spike_area: Area3D
var spike_inside := {}   # Gegner, die gerade in den Spitzpfählen stecken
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
	if id == "pitch_nose":
		_update_pitch_nose(delta)
	if spike_area == null:
		return
	var now := {}
	for b in spike_area.get_overlapping_bodies():
		if b.is_in_group("enemies") and b.hp > 0:
			if id == "pit_trap":
				b.slowed = 0.4   # Fallgrube: kaum vorwärts, etwas Schaden
				b.take_damage(5.0 * delta)
				take_damage(1.5 * delta)
			else:
				# Spitzpfähle: Stich beim Hineinlaufen, drinnen bluten und kaum vorwärts.
				# Jeder neue Gegner bricht Pfähle ab; nach USES Gegnern sind sie hin.
				var k: int = b.get_instance_id()
				now[k] = true
				b.slowed = maxf(b.slowed, 0.3)
				b.take_damage(Spikes.BLEED * delta, true)
				if not spike_inside.has(k):
					Spikes.strike(self, b)
					take_damage(max_hp / Spikes.USES)
					if hp <= 0:
						return
	spike_inside = now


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
	if id == "hut":
		var who := hut_residents().map(func(w): return w.worker_name + (" (schläft)" if w.sleeping == 1 else ""))
		var t := "Hütte: %s%s" % ["bewohnt" if who.size() > 0 else "frei", (" – " + ", ".join(PackedStringArray(who))) if not who.is_empty() else ""]
		if hp < max_hp - 0.5:
			t += "
[E] Reparieren (%d %%) – %s" % [int(hp / max_hp * 100.0), Game.cost_text(repair_cost())]
		return t
	if id == "water_barrel":
		return "[E] Trinken (Fass: %d/%d)" % [get_meta("water", 0), BARREL_MAX]
	if id == "pitch_nose":
		var b := _pitch_bucket()
		return "[E] Pech einfüllen  (Pechnase: %d/%d%s)" % [get_meta("pitch", 0), NOSE_MAX, ("  · Eimer: %d" % b.inv.count("pitch")) if b else ""]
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
	if id == "pitch_nose" and (hp >= max_hp - 0.5 or get_meta("pitch", 0) < NOSE_MAX and Game.count("pitch") > 0):
		var n := mini(NOSE_MAX - int(get_meta("pitch", 0)), Game.count("pitch"))
		if n <= 0:
			Game.notify("Die Pechnase ist voll." if get_meta("pitch", 0) >= NOSE_MAX else "Kein Pech dabei")
			return
		Game.remove_items({"pitch": n})
		set_meta("pitch", get_meta("pitch", 0) + n)
		Net.send("meta", [cells[0], "pitch", get_meta("pitch")])
		Sfx.play("pitch_pour", global_position, -6.0)
		Game.notify("%d Pech eingefüllt (%d/%d)" % [n, get_meta("pitch"), NOSE_MAX])
		return
	if id == "water_barrel":
		if get_meta("water", 0) <= 0:
			Game.notify("Fass leer")
		elif p._drink():
			set_barrel(get_meta("water", 0) - 1)
			Net.send("meta", [cells[0], "water", get_meta("water")])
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
	Net.send("hp", [cells[0], hp])
	Game.notify("%s repariert" % Game.BLUEPRINTS[id].name)


const BARREL_MAX := 10
const NOSE_MAX := 6         # Pechnase: so viele Güsse passen hinein
const NOSE_REACH := 3.5     # so weit (waagerecht) reicht der Guss
var pour_cd := 0.0


## Pechnase: steht ein Gegner darunter oder nah davor, wird brennendes Pech gegossen.
func _update_pitch_nose(delta: float) -> void:
	pour_cd -= delta
	if get_meta("pitch", 0) <= 0:   # leer: aus dem angedockten Pecheimer nachfüllen
		var b := _pitch_bucket()
		if b and b.inv.take("pitch", 1) > 0:
			set_meta("pitch", 1)
	if pour_cd > 0.0 or get_meta("pitch", 0) <= 0:
		return
	pour_cd = 0.3
	var best: Node3D = null
	var bd := NOSE_REACH
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.hp <= 0:
			continue
		var d: Vector3 = e.global_position - global_position
		var flat := Vector2(d.x, d.z).length()
		if flat < bd and d.y < 1.0 and d.y > -9.0:
			bd = flat
			best = e
	if best:
		_pour(best)


## Angedockter Pecheimer (steht direkt daneben), sonst null.
func _pitch_bucket() -> Node:
	for b in get_tree().get_nodes_in_group("pitch_buckets"):
		if b.global_position.distance_to(global_position) < 1.6 and b.inv:
			return b
	return null


func _pour(e: Node3D) -> void:
	pour_cd = 6.0
	set_meta("pitch", get_meta("pitch") - 1)
	var from := global_position + Vector3.UP * 0.7
	var to := e.global_position
	Sfx.play("pitch_pour", from, 0.0, 0.05, 0.0)
	# Pechstrahl: dunkle Tropfen fallen vom Kessel zum Ziel
	var fx := preload("res://scripts/fireball.gd")._particles(50, 0.5, 0.18, [Color(0.08, 0.06, 0.04, 1), Color(0.6, 0.2, 0.05, 0.9), Color(0.05, 0.04, 0.03, 0)], false)
	fx.one_shot = true
	fx.explosiveness = 0.2
	fx.gravity = Vector3(0, -14.0, 0)
	var v := to - from
	fx.direction = Vector3(v.x, 0.5, v.z).normalized()
	fx.spread = 12.0
	fx.initial_velocity_min = Vector2(v.x, v.z).length() * 1.2
	fx.initial_velocity_max = Vector2(v.x, v.z).length() * 1.6 + 0.5
	get_parent().add_child(fx)
	fx.global_position = from
	fx.emitting = true
	get_tree().create_timer(1.5).timeout.connect(fx.queue_free)
	await get_tree().create_timer(0.35).timeout
	if not is_inside_tree():
		return
	var Pitch := preload("res://scripts/pitch.gd")
	Pitch.puddle(get_parent(), to)
	Sfx.play("ignite", to, 0.0)
	for n in get_tree().get_nodes_in_group("enemies"):
		if n.hp > 0 and n.global_position.distance_to(to) < 2.0:
			n.take_damage(22.0)
			Pitch.ignite(n, 6.0, 5.0)


## Wasserfass: Füllstand setzen (Wasseroberfläche wandert mit).
## Hütte: wer hier wohnt.
func hut_residents() -> Array:
	return get_tree().get_nodes_in_group("workers").filter(func(w): return w.get("home") == self and w.is_alive())


## Hütte: "Zzz" zeigen, solange jemand drin schläft.
func hut_refresh() -> void:
	var zz := get_node_or_null("Zzz")
	var res := hut_residents()
	if zz:
		zz.visible = res.any(func(w): return w.sleeping == 1)
	var home := res.any(func(w): return w.sleeping == 1 or w.global_position.distance_to(global_position) < 6.0)
	var smoke := get_node_or_null("Smoke")
	if smoke:
		smoke.emitting = home
	var win := get_node_or_null("WinLight")
	if win:
		var night: bool = get_parent().get("is_night") == true
		win.visible = home and night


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
		if id == "spikes":
			Spikes.shatter(self)
		if inv != null and not Net.is_client():   # Inhalt fällt heraus und bleibt liegen
			get_parent().drop_items(global_position + Vector3.UP * 0.6, inv.contents())
		destroyed.emit(self)
		queue_free()


## Beschädigt: dunkler werden (Material gehört nur diesem Bauwerk)
func _shade() -> void:
	if id == "spikes":
		Spikes.update_phase(self, hp / max_hp)
	var k := clampf(hp / max_hp, 0.35, 1.0)
	for c in find_children("*", "MeshInstance3D", true, false):
		if c.material_override is StandardMaterial3D:
			var m: StandardMaterial3D = c.material_override
			var base: Color = c.get_meta("base", Color.WHITE)
			m.albedo_color = Color(base.r * k, base.g * k, base.b * k)
		elif c.material_override is ShaderMaterial and c.material_override.shader == preload("res://shaders/block.gdshader"):
			var base: Color = c.get_meta("base", Color.WHITE)
			c.material_override.set_shader_parameter("albedo_color", Color(base.r * k, base.g * k, base.b * k))


func get_demolish_refund() -> Dictionary:
	var cost: Dictionary = Game.BLUEPRINTS[id].cost
	var refund := {}
	for k in cost:
		var n := int(cost[k] / 2)
		if n > 0:
			refund[k] = n
	return refund
