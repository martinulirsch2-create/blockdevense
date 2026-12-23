extends Node
## Arbeiter darf nicht vor dem Totem hängen bleiben. SAVE = Pfad eines Spielstands (Kopie), sonst neue Welt mit einem Arbeiter;
## er holt sich Essen aus der Dorfmitte und muss danach satt sein.
var main


func _ready() -> void:
	Game.reset()
	var sv := OS.get_environment("SAVE")
	if sv != "":
		Game.load_pending = true
		Game.load_path = sv
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.autosave_t = -1e9
	main.trickle_timer = 9999.0
	main.player.set_physics_process(false)
	var ws := get_tree().get_nodes_in_group("workers")
	if ws.is_empty():
		main.spawn_worker("Test", {"accuracy": 5, "speed": 5, "wood": 5, "stone": 5, "farm": 5, "fish": 5, "cook": 5, "fight": 5, "craft": 5}, true)
		ws = get_tree().get_nodes_in_group("workers")
	var w = ws[0]
	if sv == "":
		w.job = "saw"
	print("TEST uhr=", main.hour, " lager=", w._storage(), " essen=", w._food_store(), " vorrat=", Game.EDIBLE.keys().filter(func(f): return Game.count(f) > 0).map(func(f): return [f, Game.count(f)]))
	if sv == "":
		main.hour = 9.0
		Game.add_item("carrot", 6)
	for r in int(OS.get_environment("ROUNDS")) if OS.has_environment("ROUNDS") else 1:
		w.hunger = 29.0
		if OS.has_environment("THIRST"):
			w.hunger = 95.0
			w.thirst = 29.0
		for i in 12:
			await get_tree().create_timer(2.5).timeout
			print("TEST ", i, " h=", snappedf(main.hour, 0.01), " tut=", w.activity(), " pos=", w.global_position.snappedf(0.01), " mitte=", snappedf(Vector2(w.global_position.x, w.global_position.z).length(), 0.01), " hunger=", roundi(w.hunger), " durst=", roundi(w.thirst), " weg=", w.path.size(), " way_ok=", w.way_ok, " no_way=", w.no_way, " err=", w.errand.get("kind", ""), "/", w.errand.get("id", ""), " traegt=", w.carry, " ziel=", w.target, " grund=", w.idle_reason())
			if sv == "" and w.hunger > 40.0:
				break
	print("TEST satt=", w.hunger > 40.0)
	if sv == "":   # ohne Lager: Last in der Dorfmitte abgeben
		w.global_position = Vector3(6, main.top_y(6, 6) + 0.3, 6)
		w.carry = {"wood": 3}
		w.delivering = true
		await get_tree().create_timer(8.0).timeout
		print("TEST abgeliefert=", w.carry.is_empty(), " mitte=", snappedf(Vector2(w.global_position.x, w.global_position.z).length(), 0.01))
	print("TEST DONE")
	get_tree().quit()
