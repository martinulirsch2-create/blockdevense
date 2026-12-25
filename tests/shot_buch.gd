extends Node
var world_seed := 1
## Wächterbuch (drei Seiten), Auswahl für neue Welten und Kette am Spielende. BD_ECHOS = Zahl der Nächte. SHOT_DIR/buch_*.png
func snap(n: String, secs := 0.4) -> void:
	await get_tree().create_timer(secs).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/buch_%s.png" % n)


func _ready() -> void:
	Game.set_language("en" if OS.get_environment("BD_LANG") == "en" else "de", false)
	var P := Game.Profile
	P.d().worlds = {1: {"nights": 21, "days": 23, "kills": 240, "castles": 1, "trees": 88, "stones": 19, "built": 131, "given": 6, "lost": 1}, 2: {"nights": 8, "days": 9, "kills": 60, "trees": 30, "lost": 1}}
	P.d().ach = {"tree1": true, "trees25": true, "wave1": true, "wave10": true, "kills100": true, "week": true, "castle": true, "nights20": true}
	var m: Control = load("res://menu.tscn").instantiate()
	add_child(m)
	m._open_records()
	await snap("a", 4.0)
	var k: Node = m.settings_panel.find_children("*", "VBoxContainer", true, false).filter(func(x): return x.has_method("show_page"))[0]
	k.show_page(1)
	await snap("b")
	k.show_page(2)
	await snap("c")
	m._close_settings()
	m._open_setup(false, {"kit": "hunter"})
	await snap("d")
	m._close_setup()
	m.queue_free()
	var hud: Node = load("res://scripts/hud.gd").new()
	add_child(hud)
	await get_tree().process_frame
	hud.show_end("The camp is lost", {"Days survived": 23, "Waves repelled": 21, "Enemies defeated": 240}, func(): pass, "New world")
	hud.end_note("The tower fell and the fire went out. But somebody wrote your name into the keeper's log.", Color(1, 0.9, 0.8))
	hud.end_echoes(P.UNLOCKS.slice(3, 5))
	hud.add_end_row("You", Game.stats)
	await snap("e", 4.0)
	hud.queue_free()
	var pm: Node = load("res://scripts/pause_menu.gd").new()
	add_child(pm)
	await get_tree().process_frame
	pm.root.show()
	pm._show_achievements()
	await snap("f", 1.5)
	print("TEST world_echoes ", "OK" if P.world_echoes(1) == 28 and P.world_echoes(2) == 11 and P.echoes() == 39 else "FEHLER")
	print("TEST DONE")
	get_tree().quit()
