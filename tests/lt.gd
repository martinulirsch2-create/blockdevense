extends Node
func _all(d: String, out: Array) -> void:
	for f in DirAccess.get_files_at(d):
		f = f.trim_suffix(".import").trim_suffix(".remap")
		if f.get_extension() in ["glb", "gltf", "jpg", "png", "res", "tres", "tscn", "ogg", "wav", "gdshader", "gd", "webp", "exr"] and not d + "/" + f in out:
			out.append(d + "/" + f)
	for s in DirAccess.get_directories_at(d):
		_all(d + "/" + s, out)
func _ready() -> void:
	var t := Time.get_ticks_msec()
	var keep := []
	if FileAccess.file_exists("res://warm.txt"):
		var l := FileAccess.get_file_as_string("res://warm.txt").split("\n", false)
		for f in l:
			ResourceLoader.load_threaded_request(f, "", true)
		for f in l:
			keep.append(ResourceLoader.load_threaded_get(f))
		print("LT warm ", l.size(), " ", Time.get_ticks_msec() - t)
	t = Time.get_ticks_msec()
	var p: PackedScene = load("res://main.tscn")
	print("LT szene ", Time.get_ticks_msec() - t)
	t = Time.get_ticks_msec()
	var m = p.instantiate()
	add_child(m)
	print("LT ready ", Time.get_ticks_msec() - t)
	t = Time.get_ticks_msec()
	for i in 3:
		await get_tree().process_frame
	print("LT bild ", Time.get_ticks_msec() - t)
	if keep.is_empty():
		var a := []
		_all("res://assets", a)
		_all("res://textures", a)
		var o := FileAccess.open("res://warm.txt", FileAccess.WRITE)
		var n := 0
		for f in a:
			if ResourceLoader.has_cached(f) and f.get_extension() in ["glb", "gltf", "jpg", "png", "webp", "res", "tres"]:
				o.store_line(f)
				n += 1
		print("LT gemerkt ", n)
	get_tree().quit()
