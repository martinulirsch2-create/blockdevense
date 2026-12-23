extends Node
## Mitspieler zu tests/mp_pack_host.gd.
var checker := false
func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	Net.my_name = "Gast"
	Net.join("127.0.0.1")


func _check() -> void:
	get_tree().create_timer(110.0).timeout.connect(get_tree().quit)
	while true:
		await get_tree().create_timer(1.0).timeout
		var w := get_tree().current_scene
		if w and w.has_method("save_data") and w.player:
			await get_tree().create_timer(16.0).timeout
			w = get_tree().current_scene
			for s in get_tree().get_nodes_in_group("structures"):
				if s.has_meta("rival"):
					continue
				match s.id:
					"big_house": print("TEST ", "OK" if s.furn() == {"Bed": "canopy_bed"} else "FEHLER", " Möbel ", s.furn(), " dach ", "OK" if s.has_node("RoofHoles") else "FEHLER", " hp ", s.hp)
					"windmill": print("TEST ", "OK" if s.get_meta("work", {}).get("on", false) else "FEHLER", " Mühle ", s.get_meta("work", {}), " dreht ", s.get_node("Works")._spin)
					"drawbridge": print("TEST ", "OK" if s.get_node("Draw").k == 1.0 else "FEHLER", " Brücke ", s.get_node("Draw").k)
			for x in get_tree().get_nodes_in_group("workers"):
				print("TEST ", "OK" if x.sleeping == 3 and not x.visible else "FEHLER", " Zuflucht ", x.sleeping, " ", x.visible, " ", x.activity())
			print("TEST ", "OK" if w.has_node("MarketFloor") and w.get_node("MarketFloor").lights.size() > 0 else "FEHLER", " Marktboden stufe ", w.camp_level)
			print("TEST DONE")
			get_tree().quit()
			return
