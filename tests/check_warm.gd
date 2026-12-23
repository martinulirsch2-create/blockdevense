extends Node
## Vorladen im Menü: so lange dauert der Weltstart danach (vom Knopf bis zum ersten Bild)
func _ready() -> void:
	var L = preload("res://scripts/loading_screen.gd")
	L.warm()
	var fps := 0.0
	for i in 60:   # Menü muss dabei flüssig bleiben
		var a := Time.get_ticks_usec()
		await get_tree().process_frame
		fps = maxf(fps, (Time.get_ticks_usec() - a) / 1000.0)
	print("TEST langes Bild beim Vorladen ms ", fps)
	while ResourceLoader.load_threaded_get_status("res://main.tscn") == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	var t := Time.get_ticks_msec()
	var m = ResourceLoader.load_threaded_get("res://main.tscn").instantiate()
	add_child(m)
	print("TEST welt ms ", Time.get_ticks_msec() - t)
	for i in 3:
		await get_tree().process_frame
	print("TEST erstes bild ms ", Time.get_ticks_msec() - t)
	print("TEST DONE")
	get_tree().quit()
