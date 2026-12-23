extends Node
## Karte: mit gedrückter linker Taste ziehen verschiebt, Loslassen danach weist nichts zu. Schmetterlinge nur über der Wiese. Totem: kein Feuer, steht am Boden.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	var hud = main.player.hud
	hud.toggle_map() if hud.has_method("toggle_map") else hud.call("_toggle_map")
	await get_tree().process_frame
	hud._map_zoom_at(Vector2(200, 200), 3.0)
	var c0: Vector2 = hud.map_center
	var b := InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_LEFT
	b.pressed = true
	b.position = Vector2(200, 200)
	hud._map_input(b)
	var m := InputEventMouseMotion.new()
	m.position = Vector2(240, 210)
	m.relative = Vector2(40, 10)
	m.button_mask = MOUSE_BUTTON_MASK_LEFT
	hud._map_input(m)
	var moved: bool = hud.map_center.x < c0.x and hud.map_center.y < c0.y and hud.map_dragged
	b.pressed = false
	hud._map_input(b)
	var c1: Vector2 = hud.map_center
	m.button_mask = 0
	hud._map_input(m)
	print("TEST Karte ziehen: ", "OK" if moved and hud.map_center == c1 and hud.map_drag.x < 0 else "FEHLER")
	var fx = main.find_children("*", "", true, false).filter(func(n): return n.has_method("_meadow"))[0]
	var n := {}
	for x in range(-main.HALF + 5, main.HALF - 5, 12):
		for z in range(-main.HALF + 5, main.HALF - 5, 12):
			var k := "Wiese" if fx._meadow(x, z) else "keine"
			var bio := "Wüste" if main.biome_amount(x, z, main.BIOME_DESERT) > 0.3 else ("Schnee" if main.biome_amount(x, z, main.BIOME_SNOW) > 0.3 else "grün")
			n[bio + " " + k] = n.get(bio + " " + k, 0) + 1
	print("TEST Schmetterlinge: ", n)
	var fire = main.pyre
	print("TEST Totem ohne Feuer: ", "OK" if not fire.is_visible_in_tree() and not main.has_node("Camp/CampSmoke") and main.get_node("Camp/Totem").global_position.y - main.CAMP_H < 0.1 else "FEHLER")
	print("TEST DONE")
	get_tree().quit()
