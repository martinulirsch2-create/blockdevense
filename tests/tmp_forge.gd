extends Node
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	Game.give_axe()
	print("TEST start tool ", Game.hotbar.slice(0, 3), " wood_axe=", Game.count("wood_axe"))
	for bp in ["workbench", "iron_axe", "cooked_meat", "arrows", "axe", "wood_pickaxe", "palisade"]:
		Game.unlock_blueprint(bp)
	print("TEST forge unlocked ", "forge" in Game.blueprints)
	var hud = main.player.hud
	var show := func(label):
		var ids := []
		for id in Game.blueprints:
			if hud._in_menu(Game.BLUEPRINTS[id]): ids.append(id)
		ids.sort()
		print("TEST ", label, " ", ids)
	hud.bench_mode = false; hud.oven_mode = false; hud.forge_mode = false
	show.call("bau")
	hud.bench_mode = true
	show.call("werkbank")
	hud.bench_mode = false; hud.oven_mode = true
	show.call("ofen")
	hud.oven_mode = false; hud.forge_mode = true
	show.call("schmiede")
	main.place_structure("forge", main.plot_cell("forge"), 0)
	Game.add_item("iron", 10); Game.add_item("stick", 10)
	print("TEST craft iron_axe at bench only: ", Game.craft("iron_axe", true, false, false))
	print("TEST craft iron_axe at forge: '", Game.craft("iron_axe", false, false, true), "' count ", Game.count("iron_axe"))
	print("TEST nails at forge: '", Game.craft("nails", false, false, true), "'")
	var f = main.structures.get(main.plot_cell("forge"))
	print("TEST forge hint ", f.hint() if f.has_method("hint") else "?")
	print("TEST DONE")
	get_tree().quit()
