extends Node
## Auftrags-Fortschritt pro Spieler: ansprechen, abgeben, speichern, laden.
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	var npc = null
	for n in get_tree().get_nodes_in_group("inhabitants"):
		if not n.quests.is_empty() and not n.quests[0].get("requires_axe", false) and n.quests[0].get("requires_waves", 0) == 0:
			npc = n
	print("TEST npc=", npc.npc_name)
	npc.interact(main.player)
	var q: Dictionary = npc.quests[0]
	for k in q.need:
		Game.add_item(k, q.need[k])
	npc.interact(main.player)
	print("TEST stage=", npc.stage, " talked=", npc.talked, " axe=", Game.has_axe, " hand_axes=", Game.count("hand_axe"))
	var d: Dictionary = main.save_data()
	Game.npc_progress.clear()
	Game.load_state(d.game)
	print("TEST after_load stage=", npc.stage)
	print("TEST DONE")
	get_tree().quit()
