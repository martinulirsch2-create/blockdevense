extends StaticBody3D
## Fällbarer Baum oder einzelner Steinwürfel eines Felsens.
## Bäume: jeder Hieb gibt Holz, nach einigen Hieben fällt der Baum.
## Stein: nur mit der Spitzhacke, jeder Würfel wird einzeln abgebaut.

var item := "wood"
var hp := 4
var bonus := 2
var chip_h := 1.0   # Höhe, an der die Splitter fliegen
var every := 2      # nur jeder so-vielte Schlag gibt Rohstoff
var hits := 0
var endless := false   # Steinader in der Mine: wird nie leer
var prog := 0.0        # angesammelte Schlagkraft (Spieler mit wenig Übung braucht mehrere Hiebe je Treffer)


func _ready() -> void:
	add_to_group("harvest_" + item)


## Passt das Werkzeug? Bäume nur mit der Axt, Stein und Erz nur mit der Spitzhacke.
func fits(tool: String) -> bool:
	return tool in ["axe", "iron_axe"] if item == "wood" else tool.ends_with("pickaxe")


## tool: Werkzeug-ID. Eisenwerkzeuge zählen doppelt. quiet: keine Meldungen
## (für Arbeiter). bag: Ertrag landet dort statt im Lager (Arbeiter tragen ihn erst hin).
## Gibt false zurück, wenn das Werkzeug nicht passt.
## strength: Schlagkraft (Spieler: wächst mit der Fähigkeit), luck: Chance auf 1 Stück mehr.
func chop(tool := "axe", quiet := false, bag = null, strength := 1.0, luck := 0.0) -> bool:
	var fx := preload("res://scripts/fx.gd")
	if item != "wood" and not tool.ends_with("pickaxe"):
		if not quiet:
			Game.notify("Spitzhacke fehlt")
		fx.mine_hit(self, global_position + Vector3.UP * chip_h, item, false)
		return false
	if item == "wood" and tool not in ["axe", "iron_axe"]:   # Bäume fällt man nur mit der Axt
		if not quiet:
			Game.notify("Bäume kann man nur mit einer Axt fällen")
		fx.mine_hit(self, global_position + Vector3.UP * chip_h, item, false)
		return false
	if hp <= 0:
		return false
	prog += (2.0 if tool.begins_with("iron") else 1.0) * strength
	var power := floori(prog)
	prog -= power
	if power > 0 and not quiet:   # Mehrspieler: Mitspieler sehen den Treffer (Arbeiter folgen später)
		Net.send("hit", [item, global_position, power])
	if power == 0:   # noch zu schwach für einen ganzen Treffer: nur Splitter
		fx.mine_hit(self, global_position + Vector3.UP * chip_h, item, false, tool.begins_with("iron"))
		var tw0 := create_tween()
		tw0.tween_property(self, "rotation:z", 0.015, 0.05)
		tw0.tween_property(self, "rotation:z", 0.0, 0.1)
		return true
	for i in power:
		if not endless:
			hp -= 1
		hits += 1
		if hp > 0 and hits % every == 0:
			var n1 := 1 + (1 if randf() < luck else 0)
			_give(bag, item, n1)
		if hp <= 0:
			break
	fx.mine_hit(self, global_position + Vector3.UP * chip_h, item, true, tool.begins_with("iron"))
	if hp > 0:
		var tw := create_tween()
		tw.tween_property(self, "rotation:z", 0.04, 0.05)
		tw.tween_property(self, "rotation:z", 0.0, 0.1)
		return true
	var nb := bonus + (1 if randf() < luck else 0)
	_give(bag, item, nb)
	if item == "wood":
		var n := randi_range(1, 2)
		_give(bag, "sapling", n)
	if item == "stone" and randf() < 0.25 + luck * 0.3:
		_give(bag, "iron", 1)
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
		var tw := create_tween()
		tw.tween_property(self, "rotation:z", 0.04, 0.05)
		tw.tween_property(self, "rotation:z", 0.0, 0.1)
		return
	_fell()


## Baum fällt / Steinwürfel zerfällt.
func _fell() -> void:
	collision_layer = 0
	# Steinwürfel darüber fällt eine Stufe nach unten
	var above = get_meta("above") if has_meta("above") else null
	if is_instance_valid(above):
		above.create_tween().tween_property(above, "position:y", above.position.y - 1.0, 0.25).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.3 if item == "stone" else 0.4)
	tw.tween_callback(queue_free)


func _give(bag, id: String, n: int) -> void:
	if bag is Dictionary:
		bag[id] = bag.get(id, 0) + n
	else:   # Spieler: Holz, Stein, Setzlinge fallen heraus und werden aufgesammelt
		Net.world().drop_items(global_position + Vector3.UP * 0.8, {id: n})
