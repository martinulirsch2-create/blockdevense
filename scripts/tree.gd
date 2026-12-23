extends StaticBody3D
## Fällbarer Baum oder einzelner Steinwürfel eines Felsens.
## Bäume: erst wenn der Baum fällt, gibt es das Holz (die Holzfäller-Übung macht nur die Hiebe stärker);
## der Baum kippt langsam zur Seite und verschwindet nach einer Weile.
## Stein: nur mit der Spitzhacke, jeder Würfel wird einzeln abgebaut.

var item := "wood"
var hp := 4
var bonus := 2
var chip_h := 1.0   # Höhe, an der die Splitter fliegen
var every := 2      # nur jeder so-vielte Schlag gibt Rohstoff
var hits := 0
var endless := false   # Steinader in der Mine: wird nie leer
var prog := 0.0        # angesammelte Schlagkraft (Spieler mit wenig Übung braucht mehrere Hiebe je Treffer)


var hp_max := 0
## Junger Baum aus einem Setzling: wächst in GROW Sekunden stetig von klein zu voll;
## Größe, Schläge (hp) und Holz wachsen mit. age < 0: ausgewachsen.
const GROW := 300.0
var age := -1.0
var _full := {}


func _ready() -> void:
	add_to_group("harvest_" + item)
	hp_max = hp
	set_process(false)   # nur junge Bäume brauchen _process (start_grow)


func start_grow(g: float) -> void:
	_full = {"scale": scale, "hp": hp, "bonus": bonus, "chip": chip_h}
	age = clampf(g, 0.0, 1.0) * GROW
	remove_from_group("harvest_wood")   # Holzfäller lassen junge Bäume stehen
	add_to_group("saplings")
	_apply_growth()
	set_process(true)


func _process(delta: float) -> void:
	if age < 0.0:
		set_process(false)
		return
	age += delta * Game.PLANT_SPEED * Game.rule("grow")
	_apply_growth()
	if age >= GROW:
		age = -1.0
		remove_from_group("saplings")
		if hp > 0:
			add_to_group("harvest_wood")
		set_process(false)


func _apply_growth() -> void:
	var g := clampf(age / GROW, 0.0, 1.0) if age >= 0.0 else 1.0
	scale = _full.scale * lerpf(0.06, 1.0, g)
	chip_h = _full.chip * lerpf(0.06, 1.0, g)
	if hp <= 0:
		return
	var dmg := hp_max - hp
	hp_max = maxi(1, roundi(_full.hp * g))
	hp = maxi(1, hp_max - dmg)
	bonus = roundi(_full.bonus * g)


## Passt das Werkzeug? Bäume nur mit der Axt, Stein und Erz nur mit der Spitzhacke.
func fits(tool: String) -> bool:
	return tool in ["hand_axe", "wood_axe", "axe", "iron_axe"] if item == "wood" else (tool.ends_with("pickaxe") or tool == "hand_axe")


var _rest := INF   # Neigung in Ruhe
var _shake_tw: Tween


## Beim Treffer kurz wackeln.
func _shake(a: float) -> void:
	if _rest == INF:
		_rest = rotation.z
	if _shake_tw:
		_shake_tw.kill()
	_shake_tw = create_tween()
	_shake_tw.tween_method(_tilt, 0.0, a, 0.05)
	_shake_tw.tween_method(_tilt, a, 0.0, 0.1)
	_shake_tw.tween_callback(_still)


func _tilt(a: float) -> void:
	rotation.z = _rest + a
	if item == "wood":
		return
	# Risse und Moos liegen in Weltlage auf dem Stein: der Shader rechnet das Wackeln wieder heraus (rock.gdshader).
	# Alle Steine teilen sich ein Material, deshalb bekommt der getroffene solange ein eigenes.
	for c in get_children():
		if c is MeshInstance3D and c.material_override is ShaderMaterial:
			if not c.has_meta("shared_mat"):
				c.set_meta("shared_mat", c.material_override)
				c.material_override = c.material_override.duplicate()
			c.material_override.set_shader_parameter("shake", Vector4(global_position.x, global_position.y, global_position.z, a))
			c.material_override.set_shader_parameter("shake_axis", global_basis.z.normalized())


func _still() -> void:
	for c in get_children():
		if c.has_meta("shared_mat"):
			c.material_override = c.get_meta("shared_mat")
			c.remove_meta("shared_mat")


