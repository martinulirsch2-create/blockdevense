extends Node
## Werkstättenbaum: Knoten, Kauf, Tempo-Buff; Talentbaum-Knoten geben Buffs bzw. Altar/Forschungstisch. Fotos von beiden Bäumen.
func _ready() -> void:
	var w = load("res://main.tscn").instantiate()
	add_child(w)
	await get_tree().create_timer(1.5).timeout
	w.hour = 12.0
	var dir := OS.get_environment("SHOT_DIR")
	Game.xp_unlocked = true
	var nd := Game.research_tree_data()
	print("TEST rtree nodes=", nd.size(), " lock sawmill=", Game.rtree_lock("sawmill"), " lock saw_fast1=", Game.rtree_lock("saw_fast1"))
	Game.level = 6
	Game.money = 5000
	for k in ["wood", "stone", "iron", "plank", "hide", "copper_bar"]:
		Game.add_item(k, 200)
	print("TEST buy sawmill=", Game.rtree_learn("sawmill"), " bp=", "sawmill" in Game.blueprints, " buy fast1=", Game.rtree_learn("saw_fast1"), " speed=", Game.workshop_speed("sawmill"), " kiln=", Game.workshop_speed("charcoal_kiln"))
	var td := Game.tree_data()
	print("TEST hubs craft=", td.craft_hub.stat, td.craft_hub.val, " xp lv=", td.xp_hub.lv, " unlock=", td.xp_hub.unlock)
	Game.level = 6; Game.talent_points = 10; Game.tree["xp_t"] = true
	print("TEST learn xp_hub=", Game.learn_node("xp_hub"), " table bp=", "research_table" in Game.blueprints, " in menu hidden=", Game.BLUEPRINTS.research_table.get("hidden", false))
	var hud = null
	for c in w.find_children("*", "CanvasLayer", true, false):
		if c.has_method("open_research"):
			hud = c
	hud.open_research(null)
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/rtree.png")
	hud.close_menus(); hud._open_tree()
	for k in td:   # Bewegungs-Ast ganz zeigen (Tragkraft zweigt an der Ausdauer ab)
		if str(k).begins_with("move"):
			Game.tree[k] = true
	print("TEST carry nodes=", td.keys().filter(func(k): return td[k].stat == "carry"), " carry_max=", Game.carry_max())
	hud.tree_panel.offset = -td.move_hub.pos * hud.tree_panel.zoom if "zoom" in hud.tree_panel else -td.move_hub.pos
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/stree.png")
	hud.close_menus()
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/minimap.png")
	print("TEST DONE")
	get_tree().quit()
