extends Node
## Test: BD_ROLE=host meldet ein Spiel an und schreibt den Code in BD_CODEFILE; BD_ROLE=join verbindet sich damit.
func _ready() -> void:
	Net.status.connect(func(t): print("STATUS ", t))
	multiplayer.connected_to_server.connect(func(): print("JOIN_OK"))
	multiplayer.peer_connected.connect(func(id): print("PEER ", id))
	var role := OS.get_environment("BD_ROLE")
	var f := OS.get_environment("BD_CODEFILE")
	if role == "host":
		Net.host()
		for i in 200:
			await get_tree().create_timer(0.1).timeout
			if Net.code != "":
				break
		print("CODE ", Net.code)
		var fa := FileAccess.open(f, FileAccess.WRITE)
		fa.store_string(Net.code)
		fa.close()
		await get_tree().create_timer(60.0).timeout
	else:
		var c := FileAccess.get_file_as_string(f).strip_edges()
		print("JOIN ", c)
		Net.join(c)
		await get_tree().create_timer(float(OS.get_environment("BD_WAIT")) if OS.get_environment("BD_WAIT") != "" else 40.0).timeout
	get_tree().quit()
