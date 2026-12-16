extends Node
## Welcher Teil des Grabens macht den langen ersten Frame?
var last := 0
var ft := 0.0
func _process(_d: float) -> void:
	var now := Time.get_ticks_usec()
	if last > 0:
		ft = (now - last) / 1000.0
	last = now
func _next(name: String, f: Callable) -> void:
	await get_tree().create_timer(0.7).timeout
	f.call()
	await get_tree().process_frame
	await get_tree().process_frame
	var a := ft
	await get_tree().process_frame
	print("TEST ", name, " frame=", snappedf(a, 0.1), " next=", snappedf(ft, 0.1))
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(3.0).timeout
	await _next("nothing", func(): pass)
	await _next("soil_update", func(): main.soil_tex.update(main.soil_img))
	await _next("grass_remove", func(): main._remove_grass(Vector2i(20, 8)))
	await _next("splat_update", func(): main.splat_tex.update(main.splat_img))
	await _next("refresh_terrain", func(): main.refresh_terrain_at(20, 9))
	await get_tree().create_timer(1.0).timeout
	await _next("nothing2", func(): pass)
	get_tree().quit()
