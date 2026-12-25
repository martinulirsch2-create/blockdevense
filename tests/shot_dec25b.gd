extends Node
## Bilder: Erklärkasten der Einleitung, Statusleiste, Ringe im Inventar, neue Symbole.


func shot(n: String) -> void:
	await get_tree().create_timer(0.7).timeout
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_%s.jpg" % n)


func _ready() -> void:
	seed(7)
	Game.player_class = "krieger"
	var m: Node3D = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(4.0).timeout
	var p: Node = get_tree().get_first_node_in_group("player")
	p.hud._refresh()
	await shot("tut1")
	Game.has_axe = true
	Game.has_book = true
	p.hud._refresh()
	await shot("tut2")
	Game.xp_unlocked = true
	p.set_meta("poison_until", Time.get_ticks_msec() / 1000.0 + 60.0)
	p.set_meta("chill_until", Time.get_ticks_msec() / 1000.0 + 60.0)
	p.set_meta("tended_until", Time.get_ticks_msec() / 1000.0 + 60.0)
	p.hp = 60.0
	m.pact = "greed"
	p.dash_cd = 30.0
	p.hud._refresh()
	await shot("fx")
	for id in ["iron_helmet", "armor", "iron_legs", "iron_boots", "copper_helmet", "copper_armor", "copper_legs", "copper_boots", "fur_helmet", "fur_vest", "fur_legs", "fur_boots", "chief_helmet", "treasure_map", "ring_king", "ring_life"]:
		Game.add_item(id)
	Game.player_gear.ring1 = "ring_king"
	Game.player_gear.ring2 = "ring_life"
	Game.player_gear.head = "iron_helmet"
	p.hud.toggle_inventory()
	await shot("inv")
	print("TEST DONE")
	get_tree().quit()
