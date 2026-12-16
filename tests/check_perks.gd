extends Node
## Forschungseffekte in der gemeinsamen Welt: Erbauer-Bits an Bauten, Pflanzer an Feldern, Team für Arbeiter.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	Game.research.clear()
	var c1 := Vector3i(20, main.h_at(20, 8), 8)
	main.place_structure("stone_wall", c1, 0)
	Game.research["masonry"] = true
	var c2 := Vector3i(22, main.h_at(22, 8), 8)
	main.place_structure("stone_wall", c2, 0)
	var c3 := Vector3i(24, main.h_at(24, 8), 8)
	main.place_structure("stone_wall", c3, 0, 0, "Gast")   # Mitspieler ohne Forschung baut
	print("TEST walls hp=", main.structures[c1].max_hp, " ", main.structures[c2].max_hp, " guest=", main.structures[c3].max_hp)
	var p1 := Vector3i(20, main.h_at(20, 12), 12)
	var p2 := Vector3i(23, main.h_at(23, 12), 12)
	main.place_structure("palisade", p1, 0)
	main.place_structure("palisade", p2, 0, 0, "Gast")
	var h1: float = main.structures[p1].max_hp
	var h2: float = main.structures[p2].max_hp
	Game.research["hardened_wood"] = true
	main.harden_wood_of("")   # eigener (Einzelspieler)
	print("TEST harden own=", main.structures[p1].max_hp / h1, " guest=", main.structures[p2].max_hp / h2)
	main.harden_wood_of("Gast")
	print("TEST harden guest after his research=", main.structures[p2].max_hp / h2)
	# Team-Forschung
	Game.research.erase("warcraft")
	print("TEST team before=", Game.team_has("warcraft"))
	Net.team_research[99] = ["warcraft"]
	print("TEST team after=", Game.team_has("warcraft"))
	Net.team_research.clear()
	# Felder
	var d: Dictionary = main.save_data()
	var rps := []
	for e in d.structures:
		if e.cell in [c1, c2, c3]:
			rps.append([e.rp, e.by])
	print("TEST saved rp=", rps)
	get_tree().quit()
