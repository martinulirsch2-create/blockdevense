extends Node
## Mehrspieler über noray (Host): hosten, Spiel-Code in SHOT_DIR/noray_code.txt schreiben, auf Mitspieler warten.
## Zusammen mit tests/mp_noray_join.tscn starten.

func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var f := OS.get_environment("SHOT_DIR") + "/noray_code.txt"
	DirAccess.remove_absolute(f)
	Game.reset()
	Net.my_name = "Host"
	print("TEST nhost ok=", Net.host())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	for n in get_tree().get_nodes_in_group("inhabitants"):
		n.hp = 1.0e6
	var t := 0.0
	while Net.code == "" and t < 20.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	print("TEST nhost code_len=", Net.code.length(), " is_code=", Net.is_code(Net.code))
	var fa := FileAccess.open(f, FileAccess.WRITE)
	fa.store_string(Net.code)
	fa.close()
	t = 0.0
	while Net.remotes.is_empty() and t < 100.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	print("TEST nhost remotes=", Net.remotes.size(), " names=", Net.names.values(), " took=", t)
	await get_tree().create_timer(8.0).timeout
	print("TEST DONE")
	get_tree().quit()
