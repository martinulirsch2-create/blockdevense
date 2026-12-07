extends Node
## Prüft: passt das Werkzeug zum Material? (Axt nur Holz, Spitzhacke nur Stein/Erz)
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var t = get_tree().get_nodes_in_group("harvest_wood")[0]
	var s = get_tree().get_nodes_in_group("harvest_stone")[0]
	print("TEST fits wood/axe=%s wood/pickaxe=%s stone/axe=%s stone/pickaxe=%s stone/iron_pickaxe=%s" % [
		t.fits("axe"), t.fits("pickaxe"), s.fits("axe"), s.fits("pickaxe"), s.fits("iron_pickaxe")])
	get_tree().quit()
