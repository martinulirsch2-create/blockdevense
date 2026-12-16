extends Node
## Mehrspieler-Test über Spiel-Code (noray): hostet, schreibt den Code in eine Datei, wartet auf einen Gast.
func _ready() -> void:
	Game.reset()
	Net.my_name = "Host"
	print("TEST host ok=", Net.host())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	var t := 0.0
	while Net.code == "" and t < 60.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	print("TEST code=", Net.code)
	var f := FileAccess.open(OS.get_environment("MP_CODE_FILE"), FileAccess.WRITE)
	f.store_string(Net.code)
	f.close()
	t = 0.0
	while Net.remotes.is_empty() and t < 260.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	print("TEST host remotes=", Net.remotes.size(), " after ", t)
	await get_tree().create_timer(5.0).timeout
	get_tree().quit()
