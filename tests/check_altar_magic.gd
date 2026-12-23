extends Node
## Opferaltar statt Magietisch, Karawanen-Meldung um 8 Uhr.
func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	Game.reset()
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(3.0).timeout
	main.autosave_t = -1e9
	print("TEST ohne altar: ", Game.magic_research_lock("spell_power"))
	var c := Vector3i(-6, main.anchor_height("altar", Vector3i(-6, 0, -1)), -1)
	main.place_structure("altar", c, 1)
	await get_tree().process_frame
	print("TEST mit altar: ", Game.magic_research_lock("spell_power"), " hat=", main.has_structure("altar"), " tisch-plot=", main.OLD_PLOTS.has("magic_table"))
	var alt = null
	for s in get_tree().get_nodes_in_group("structures"):
		if s.id == "altar":
			alt = s
	print("TEST kristall=", alt.find_children("*", "OmniLight3D", true, false).size() > 0)
	print("TEST prompt=", alt.get_prompt().replace("\n", " | "))
	var got := []
	Game.announced.connect(func(t): got.append(t))
	var d := 2
	while not main.caravan_comes(d):
		d += 1
	main.day_count = d
	main.hour = 7.0
	await get_tree().create_timer(1.5).timeout
	print("TEST 7 uhr karawane=", main.get_node_or_null("Karawane") != null, " gemeldet_tag=", main._caravan_told)
	main.hour = 8.05
	await get_tree().create_timer(1.5).timeout
	print("TEST 8 uhr gemeldet_tag=", main._caravan_told, " tag=", d, " ansagen=", got)
	print("TEST DONE")
	get_tree().quit()
