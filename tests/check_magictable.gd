extends Node
## Magietisch (Modell + Kristall-Effekte), Magie-Forschung im Buch, Opferkunst, Zauber-Freischaltung.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	main.trickle_timer = 99999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var p = main.player
	Game.level = 20
	Game.xp_unlocked = true
	Game.money = 2000
	Game.elements = {"fire": 300, "water": 300, "air": 300, "earth": 300}
	for i in 3:
		Game.learn_talent("arcane")
	Game.learn_talent("pyromancy")
	print("TEST vorher: gift='", Game.spell_lock("poison", "wand_arcane"), "' feuer='", Game.spell_lock("fire", "wand_fire"), "' bp feuerstab=", "wand_fire" in Game.blueprints)
	print("TEST spell_power ohne tisch: '", Game.magic_research_lock("spell_power"), "'")
	print("TEST tisch lernen ok=", Game.learn_magic_research("magic_table"), " bp=", "magic_table" in Game.blueprints, " gold=", Game.money, " luft=", Game.elements.air)
	print("TEST spell_power ohne gebauten tisch: '", Game.magic_research_lock("spell_power"), "'")
	main.place_structure("magic_table", main.plot_cell("magic_table"), 0)
	var t = main.structures[main.plot_cell("magic_table")]
	print("TEST gebaut: ", main.has_structure("magic_table"), " prompt=", t.get_prompt())
	var dmg0: float = Game.spell_damage("arcane", "wand_arcane")
	var fish0: int = Game.item_elements("fish", 10).values().reduce(func(a, b): return a + b)
	for r in ["spell_poison", "spell_power", "sacrifice", "wand_fire"]:
		print("TEST lerne ", r, " lock='", Game.magic_research_lock(r), "' ok=", Game.learn_magic_research(r))
	var fish1: int = Game.item_elements("fish", 10).values().reduce(func(a, b): return a + b)
	print("TEST schaden arkan ", snappedf(dmg0, 0.1), " -> ", snappedf(Game.spell_damage("arcane", "wand_arcane"), 0.1), "  fisch-elemente ", fish0, " -> ", fish1)
	print("TEST nachher: gift='", Game.spell_lock("poison", "wand_arcane"), "' feuer='", Game.spell_lock("fire", "wand_fire"), "' bp feuerstab=", "wand_fire" in Game.blueprints)
	print("TEST frost ohne vorstufe? '", Game.magic_research_lock("spell_master"), "'  mana arkan=", Game.spell_mana("arcane"))
	# Bild vom Tisch
	p.global_position = t.global_position + Vector3(0.6, 0.3, 2.6)
	p.look_at(t.global_position + Vector3.UP * 1.0)
	p.rotation.x = 0
	p.cam.rotation.x = -0.05
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/magic_table.png")
	main.hour = 22.0
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/magic_table_night.png")
	main.hour = 10.0
	t.interact(p)
	await get_tree().create_timer(0.5).timeout
	p.hud.book_sel = "wand_frost"
	p.hud._refresh_book()
	await get_tree().create_timer(0.4).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/magic_book2.png")
	print("TEST buch modus=", p.hud.book_mode)
	print("TEST DONE")
	get_tree().quit()
