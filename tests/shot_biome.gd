extends Node
## Biome: Bilder im Schnee (Norden) und in der Wüste (Süden) -> SHOT_DIR/biome_snow.png, biome_desert.png
func _ready() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	print("TEST cacti=", main.cacti_count, " biome(0,-220)=", main.biome(0, -220), " biome(0,220)=", main.biome(0, 220), " biome(0,0)=", main.biome(0, 0))
	main.hour = 12.0
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.current = true
	var fl := 0
	for l in main.lakes:
		if l.get("frozen", false):
			fl += 1
	print("TEST frozen_lakes=", fl, " of ", main.lakes.size())
	var ice = null
	for l in main.lakes:
		if l.get("frozen", false):
			ice = l
	if ice:
		var c: Vector2 = ice.center
		main.player.global_position = Vector3(c.x, ice.h + 2.0, c.y)
		await get_tree().create_timer(1.5).timeout
		print("TEST on_ice_y=", snappedf(main.player.global_position.y, 0.01), " lake_h=", ice.h, " water_level=", main.water_level(c.x, c.y))
		cam.global_position = Vector3(c.x - ice.r - 6, ice.h + 7, c.y + ice.r + 6)
		cam.look_at(Vector3(c.x, ice.h, c.y))
		await get_tree().create_timer(2.0).timeout
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/biome_ice.png")
	for b in [["snow", -205.0, -1.0], ["desert", 215.0, 1.0], ["edge", -120.0, -1.0], ["edge_s", 120.0, 1.0]]:
		var z: float = b[1]
		main.player.global_position = Vector3(60, main.top_y(60, z) + 1.0, z)
		cam.global_position = Vector3(60, main.top_y(60, z) + 12.0, z - b[2] * 4.0)
		cam.look_at(Vector3(60, main.top_y(60, z), z + b[2] * 30.0))
		await get_tree().create_timer(2.5).timeout
		get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/biome_" + b[0] + ".png")
	get_tree().quit()
