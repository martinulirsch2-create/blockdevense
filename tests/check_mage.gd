extends Node
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	var p = main.player
	var hud = p.hud
	Game.player_class = ""
	hud.open_class_select()
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/klassen.png")
	hud._pick_class("magier")
	Game.level = 5
	Game.mana = Game.mana_max()
	p.attack_cd = 0.0
	var m0: float = Game.mana
	p._cast("wand_arcane")
	print("TEST mage lv5 wand=", Game.count("wand_arcane"), " mana_max=", Game.mana_max(), " used=", m0 - Game.mana, " arcane_lv=", Game.talent_lv("arcane"), " lock=", Game.talent_lock("arcane"))
	print("TEST DONE")
	get_tree().quit()
