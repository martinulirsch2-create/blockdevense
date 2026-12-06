extends Node
## Prüft: Burgherr fällt -> Burg leer + Rohstoffhändler mit sinkenden Preisen; Krieger hält Stellung.


func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var boss: Node = null
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_meta("castle") and e.get_meta("castle") == 0:
			boss = e
	var c: Vector2 = Vector2(main.caves[0].center)
	var near := func() -> int:
		var n := 0
		for e in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(e) and e.hp > 0 and Vector2(e.global_position.x, e.global_position.z).distance_to(c) < 26.0:
				n += 1
		return n
	print("TEST castle0 boss=", boss.kind if boss else "none", " enemies before=", near.call(), " world size=", main.SIZE)
	boss.take_damage(999999.0)
	for i in 5:
		await get_tree().process_frame
	var t = main.get_node_or_null("Rohstoffhaendler0")
	print("TEST enemies after=", near.call(), " trader=", t != null)
	Game.add_item("wood", 200)
	var p0: float = t.price("wood")
	var g0: int = Game.money
	var got: int = t.sell("wood", 100)
	print("TEST sold 100 wood for ", got, " gold, price ", snappedf(p0, 0.01), " -> ", snappedf(t.price("wood"), 0.01), " money +", Game.money - g0)
	var w = main.spawn_worker("K", {}, true)
	w.set_job("warrior", true)
	w.toggle_hold()
	print("TEST warrior hold=", w.hold, " prompt=", w.get_prompt(), " activity=", w.activity())
	print("TEST DONE")
	get_tree().quit()
