extends Node
## Spielversion hängt nicht an der Vorladeliste, die make_zip umschreibt (Ordner und Zip müssen zusammen spielen).
func _ready() -> void:
	var p := "res://scripts/warm_list.gd"
	var old := FileAccess.get_file_as_string(p)
	var a: String = Net._calc_version()
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(old + "# x\r\n")
	f.close()
	var b: String = Net._calc_version()
	f = FileAccess.open(p, FileAccess.WRITE)
	f.store_string(old)
	f.close()
	print("TEST version %s %s %s" % [a, b, "OK" if a == b else "FEHLER"])
	print("TEST DONE")
	get_tree().quit()
