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


func _ready() -> void:
	add_to_group("harvest_" + item)


## tool: Werkzeug-ID. Eisenwerkzeuge zählen doppelt. quiet: keine Meldungen
## (für Arbeiter). bag: Ertrag landet dort statt im Lager (Arbeiter tragen ihn erst hin).
## Gibt false zurück, wenn das Werkzeug nicht passt.
func chop(tool := "axe", quiet := false, bag = null) -> bool:
	var chips := Color(0.55, 0.38, 0.2) if item == "wood" else Color(0.5, 0.5, 0.5)
	var fx := preload("res://scripts/fx.gd")
	if item != "wood" and not tool.ends_with("pickaxe"):
		if not quiet:
			Game.notify("%s kannst du nur mit einer Spitzhacke abbauen." % Game.item_name(item))
		fx.burst(self, global_position + Vector3.UP * chip_h, chips, 4, 1.5, 0.04)
		return false
	if hp <= 0:
		return false
	var power := 2 if tool.begins_with("iron") else 1
	for i in power:
		if not endless:
			hp -= 1
		hits += 1
		if hp > 0 and hits % every == 0:
			_give(bag, item, 1)
			if not quiet:
				Game.notify("+1 %s" % Game.item_name(item))
		if hp <= 0:
			break
	fx.burst(self, global_position + Vector3.UP * chip_h, chips, 10, 2.5, 0.06)
	if hp > 0:
		var tw := create_tween()
		tw.tween_property(self, "rotation:z", 0.04, 0.05)
		tw.tween_property(self, "rotation:z", 0.0, 0.1)
		return true
	_give(bag, item, bonus)
	if not quiet:
		Game.notify("+%d %s" % [bonus, Game.item_name(item)])
	if item == "wood":
		var n := randi_range(1, 2)
		_give(bag, "sapling", n)
		if not quiet:
			Game.notify("+%d Setzlinge" % n)
	if item == "stone" and randf() < 0.25:
		_give(bag, "iron", 1)
		if not quiet:
			Game.notify("+1 Eisen")
	collision_layer = 0
	# Steinwürfel darüber fällt eine Stufe nach unten
	var above = get_meta("above") if has_meta("above") else null
	if is_instance_valid(above):
		above.create_tween().tween_property(above, "position:y", above.position.y - 1.0, 0.25).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.3 if item == "stone" else 0.4)
	tw.tween_callback(queue_free)
	return true


func _give(bag, id: String, n: int) -> void:
	if bag is Dictionary:
		bag[id] = bag.get(id, 0) + n
	else:
		Game.add_item(id, n)
