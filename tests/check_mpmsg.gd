extends Node
## Lange Beitritts-Fehlermeldung im Hauptmenü wird umgebrochen (Bild).
func _ready() -> void:
	var m: Node = load("res://menu.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(0.8).timeout
	m._multiplayer()
	Net.status.emit("Keine Verbindung zum Spiel Wvdd3RQf3aFLXKMSfq3KW. VPN ausschalten und das Spiel in der Windows-Firewall erlauben (bei euch beiden), dann nochmal.")
	await get_tree().create_timer(0.5).timeout
	print("TEST status rect=", m.mp_status.get_global_rect(), " screen=", get_viewport().get_visible_rect().size)
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/mpmsg.png")
	print("TEST DONE")
	get_tree().quit()
