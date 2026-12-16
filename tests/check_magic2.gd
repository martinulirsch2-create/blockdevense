extends Node
## Stäbe/Zauber, Magietalente für Gold+Elemente, Gift-Zauber, Altar-Effekte (Bild).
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
	Game.money = 1000
	Game.elements = {"fire": 100, "water": 100, "air": 100, "earth": 100}
	for sid in Game.SPELL_ORDER:
		print("TEST ", sid, " mit arkan='", Game.spell_lock(sid, "wand_arcane"), "' mit frost='", Game.spell_lock(sid, "wand_frost"), "'")
	var ok: bool = Game.learn_talent("arcane")
	print("TEST lerne arkan ok=", ok, " gold=", Game.money, " luft=", Game.elements.air, " tp=", Game.talent_points)
	for i in 2:
		Game.learn_talent("arcane")
	Game.learn_talent("cryomancy")
	Game.learn_talent("pyromancy")
	print("TEST raenge ", Game.talents, " gold=", Game.money, " elemente=", Game.elements)
	for sid in Game.SPELL_ORDER:
		print("TEST ", sid, " arkan:'", Game.spell_lock(sid, "wand_arcane"), "' feuer:'", Game.spell_lock(sid, "wand_fire"), "' frost:'", Game.spell_lock(sid, "wand_frost"), "' schaden frost=", snappedf(Game.spell_damage(sid, "wand_frost"), 0.1))
	Game.money = 0
	print("TEST ohne gold: ", Game.magic_cost_lock("mana"), " lernt=", Game.learn_talent("mana"))
	# Giftzauber
	var e = main._spawn_enemy("orc", p.global_position + Vector3(0, 0, -6))
	await get_tree().create_timer(0.3).timeout
	e.set_physics_process(false)
	var hp0: float = e.hp
	var s := Area3D.new()
	s.set_script(preload("res://scripts/spell.gd"))
	main.add_child(s)
	var to: Vector3 = e.global_position + Vector3.UP * 1.0
	var from: Vector3 = to + Vector3(0, 0, 3)
	s.setup(from, (to - from).normalized() * 20.0, "poison", Game.spell_damage("poison", "wand_arcane"), 3)
	await get_tree().create_timer(0.6).timeout
	var hp1: float = e.hp
	await get_tree().create_timer(5.5).timeout
	print("TEST gift: hp ", hp0, " -> Treffer ", hp1, " -> nach 5 s ", e.hp)
	# R-Wechsel
	Game.add_item("wand_frost", 1)
	Game.hotbar[0] = "wand_frost"
	Game.selected = 0
	var picks := []
	for i in 4:
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_R
		ev.pressed = true
		p._unhandled_input(ev) if p.has_method("_unhandled_input") else p._input(ev)
		picks.append(Game.spell_pick)
	print("TEST R wechselt: ", picks)
	# Altar
	main.place_structure("altar", main.plot_cell("altar"), 0)
	var alt = main.structures[main.plot_cell("altar")]
	p.global_position = alt.global_position + Vector3(0, 0.5, 3.5)
	p.look_at(alt.global_position + Vector3.UP * 1.5)
	p.rotation.x = 0
	p.cam.rotation.x = 0.1
	Game.add_item("iron_sword", 1)
	Game.add_item("fish", 20)
	Game.hotbar[1] = "iron_sword"
	Game.selected = 1
	alt.interact(p)
	await get_tree().create_timer(0.35).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/altar_sword.png")
	await get_tree().create_timer(2.0).timeout
	Game.hotbar[1] = "fish"
	alt.interact(p)
	await get_tree().create_timer(0.35).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/altar_fish.png")
	print("TEST elemente ", Game.elements)
	p.hud.toggle_book()
	await get_tree().create_timer(0.3).timeout
	p.hud.book_mode = "magic"
	p.hud.book_sel = "arcane"
	p.hud._refresh_book()
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(dir + "/magic_book.png")
	print("TEST DONE")
	get_tree().quit()
