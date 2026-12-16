extends Node
## Pfeilwahl: R halten, Maus nach rechts (Silberpfeile), R loslassen; Schuss nimmt Silberpfeile. SHOT_DIR = Bild vom Rad.
func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.trickle_timer = 9999.0
	var p = main.player
	for k in ["arrow", "feather_arrow", "silver_arrow", "fire_arrow"]:
		Game.add_item(k, 5)
	Game.add_item("bow", 1)
	var key := func(down: bool) -> void:
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_R
		ev.pressed = down
		p._unhandled_input(ev)
	var mv := func(rel: Vector2) -> void:
		var ev := InputEventMouseMotion.new()
		ev.relative = rel
		p._unhandled_input(ev)
	var rot0: float = p.rotation.y
	key.call(true)
	mv.call(Vector2(60, 5))
	mv.call(Vector2(40, -3))
	await get_tree().process_frame
	if dir != "":
		get_viewport().get_texture().get_image().save_png(dir + "/wheel.png")
	print("TEST wheel open=", p.hud.arrow_wheel.visible, " choice=", p.hud.wheel_choice(), " view_turned=", not is_equal_approx(rot0, p.rotation.y))
	key.call(false)
	print("TEST picked=", Game.arrow_pick, " wheel_hidden=", not p.hud.arrow_wheel.visible, " shaft=", p._arrow_shaft())
	key.call(true)
	mv.call(Vector2(-80, 0))
	key.call(false)
	print("TEST left=", Game.arrow_pick)
	key.call(true)
	key.call(false)
	print("TEST center=", Game.arrow_pick, " shaft=", p._arrow_shaft())
	Game.arrow_pick = "silver_arrow"
	Game.remove_items({"silver_arrow": 5})
	print("TEST empty_fallback shaft=", p._arrow_shaft())
	print("TEST DONE")
	get_tree().quit()