## tool: Werkzeug-ID. Eisenwerkzeuge zählen doppelt. quiet: keine Meldungen
## (für Arbeiter). bag: Ertrag landet dort statt im Lager (Arbeiter tragen ihn erst hin).
## Gibt false zurück, wenn das Werkzeug nicht passt.
## strength: Schlagkraft (Spieler: wächst mit der Fähigkeit), luck: Chance auf 1 Stück mehr.
func chop(tool := "axe", quiet := false, bag = null, strength := 1.0, luck := 0.0) -> bool:
	var fx := preload("res://scripts/fx.gd")
	if item != "wood" and not (tool.ends_with("pickaxe") or tool == "hand_axe"):
		if not quiet:
			Game.notify("Pickaxe missing")
		fx.mine_hit(self, get_meta("hit_at", global_position + Vector3.UP * chip_h), item, false)
		return false
	if item == "wood" and tool not in ["hand_axe", "wood_axe", "axe", "iron_axe"]:   # Bäume fällt man nur mit der Axt
		if not quiet:
			Game.notify("Axe missing")
		fx.mine_hit(self, get_meta("hit_at", global_position + Vector3.UP * chip_h), item, false)
		return false
	if hp <= 0:
		return false
	prog += (2.0 if tool.begins_with("iron") else (0.85 if tool == "hand_axe" else (0.45 if tool.begins_with("wood") else 1.0))) * strength * 1.3   # Faustkeil schwach, Holzwerkzeug sehr schwach
	var power := floori(prog)
	prog -= power
	if power > 0 and not quiet:   # Mehrspieler: Mitspieler sehen den Treffer (Arbeiter folgen später)
		Net.send("hit", [item, global_position, power])
	if power == 0:   # noch zu schwach für einen ganzen Treffer: nur Splitter
		fx.mine_hit(self, get_meta("hit_at", global_position + Vector3.UP * chip_h), item, false, tool.begins_with("iron"))
		_shake(0.015)
		return true
	for i in power:
		if not endless:
			hp -= 1
		hits += 1
		if hp > 0 and hits % every == 0 and item != "wood":
			var n1 := 1 + (1 if randf() < luck else 0)
			_give(bag, item, n1)
			if item == "stone" and randf() < 0.25:   # hin und wieder springt ein Kiesel mit heraus
				_give(bag, "pebble", 1)
		if hp <= 0:
			break
	fx.mine_hit(self, get_meta("hit_at", global_position + Vector3.UP * chip_h), item, true, tool.begins_with("iron"))
	if hp > 0:
		_shake(0.04)
		return true
	var nb := bonus + (1 if randf() < luck else 0)
	if item == "wood":   # alles Holz erst am Ende, unabhängig von der Übung
		nb = bonus + maxi(0, hp_max - 1) / every
		_give(bag, "stick", randi_range(1, 2) if age < 0.0 or age > GROW * 0.3 else 0)
		if age < 0.0 or age > GROW * 0.6:   # kleine junge Bäume geben keine Setzlinge
			_give(bag, "sapling", randi_range(1, 2))
	if bag == null and item in ["wood", "stone"]:
		nb = Game.harvest_amount(nb)   # Bauer: mehr Holz und Stein
	_give(bag, item, nb)
	if item == "stone" and randf() < 0.5:   # beim Zerbrechen bröckelt manchmal ein Kiesel ab
		_give(bag, "pebble", 1)
	if item == "stone" and randf() < 0.25 + luck * 0.3:
		_give(bag, "iron_ore", 1)
	elif item == "stone" and randf() < 0.2 + luck * 0.25:   # Kupfererz kommt ab und zu mit (wie Eisen)
		_give(bag, "copper_ore", 1)
	if not quiet:
		Game.add_stat("trees" if item == "wood" else "stones")
	_fell()
	return true


## Mehrspieler: ein Mitspieler hat hier zugeschlagen (ohne Ertrag für uns).
func remote_hit(power: int) -> void:
	if hp <= 0:
		return
	if not endless:
		hp -= power
	hits += power
	preload("res://scripts/fx.gd").mine_hit(self, global_position + Vector3.UP * chip_h, item, true)
	Sfx.play("chop" if item == "wood" else "mine", global_position + Vector3.UP * chip_h, -12.0)
	if hp > 0:
		_shake(0.04)
		return
	_fell()


## Baum fällt / Steinwürfel zerfällt.
func _fell() -> void:
	collision_layer = 0
	# Stein darüber fällt auf den Boden (world.gd ROCK_STEP)
	var above = get_meta("above") if has_meta("above") else null
	if is_instance_valid(above):
		above.create_tween().tween_property(above, "position:y", above.position.y - 0.62, 0.25).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	if item == "wood":
		_topple()
		return
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.3)
	tw.tween_callback(queue_free)


## Baum kippt langsam (vom Spieler weg) zur Seite, federt kurz nach, liegt eine Weile und versinkt dann.
func _topple() -> void:
	remove_from_group("harvest_wood")
	remove_from_group("saplings")
	set_process(false)
	if Net.world() and Net.world().has_method("tree_felled"):
		Net.world().tree_felled(global_position)   # Laubfleck verblasst später
	var away := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
	var w = Net.world()
	if w and w.get("player") and is_instance_valid(w.player):
		away = global_position - w.player.global_position
		away.y = 0
	if away.length() < 0.1:
		away = Vector3.RIGHT
	away = away.normalized().rotated(Vector3.UP, randf_range(-0.5, 0.5))
	var axis := Vector3.UP.cross(away).normalized()   # Kippachse am Stammfuß
	var b0 := basis
	var lie := PI / 2 - 0.08
	var set_tilt := func(a: float): basis = Basis(axis, a) * b0
	var tw := create_tween()
	tw.tween_method(set_tilt, 0.0, 0.06, 0.6).set_ease(Tween.EASE_OUT)   # knarzt erst kurz
	tw.tween_method(set_tilt, 0.06, lie, 2.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(set_tilt, lie, lie - 0.07, 0.18).set_ease(Tween.EASE_OUT)   # schlägt auf und federt
	tw.tween_method(set_tilt, lie - 0.07, lie, 0.25).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): Sfx.play("chop", global_position + away * 3.0, -6.0))
	tw.tween_interval(8.0)
	tw.tween_property(self, "position:y", position.y - 1.6, 3.0).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "scale", Vector3(0.6, 0.6, 0.6), 3.0)
	tw.tween_callback(queue_free)


func _give(bag, id: String, n: int) -> void:
	if n <= 0:
		return
	if bag is Dictionary:
		bag[id] = bag.get(id, 0) + n
	else:   # Spieler: Holz, Stein, Setzlinge fallen heraus und werden aufgesammelt
		Net.world().drop_items(global_position + Vector3.UP * 0.8, {id: n})
