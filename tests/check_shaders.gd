extends Node
## Übersetzt jeden Shader einmal (mit Fenster starten, nicht headless): Fehler erscheinen als "SHADER ERROR" im Protokoll,
## und ein kaputter Shader hat keine Parameterliste mehr.
func _ready() -> void:
	var bad := 0
	var n := 0
	for f in DirAccess.get_files_at("res://shaders"):
		if not f.ends_with(".gdshader"):
			continue
		n += 1
		var s: Shader = load("res://shaders/" + f)
		if s.code.contains("uniform ") and RenderingServer.get_shader_parameter_list(s.get_rid()).is_empty():
			bad += 1
			print("TEST FEHLT Shader ", f)
	print("TEST Shader ", n, " kaputt ", bad)
	print("TEST DONE")
	get_tree().quit()
